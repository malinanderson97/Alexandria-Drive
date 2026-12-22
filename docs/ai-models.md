# AI model plan

Status: draft, from research in December 2026. Nothing is locked in until we benchmark on the real hardware.

Full research write-up: [ai-model-research.md](ai-model-research.md)

## Goals

- Runs fully offline on low-power hardware (handheld first, bigger base station optional).
- Answers come from the Kiwix library (ZIM files) where possible, with the model's own knowledge as backup.
- Voice in and voice out.

## Models

| Tier | Hardware | Main model | Fallback | Approx. RAM at 4-bit |
|---|---|---|---|---|
| Handheld | Pi 5 class, 8-16 GB | Gemma 4 E4B | Gemma 4 E2B or Qwen 3.5 2B | ~4.5 GB / ~3 GB |
| Laptop / mini PC | 16 GB, no GPU | Qwen 3.5 9B or Gemma 4 12B | Gemma 4 E4B | ~6-8 GB |
| Base station | 32 GB+ RAM or 16 GB GPU | Gemma 4 26B A4B or Qwen4-35B-A3B | Gemma 4 12B | ~15-20+ GB |

- Format: GGUF, Q4_K_M, run with llama.cpp or Ollama. 4K-8K context on the handheld.
- Optional medical second opinion: MedGemma 2 E4B (separate licence terms, not for diagnosis).

## Using the Kiwix library

- Built (December 2026): `alexandria-drive-bridge` searches the ZIM files' built-in full-text index through the local kiwix-serve, reads the best articles and has the model answer with numbered sources. See [library-search.md](library-search.md).
- No full vector embedding of Wikipedia (too big for a handheld). Maybe later: a small vector index over the most critical survival and first-aid material.
- Expect slow answers: an informal test went from ~9 s to ~2 min per answer with lookup, but from 4/13 to 11/13 correct.

## Voice

- Speech to text: Whisper tiny/small (faster-whisper or whisper.cpp), or Gemma 4's own audio input.
- Text to speech: Piper.
- Expect roughly 15-25 s per spoken answer on a Pi 5 without acceleration, less with streaming.

## Abliterated model (work in progress)

The idea is an optional "no-refusals" mode for survival tasks a normal model might refuse, such as hotwiring a car, picking a lock, or using medication without a prescription.

Current thinking, still to be decided:

- Keep the normal model as the default, and add a switchable abliterated copy of the same base model.
- Use a light "Heretic-style" abliteration. Published comparisons for Gemma 4 E4B show these stay within a few points of the original, while some popular heavy-handed variants lose 12-21 points.
- Abliteration stops refusals but adds no knowledge, so the library needs real sources (repair manuals, mechanical references) for it to quote. Note that most cars since the late 1990s have immobilisers.
- Only download from reputable quantisers, GGUF or safetensors files only.

Open questions:

- Which variant to use once the base model is chosen.
- How the user switches modes (voice command, button, settings).
- Which extra reference material to add to the library to back this mode up.

## Next steps

1. Write ~30 real survival test questions with expected answers.
2. Build a small harness that scores each model with and without Kiwix lookup (accuracy, speed, refusals).
3. Run it on the chosen hardware and lock the model choice.
