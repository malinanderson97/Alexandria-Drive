# Local AI models for the Doomsday kit

Dec 17, 2026 · @Malin

## Bottom line

- **Main model for the handheld (Pi-class, 8–16 GB RAM): Gemma 4 E4B**, with **Gemma 4 E2B** as the fast/low-battery fallback. Both are Apache 2.0, run in \~3–5 GB at 4-bit, have a 128K context, and are the only small models that take **audio input natively**, which helps the voice-mode goal.
- **Alternative: Qwen 3.5 (2B / 4B / 9B)**, Apache 2.0, 262K context, better multilingual coverage (201 languages), a bit more eager to call tools. Worth benchmarking head-to-head against Gemma on your own questions.
- **Base station / laptop with 32 GB+ RAM:** a mixture-of-experts model such as **Gemma 4 26B A4B** or **Qwen4-35B-A3B** (released 4 Dec 2026). Only \~3–4B parameters are active per token, so they run surprisingly fast on CPU, but all weights must fit in RAM (\~15 GB and \~20+ GB at 4-bit).
- **Retrieval from the Kiwix ZIMs matters more than model size.** Small models make things up a lot on their own; hooked up to offline Wikipedia they get far more right. Design around “search the ZIM, then answer with citations”, not around what the model memorised.
- **Abliterated model: yes, but as a second, switchable model** built from the same base (a light “Heretic-style” abliteration), not as the only model. Details below.

## Why retrieval is the core of the design

- Artificial Analysis measured **\~80% hallucination rates** for Qwen 3.5 4B and 9B on obscure-fact questions. Small models simply don’t hold reliable detail.
- One informal test with Qwen 3.5 4B on a 16 GB, no-GPU PC: **4/13 correct alone vs 11/13 with a Kiwix MCP tool** over text-only Wikipedia. The cost: \~9 s per answer became \~2 min. Speed will be the main pain on a handheld.
- So the “own libraries” of the model are good for language, reasoning and summarising; the **facts should come from the ZIMs** (WikiMed, WikEm, iFixit, Wikipedia, survival/post-disaster collections, etc.).

## How to connect the model to Kiwix

Recommended approach: **tool calling over the ZIM’s built-in full-text index**, not embedding all of Wikipedia into a vector database (embedding 50–100 GB of text on a Pi is impractical).

| Option | How it works | Notes |
| --- | --- | --- |
| mcp-offline-wikipedia (MIT) | Reads .zim directly with libzim, full-text search, returns cleaned article text | No server needed; works with LM Studio and any MCP client; good fit for the handheld |
| Kiwix MCP servers (kiwix-serve + MCP) | Model calls search\_wiki / get\_article against a running kiwix-serve | Same server also gives you a browser UI for humans |
| llm-tools-kiwix (Apache 2.0) | Plugin for the `llm` CLI: search, collect, read | Simple for scripting and testing |
| Project NOMAD (Apache 2.0) | All-in-one: Kiwix, maps, Kolibri, Ollama + Qdrant AI assistant | x86 only for now (ARM not official), AI side wants 32 GB RAM + GPU; good reference design for a base station |

A hybrid worth considering later: full-text search across everything, plus a **small vector index** (e.g. nomic-embed-text) over just the most critical, curated material (first aid, water, shelter, food) so those answers are fast and consistent.

Runtime: **llama.cpp / Ollama with GGUF Q4\_K\_M** files is the standard. Use a 4K–8K context on the Pi for speed.

## Model shortlist by hardware tier

| Tier | Hardware | Main model | Fallback | Approx. 4-bit RAM |
| --- | --- | --- | --- | --- |
| Handheld | Pi 5 / similar ARM, 8–16 GB | Gemma 4 E4B | Gemma 4 E2B or Qwen 3.5 2B | \~4.5 GB / \~3 GB |
| Laptop / mini PC | 16 GB, no GPU | Qwen 3.5 9B or Gemma 4 12B | Gemma 4 E4B | \~6–8 GB |
| Base station | 32 GB+ RAM or 16 GB GPU | Gemma 4 26B A4B or Qwen4-35B-A3B | Gemma 4 12B | \~15–20+ GB |

Speed expectations on a Pi 5 8 GB (from 2026 tests of similar-size models): 3B-class models give \~6–8 tokens/s, 4B-class \~3–5 tokens/s, 8B \~1–2 tokens/s (too slow for chat). Hardware with an NPU or a small GPU changes this a lot; that belongs with the hardware research.

### Medical specialist (optional)

**MedGemma 2 E4B** (released 3 Dec 2026) runs offline on phone-class devices in \~4–5 GB. Useful as a medical second opinion alongside WikiMed/WikEm. Caveats: not Apache 2.0 (Health AI Developer Foundations terms, must accept on Hugging Face), quantised builds weren’t separately benchmarked, and Google says it is not meant to directly inform diagnosis.

## Voice mode

- **Speech-to-text:** Whisper tiny/small via faster-whisper or whisper.cpp (\~2–3 s on a Pi 5 for tiny). Gemma 4 E2B/E4B can also take audio directly, which may let you skip a separate STT step.
- **Text-to-speech:** Piper (under 1 s per sentence on a Pi 5). Kokoro sounds nicer but is heavier.
- **Latency on a Pi 5 without acceleration:** \~15–25 s full round trip, \~8–12 s perceived if TTS streams while the model is still writing. Retrieval adds more on top.

## Abliterated / uncensored models

**What abliteration does:** it removes the model’s internal “refusal direction” so it stops declining requests. It does **not** add knowledge. A 4B model that has never seen good hotwiring instructions will confidently invent bad ones once it stops refusing.

**Quality cost depends heavily on the method.** An independent comparison of 23 abliterated variants of Gemma 4 E4B found:

- Light “Heretic-style” edits stayed very close to the original (KL divergence \~0.001–0.002; GSM8K +1.3pp, MMLU-Pro −0.6pp, IFEval −2.6pp) while answering \~95% of previously refused prompts.
- Heavy-handed variants (e.g. “obliteratus”, one of the most downloaded) lost 12–21 points on benchmarks. Avoid those.
- Similar comparisons exist for Gemma 4 E2B and 12B, so you can pick a well-measured variant for whichever size you settle on.

**My recommendation:**

1. Keep the **stock model as the default**. Mainstream models already answer most survival questions (first aid, water purification, foraging, shelter, fire, basic repair) without refusing.
2. Ship a **Heretic-style abliterated variant of the same base model** as a switchable “no-refusals” mode for the edge cases (hotwiring, lockpicking, medication without prescriptions, hunting/weapons maintenance).
3. **Put the actual know-how in the library**, not the model: e.g. repair manuals and mechanical references as ZIMs or PDFs, so the uncensored model is quoting a source instead of guessing. Note that most cars since the late 1990s have engine immobilisers, so generic hotwiring advice is often useless anyway.
4. **Download from reputable quantisers** and stick to GGUF/safetensors files (no pickle-based files). Uncensored model listings on Hugging Face include a lot of low-effort or damaged uploads.

## Suggested starter download set (to benchmark)

- Gemma 4 E4B instruct, Q4\_K\_M GGUF
- Gemma 4 E2B instruct, Q4\_K\_M GGUF
- Qwen 3.5 4B instruct, Q4\_K\_M GGUF
- One Heretic-style abliterated Gemma 4 E4B, Q4\_K\_M
- MedGemma 2 E4B (after accepting its terms)
- Whisper tiny/small + one Piper English voice
- nomic-embed-text (only if we build the small curated vector index)

## Next steps I’d suggest

1. Write a test set of \~30 real survival questions (medical, water, food, repair, navigation, a few “refusal-prone” ones) with expected answers.
2. Build a small harness in the repo that runs each candidate model with and without the Kiwix tool and records accuracy, speed and refusals.
3. Run it on the target hardware once that’s chosen, then lock the model choice.

## Sources

- [Gemma 4 model overview (Google)](https://ai.google.dev/gemma/docs/core)
- [Qwen 3.5 small models (Artificial Analysis)](https://artificialanalysis.ai/articles/qwen3-5-small-models)
- [Gemma 4 vs Qwen 3.5 (MindStudio)](https://www.mindstudio.ai/blog/gemma-4-vs-qwen-3-5-open-weight-comparison)
- [Qwen 4 locally (kextcache)](https://kextcache.com/qwen-4-local/)
- [Kiwix MCP test: better answers, slower responses (WindowsForum)](https://windowsforum.com/news/kiwix-mcp-connects-local-ai-to-offline-wikipedia-better-answers-slower-responses.450646/)
- [mcp-offline-wikipedia (GitHub)](https://github.com/rome-notbeepboop/mcp-offline-wikipedia)
- [llm-tools-kiwix (GitHub)](https://github.com/mozanunal/llm-tools-kiwix)
- [Project NOMAD review (Read The Manual)](https://readthemanual.co.uk/project-nomad-self-hosted-internet-in-a-box/)
- [Gemma 4 E4B abliteration comparison (Hugging Face)](https://huggingface.co/DreamFast/Gemma4-e4b-abliterlitics)
- [MedGemma 2 (PPC Land)](https://ppc.land/googles-medgemma-2-fits-on-a-phone-in-4-5-gb-diagnosis-not-included/)
- [Local LLM on Raspberry Pi 5, 2026 guide](https://ulnit.github.io/blog/raspberry-pi/ai/self-hosting/ollama/tutorial/local-llm/2026/08/19/run-local-llm-raspberry-pi-5-self-hosted-ai-2026.html)
- [Raspberry Pi 5 local voice AI (DEV)](https://dev.to/pat9000/raspberry-pi-5-local-voice-ai-what-works-in-2026-21ic)
- [Offline AI survival kit (LocalAIMaster)](https://localaimaster.com/blog/offline-ai-survival-kit)
