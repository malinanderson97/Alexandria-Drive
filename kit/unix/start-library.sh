#!/usr/bin/env bash
# Opens the Kiwix library in your web browser (fully offline) with kiwix-serve.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SERVE="$(find "$ROOT/apps/kiwix-tools" -name kiwix-serve -type f 2>/dev/null | head -1)"
[ -z "$SERVE" ] && SERVE="$(command -v kiwix-serve)"
ZIMS=()
for z in "$ROOT"/kiwix/zim/*.zim; do [ -f "$z" ] && [ ! -f "$z.part" ] && ZIMS+=("$z"); done
if [ ${#ZIMS[@]} -eq 0 ]; then echo "  No finished library archives yet. Run ./install.sh first."; exit 1; fi
if [ -z "$SERVE" ]; then
  echo "  kiwix-serve is missing. Install the Kiwix app from https://kiwix.org/en/applications/"
  echo "  and open the .zim files in $ROOT/kiwix/zim"; exit 1
fi
chmod +x "$SERVE" 2>/dev/null
OPEN=xdg-open; [ "$(uname -s)" = Darwin ] && OPEN=open
echo ""
echo "  Opening ${#ZIMS[@]} archives at http://127.0.0.1:8081 . Press Ctrl+C to stop."
( for _ in $(seq 1 300); do
    if curl -fs http://127.0.0.1:8081/ >/dev/null 2>&1; then $OPEN http://127.0.0.1:8081 >/dev/null 2>&1; break; fi
    sleep 2
  done ) &
exec "$SERVE" --address=127.0.0.1 --port=8081 "${ZIMS[@]}"
