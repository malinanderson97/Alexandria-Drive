**Alexandria Drive: a free, offline, searchable mega-library.** Built for an internet blackout: all the knowledge you'd need to survive and rebuild, saved on your own drive. The whole of Wikipedia, medical guides, a full survival guide and much more, compressed by Kiwix, with AI assistants that run entirely on your own computer and search it for you (including abliterated models). Free to download, so make a few copies. Website: https://malinanderson97.github.io/Alexandria-Drive/

Pick the kit that fits your drive, unzip it onto the drive, and run the installer inside (`Install-Alexandria-Drive.cmd` on Windows, `Install-Alexandria-Drive.command` on Mac, `./install.sh` on Linux). The zip is tiny; the installer downloads everything from the original publishers (Kiwix and Hugging Face) and checks every file.

| Kit | Best for | What you get | Size | Drive |
|---|---|---|---|---|
| **Pocket** | A USB stick for a grab bag | Essential survival and medical library with a compact Wikipedia, plus two small AI models | ~59 GB | 64 GB |
| **Handheld** | A laptop or small low-power computer | Essential library with all of Wikipedia (text only), plus the recommended AI model and a smaller backup | ~103 GB | 128 GB+ |
| **Base station** | A home computer with a big external drive | Much bigger library with pictures, field manuals, textbooks, prepping videos and a Europe map, plus all 9 AI models | ~353 GB | 512 GB |
| **Everything** | A complete copy to keep or share | All of the above plus every English Project Gutenberg book, Khan Academy lessons and a world map | ~830 GB | 1 TB |

New in this release: the installer gets llama.cpp (the program that runs the AI) from this release, so it no longer fails when llama.cpp renames its downloads; the library search program downloads correctly on Windows again; and the installer stops straight away on a FAT32 drive (it can't hold files over 4 GB) and explains how to reformat it as exFAT. If an earlier install said it couldn't get llama.cpp or the library search, run the installer again: it only downloads what's missing. Drives that run the AI chat now also clear out the old chat page that some browsers kept showing ("Server unavailable, 404").

Every kit includes the free Kiwix reader app for Windows, Mac, Linux and Android. AI models make mistakes: check important answers against the library. The "heretic" models have their refusals removed; use the normal models first. Free to use and share, with no warranty.
