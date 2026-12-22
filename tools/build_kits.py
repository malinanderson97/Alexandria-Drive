#!/usr/bin/env python3
"""Build the downloadable kit zips into dist/.

    python3 tools/build_kits.py [version]

Each zip is small (scripts and manifests only). The same installer is in every zip; the only
difference is kit/kit.conf, which sets which kit it installs by default.
"""
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KIT = ROOT / "kit"
DIST = ROOT / "dist"
KITS = ["pocket", "handheld", "base", "everything"]
EXEC_SUFFIXES = (".sh", ".command")
TOP = "Alexandria-Drive"  # folder people get when they unzip a kit


def add(z, src: Path, arc: str):
    info = zipfile.ZipInfo(arc, date_time=(2026, 1, 1, 0, 0, 0))
    info.compress_type = zipfile.ZIP_DEFLATED
    mode = 0o755 if src.suffix in EXEC_SUFFIXES else 0o644
    info.external_attr = (0o100000 | mode) << 16
    z.writestr(info, src.read_bytes())


def main():
    version = sys.argv[1] if len(sys.argv) > 1 else "dev"
    DIST.mkdir(exist_ok=True)
    for kit in KITS:
        out = DIST / f"alexandria-drive-{kit}-kit.zip"
        with zipfile.ZipFile(out, "w") as z:
            for f in sorted((KIT / "root").iterdir()):
                add(z, f, f"{TOP}/{f.name}")
            for sub in ("manifest", "windows", "unix"):
                for f in sorted((KIT / sub).iterdir()):
                    add(z, f, f"{TOP}/kit/{sub}/{f.name}")
            conf = f"KIT={kit}\nVERSION={version}\n".encode()
            info = zipfile.ZipInfo(f"{TOP}/kit/kit.conf", date_time=(2026, 1, 1, 0, 0, 0))
            info.external_attr = (0o100644) << 16
            z.writestr(info, conf)
        print(f"{out.relative_to(ROOT)}  {out.stat().st_size / 1024:.0f} KB")
        # Same zip under the old name, so download links shared before the rename keep working.
        (DIST / f"doomsday-{kit}-kit.zip").write_bytes(out.read_bytes())


if __name__ == "__main__":
    main()
