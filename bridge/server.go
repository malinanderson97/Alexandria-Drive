package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io/fs"
	"log"
	"net/http"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const systemPrompt = `You are the Alexandria Drive assistant, an offline survival and general knowledge assistant running on the user's own computer with no internet.
When library excerpts are given, base your answer on them and cite them like [1] or [2] right after the facts they support.
If the excerpts don't cover the question, say so in one short sentence, then answer from your own knowledge and say that part is not from the library.
Be practical and clear: short paragraphs or numbered steps. For medical, electrical or other dangerous tasks, give the key safety warnings.`

const queryPrompt = `You write search words for an offline encyclopedia (Wikipedia, WikiMed, survival and repair guides).
Read the conversation and reply with 2 to 4 search words for the user's LAST message.
Put the topic's own name first and keep it whole, for example "solar still", "tourniquet", "water purification", "splint fracture".
Don't add general words like design, construction, materials, methods, types or guide.
Reply with the words only, nothing else.
If the last message needs no lookup (a greeting, thanks, or a question about the previous answer's wording), reply: NONE`

type server struct {
	cfg      config
	lib      *library
	ai       *llm
	mux      *http.ServeMux
	ready    atomic.Bool
	articles int
	excerpt  int
	busy     sync.Mutex
}

func newServer(c config, lib *library, ai *llm) *server {
	s := &server{cfg: c, lib: lib, ai: ai, mux: http.NewServeMux(), articles: 4, excerpt: 1500}
	ui, _ := fs.Sub(uiFiles, "ui")
	files := http.FileServer(http.FS(ui))
	s.mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		// Never let the browser keep an old copy of the page (see below).
		w.Header().Set("Cache-Control", "no-store")
		files.ServeHTTP(w, r)
	})
	// Older kits ran llama-server's own chat page on this same port. That page installs a
	// service worker, so the browser keeps showing it from its own store even though the bridge
	// is answering now. Two ways out, whichever the browser reaches first:
	//  - its API requests still come here: pass them on to llama-server so the old page works,
	//    and tell the browser to drop the cache and the service worker for this address;
	//  - the browser checks for a newer service worker: give it one that removes itself and
	//    reloads the page, which then comes from the bridge.
	llamaProxy := newKiwixProxy(ai.base)
	for _, p := range []string{"/props", "/v1/", "/slots", "/models", "/completion", "/tokenize", "/detokenize", "/apply-template"} {
		s.mux.HandleFunc(p, func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Clear-Site-Data", `"cache", "storage"`)
			llamaProxy.ServeHTTP(w, r)
		})
	}
	for _, p := range []string{"/service-worker.js", "/sw.js"} {
		s.mux.HandleFunc(p, func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Content-Type", "application/javascript")
			w.Header().Set("Cache-Control", "no-store")
			w.Write([]byte(removeServiceWorker))
		})
	}
	s.mux.HandleFunc("/api/status", s.status)
	s.mux.HandleFunc("/api/chat", s.chat)
	s.mux.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		if !s.ready.Load() {
			http.Error(w, "loading", http.StatusServiceUnavailable)
			return
		}
		w.Write([]byte("ok"))
	})
	s.mux.Handle("/library/", newKiwixProxy(lib.base))
	return s
}

// removeServiceWorker replaces the old chat page's service worker with one that unregisters
// itself and reloads every open tab.
const removeServiceWorker = `self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    await self.registration.unregister();
    for (const key of await caches.keys()) await caches.delete(key);
    for (const client of await self.clients.matchAll({ type: 'window' })) client.navigate(client.url);
  })());
});
`

func (s *server) setReady() { s.ready.Store(true) }

func (s *server) ServeHTTP(w http.ResponseWriter, r *http.Request) { s.mux.ServeHTTP(w, r) }

func (s *server) status(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]any{
		"ready":   s.ready.Load(),
		"model":   s.cfg.modelLabel,
		"books":   s.lib.bookCount(),
		"version": version,
	})
}

type chatRequest struct {
	Messages   []message `json:"messages"`
	UseLibrary bool      `json:"useLibrary"`
}

type source struct {
	N     int    `json:"n"`
	Title string `json:"title"`
	Book  string `json:"book"`
	URL   string `json:"url"`
}

func (s *server) chat(w http.ResponseWriter, r *http.Request) {
	if r.Method != "POST" {
		http.Error(w, "POST only", http.StatusMethodNotAllowed)
		return
	}
	var req chatRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || len(req.Messages) == 0 {
		http.Error(w, "bad request", http.StatusBadRequest)
		return
	}
	flusher, ok := w.(http.Flusher)
	if !ok {
		http.Error(w, "streaming not supported", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	send := func(kind string, v any) {
		b, _ := json.Marshal(map[string]any{"type": kind, "data": v})
		fmt.Fprintf(w, "data: %s\n\n", b)
		flusher.Flush()
	}
	ctx := r.Context()
	if !s.ready.Load() {
		send("error", "The AI model is still loading. Try again in a moment.")
		return
	}
	// One question at a time: the AI is much faster when it isn't sharing the CPU.
	s.busy.Lock()
	defer s.busy.Unlock()

	msgs := trimHistory(req.Messages, 8, 2500)
	last := msgs[len(msgs)-1]
	if last.Role != "user" {
		send("error", "The last message must be a question.")
		return
	}
	start := time.Now()
	timings := map[string]float64{}

	excerpts := ""
	if req.UseLibrary && s.lib.available() {
		send("status", "Choosing search words...")
		t0 := time.Now()
		terms := s.searchTerms(ctx, msgs)
		timings["searchWords"] = time.Since(t0).Seconds()
		if len(terms) > 0 {
			send("status", fmt.Sprintf("Searching %d books for: %s", s.lib.bookCount(), strings.Join(terms, " ")))
			t1 := time.Now()
			hits := s.lib.search(ctx, terms, last.Content, s.articles)
			timings["search"] = time.Since(t1).Seconds()
			if len(hits) > 0 {
				send("status", fmt.Sprintf("Reading %d articles...", len(hits)))
				t2 := time.Now()
				var wg sync.WaitGroup
				for i := range hits {
					wg.Add(1)
					go func(h *hit) {
						defer wg.Done()
						if err := s.lib.read(ctx, h, terms, s.excerpt); err != nil {
							h.Text = h.Snippet
						}
					}(&hits[i])
				}
				wg.Wait()
				timings["read"] = time.Since(t2).Seconds()
				var b strings.Builder
				var srcs []source
				n := 0
				for _, h := range hits {
					if strings.TrimSpace(h.Text) == "" {
						continue
					}
					n++
					fmt.Fprintf(&b, "[%d] %s (from %s)\n%s\n\n", n, h.Title, h.Book.Title, h.Text)
					srcs = append(srcs, source{N: n, Title: h.Title, Book: h.Book.Title, URL: h.Path})
				}
				excerpts = b.String()
				send("sources", srcs)
			} else {
				send("sources", []source{})
			}
		}
	}

	final := []message{{Role: "system", Content: systemPrompt}}
	final = append(final, msgs[:len(msgs)-1]...)
	q := last.Content
	if excerpts != "" {
		q = "Library excerpts:\n\n" + excerpts + "Using the excerpts above, answer this: " + last.Content
	}
	final = append(final, message{Role: "user", Content: q})

	send("status", "Writing the answer...")
	t3 := time.Now()
	first := true
	err := s.ai.stream(ctx, final, func(tok string) {
		if first {
			timings["firstWord"] = time.Since(t3).Seconds()
			first = false
		}
		send("token", tok)
	})
	timings["answer"] = time.Since(t3).Seconds()
	timings["total"] = time.Since(start).Seconds()
	if err != nil && ctx.Err() == nil {
		send("error", err.Error())
		return
	}
	log.Printf("Answered in %.1fs (search words %.1fs, search %.2fs, read %.2fs, first word %.1fs)",
		timings["total"], timings["searchWords"], timings["search"], timings["read"], timings["firstWord"])
	send("done", timings)
}

// searchTerms asks the AI for a few search words; if that fails, it uses the question's own words.
func (s *server) searchTerms(ctx context.Context, msgs []message) []string {
	var convo strings.Builder
	from := len(msgs) - 3
	if from < 0 {
		from = 0
	}
	for _, m := range msgs[from:] {
		c := m.Content
		if len(c) > 600 {
			c = c[:600] + "..."
		}
		fmt.Fprintf(&convo, "%s: %s\n", m.Role, c)
	}
	qctx, cancel := context.WithTimeout(ctx, 90*time.Second)
	defer cancel()
	out, err := s.ai.complete(qctx, []message{
		{Role: "system", Content: queryPrompt},
		{Role: "user", Content: convo.String()},
	}, 24)
	if err == nil {
		out = strings.TrimSpace(out)
		if strings.HasPrefix(strings.ToUpper(out), "NONE") {
			return nil
		}
		if t := cleanTerms(out, 4); len(t) > 0 {
			return t
		}
	} else {
		log.Printf("Search words step failed, using the question's own words: %v", err)
	}
	return cleanTerms(msgs[len(msgs)-1].Content, 5)
}

func trimHistory(msgs []message, maxMsgs, maxChars int) []message {
	var out []message
	for _, m := range msgs {
		if m.Role != "user" && m.Role != "assistant" {
			continue
		}
		if len(m.Content) > maxChars {
			m.Content = m.Content[:maxChars] + "..."
		}
		out = append(out, m)
	}
	if len(out) > maxMsgs {
		out = out[len(out)-maxMsgs:]
	}
	for len(out) > 1 && out[0].Role != "user" {
		out = out[1:]
	}
	return out
}
