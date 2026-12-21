package main

import (
	"context"
	"encoding/json"
	"encoding/xml"
	"fmt"
	"html"
	"io"
	"math/rand"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"
	"unicode"
)

// library searches the ZIM archives through the local kiwix-serve (served under /library).
type library struct {
	base     string
	client   *http.Client
	parallel atomic.Int32  // books searched at once
	budget   time.Duration // time limit for one search across all books
	warm     atomic.Bool
	busy     atomic.Int32 // questions being searched right now; the warm-up waits for them
	mu       sync.RWMutex
	books    []book
}

type book struct {
	Name     string
	Title    string
	Language string
	Articles int
}

type hit struct {
	Book    book
	Title   string
	Path    string // /library/content/<book>/<article>
	Snippet string
	Rank    int // position in that book's own results
	Score   float64
	Text    string // excerpt we hand to the AI
}

func newLibrary(base string) *library {
	l := &library{base: base, client: &http.Client{Timeout: 60 * time.Second}, budget: 8 * time.Second}
	l.parallel.Store(3)
	return l
}

func (l *library) available() bool {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return len(l.books) > 0
}

func (l *library) bookCount() int {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return len(l.books)
}

// load waits for kiwix-serve and reads its catalog of books.
func (l *library) load(ctx context.Context) error {
	if l.base == "" {
		return fmt.Errorf("no library")
	}
	wctx, cancel := context.WithCancel(ctx)
	defer cancel()
	go func() {
		for wctx.Err() == nil {
			if kiwixDied.Load() {
				cancel()
			}
			time.Sleep(500 * time.Millisecond)
		}
	}()
	if !waitHealthy(wctx, l.base+"/library/", 5*time.Minute) {
		return fmt.Errorf("kiwix-serve did not start")
	}
	body, err := l.get(ctx, "/library/catalog/v2/entries?count=-1")
	if err != nil {
		return err
	}
	var feed struct {
		Entries []struct {
			Name     string `xml:"name"`
			Title    string `xml:"title"`
			Language string `xml:"language"`
			Articles int    `xml:"articleCount"`
			Links    []struct {
				Type string `xml:"type,attr"`
				Href string `xml:"href,attr"`
			} `xml:"link"`
		} `xml:"entry"`
	}
	if err := xml.Unmarshal(body, &feed); err != nil {
		return fmt.Errorf("reading the library catalog: %w", err)
	}
	var books []book
	for _, e := range feed.Entries {
		// kiwix-serve names each book after its file (its content link), not the catalog name.
		name := ""
		for _, ln := range e.Links {
			if ln.Type == "text/html" && strings.HasPrefix(ln.Href, "/library/content/") {
				name = strings.TrimPrefix(ln.Href, "/library/content/")
			}
		}
		if name != "" {
			books = append(books, book{Name: name, Title: e.Title, Language: e.Language, Articles: e.Articles})
		}
	}
	if len(books) == 0 {
		return fmt.Errorf("the library catalog is empty")
	}
	l.mu.Lock()
	l.books = books
	l.mu.Unlock()
	return nil
}

func (l *library) get(ctx context.Context, path string) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", l.base+path, nil)
	if err != nil {
		return nil, err
	}
	resp, err := l.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(io.LimitReader(resp.Body, 8<<20))
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("%s: HTTP %d", path, resp.StatusCode)
	}
	return b, nil
}

// search runs the query against every book in parallel and returns the best articles overall.
// Each book's own full-text index (Xapian) does the heavy lifting, so this stays fast even for
// hundreds of GB: nothing is scanned, only looked up.
func (l *library) search(ctx context.Context, terms []string, question string, maxArticles int) []hit {
	l.mu.RLock()
	books := append([]book(nil), l.books...)
	l.mu.RUnlock()
	if len(books) == 0 || len(terms) == 0 {
		return nil
	}
	l.busy.Add(1)
	defer l.busy.Add(-1)

	// A few books at a time: on a spinning hard drive, searching dozens of books at once makes
	// the disk jump around so much that everything slows to a crawl. Books that haven't answered
	// within the time budget are skipped for this question.
	sctx, cancel := context.WithTimeout(ctx, l.budget)
	defer cancel()
	// The core books (Wikipedia, WikiMed, Appropedia) are searched straight away, each on its
	// own, and get extra time: they are big, so a cold search on a hard drive can be slow, but
	// they hold most of the answers. The rest share a few workers and the normal time budget.
	cctx, ccancel := context.WithTimeout(ctx, l.budget+10*time.Second)
	defer ccancel()
	var mu sync.Mutex
	var all []hit
	var wg sync.WaitGroup
	add := func(h []hit) {
		mu.Lock()
		all = append(all, h...)
		mu.Unlock()
	}
	// Focused books on the question's subject (e.g. Interpersonal Skills Q&A for a dispute with a
	// neighbour) join the core books, and the medical encyclopedias only count as core for
	// medical questions.
	words := subjectWords(terms, question)
	medical := matchesAny(words, medicalStems)
	focus := focusBooks(prioritise(books), words, 3)
	queue := make(chan book, len(books))
	for _, b := range prioritise(books) {
		if focus[b.Name] || (isCore(b) && (medical || !isMedical(b))) {
			wg.Add(1)
			go func(b book) {
				defer wg.Done()
				add(l.searchBook(cctx, b, terms))
			}(b)
		} else {
			queue <- b
		}
	}
	close(queue)
	for w := 0; w < max(1, int(l.parallel.Load())); w++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for b := range queue {
				if sctx.Err() != nil {
					return
				}
				add(l.searchBook(sctx, b, terms))
			}
		}()
	}
	wg.Wait()

	// Score: the book's own ranking, plus how many search words appear in the title and snippet.
	for i := range all {
		h := &all[i]
		h.Score = 3.0 / float64(h.Rank+1)
		title := strings.ToLower(h.Title)
		snip := strings.ToLower(h.Snippet)
		inTitle := 0
		for _, t := range terms {
			if strings.Contains(title, stemPrefix(t)) {
				h.Score += 2
				inTitle++
			}
			if strings.Contains(snip, stemPrefix(t)) {
				h.Score += 0.5
			}
		}
		if inTitle == 0 {
			h.Score = max(0.01, h.Score-1.5) // no search word in the title: probably only mentions the subject
		}
		if focus[h.Book.Name] {
			h.Score += 1 // a book on exactly this subject
		}
		phrase := strings.Join(terms[:min(2, len(terms))], " ")
		if strings.EqualFold(strings.TrimSpace(h.Title), strings.Join(terms, " ")) || strings.EqualFold(strings.TrimSpace(h.Title), phrase) {
			h.Score += 6 // the article is about exactly this
		} else if len(terms) > 1 && strings.Contains(title, strings.ToLower(phrase)) {
			h.Score += 3 // the title has the key phrase, e.g. "Concentrated solar still"
		}

		// Index and navigation pages ("Category:...", "Portal:...") make poor sources.
		if i := strings.Index(h.Title, ":"); i > 0 && i < 12 && !strings.Contains(h.Title[:i], " ") {
			h.Score = -1
		}
	}
	sort.SliceStable(all, func(i, j int) bool { return all[i].Score > all[j].Score })

	// Take the best, at most 2 per book and no duplicate titles.
	var out []hit
	perBook := map[string]int{}
	seen := map[string]bool{}
	for _, h := range all {
		key := strings.ToLower(h.Title)
		if h.Score < 0 || seen[key] || perBook[h.Book.Name] >= 2 {
			continue
		}
		seen[key] = true
		perBook[h.Book.Name]++
		out = append(out, h)
		if len(out) == maxArticles {
			break
		}
	}
	return out
}

func (l *library) searchBook(ctx context.Context, b book, terms []string) []hit {
	// Kiwix full-text search needs every word to match, so drop the least important words
	// (the AI lists the most important first) until something is found.
	// At most two tries per book (all words, then the two most important) to keep disk reads low.
	tries := []int{len(terms)}
	if len(terms) > 2 {
		tries = append(tries, 2)
	}
	for _, n := range tries {
		hits, err := l.fullText(ctx, b, strings.Join(terms[:n], " "), 4)
		if err != nil {
			if ctx.Err() != nil {
				return nil
			}
			// No full-text index in this book: look the words up in its titles instead.
			return l.titles(ctx, b, strings.Join(terms, " "), 2)
		}
		if len(hits) > 0 {
			return hits
		}
	}
	return nil
}

func (l *library) fullText(ctx context.Context, b book, q string, n int) ([]hit, error) {
	v := url.Values{"books.name": {b.Name}, "pattern": {q}, "format": {"xml"}, "pageLength": {fmt.Sprint(n)}}
	body, err := l.get(ctx, "/library/search?"+v.Encode())
	if err != nil {
		return nil, err
	}
	var rss struct {
		Items []struct {
			Title       string `xml:"title"`
			Link        string `xml:"link"`
			Description string `xml:"description"`
		} `xml:"channel>item"`
	}
	if err := xml.Unmarshal(body, &rss); err != nil {
		return nil, err
	}
	var hits []hit
	for i, it := range rss.Items {
		hits = append(hits, hit{Book: b, Title: it.Title, Path: it.Link, Snippet: stripTags(it.Description), Rank: i})
	}
	return hits, nil
}

func (l *library) titles(ctx context.Context, b book, q string, n int) []hit {
	v := url.Values{"content": {b.Name}, "term": {q}, "count": {fmt.Sprint(n)}}
	body, err := l.get(ctx, "/library/suggest?"+v.Encode())
	if err != nil {
		return nil
	}
	var sugg []struct {
		Label string `json:"label"`
		Value string `json:"value"`
		Kind  string `json:"kind"`
		Path  string `json:"path"`
	}
	if json.Unmarshal(body, &sugg) != nil {
		return nil
	}
	var hits []hit
	for i, s := range sugg {
		if s.Kind != "path" || s.Path == "" {
			continue
		}
		p := "/library/content/" + b.Name + "/" + strings.TrimPrefix(s.Path, "/")
		hits = append(hits, hit{Book: b, Title: stripTags(s.Value), Path: p, Rank: i + 2})
	}
	return hits
}

// read fetches an article and keeps the paragraphs that best match the search words.
func (l *library) read(ctx context.Context, h *hit, terms []string, budget int) error {
	body, err := l.get(ctx, h.Path)
	if err != nil {
		return err
	}
	paras := articleParagraphs(string(body))
	if len(paras) == 0 {
		h.Text = h.Snippet
		return nil
	}
	type scored struct {
		i     int
		score float64
	}
	var ss []scored
	for i, p := range paras {
		lp := strings.ToLower(p)
		s := 0.0
		for j, t := range terms {
			c := strings.Count(lp, stemPrefix(t))
			if c > 0 {
				w := 1.0 / float64(j+1) // earlier words matter more
				s += w * (1 + 0.3*float64(min(c, 5)))
			}
		}
		if i == 0 {
			s += 0.8 // the opening paragraph usually defines the topic
		}
		ss = append(ss, scored{i, s})
	}
	sort.SliceStable(ss, func(a, b int) bool { return ss[a].score > ss[b].score })
	keep := map[int]bool{}
	used := 0
	for _, s := range ss {
		if s.score <= 0 {
			break
		}
		p := paras[s.i]
		if used+len(p) > budget {
			if used > budget/2 {
				continue
			}
			p = p[:budget-used]
		}
		keep[s.i] = true
		used += len(p)
		if used >= budget {
			break
		}
	}
	var b strings.Builder
	for i, p := range paras {
		if keep[i] {
			if len(p) > budget {
				p = p[:budget]
			}
			b.WriteString(p)
			b.WriteString("\n")
		}
	}
	h.Text = strings.TrimSpace(b.String())
	if h.Text == "" {
		h.Text = h.Snippet
	}
	return nil
}

var (
	reDrop  = regexp.MustCompile(`(?is)<(script|style|noscript|svg|math|table|figure|nav|footer|header|sup)\b.*?</(script|style|noscript|svg|math|table|figure|nav|footer|header|sup)>`)
	reBlock = regexp.MustCompile(`(?i)</?(p|div|li|h[1-6]|br|dd|dt|pre|blockquote|section|tr)\b[^>]*>`)
	reTag   = regexp.MustCompile(`(?s)<[^>]*>`)
	reSpace = regexp.MustCompile(`[ \t\r\f\v\x{00a0}]+`)
	reBody  = regexp.MustCompile(`(?is)<body[^>]*>(.*)</body>`)
)

func stripTags(s string) string {
	s = reTag.ReplaceAllString(s, "")
	return strings.TrimSpace(reSpace.ReplaceAllString(html.UnescapeString(s), " "))
}

// articleParagraphs turns article HTML into plain-text paragraphs, dropping tables, menus and
// references, and very short lines.
func articleParagraphs(page string) []string {
	if m := reBody.FindStringSubmatch(page); m != nil {
		page = m[1]
	}
	page = reDrop.ReplaceAllString(page, " ")
	page = reBlock.ReplaceAllString(page, "\n")
	page = reTag.ReplaceAllString(page, "")
	page = html.UnescapeString(page)
	var out []string
	for _, line := range strings.Split(page, "\n") {
		line = strings.TrimSpace(reSpace.ReplaceAllString(line, " "))
		if len(line) < 60 || !strings.ContainsAny(line, ".:;!?") {
			continue
		}
		lower := strings.ToLower(line)
		if strings.HasPrefix(lower, "retrieved from") || strings.HasPrefix(lower, "this article") && strings.Contains(lower, "license") {
			continue
		}
		out = append(out, line)
	}
	return out
}

// stemPrefix is a crude stem: "bleeding" and "bleed" both match "blee"-ish prefixes. It keeps
// at least 4 letters so short words stay exact.
func stemPrefix(t string) string {
	t = strings.ToLower(t)
	r := []rune(t)
	if len(r) <= 4 {
		return t
	}
	n := len(r) - 2
	if n < 4 {
		n = 4
	}
	if n > 7 {
		n = 7
	}
	return string(r[:n])
}

var stopwords = map[string]bool{}

func init() {
	for _, w := range strings.Fields(`a an the and or but if of to in on at by for with from into onto about as is are was were be been being
	do does did doing have has had having i me my we our you your he she it its they them their this that these those
	what which who whom whose when where why how can could should would will shall may might must not no yes so than then
	there here just also very too more most much many some any all each few other such own same only up down out over under
	again further once please tell explain show give help need want know find search keywords query library
	design construction materials material methods method types type ways way guide guides process techniques technique
	steps step instructions tips basics overview information`) {
		stopwords[w] = true
	}
}

// cleanTerms splits text into search words, dropping punctuation, duplicates and filler words.
func cleanTerms(s string, max int) []string {
	f := strings.FieldsFunc(s, func(r rune) bool { return !unicode.IsLetter(r) && !unicode.IsDigit(r) && r != '-' && r != '\'' })
	var out []string
	seen := map[string]bool{}
	for _, w := range f {
		w = strings.Trim(strings.ToLower(w), "-'")
		if len(w) < 2 || stopwords[w] || seen[w] {
			continue
		}
		seen[w] = true
		out = append(out, w)
		if len(out) == max {
			break
		}
	}
	return out
}

// warmUp runs one small search in every book, one book at a time, while the AI model is still
// loading. That pulls the start of each search index into memory, so the first real question
// doesn't have to wait for a cold disk.
func (l *library) warmUp(ctx context.Context) {
	l.mu.RLock()
	books := append([]book(nil), l.books...)
	l.mu.RUnlock()
	for _, b := range books {
		// A real question comes first: on a hard drive the warm-up reads would slow it down.
		for l.busy.Load() > 0 && ctx.Err() == nil {
			time.Sleep(200 * time.Millisecond)
		}
		if ctx.Err() != nil {
			return
		}
		wctx, cancel := context.WithTimeout(ctx, 60*time.Second)
		_, _ = l.fullText(wctx, b, "water", 1)
		cancel()
	}
	l.warm.Store(true)
}

// probeSpeed reads 4 KB at 24 random places in the largest archive and returns the middle time.
// The archive is far bigger than any memory cache, so these are real reads from the drive: a
// spinning hard drive has to move its head for each one (about 10 to 20 ms), while a USB stick
// or SSD answers in about a millisecond or less.
func probeSpeed(files []string) time.Duration {
	var path string
	var size int64
	for _, f := range files {
		if st, err := os.Stat(f); err == nil && st.Size() > size {
			path, size = f, st.Size()
		}
	}
	if size < 1<<30 {
		return 0 // too small to get past the cache
	}
	fh, err := os.Open(path)
	if err != nil {
		return 0
	}
	defer fh.Close()
	buf := make([]byte, 4096)
	rng := rand.New(rand.NewSource(time.Now().UnixNano()))
	var times []time.Duration
	for i := 0; i < 24; i++ {
		off := rng.Int63n(size-4096) &^ 4095
		t := time.Now()
		if _, err := fh.ReadAt(buf, off); err != nil {
			return 0
		}
		times = append(times, time.Since(t))
	}
	sort.Slice(times, func(i, j int) bool { return times[i] < times[j] })
	return times[len(times)/2]
}

// prioritise puts the broadest, most useful books first, so they are searched even if the time
// budget runs out on a slow drive.
func prioritise(books []book) []book {
	rank := func(b book) int {
		n := strings.ToLower(b.Name + " " + b.Title)
		switch {
		case strings.Contains(n, "medicine") || strings.Contains(n, "wikimed"):
			return 0
		case strings.Contains(n, "wikipedia"):
			return 1
		case strings.Contains(n, "survival") || strings.Contains(n, "prepper") || strings.Contains(n, "first aid") || strings.Contains(n, "wikihow"):
			return 2
		case strings.Contains(n, "gutenberg") || strings.Contains(n, "khan") || strings.Contains(n, "openstreetmap") || strings.Contains(n, "maps"):
			return 4
		}
		return 3
	}
	// Within the same rank, smaller books first: they answer fastest, and focused books (a Q&A
	// site on one subject) are often the best source, so they shouldn't wait behind big ones.
	out := append([]book(nil), books...)
	sort.SliceStable(out, func(i, j int) bool {
		ri, rj := rank(out[i]), rank(out[j])
		if ri != rj {
			return ri < rj
		}
		return out[i].Articles < out[j].Articles
	})
	return out
}

// isCore marks the big general references that are always searched in full.
func isCore(b book) bool {
	n := strings.ToLower(b.Name + " " + b.Title)
	return strings.Contains(n, "wikipedia") || strings.Contains(n, "wikimed") || strings.Contains(n, "medicine") || strings.Contains(n, "appropedia")
}
