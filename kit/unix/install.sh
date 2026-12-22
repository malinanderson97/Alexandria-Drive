#!/usr/bin/env bash
# Alexandria Drive kit installer for macOS and Linux.
# Downloads the Kiwix library, the AI models and the programs to run them into the folder this kit
# was unzipped to. Everything comes straight from the original publishers (Kiwix, Hugging Face,
# GitHub) and every file is checked against its published SHA-256 checksum.
# Safe to stop (Ctrl+C) and run again: it skips finished files and resumes partial ones.
#
# Options: --kit pocket|handheld|base|everything  --parts both|library|ai
#          --no-refusals no (leave out the abliterated models)  --yes (don't ask)  --plan (only show the plan)
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MANIFEST="$ROOT/kit/manifest"
ZIM="$ROOT/kiwix/zim"
MODELS="$ROOT/models"
APPS="$ROOT/apps"
LOGS="$ROOT/logs"
CATALOG="https://opds.library.kiwix.org/catalog/v2/entries?count=10000"
UA="alexandria-drive-kit"

KIT=""; PARTS=""; NOREF=""; YES=0; PLAN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --kit) KIT="$2"; shift ;;
    --parts) PARTS="$2"; shift ;;
    --no-refusals) NOREF="$2"; shift ;;
    --yes|-y) YES=1 ;;
    --plan) PLAN=1 ;;
    *) echo "Unknown option: $1"; exit 2 ;;
  esac
  shift
done

say() { printf '%s\n' "$*"; }
gb() { awk -v b="$1" 'BEGIN { printf "%.1f GB", b / 1e9 }'; }
ask() { # ask "question" default
  if [ "$YES" = 1 ]; then REPLY="$2"; return; fi
  read -r -p "$1 " REPLY </dev/tty || REPLY=""
  [ -z "$REPLY" ] && REPLY="$2"
}
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
fetch() { curl -fsSL -A "$UA" --retry 5 --retry-delay 10 "$@"; }
# Manifest rows without comments and header. Empty fields become "-" so "read" keeps the columns.
rows() { grep -v '^#' "$1" | tail -n +2 | awk -F'\t' -v OFS='\t' '{ for (i = 1; i <= NF; i++) if ($i == "") $i = "-"; print }'; }
in_kit() { case ",$1," in *",$KIT,"*) return 0 ;; esac; return 1; }
# True if a finished copy of this archive is already in kiwix/zim. Matches by catalog name and
# by the file name in the download link (they differ for a few, e.g. gardenology.org_en_all).
have_zim() { # have_zim name flavour url
  local p f
  for p in "${1}_${2:+${2}_}" "$(basename "${3%.meta4}" | sed -E 's/_[0-9]{4}-[0-9]{2}[a-z]?\.zim$/_/')"; do
    for f in "$ZIM"/"$p"*.zim; do
      [ -f "$f" ] && [ ! -f "$f.part" ] && return 0
    done
  done
  return 1
}

if [ -z "$KIT" ] && [ -f "$ROOT/kit/kit.conf" ]; then KIT="$(sed -n 's/^KIT=//p' "$ROOT/kit/kit.conf" | tr -d '\r ')"; fi
case "$KIT" in pocket|handheld|base|everything) ;; *) KIT=handheld ;; esac

OS="$(uname -s)"; ARCH="$(uname -m)"
# macOS marks everything unzipped from a download as "from the internet", and then refuses to
# open the start-*.command shortcuts. Once you have allowed this installer, clear that mark for
# the whole kit folder so the shortcuts open with a double-click.
[ "$OS" = Darwin ] && xattr -dr com.apple.quarantine "$ROOT" 2>/dev/null
say ""
say "  ALEXANDRIA DRIVE: OFFLINE MEGA-LIBRARY  -  $KIT kit"
say "  Installs into: $ROOT"
say ""

if [ -z "$PARTS" ]; then
  say "  What do you want to install?"
  say "    1  Library and AI (recommended)"
  say "    2  Library only (Kiwix archives)"
  say "    3  AI only (models and chat program)"
  ask "  Number [1]" 1
  case "$REPLY" in 2) PARTS=library ;; 3) PARTS=ai ;; *) PARTS=both ;; esac
fi
WANT_LIB=0; WANT_AI=0
[ "$PARTS" != ai ] && WANT_LIB=1
[ "$PARTS" != library ] && WANT_AI=1

# Selected rows
LIB_ROWS=""; MODEL_ROWS=""
if [ "$WANT_LIB" = 1 ]; then
  LIB_ROWS="$(rows "$MANIFEST/library.tsv" | awk -F'\t' -v k="$KIT" '(","$6",") ~ (","k",")')"
fi
if [ "$WANT_AI" = 1 ]; then
  MODEL_ROWS="$(rows "$MANIFEST/models.tsv" | awk -F'\t' -v k="$KIT" -v r="$NOREF" '(","$4",") ~ (","k",") && ($5=="no" || r!="no")')"
fi

lib_bytes=0; model_bytes=0; todo=0
if [ -n "$LIB_ROWS" ]; then
  while IFS=$'\t' read -r name flavour title section size kits url; do
    [ "$flavour" = - ] && flavour=""
    lib_bytes=$((lib_bytes + size))
    have_zim "$name" "$flavour" "$url" || todo=$((todo + size))
  done <<< "$LIB_ROWS"
fi
if [ -n "$MODEL_ROWS" ]; then
  while IFS=$'\t' read -r num folder label kits abl ram lic role repo file size sha; do
    model_bytes=$((model_bytes + size))
    [ -f "$MODELS/$folder/$file" ] || todo=$((todo + size))
  done <<< "$MODEL_ROWS"
fi
READER_BYTES=430000000
if [ "$WANT_LIB" = 1 ] && [ ! -d "$APPS/kiwix-reader/android" ]; then todo=$((todo + READER_BYTES)); fi
mkdir -p "$ROOT" && free=$(( $(df -Pk "$ROOT" | awk 'NR==2 {print $4}') * 1024 ))

say ""
say "  Plan"
if [ "$WANT_LIB" = 1 ]; then
  say "    Library: $(printf '%s\n' "$LIB_ROWS" | grep -c .) archives  $(gb $lib_bytes)"
  say "    Kiwix reader apps for Windows, Mac, Linux and Android  $(gb $READER_BYTES)"
fi
if [ "$WANT_AI" = 1 ]; then
  say "    AI:      $(printf '%s\n' "$MODEL_ROWS" | awk -F'\t' '$8=="model"' | grep -c .) models    $(gb $model_bytes)"
  printf '%s\n' "$MODEL_ROWS" | awk -F'\t' '$8=="model" { print "               - " $3 }'
fi
say "    Still to download: $(gb $todo)    Free space here: $(gb $free)"
if [ "$todo" -gt "$free" ]; then
  say ""
  say "  Not enough free space. Use a bigger drive, or pick a smaller kit / fewer parts."
  [ "$PLAN" = 1 ] || exit 1
fi
# FAT32 can't hold a file over 4 GB, and Wikipedia and the AI models are bigger than that.
fstype="$(stat -f -c %T "$ROOT" 2>/dev/null || true)"
[ "$OS" = Darwin ] && fstype="$(diskutil info "$(df "$ROOT" | awk 'NR==2 {print $1}')" 2>/dev/null | awk -F: '/File System Personality/ {print $2}')"
case "$fstype" in *msdos*|*vfat*|*FAT32*|*"MS-DOS"*)
  if printf '%s\n%s\n' "$LIB_ROWS" "$MODEL_ROWS" | awk -F'\t' '{ for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+$/ && $i + 0 >= 4294967296) found = 1 } END { exit !found }'; then
    say ""
    say "  This drive is formatted as FAT32, which can't hold files over 4 GB."
    say "  Wikipedia and the AI models are bigger than that, so the kit won't fit as it is."
    say "  Reformat the drive as exFAT (works on Windows, Mac and Linux), then run this again."
    say "  Formatting erases everything on the drive, so copy off anything you want to keep first."
    [ "$PLAN" = 1 ] || exit 1
  fi ;;
esac
[ "$PLAN" = 1 ] && exit 0
say ""
ask "  Start downloading? Y/n" y
case "$REPLY" in [yY]*) ;; *) exit 0 ;; esac

mkdir -p "$ZIM" "$MODELS" "$APPS" "$LOGS"

# Download one file with resume, then check its SHA-256. download URL DEST SHA
download() {
  local url="$1" dest="$2" want="$3" got rc
  if [ -f "$dest" ] && [ ! -f "$dest.part" ]; then return 0; fi
  say "  Downloading $(basename "$dest")"
  for attempt in 1 2 3; do
    if command -v aria2c >/dev/null; then
      aria2c --continue=true --allow-overwrite=true --auto-file-renaming=false --split=4 \
        --max-connection-per-server=4 --max-tries=0 --retry-wait=30 --console-log-level=warn \
        --summary-interval=60 --dir="$(dirname "$dest")" --out="$(basename "$dest").part" "$url" || continue
    else
      curl -fL -A "$UA" --retry 20 --retry-delay 30 -C - -o "$dest.part" "$url"
      rc=$?
      [ "$rc" = 33 ] && rm -f "$dest.part" # server can't resume: start this file again
      [ "$rc" = 0 ] || continue
    fi
    if [ -n "$want" ]; then
      say "  Checking $(basename "$dest")..."
      got="$(sha256 "$dest.part")"
      if [ "$got" != "$want" ]; then
        say "  Checksum mismatch for $(basename "$dest"), downloading it again."
        rm -f "$dest.part" "$dest.part.aria2"; continue
      fi
    fi
    mv "$dest.part" "$dest"; rm -f "$dest.part.aria2"; return 0
  done
  say "  FAILED: $(basename "$dest"). Run the installer again to retry."
  echo "$(date) failed $url" >> "$LOGS/errors.log"
  return 1
}

# Unpack a .zip or .tar.gz into a folder
unpack() {
  mkdir -p "$2"
  case "$1" in
    *.zip) unzip -q -o "$1" -d "$2" ;;
    *) tar -xzf "$1" -C "$2" ;;
  esac
}

# ---------- programs ----------
if [ "$WANT_AI" = 1 ] && ! find "$APPS/llama.cpp" -name llama-server -type f 2>/dev/null | grep -q .; then
  say "  Getting llama.cpp (runs the AI models)..."
  case "$OS-$ARCH" in
    Darwin-arm64) pat='bin-macos-arm64\.(zip|tar\.gz)"'; target=macos-arm64 ;;
    Darwin-*) pat='bin-macos-x64\.(zip|tar\.gz)"'; target=macos-x64 ;;
    Linux-aarch64|Linux-arm64) pat='bin-ubuntu-arm64\.(zip|tar\.gz)"'; target=ubuntu-arm64 ;;
    *) pat='bin-ubuntu-x64\.(zip|tar\.gz)"'; target=ubuntu-x64 ;;
  esac
  # First choice: the copy carried by this kit's own release (checked with its checksum).
  KIT_REL="https://github.com/malinanderson97/Alexandria-Drive/releases/latest/download"
  tmp="$(mktemp -d)"
  if fetch -o "$tmp/sums" "$KIT_REL/llama.cpp.sha256"; then
    line="$(grep -E "  llama\.cpp-$target\.(zip|tar\.gz)  " "$tmp/sums" | head -1)"
    name="$(printf '%s' "$line" | awk '{print $2}')"
    if [ -n "$name" ] && fetch -o "$tmp/$name" "$KIT_REL/$name" \
       && [ "$(sha256 "$tmp/$name")" = "$(printf '%s' "$line" | awk '{print $1}')" ] \
       && unpack "$tmp/$name" "$APPS/llama.cpp"; then
      printf '%s\n' "$line" | awk '{print $3}' > "$APPS/llama.cpp/VERSION.txt"
    fi
  fi
  rm -rf "$tmp"

  # The newest release doesn't always have every build yet, so take the newest one that does.
  url=""
  find "$APPS/llama.cpp" -name llama-server -type f 2>/dev/null | grep -q . ||
  url="$(fetch "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" | grep -o '"browser_download_url": *"[^"]*' | sed 's/.*"//' | grep -E "${pat%\"}$" | head -1)"
  if [ -n "$url" ]; then
    tmp="$(mktemp -d)"; f="$tmp/$(basename "$url")"
    if fetch -o "$f" "$url" && unpack "$f" "$APPS/llama.cpp"; then echo "$(basename "$url")" > "$APPS/llama.cpp/VERSION.txt"; fi
    rm -rf "$tmp"
  fi
  if ! find "$APPS/llama.cpp" -name llama-server -type f 2>/dev/null | grep -q .; then
    say "  Could not get llama.cpp automatically. Install it yourself (macOS: 'brew install llama.cpp')"
    say "  or download a build from https://github.com/ggml-org/llama.cpp/releases into apps/llama.cpp"
  fi
fi

if [ "$WANT_LIB" = 1 ] && ! find "$APPS/kiwix-tools" -name kiwix-serve -type f 2>/dev/null | grep -q .; then
  say "  Getting kiwix-serve (opens the library in your browser)..."
  case "$OS-$ARCH" in
    Darwin-arm64) kt=kiwix-tools_macos-arm64.tar.gz ;;
    Darwin-*) kt=kiwix-tools_macos-x86_64.tar.gz ;;
    Linux-aarch64|Linux-arm64) kt=kiwix-tools_linux-aarch64.tar.gz ;;
    Linux-armv7l|Linux-armv6l) kt=kiwix-tools_linux-armhf.tar.gz ;;
    *) kt=kiwix-tools_linux-x86_64.tar.gz ;;
  esac
  tmp="$(mktemp -d)"
  fetch -o "$tmp/$kt" "https://download.kiwix.org/release/kiwix-tools/$kt" && unpack "$tmp/$kt" "$APPS/kiwix-tools"
  rm -rf "$tmp"
  if ! find "$APPS/kiwix-tools" -name kiwix-serve -type f 2>/dev/null | grep -q .; then
    say "  Could not get kiwix-serve. You can read the library with the Kiwix app instead:"
    say "  https://kiwix.org/en/applications/  (then open the files in kiwix/zim)"
  fi
fi

# The library bridge lets the AI search the Kiwix library on this drive before it answers.
# One zip holds the builds for Windows, Mac and Linux, so the drive works on any of them.
BRIDGE_REL="https://github.com/malinanderson97/Alexandria-Drive/releases/latest/download"
# (Drives set up before the rename have it in apps/doomsday-bridge, which still works.)
if [ "$WANT_AI" = 1 ] && [ "$WANT_LIB" = 1 ] && [ ! -f "$APPS/alexandria-drive-bridge/alexandria-drive-bridge-linux-amd64" ] \
   && [ ! -f "$APPS/doomsday-bridge/doomsday-bridge-linux-amd64" ]; then
  say "  Getting the library search bridge (lets the AI search the library)..."
  tmp="$(mktemp -d)"
  if fetch -o "$tmp/b.zip" "$BRIDGE_REL/alexandria-drive-bridge.zip" && fetch -o "$tmp/b.sha" "$BRIDGE_REL/alexandria-drive-bridge.zip.sha256" \
     && [ "$(sha256 "$tmp/b.zip")" = "$(cut -d' ' -f1 "$tmp/b.sha" | tr -d '\r\n' | tr 'A-F' 'a-f')" ]; then
    unpack "$tmp/b.zip" "$APPS/alexandria-drive-bridge" && chmod +x "$APPS"/alexandria-drive-bridge/alexandria-drive-bridge-* 2>/dev/null
  else
    say "  Could not get the library search bridge. The AI chat still works, it just won't search"
    say "  the library. Run the installer again later."
  fi
  rm -rf "$tmp"
fi

# Kiwix reader apps for every platform, kept on the drive so it can be read on any computer or phone.
if [ "$WANT_LIB" = 1 ]; then
  KR="https://download.kiwix.org/release"
  for r in "windows|$KR/kiwix-desktop/kiwix-desktop_windows_x64.zip" "linux|$KR/kiwix-desktop/kiwix-desktop_x86_64.appimage" \
           "macos|$KR/kiwix-macos/kiwix-macos.dmg" "android|$KR/kiwix-android/kiwix.apk"; do
    d="$APPS/kiwix-reader/${r%%|*}"; u="${r#*|}"
    [ -n "$(ls -A "$d" 2>/dev/null)" ] && continue
    say "  Getting the Kiwix reader app for ${r%%|*}..."
    mkdir -p "$d"
    if fetch -o "$d/$(basename "$u")" "$u"; then
      case "$u" in *.zip) unzip -q -o "$d/$(basename "$u")" -d "$d" && rm -f "$d/$(basename "$u")" ;; *.appimage) chmod +x "$d/$(basename "$u")" ;; esac
    else
      say "  Could not get the Kiwix reader for ${r%%|*} (get it from https://kiwix.org/en/applications/)"; rm -rf "$d"
    fi
  done
fi

# ---------- library ----------
fails=0
if [ -n "$LIB_ROWS" ]; then
  say ""
  say "  Looking up the newest version of each archive in the Kiwix catalog..."
  # One catalog entry per line. (A literal newline in the sed replacement: macOS sed doesn't understand \n there.)
  catalog="$(fetch "$CATALOG" 2>/dev/null | tr -d '\n' | sed 's/<entry>/\
<entry>/g')" || catalog=""
  while IFS=$'\t' read -r name flavour title section size kits fallback; do
    [ "$flavour" = - ] && flavour=""
    have_zim "$name" "$flavour" "$fallback" && continue
    meta4="$(printf '%s\n' "$catalog" | grep -F "<name>$name</name>" | grep -F "<flavour>$flavour</flavour>" \
      | grep -o 'href="[^"]*\.zim\.meta4"' | head -1 | sed 's/^href="//; s/"$//')"
    [ -z "$meta4" ] && meta4="$fallback"
    url="${meta4%.meta4}"; file="$(basename "$url")"
    if [ -f "$ZIM/$file" ] && [ ! -f "$ZIM/$file.part" ]; then continue; fi
    want="$(fetch "$meta4" 2>/dev/null | grep -o '<hash type="sha-256">[0-9a-f]*' | sed 's/.*>//' | head -1)"
    download "$url" "$ZIM/$file" "$want" || fails=$((fails + 1))
  done <<< "$LIB_ROWS"
fi

# ---------- models ----------
if [ -n "$MODEL_ROWS" ]; then
  while IFS=$'\t' read -r num folder label kits abl ram lic role repo file size sha; do
    mkdir -p "$MODELS/$folder"
    download "https://huggingface.co/$repo/resolve/main/$file" "$MODELS/$folder/$file" "$sha" || fails=$((fails + 1))
  done <<< "$MODEL_ROWS"
fi

chmod +x "$ROOT"/*.sh "$ROOT"/*.command "$ROOT"/kit/unix/*.sh 2>/dev/null
[ "$OS" = Darwin ] && xattr -dr com.apple.quarantine "$ROOT" 2>/dev/null
say ""
if [ "$fails" -gt 0 ]; then say "  $fails downloads did not finish. Run the installer again to carry on."; else say "  Done."; fi
if [ "$OS" = Darwin ]; then X=command; else X=sh; fi
[ "$WANT_AI" = 1 ] && say "  Chat with the AI:      start-ai-chat.$X"
if [ "$WANT_LIB" = 1 ]; then
  say "  Read the library:      start-kiwix-reader.$X (Kiwix app) or start-library.$X (in your browser)"
  say "  The Kiwix app for Windows, Mac, Linux and Android phones is in apps/kiwix-reader"
fi
say "  Everything works offline from now on."
