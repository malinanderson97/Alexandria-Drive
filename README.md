# Doomsday

An offline survival library (Kiwix) plus local AI agents, and a design for a solar and hand-crank powered handheld computer to run them.

## Download the kit (free)

Pick a kit, unzip it onto your drive, and run the installer inside. The zips are tiny: the installer downloads the library from Kiwix and the AI models from Hugging Face, checks every file's SHA-256, and can be stopped and restarted at any time.

| Kit | What you get | Download size | Drive |
|---|---|---|---|
| [Pocket](https://github.com/malinanderson97/Doomsday/releases/latest/download/doomsday-pocket-kit.zip) | Core survival library with a small Wikipedia, Gemma 4 E2B | ~51 GB | 64 GB |
| [Handheld](https://github.com/malinanderson97/Doomsday/releases/latest/download/doomsday-handheld-kit.zip) | Core library with all of Wikipedia (text), Gemma 4 E4B and E2B | ~96 GB | 128 GB+ |
| [Base station](https://github.com/malinanderson97/Doomsday/releases/latest/download/doomsday-base-kit.zip) | Core + extended library, Wikipedia with pictures, 7 AI models up to Gemma 4 26B | ~318 GB | 512 GB |
| [Everything](https://github.com/malinanderson97/Doomsday/releases/latest/download/doomsday-everything-kit.zip) | Adds all of Project Gutenberg, Khan Academy and the world map | ~796 GB | 1 TB |

- **Windows:** double-click `Install-Doomsday.cmd`. **macOS:** `Install-Doomsday.command`. **Linux:** `./install.sh`.
- Each kit can install the library only, the AI only, or both. The abliterated "no-refusals" models are optional and off by default.
- Once installed, everything runs offline: `start-ai-chat` opens a chat with a model in your browser, `start-library` opens the library.
- How the kits are built and published, and the licence check: [docs/download-kits.md](docs/download-kits.md).

## Docs

- [AI model plan](docs/ai-models.md)
- [AI model research](docs/ai-model-research.md)
