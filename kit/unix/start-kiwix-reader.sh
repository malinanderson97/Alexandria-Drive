#!/usr/bin/env bash
# Opens the Kiwix reader app (fully offline). Use "Open file" in the app and pick a .zim file in kiwix/zim.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
R="$ROOT/apps/kiwix-reader"
echo ""
echo "  To open a book in the Kiwix reader, choose Open file and go to $ROOT/kiwix/zim"
if [ "$(uname -s)" = Darwin ]; then
  dmg="$(ls "$R"/macos/*.dmg 2>/dev/null | head -1)"
  if [ -d /Applications/Kiwix.app ]; then open -a Kiwix; exit 0; fi
  [ -z "$dmg" ] && { echo "  The Kiwix reader is not on this drive yet. Run ./install.sh first."; exit 1; }
  echo "  Opening the Kiwix installer: drag Kiwix into Applications, then run this again."
  open "$dmg"
else
  app="$(ls "$R"/linux/*.appimage 2>/dev/null | head -1)"
  [ -z "$app" ] && { echo "  The Kiwix reader is not on this drive yet. Run ./install.sh first."; exit 1; }
  chmod +x "$app" 2>/dev/null
  if [ "$(uname -m)" != x86_64 ]; then echo "  The Linux Kiwix app on this drive is for x86_64 PCs. Use ./start-library.sh instead."; exit 1; fi
  exec "$app"
fi
