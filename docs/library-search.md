# How library search works

`start-ai-chat` lets the AI search the Kiwix library on your drive before it answers. Nothing goes online: the search runs against the `.zim` files on the drive itself.

## What happens when you ask a question

1. **Search words.** The AI turns your question (and the last couple of messages, for follow-ups) into 2 to 5 search words. This is a very short reply, so it only takes a moment.
2. **Search.** The bridge asks the local `kiwix-serve` to search every book on the drive at once. Each Kiwix archive ships with its own full-text search index (Xapian), so this is a lookup, not a scan: it stays quick even for hundreds of GB.
3. **Read.** It opens the best 4 articles (at most 2 from any one book) and keeps the paragraphs that match your question best, about 1,500 characters from each.
4. **Answer.** The AI answers from those excerpts and cites them as [1], [2] and so on. The sources are listed under the answer; click one to read the full article in your browser.

If nothing in the library matches, the AI says so and answers from its own knowledge. Untick **Search the library** for a plain chat.

## Where the time goes

The search itself takes a few seconds on a USB stick or SSD. Spinning hard drives are much slower at jumping around inside big files, so the bridge searches 3 books at a time, the most useful books first (medical, Wikipedia, survival), skips any book that hasn't answered within 8 seconds, and warms up every book's search index while the AI model is loading. Tested on Malin's PC (CPU only, Gemma 4 E2B): 18 to 27 seconds per answer from a USB stick with 42 books. Most of the wait is the AI reading the excerpts (about 1,500 to 2,000 words of extra text) on the computer's CPU before it starts writing. Smaller models (Gemma 4 E2B, Qwen 3.5 4B) are noticeably quicker than the bigger ones. The chat shows how long each answer took.

## The parts

- `bridge/` is the source of `alexandria-drive-bridge`, a small Go program with no dependencies. It starts `llama-server` (the AI) and `kiwix-serve` (the library) in the background, serves the chat page at http://127.0.0.1:8080, and does the search and reading. The library is also available at http://127.0.0.1:8080/library/.
- `tools/build_bridge.sh` builds it for Windows, Mac and Linux (Intel and ARM, including the Raspberry Pi) into `dist/alexandria-drive-bridge.zip` (plus `doomsday-bridge.zip` with the old program names, for kits released before the rename). The release workflow publishes that zip with its SHA-256 checksum, and the installers download it into `apps/doomsday-bridge`.
- If the bridge is missing, `start-ai-chat` falls back to the plain llama.cpp chat without library search.

## Running it by hand

```
alexandria-drive-bridge --root <Alexandria Drive folder> --model <model.gguf> [--mmproj <mmproj.gguf>]
                [--zim-dir <folder>;<folder>] [--llama-server <path>] [--kiwix-serve <path>]
                [--search-parallel 3] [--search-seconds 8]
```

Drive speed is checked automatically at start-up, before anything else reads from the drive: 24 small reads at random places in the largest archive are timed (too far apart to come from the memory cache), and on a fast drive (USB stick or SSD, under 4 ms per read; a spinning hard drive takes 10 to 20 ms) 8 books are searched at once instead of 3. Spinning hard drives keep 3 so the disk doesn't thrash. Passing `--search-parallel` turns this off.

`--help` lists every option. Archives that kiwix-serve can't open are skipped (`--skipInvalid`), so one damaged file doesn't stop the library. Logs from llama-server and kiwix-serve go to the system temp folder (`alexandria-drive-llama-server.log`, `alexandria-drive-kiwix-serve.log`).
