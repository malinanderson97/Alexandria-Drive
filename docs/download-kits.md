# Downloadable kits

The free kits are small zips (about 20 KB each) that contain the installer, the launchers and two manifests. The installer downloads the content from the original publishers, so the repository and its releases never host any archives or model weights.

## Why installers rather than the files themselves

- The content is far too big to host: the Everything kit is ~820 GB, and GitHub release files are limited to 2 GB each.
- Downloading from Kiwix and Hugging Face means people always get files the publishers checked, and the kit doesn't redistribute anything (see licences below).
- The installer looks up the newest version of each Kiwix archive at install time, so the kits don't go stale when Kiwix publishes updates. The manifest links are only a fallback.
- Plain zips with scripts are safer to share than a home-made `.exe`: Windows SmartScreen and antivirus tools flag unsigned installers, and anyone can read what the scripts do.

## What's in the repo

| Path | What it is |
|---|---|
| `kit/manifest/library.tsv` | Kiwix archives, sizes, which kits include them, fallback links |
| `kit/manifest/models.tsv` | AI models: Hugging Face repo, file, size, SHA-256, which kits include them |
| `kit/windows/` | PowerShell installer and launchers (run through the `.cmd` files) |
| `kit/unix/` | Bash installer and launchers for macOS and Linux |
| `kit/root/` | Files at the top of each zip: `Install-Alexandria-Drive.cmd`, `README.txt`, `LICENSES.txt`, ... |
| `tools/update_library_manifest.py` | Rebuilds `library.tsv` from the Kiwix catalog and the picks in `library/` |
| `tools/build_kits.py` | Builds `dist/alexandria-drive-<kit>-kit.zip` (plus copies under the old `doomsday-` names so older links keep working) |
| `.github/workflows/release-kits.yml` | Builds and publishes the zips when a `v*` tag is pushed |

## The kits

| Kit | Library | Models (abliterated ones optional) |
|---|---|---|
| pocket | core set, Wikipedia "mini" instead of text-only (48 GB) | Gemma 4 E2B, E4B heretic (~59 GB total) |
| handheld | core set (86 GB) | Gemma 4 E4B, E2B, E4B heretic |
| base | core + extended, Wikipedia with pictures (277 GB) | all 9 models |
| everything | exactly what is on the original Alexandria Drive build (753 GB) | all 9 models |

Every kit also downloads the Kiwix reader apps (Kiwix Desktop for Windows and Linux, Kiwix for macOS, Kiwix for Android; ~0.4 GB) into `apps/kiwix-reader/`, plus `kiwix-serve` for the computer it's installed on. The heretic (abliterated) models are included by default; `--no-refusals no` / `-NoRefusals no` leaves them out.

## Publishing a release

1. Optionally refresh sizes: `python3 tools/update_library_manifest.py`.
2. Create a tag such as `v1.0` (or run "Release kits" from the Actions tab and type the tag).
3. The workflow builds the four zips and publishes them as a GitHub Release. The links in the README always point to the latest release.

## Licence check (December 2026)

Because the kit downloads everything from the original publishers, it does not redistribute any content or weights itself. The kit scripts are MIT licensed.

- **Models.** Gemma 4 and Qwen 3.5 are Apache 2.0, and so are the Unsloth GGUF builds and the heretic (abliterated) derivatives. MedGemma is under Google's Health AI Developer Foundations terms: anyone who redistributes it must pass on those terms and a notice, and it must not be used as a medical device. The kit's `LICENSES.txt` carries that notice.
- **Library.** Most archives are CC BY-SA (Wikimedia, Stack Exchange, Appropedia and others) or public domain/government works. iFixit, Khan Academy and most LibreTexts books are non-commercial (CC BY-NC-SA), so the kit must stay free. The prepper video channels are their creators' copyright, published by Kiwix.
- **Programs.** llama.cpp (MIT), aria2 (GPL-2.0) and kiwix-tools (GPL-3.0) are downloaded from their official releases.
- **If you ever share a pre-filled drive or torrent** instead of the installer, you'd be redistributing: keep attributions and `LICENSES.txt` with it, include the HAI-DEF terms for MedGemma, don't charge for it (non-commercial archives), and consider leaving out the video channels.
