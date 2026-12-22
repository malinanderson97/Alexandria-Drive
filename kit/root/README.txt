ALEXANDRIA DRIVE: A FREE, OFFLINE, SEARCHABLE MEGA-LIBRARY
==========================================================
Quick AI answers from your own offline library of survival, medical, repair and general knowledge
(Kiwix). Ask a question and a local AI searches the library and answers from it, all on your own
computer with no internet once installed.

This download is small. The installer fetches the actual content (tens to hundreds of GB) straight
from the original publishers: archives from Kiwix, AI models from Hugging Face, programs from
GitHub and Kiwix. Every file is checked against its published SHA-256 checksum.

HOW TO INSTALL
--------------
1. Unzip this folder onto the drive you want to use (a USB drive or SSD is ideal).
   Keep everything inside the Alexandria-Drive folder together.
2. Windows: double-click Install-Alexandria-Drive.cmd
   (If Windows says "Windows protected your PC", click "More info" then "Run anyway".)
   macOS:   macOS blocks downloaded files the first time ("could not verify..."). Either:
            - open Terminal, type "bash " (with a space), drag Install-Alexandria-Drive.command into the
              window and press Return, or
            - click Done, then System Settings > Privacy & Security > Open Anyway > Open.
            If asked whether Terminal may access a removable volume, click Allow. After that, the
            .command shortcuts below open with a double-click.
   Linux:   open a terminal in this folder and run ./install.sh
3. Choose Library and AI, Library only, or AI only. The installer shows the size, checks you have
   space, and starts. Big downloads can take hours or days: you can close it at any time and run
   it again to carry on where it stopped.

HOW TO USE (OFFLINE)
--------------------
 Ask the AI:         Windows: start-ai-chat.cmd    Mac: start-ai-chat.command    Linux: ./start-ai-chat.sh
                     Pick a model by number. The chat opens in your browser at http://127.0.0.1:8080
                     The AI searches the library on this drive, answers from the best articles and
                     lists them as numbered sources you can click to read. Untick "Search the
                     library" for a plain chat. Nothing goes online.
 Read the library:   Windows: start-kiwix-reader.cmd    Mac: start-kiwix-reader.command    Linux: ./start-kiwix-reader.sh
                     Opens the Kiwix reader app. Use "Open file" and pick a book in kiwix\zim.
                     Or: start-library (.cmd / .command / .sh) opens every book at once in your
                     browser at http://127.0.0.1:8081
 Kiwix reader apps:  The installer puts the Kiwix app for Windows, Mac, Linux and Android on the
                     drive, in apps\kiwix-reader, so you can read the library on any computer, and
                     copy books to a phone (install kiwix.apk, then open the .zim files).

THE KITS
--------
 Every kit includes the Kiwix reader apps (0.4 GB).
 Kit            Library                                            AI models                       Total     Drive
 Pocket         Core set with a small Wikipedia (48 GB)            Gemma 4 E2B, E4B heretic        ~59 GB    64 GB
 Handheld       Core set, all of Wikipedia text-only (86 GB)       Gemma 4 E4B, E2B, E4B heretic   ~103 GB   128 GB+
 Base station   Core + extended, Wikipedia with pictures (277 GB)  All 9 models                    ~353 GB   512 GB
 Everything     Adds all of Project Gutenberg, Khan Academy and    All 9 models                    ~830 GB   1 TB
                the world map (753 GB)
 The installer is the same in every kit; you can switch kit with  --kit pocket|handheld|base|everything

AI MODELS
---------
 Gemma 4 E2B / E4B        Small, fast. E4B is the recommended main model (8 GB RAM is enough).
 Qwen 3.5 4B / 9B         Alternatives. 9B is smarter and needs ~12 GB RAM.
 Gemma 4 12B              Smarter, slower, ~16 GB RAM.
 MedGemma 2 E4B           Medical second opinion only. NOT for diagnosis or treatment decisions.
 Gemma 4 26B A4B          Base-station model, needs 24 GB+ RAM.
 "heretic" models         NO-REFUSALS mode. Abliterated: their safety refusals are removed, so they
                          answer things a normal model declines. They know nothing extra and can be
                          confidently wrong. Adults only; always check answers against the library.
                          Use the normal models by default.

IMPORTANT
---------
AI models make mistakes. For medical, electrical, chemical or other dangerous tasks, check what the
AI says against the library, and get real professional help whenever you can.
This kit is provided free, as is, with no warranty. See LICENSES.txt for the licences of the
programs, archives and models it downloads.
