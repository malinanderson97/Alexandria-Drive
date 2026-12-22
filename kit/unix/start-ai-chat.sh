#!/usr/bin/env bash
# Starts a local AI chat (fully offline) with llama.cpp and opens it in your web browser.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MODELS="$ROOT/models"
SERVER="$(find "$ROOT/apps/llama.cpp" -name llama-server -type f 2>/dev/null | head -1)"
[ -z "$SERVER" ] && SERVER="$(command -v llama-server)"
if [ -z "$SERVER" ]; then echo "  llama.cpp is not installed yet. Run ./install.sh first."; exit 1; fi
chmod +x "$SERVER" 2>/dev/null

if [ "$(uname -s)" = Darwin ]; then RAM=$(( $(sysctl -n hw.memsize) / 1073741824 )); OPEN=open
else RAM=$(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) / 1048576 )); OPEN=xdg-open; fi

LIST=()
while IFS=$'\t' read -r num folder label kits abl ram lic role repo file size sha; do
  [ "$role" = model ] || continue
  [ -f "$MODELS/$folder/$file" ] || continue
  proj="$(grep -v '^#' "$ROOT/kit/manifest/models.tsv" | awk -F'\t' -v f="$folder" '$2==f && $8=="mmproj" {print $10}' | head -1)"
  LIST+=("$label|$ram|$MODELS/$folder/$file|${proj:+$MODELS/$folder/$proj}")
done < <(grep -v '^#' "$ROOT/kit/manifest/models.tsv" | tail -n +2)
if [ ${#LIST[@]} -eq 0 ]; then echo "  No AI models are installed yet. Run ./install.sh first."; exit 1; fi

echo ""
echo "  Pick a model (this computer has about $RAM GB of RAM):"
i=1
for e in "${LIST[@]}"; do
  IFS='|' read -r label ram path proj <<< "$e"
  note=""; [ "$ram" -gt "$RAM" ] && note="  [needs ~$ram GB RAM]"
  printf '   %2d  %s%s\n' "$i" "$label" "$note"; i=$((i + 1))
done
echo ""
read -r -p "  Number [1] " c; c=${c:-1}
e="${LIST[$((c - 1))]}"
[ -z "$e" ] && { echo "  Not a valid choice."; exit 1; }
IFS='|' read -r label ram path proj <<< "$e"

# With the library bridge, the AI searches the Kiwix library on this drive before it answers.
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) BR=darwin-arm64 ;; Darwin-*) BR=darwin-amd64 ;;
  Linux-aarch64|Linux-arm64) BR=linux-arm64 ;; Linux-armv7l|Linux-armv6l) BR=linux-arm ;;
  *) BR=linux-amd64 ;;
esac
BRIDGE="$ROOT/apps/alexandria-drive-bridge/alexandria-drive-bridge-$BR"
# Drives set up before the rename have the bridge in apps/doomsday-bridge.
[ -f "$BRIDGE" ] || BRIDGE="$ROOT/apps/doomsday-bridge/doomsday-bridge-$BR"
if [ -f "$BRIDGE" ]; then
  chmod +x "$BRIDGE" 2>/dev/null
  [ "$(uname -s)" = Darwin ] && xattr -d com.apple.quarantine "$BRIDGE" 2>/dev/null
  echo ""
  echo "  Loading $label and your library. This can take a minute or two from a USB drive."
  echo "  Your browser opens by itself at http://127.0.0.1:8080 when it's ready. Press Ctrl+C to stop."
  echo ""
  BARGS=(--root "$ROOT" --model "$path" --label "$label" --llama-server "$SERVER")
  [ -n "$proj" ] && [ -f "$proj" ] && BARGS+=(--mmproj "$proj")
  exec "$BRIDGE" "${BARGS[@]}"
fi

# No bridge yet (run ./install.sh again to get it): plain chat without library search.
echo ""
echo "  Loading $label. This can take a minute or two from a USB drive."
echo "  (Library search is not installed. Run ./install.sh again to add it.)"
echo "  Your browser opens by itself at http://127.0.0.1:8080 when it's ready. Press Ctrl+C to stop."
( for _ in $(seq 1 600); do
    if curl -fs http://127.0.0.1:8080/health >/dev/null 2>&1; then $OPEN http://127.0.0.1:8080 >/dev/null 2>&1; break; fi
    sleep 2
  done ) &
ARGS=(-m "$path" -c 8192 --host 127.0.0.1 --port 8080)
[ -n "$proj" ] && [ -f "$proj" ] && ARGS+=(--mmproj "$proj")
exec "$SERVER" "${ARGS[@]}"
