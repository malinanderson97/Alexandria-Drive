// alexandria-drive-bridge connects the local AI (llama.cpp) to the offline Kiwix library on the same drive.
//
// It starts llama-server and kiwix-serve in the background, then serves a chat page. For each
// question it asks the AI for search words, searches the full-text index of every ZIM archive on
// the drive (through kiwix-serve, never the internet), reads the best matching articles, and has
// the AI answer from them with numbered sources you can click to open the article.
//
//	alexandria-drive-bridge --root D:\Alexandria-Drive --model D:\Alexandria-Drive\models\gemma-4-E4B\gemma-4-E4B-it-Q4_K_M.gguf
package main

import (
	"context"
	"embed"
	"flag"
	"fmt"
	"io"
	"io/fs"
	"log"
	"net"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"sync/atomic"
	"syscall"
	"time"
)

//go:embed ui
var uiFiles embed.FS

// kiwixDied is set if kiwix-serve exits, so we stop waiting for it.
var kiwixDied atomic.Bool

var version = "dev"

type config struct {
	root           string
	model          string
	mmproj         string
	modelLabel     string
	llamaServer    string
	kiwixServe     string
	zimDirs        string
	ctx            int
	searchParallel int
	searchBudget   int
	threads        int
	port           int
	llamaPort      int
	kiwixPort      int
	llamaURL       string
	kiwixURL       string
	noBrowser      bool
	logDir         string
}

func main() {
	var c config
	flag.StringVar(&c.root, "root", "", "Alexandria Drive folder (holds apps, models and kiwix). Default: two folders up from this program")
	flag.StringVar(&c.model, "model", "", "GGUF model file to load")
	flag.StringVar(&c.mmproj, "mmproj", "", "optional vision projector (mmproj) file for the model")
	flag.StringVar(&c.modelLabel, "label", "", "model name shown in the chat page")
	flag.StringVar(&c.llamaServer, "llama-server", "", "path to llama-server (default: search ROOT/apps/llama.cpp)")
	flag.StringVar(&c.kiwixServe, "kiwix-serve", "", "path to kiwix-serve (default: search ROOT/apps/kiwix-tools)")
	flag.StringVar(&c.zimDirs, "zim-dir", "", "folder(s) holding .zim files, separated by ';' (default: ROOT/kiwix/zim)")
	flag.IntVar(&c.ctx, "ctx", 8192, "AI context size in tokens")
	flag.IntVar(&c.threads, "threads", 0, "CPU threads for the AI (0 = llama.cpp default)")
	flag.IntVar(&c.searchParallel, "search-parallel", 3, "how many books to search at once (lower is better for spinning hard drives)")
	flag.IntVar(&c.searchBudget, "search-seconds", 8, "give up on books that haven't answered after this many seconds")
	flag.IntVar(&c.port, "port", 8080, "port for the chat page")
	flag.IntVar(&c.llamaPort, "llama-port", 8079, "internal port for llama-server")
	flag.IntVar(&c.kiwixPort, "kiwix-port", 8082, "internal port for kiwix-serve")
	flag.StringVar(&c.llamaURL, "llama-url", "", "use an already running llama-server at this URL instead of starting one")
	flag.StringVar(&c.kiwixURL, "kiwix-url", "", "use an already running kiwix-serve at this URL (must be served under /library) instead of starting one")
	flag.BoolVar(&c.noBrowser, "no-browser", false, "don't open the web browser")
	flag.StringVar(&c.logDir, "log-dir", "", "folder for llama-server and kiwix-serve logs (default: system temp folder)")
	showVersion := flag.Bool("version", false, "print version and exit")
	flag.Parse()
	if *showVersion {
		fmt.Println("alexandria-drive-bridge", version)
		return
	}
	log.SetFlags(log.Ltime)

	if c.root == "" {
		if exe, err := os.Executable(); err == nil {
			c.root = filepath.Dir(filepath.Dir(filepath.Dir(exe))) // ROOT/apps/alexandria-drive-bridge/<exe>
		}
	}
	if c.logDir == "" {
		c.logDir = os.TempDir()
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	var children []*exec.Cmd
	defer func() {
		for _, cmd := range children {
			if cmd.Process != nil {
				_ = cmd.Process.Kill()
			}
		}
	}()

	// --- Kiwix library -------------------------------------------------------------------
	kiwixBase := c.kiwixURL
	var zims []string
	var readTime time.Duration
	if kiwixBase == "" {
		zims = findZims(c)
		// Check how fast the drive is before anything else starts reading from it (well under a
		// second, even on a spinning hard drive).
		readTime = probeSpeed(zims)
		serve := c.kiwixServe
		if serve == "" {
			serve = findExe(filepath.Join(c.root, "apps", "kiwix-tools"), "kiwix-serve")
		}
		switch {
		case len(zims) == 0:
			log.Printf("No .zim library files found, so the AI will answer without the library.")
		case serve == "":
			log.Printf("kiwix-serve was not found in %s, so the AI will answer without the library.", filepath.Join(c.root, "apps", "kiwix-tools"))
		default:
			args := []string{"--address=127.0.0.1", "--port=" + strconv.Itoa(c.kiwixPort), "--urlRootLocation=/library", "--threads=8", "--skipInvalid"}
			args = append(args, zims...)
			cmd, err := startChild(serve, args, filepath.Join(c.logDir, "alexandria-drive-kiwix-serve.log"))
			if err != nil {
				log.Printf("Could not start kiwix-serve: %v", err)
			} else {
				children = append(children, cmd)
				kiwixBase = fmt.Sprintf("http://127.0.0.1:%d", c.kiwixPort)
				log.Printf("Library: %d archives", len(zims))
				kiwixLog := filepath.Join(c.logDir, "alexandria-drive-kiwix-serve.log")
				go func() {
					_ = cmd.Wait()
					if ctx.Err() == nil {
						log.Printf("The library program (kiwix-serve) stopped, so the AI will answer without the library. See %s", kiwixLog)
						kiwixDied.Store(true)
					}
				}()
			}
		}
	}

	// --- AI model ------------------------------------------------------------------------
	llamaBase := c.llamaURL
	if llamaBase == "" {
		if c.model == "" {
			log.Fatal("No model given. Use --model <file.gguf> (start-ai-chat does this for you).")
		}
		server := c.llamaServer
		if server == "" {
			server = findExe(filepath.Join(c.root, "apps", "llama.cpp"), "llama-server")
		}
		if server == "" {
			log.Fatalf("llama-server was not found in %s. Run the installer first.", filepath.Join(c.root, "apps", "llama.cpp"))
		}
		args := []string{"-m", c.model, "-c", strconv.Itoa(c.ctx), "--host", "127.0.0.1", "--port", strconv.Itoa(c.llamaPort)}
		if c.mmproj != "" {
			if _, err := os.Stat(c.mmproj); err == nil {
				args = append(args, "--mmproj", c.mmproj)
			}
		}
		if c.threads > 0 {
			args = append(args, "-t", strconv.Itoa(c.threads))
		}
		cmd, err := startChild(server, args, filepath.Join(c.logDir, "alexandria-drive-llama-server.log"))
		if err != nil {
			log.Fatalf("Could not start llama-server: %v", err)
		}
		children = append(children, cmd)
		llamaBase = fmt.Sprintf("http://127.0.0.1:%d", c.llamaPort)
		go func() {
			_ = cmd.Wait()
			if ctx.Err() == nil {
				log.Printf("The AI program stopped. See %s", filepath.Join(c.logDir, "alexandria-drive-llama-server.log"))
				stop()
			}
		}()
	}
	if c.modelLabel == "" && c.model != "" {
		c.modelLabel = strings.TrimSuffix(filepath.Base(c.model), ".gguf")
	}

	lib := newLibrary(kiwixBase)
	lib.parallel.Store(int32(max(1, c.searchParallel)))
	parallelSet := false
	flag.Visit(func(f *flag.Flag) {
		if f.Name == "search-parallel" {
			parallelSet = true
		}
	})
	// Fast drives (USB sticks, SSDs) search more books at once; spinning hard drives keep the
	// gentle default so the disk doesn't thrash.
	if !parallelSet && len(zims) >= 6 && readTime > 0 {
		ms := float64(readTime.Microseconds()) / 1000
		if readTime < 4*time.Millisecond {
			lib.parallel.Store(8)
			log.Printf("Fast drive (%.1f ms per read): searching 8 books at once", ms)
		} else {
			log.Printf("Slow drive, probably a spinning hard drive (%.1f ms per read): searching %d books at once", ms, lib.parallel.Load())
		}
	}
	lib.budget = time.Duration(max(2, c.searchBudget)) * time.Second
	ai := &llm{base: llamaBase}
	srv := newServer(c, lib, ai)

	ln, err := net.Listen("tcp", fmt.Sprintf("127.0.0.1:%d", c.port))
	if err != nil {
		log.Fatalf("Port %d is busy. Is the AI chat already open in another window? (%v)", c.port, err)
	}
	httpSrv := &http.Server{Handler: srv}
	go func() {
		if err := httpSrv.Serve(ln); err != nil && err != http.ErrServerClosed {
			log.Fatal(err)
		}
	}()
	pageURL := fmt.Sprintf("http://127.0.0.1:%d", c.port)

	go func() {
		if kiwixBase != "" {
			if err := lib.load(ctx); err != nil {
				log.Printf("Library search is not available: %v", err)
			} else {
				log.Printf("Library ready: %d books searchable", len(lib.books))
				t := time.Now()
				lib.warmUp(ctx)
				log.Printf("Library search index warmed up in %.0fs", time.Since(t).Seconds())
			}
		}
	}()
	go func() {
		log.Printf("Loading the AI model. This can take a minute or two from a USB drive...")
		if waitHealthy(ctx, llamaBase+"/health", 20*time.Minute) {
			srv.setReady()
			log.Printf("Ready. Chat at %s  (close this window or press Ctrl+C to stop)", pageURL)
			if !c.noBrowser {
				openBrowser(pageURL)
			}
		}
	}()

	<-ctx.Done()
	log.Printf("Stopping...")
	shut, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	_ = httpSrv.Shutdown(shut)
}

func startChild(path string, args []string, logPath string) (*exec.Cmd, error) {
	if runtime.GOOS != "windows" {
		_ = os.Chmod(path, 0o755)
	}
	cmd := exec.Command(path, args...)
	cmd.Dir = filepath.Dir(path)
	if f, err := os.Create(logPath); err == nil {
		cmd.Stdout, cmd.Stderr = f, f
	}
	return cmd, cmd.Start()
}

func findExe(dir, name string) string {
	if runtime.GOOS == "windows" {
		name += ".exe"
	}
	found := ""
	_ = filepath.WalkDir(dir, func(p string, d fs.DirEntry, err error) error {
		if err != nil || found != "" {
			return nil
		}
		if !d.IsDir() && strings.EqualFold(d.Name(), name) {
			found = p
			return fs.SkipAll
		}
		return nil
	})
	if found == "" {
		if p, err := exec.LookPath(name); err == nil {
			found = p
		}
	}
	return found
}

// findZims lists finished .zim files (no unfinished download next to them), largest last so the
// smaller, more focused books are searched first.
func findZims(c config) []string {
	dirs := []string{filepath.Join(c.root, "kiwix", "zim")}
	if c.zimDirs != "" {
		dirs = strings.Split(c.zimDirs, ";")
	}
	type z struct {
		path string
		size int64
	}
	var list []z
	seen := map[string]bool{}
	for _, d := range dirs {
		d = strings.TrimSpace(d)
		if d == "" {
			continue
		}
		_ = filepath.WalkDir(d, func(p string, e fs.DirEntry, err error) error {
			if err != nil || e.IsDir() || !strings.EqualFold(filepath.Ext(p), ".zim") {
				return nil
			}
			for _, side := range []string{".aria2", ".part", ".download"} {
				if _, err := os.Stat(p + side); err == nil {
					return nil
				}
			}
			if info, err := e.Info(); err == nil && !seen[strings.ToLower(e.Name())] {
				seen[strings.ToLower(e.Name())] = true
				list = append(list, z{p, info.Size()})
			}
			return nil
		})
	}
	sort.Slice(list, func(i, j int) bool { return list[i].size < list[j].size })
	out := make([]string, len(list))
	for i, v := range list {
		out[i] = v.path
	}
	return out
}

func waitHealthy(ctx context.Context, u string, max time.Duration) bool {
	client := &http.Client{Timeout: 3 * time.Second}
	deadline := time.Now().Add(max)
	for time.Now().Before(deadline) {
		if ctx.Err() != nil {
			return false
		}
		if resp, err := client.Get(u); err == nil {
			io.Copy(io.Discard, resp.Body)
			resp.Body.Close()
			if resp.StatusCode == 200 {
				return true
			}
		}
		select {
		case <-ctx.Done():
			return false
		case <-time.After(1 * time.Second):
		}
	}
	return false
}

func openBrowser(u string) {
	var cmd *exec.Cmd
	switch runtime.GOOS {
	case "windows":
		cmd = exec.Command("rundll32", "url.dll,FileProtocolHandler", u)
	case "darwin":
		cmd = exec.Command("open", u)
	default:
		cmd = exec.Command("xdg-open", u)
	}
	_ = cmd.Start()
}

func newKiwixProxy(base string) http.Handler {
	if base == "" {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			http.Error(w, "The library is not running.", http.StatusServiceUnavailable)
		})
	}
	u, _ := url.Parse(base)
	return httputil.NewSingleHostReverseProxy(u)
}
