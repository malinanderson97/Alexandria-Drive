#!/usr/bin/env python3
"""Copy the newest llama.cpp CPU builds into dist/ so each kit release carries its own copy.

The installers fetch llama.cpp from this repository's latest release first (fixed names, with
checksums), and only fall back to searching llama.cpp's own releases. That way a renamed or
missing build upstream can't break an install. Run by .github/workflows/release-kits.yml.
"""
import hashlib, json, os, re, sys, urllib.request

API = "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30"
BAD = re.compile(r"cuda|cudart|hip|rocm|sycl|vulkan|opencl|kompute|musa|cann|xcframework", re.I)
# target name -> patterns, best first
TARGETS = {
    "win-x64": [r"bin-win-cpu-x64\.zip$", r"win.*cpu.*x64.*\.zip$", r"win.*x64.*cpu.*\.zip$", r"bin-win-x64\.zip$"],
    "win-arm64": [r"bin-win-cpu-arm64\.zip$", r"win.*cpu.*arm64.*\.zip$", r"win.*arm64.*cpu.*\.zip$", r"bin-win-arm64\.zip$"],
    "macos-arm64": [r"bin-macos-arm64\.(zip|tar\.gz)$"],
    "macos-x64": [r"bin-macos-x64\.(zip|tar\.gz)$"],
    "ubuntu-x64": [r"bin-ubuntu-x64\.(zip|tar\.gz)$", r"ubuntu.*cpu.*x64.*\.(zip|tar\.gz)$"],
    "ubuntu-arm64": [r"bin-ubuntu-arm64\.(zip|tar\.gz)$", r"ubuntu.*cpu.*arm64.*\.(zip|tar\.gz)$"],
}
REQUIRED = {"win-x64"}


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "alexandria-drive-release"})
    if os.environ.get("GH_TOKEN") and "api.github.com" in url:
        req.add_header("Authorization", "Bearer " + os.environ["GH_TOKEN"])
    return urllib.request.urlopen(req, timeout=300)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "dist"
    os.makedirs(out, exist_ok=True)
    data = json.load(get(API))
    if not isinstance(data, list):
        sys.exit(f"unexpected answer from GitHub: {str(data)[:300]}")
    # llama.cpp marks its builds as pre-releases, so only drafts are skipped.
    releases = [r for r in data if not r.get("draft")]
    print(f"{len(data)} llama.cpp releases listed, {sum(1 for r in data if r.get('prerelease'))} marked pre-release")
    if releases:
        print("newest llama.cpp", releases[0]["tag_name"], "Windows assets:",
              [a["name"] for a in releases[0]["assets"] if "win" in a["name"]])
    sums, missing = [], []
    for target, pats in TARGETS.items():
        pick = None
        for pat in pats:
            for r in releases:
                for a in r["assets"]:
                    if re.search(pat, a["name"]) and not BAD.search(a["name"]):
                        pick = (r, a)
                        break
                if pick:
                    break
            if pick:
                break
        if not pick:
            missing.append(target)
            print("no build found for", target)
            continue
        r, a = pick
        ext = ".tar.gz" if a["name"].endswith(".tar.gz") else ".zip"
        name = f"llama.cpp-{target}{ext}"
        data = get(a["browser_download_url"]).read()
        with open(os.path.join(out, name), "wb") as f:
            f.write(data)
        sums.append(f"{hashlib.sha256(data).hexdigest()}  {name}  {r['tag_name']}/{a['name']}")
        print(f"{target}: {r['tag_name']} {a['name']} -> {name} ({len(data) // 1048576} MB)")
    with open(os.path.join(out, "llama.cpp.sha256"), "w") as f:
        f.write("\n".join(sums) + "\n")
    if REQUIRED & set(missing):
        sys.exit("required llama.cpp build missing: " + ", ".join(sorted(REQUIRED & set(missing))))


if __name__ == "__main__":
    main()
