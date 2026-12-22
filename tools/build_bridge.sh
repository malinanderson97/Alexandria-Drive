#!/usr/bin/env bash
# Build the library search bridge for every platform into dist/alexandria-drive-bridge.zip (+ .sha256).
# Also writes dist/doomsday-bridge.zip, the same programs under their old names, for kits
# released before the rename (they download that file and look for doomsday-bridge-*).
#   tools/build_bridge.sh [version]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-dev}"
OUT="$ROOT/dist/bridge"
rm -rf "$OUT"; mkdir -p "$OUT"
cd "$ROOT/bridge"
for target in windows/amd64 windows/arm64 darwin/arm64 darwin/amd64 linux/amd64 linux/arm64 linux/arm; do
  os="${target%/*}"; arch="${target#*/}"
  name="alexandria-drive-bridge-$os-$arch"; [ "$os" = windows ] && name="$name.exe"
  CGO_ENABLED=0 GOOS="$os" GOARCH="$arch" GOARM=7 go build -trimpath -ldflags "-s -w -X main.version=$VERSION" -o "$OUT/$name" .
  echo "built $name"
done
cp "$ROOT/LICENSE" "$OUT/LICENSE.txt"
cd "$OUT"
rm -f ../alexandria-drive-bridge.zip ../doomsday-bridge.zip
python3 - <<'PY'
import os, zipfile
for zname, prefix in (("alexandria-drive-bridge.zip", "alexandria-drive-bridge"), ("doomsday-bridge.zip", "doomsday-bridge")):
    with zipfile.ZipFile("../" + zname, "w", zipfile.ZIP_DEFLATED) as z:
        for n in sorted(os.listdir(".")):
            prog = n.startswith("alexandria-drive-bridge")
            arc = n.replace("alexandria-drive-bridge", prefix, 1) if prog else n
            info = zipfile.ZipInfo(arc, date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (0o100755 if prog else 0o100644) << 16
            z.writestr(info, open(n, "rb").read())
PY
cd ..
sha256sum alexandria-drive-bridge.zip > alexandria-drive-bridge.zip.sha256
sha256sum doomsday-bridge.zip > doomsday-bridge.zip.sha256
ls -la alexandria-drive-bridge.zip doomsday-bridge.zip; cat alexandria-drive-bridge.zip.sha256
