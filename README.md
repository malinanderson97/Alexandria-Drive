# Alexandria Drive: a free, offline, searchable mega-library

**Website and downloads: https://malinanderson97.github.io/Alexandria-Drive/**

Built for an internet blackout: all the knowledge you'd need to survive and rebuild, saved on your own drive.

It holds the whole of Wikipedia, medical guides, a full survival guide and much more, compressed by Kiwix so it fits on anything from a USB stick to a laptop or a big hard drive.

To help you find answers fast, it comes with a suite of AI assistants that run entirely on your own computer. Ask a question and they search the library for you. They include abliterated models, so in an end-of-the-world situation the AI won't hold back information that could save your life.

Some people sell kits like this. I think that's wrong, so this one is [free to download](#download-free). Make a few copies.

Malin

**What's in it**

- **Quick answers that search the library.** The AI looks your question up in the built-in search index of every book on the drive (seconds, even for hundreds of GB), reads the best few articles and answers from them, so you can click through and check.
- **An offline library** (read with the free Kiwix app): Wikipedia, medical encyclopedias and first-aid guides, NHS and government emergency advice, water, food and farming guides, repair manuals (iFixit and more), knots, renewable energy, maps, and thousands of answered how-to questions.
- **Offline AI assistants** that run on an ordinary computer: open models from Google (Gemma 4) and Alibaba (Qwen 3.5), a medical second-opinion model (MedGemma), and "heretic" versions with their refusals removed for emergencies where a normal model might refuse to help.
- **The Kiwix reader app** for Windows, Mac, Linux and Android, kept on the drive, so you can read the library on any computer or copy it to a phone.

## Download (free)

Pick the kit that fits your drive. Each download is a small zip with an installer inside. Unzip it onto the drive you want to use, then run the installer: it downloads everything straight from the original publishers (Kiwix and Hugging Face), checks every file, and can be stopped and restarted at any time.

| Kit | Best for | What you get | Size | Drive |
|---|---|---|---|---|
| [**Pocket**](https://github.com/malinanderson97/Alexandria-Drive/releases/latest/download/alexandria-drive-pocket-kit.zip) | A USB stick for a grab bag or glovebox | The essential survival and medical library with a compact Wikipedia, plus two small AI models that run on almost any laptop | ~59 GB | 64 GB |
| [**Handheld**](https://github.com/malinanderson97/Alexandria-Drive/releases/latest/download/alexandria-drive-handheld-kit.zip) | A laptop, or a small low-power computer such as a Raspberry Pi | The same essential library with all of Wikipedia (text only), plus the recommended AI model and its smaller backup | ~103 GB | 128 GB or more |
| [**Base station**](https://github.com/malinanderson97/Alexandria-Drive/releases/latest/download/alexandria-drive-base-kit.zip) | A home computer with a big external drive | Much bigger library: Wikipedia with pictures, military field manuals and medical textbooks, science and engineering textbooks, classic books on farming and medicine, prepping videos and a Europe map, plus all 9 AI models (the largest needs 24 GB of RAM) | ~353 GB | 512 GB |
| [**Everything**](https://github.com/malinanderson97/Alexandria-Drive/releases/latest/download/alexandria-drive-everything-kit.zip) | Keeping a complete copy, or sharing with a community | All of the above, plus every English book in Project Gutenberg (tens of thousands), Khan Academy's video lessons and a map of the whole world | ~830 GB | 1 TB |

**How to install**

1. Download a kit and unzip it onto your USB drive or hard drive.
2. Run the installer: **Windows** double-click `Install-Alexandria-Drive.cmd` (if Windows warns you, click "More info" then "Run anyway"). **Mac** see below. **Linux** run `./install.sh`.
3. Leave it to download. Big kits can take hours or days; you can close it and run it again to carry on.

**On a Mac:** macOS blocks files downloaded from the internet that aren't from the App Store, so double-clicking `Install-Alexandria-Drive.command` the first time says it "could not verify" it. Either open **Terminal**, type `bash` and a space, drag `Install-Alexandria-Drive.command` into the window and press Return; or click **Done**, go to **System Settings > Privacy & Security**, click **Open Anyway** next to the message about it, then **Open**. If asked whether Terminal may access a removable volume, click **Allow**. After the installer has run once, the `.command` shortcuts open with a normal double-click.

**How to use it (no internet needed)**

Double-click the shortcut for your computer: `.cmd` on Windows, `.command` on a Mac, `.sh` on Linux.

- `start-kiwix-reader` opens the Kiwix app to read the library.
- `start-library` opens the whole library in your web browser.
- `start-ai-chat` is the quickest way to an answer: pick an AI model, then ask in your web browser. The AI searches the library and answers with numbered sources you can open.

**Please note:** AI models make mistakes. For medical or dangerous tasks, check what the AI says against the library and get professional help whenever you can. The "heretic" models answer things normal models refuse; they know nothing extra and can be confidently wrong, so use the normal models first. Free to use and share, with no warranty. Licences: [LICENSES.txt](kit/root/LICENSES.txt).

## About the project

Alexandria Drive (developed in this repository as "Doomsday") also includes research for a future solar and hand-crank powered handheld computer to carry the kit. How the kits are built and published: [docs/download-kits.md](docs/download-kits.md).

## Docs

- [How library search works](docs/library-search.md)

- [AI model plan](docs/ai-models.md)
- [AI model research](docs/ai-model-research.md)
