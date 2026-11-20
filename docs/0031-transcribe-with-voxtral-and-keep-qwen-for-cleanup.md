# ADR-031: Transcribe with Voxtral and keep Qwen for cleanup

**Status**: Accepted

**Date**: 2026-11-20

**Amends**: [ADR-014](0014-run-inference-on-device.md). Inference stays on-device; MLX joins WhisperKit/Core ML and llama.cpp as a local runtime.

**Related**: [ADR-030](0030-keep-spelling-corrections-out-of-whisper-prompts.md) (its Whisper-specific reasons do not apply to Voxtral) and [ADR-003](0003-qwen3-asr-reversion.md) (earlier Qwen3-ASR evaluation).

## Decision

Transcribe with Voxtral through MLX. Users choose Voxtral Mini 3B (8-bit) or Voxtral Small 24B (4-bit). The corrected words from the spelling-corrections list go into the initial transcription prompt. Qwen 3.5 9B continues to do cleanup, categorization, filenames and metadata as before.

## Models tested

Four reviewed fixtures (three Dutch, one English) and synthetic 38-minute Dutch and 15-minute English files; word error rate:

| Model | Short fixtures | With names | 38-min Dutch |
|---|---:|---:|---:|
| Whisper Large-v2 (previous) | 4.03% | — | 4.12% |
| Rumble-2-Flash | 4.49% | no effect | 4.59% |
| Cohere Transcribe | 5.91% | breaks | 7.67% |
| Voxtral Mini | 3.53% | 3.03% | 3.89% |
| Voxtral Small | 3.48% | 2.71% | 2.77% |

Cohere dropped sentences. llama.cpp's Voxtral audio path passed about two-thirds of the audio, so MLX is required. Lists of up to 150 corrected names added no unspoken names.

## Consequences

MLX joins WhisperKit and llama.cpp as an on-device runtime. Voxtral Small needs about 26 GB; Mini fits 16 GB Macs with 2-minute chunks. Language is detected automatically and passed to Voxtral, because untagged Mini translated Dutch into English. Details: [evaluation report](../eval/suites/transcribe/history/comparisons/2026-11-20-voxtral/README.md).
