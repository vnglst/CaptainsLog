# Transcription model comparison · 2026-11-19 to 2026-11-20

Comparison of Whisper Large-v2 (current), Rumble-2-Flash, Cohere Transcribe 03-2026, Voxtral Small 24B
and Voxtral Mini 3B for transcription, plus Voxtral Small as a replacement for Qwen 3.5 9B in the text
stages. All inference ran on-device on an Apple M5 with 32 GB (macOS 27.2.1), one model at a time, from
revision `755ffad`. Outputs and tools are preserved in this folder; scores were produced by the repository
validator (`make evals ARGS="--validate-run …"`) unless noted.

## Conclusion

- **Voxtral transcribes best**, mainly in Dutch and on names. With a names list in chat mode, Voxtral
  Small reaches 2.71% WER on the reviewed fixtures (Whisper 4.03%) and 2.77% on a 38-minute Dutch file
  (Whisper 4.12%). Voxtral Mini is close (3.03% and 3.59–3.99%) and fits a 16 GB Mac with 2-minute chunks.
- **English is on par**: 15-minute English file Whisper 4.16%, Voxtral Small 4.25%, Voxtral Mini 4.25%.
- **Names lists are safe** up to 150 names (140 never spoken): no inserted or substituted names.
- **Qwen remains the better cleanup editor.** No Voxtral prompt variant beat it; two variants silently
  destroyed content. The quality gain comes from Voxtral's transcript: Voxtral + names → Qwen cleanup scores
  2.9% on the Dutch pipeline reference, against 3.9% for the current Whisper → Qwen pipeline.
- **Runtime matters**: Voxtral must run through MLX. llama.cpp (build 12110) frames Voxtral audio incorrectly
  and passes the model about two-thirds of the audio tokens.
- Rumble-2-Flash and Cohere Transcribe are not recommended (see below).

## Fixtures and method

| Set | Content | Purpose |
|---|---|---|
| Reviewed transcription fixtures | 3 Dutch + 1 English recording, 2,181 words ([cases](../../../cases.json)) | Short-form WER, names, semantics |
| Synthetic Dutch long file | The three Dutch fixtures ×3 in rotating order, 2 s gaps; 38.2 min, 5,316 scored words | Long-form behaviour ([tool](tools/build_long_dutch_fixture.py)) |
| Synthetic English long file | *World War Z* ×5, 2 s gaps; 15.6 min, 2,045 scored words | Long-form English (only one English recording exists) |
| Cleanup cases | 2 cleanup-suite cases, TNG English and German scripts, Whisper transcript of the Dutch TNG recording against the pipeline reference | Editing and preservation ([cases](outputs/cleanup/cases)) |
| Text suites | categorize, filename, enrich (all English) | Voxtral as text model |

Name tests used 10 target names from the fixtures plus unspoken distractors: [40 names](tools/names40.json),
[150 names](tools/names150.json). Repeated content in the synthetic long files is a harsher test than real
speech for decoders that can skip between identical passages.

## Transcription results

### Reviewed fixtures (WER; English 409 words, Dutch 1,772 words)

| Model and mode | All | English | Dutch | Target names (23) |
|---|---:|---:|---:|---:|
| Whisper Large-v2 (current) | 4.03% | 3.91% | 4.06% | — |
| Rumble-2-Flash | 4.49% | 4.65% | 4.46% | 4 |
| Rumble-2-Flash + 40 names | 4.36% | 4.65% | 4.29% | 6 |
| Cohere Transcribe | 5.91% | 7.82% | 5.47% | 5 |
| Voxtral Small, transcription mode | 3.67% | 4.40% | 3.50% | 6 |
| Voxtral Small, chat mode | 3.48% | 4.16% | 3.33% | 7 |
| **Voxtral Small, chat + 40 names** | **2.80%** | 3.42% | **2.65%** | **20** |
| Voxtral Small, chat + 40 names, automatic language | 2.71% | 3.42% | 2.54% | 20 |
| Voxtral Mini, transcription mode | 4.17% | 3.91% | 4.23% | 6 |
| Voxtral Mini, chat mode | 3.53% | 3.67% | 3.50% | 7 |
| **Voxtral Mini, chat + 40 names** | **3.03%** | 3.67% | 2.88% | 19 |

On English, Whisper wrote "Harley-Davidson **skilled**" for "killed"; Voxtral's extra English edits are
mostly formatting ("GIs" for "G.I.s").

### Long files

| Model | 38-min Dutch | 15-min English | Content |
|---|---:|---:|---|
| Whisper Large-v2 | 4.12% | 4.16% | intact |
| Rumble-2-Flash, whole file | 42.31% | — | skipped ~10 min, stopped early; 23.2 GB |
| Rumble-2-Flash, 5-min chunks | 4.59% | — | intact |
| Cohere Transcribe (built-in 35 s chunks) | 7.67% | — | 3 sentences dropped, 77-word loop |
| **Voxtral Small, 5-min chunks** | **2.77%** | 4.25% | intact |
| Voxtral Mini, 5-min chunks | 3.59% | 4.25% | intact |
| Voxtral Mini, 2-min chunks, 10 GB cap | 3.99% (3.89% automatic language) | — | intact |

### Names lists (Voxtral Small, chat mode, Durins volk + Dutch TNG)

| List | WER (Durins / TNG) | Target names | Unspoken names inserted | TNG time |
|---|---:|---:|---|---:|
| none | 3.00% / 2.99% | 7/16 | 1 (own guess) | 625 s |
| 40 names | 2.00% / 2.49% | 13/16 | none | 657 s |
| 150 names | 2.00% / 2.58% | 13/16 | none | 677 s |

Rumble ignored names; Cohere has no supported prompt and collapsed through its undocumented context slot
(9.22% with 10 names, 99.08% with 40).

### Speed and memory (38-min Dutch file unless noted)

| Model | Wall time | Peak memory | Runtime |
|---|---:|---:|---|
| Whisper Large-v2 | 866 s | 0.5 GB process (Neural Engine not counted) | WhisperKit / Core ML |
| Rumble-2-Flash, 5-min chunks | 190 s | 6.7 GB | PyTorch MPS |
| Cohere Transcribe | 64 s | 23.2 GB (all chunks batched) | PyTorch MPS |
| Voxtral Small | 2,200 s | 19.8 GB MLX, 26.5 GB process | MLX 0.32.4 |
| Voxtral Mini, 5-min chunks | 932 s | 10.3 GB MLX, 25.9 GB process (buffer cache) | MLX 0.32.4 |
| Voxtral Mini, 2-min chunks, cache off, 10 GB cap | 740 s | 9.7 GB process | MLX 0.32.4 |

The 16 GB result is simulated with an MLX memory cap on the 32 GB machine; the cap itself did not change
output at equal chunk size. 2-minute chunks cost about 0.4–0.5 points of WER.

## Language

The app detects language today; Voxtral must not require a user choice. Without a tag, transcription mode
produced the correct language for every file for both models. The first 60 words identify the language
with Apple `NaturalLanguage` (Dutch 1.000, English 0.997; [tool](tools/detect_language.swift)). In chat mode
without a named language, **Voxtral Mini translated two Dutch recordings into English** despite "Do not
translate"; with a wrong `lang:nl` tag it translated one English chunk into Dutch. Name the detected
language in chat mode. Transcription mode also wrote pre-1947 Dutch spellings ("groote", "oogen"); chat mode
did not.

## Cleanup

All runs used the app's sampler (top-k 40, top-p 0.9, temperature 0.6) through `llama-server`; scores are
word error against the cleanup reference ([metrics](tools/cleanup_metrics.py)).

| Configuration (seed 1) | Editing cases | Held out (DE, NL) | Notes |
|---|---:|---:|---|
| Qwen 9B, current prompt | 12.0% | 2.0% | edits well; once changed meaning ("Captain's log has some great ideas") |
| Voxtral, current prompt | 35.3% | 2.0% | preserves, barely edits |
| A: `[SYSTEM_PROMPT]` slot | 22.4% | 43.4% | returned only the last 194 of 1,136 German words |
| B: examples as turns | 28.5% | 49.0% | answered the Dutch log with the prompt's holiday example |
| C: [rewritten rules](tools/cleanup-prompt-variant-C.md) in system slot | 18.6% | 2.5% | |
| D: rewritten rules in user turn | 21.8% | 2.4% | deleted a garbled sentence and the valid one after it |
| E: rewritten rules after the transcript | 6.3% | 2.0% | dev score inflated: `book-reference` equals a prompt example; barely edits Dutch |

The production prompt's second example is identical to the `book-reference` case, so that case favours every
variant. On the Whisper transcript neither model repaired recognition errors such as "Kijk ho haal de molly";
Qwen introduced "verwezenlijkt" for "Halverwege".

### Where the gain comes from (Dutch TNG, pipeline reference)

| Pipeline | Error | Paragraphs (ref 14) |
|---|---:|---:|
| Whisper → Qwen (current) | 3.9% | 9 |
| Voxtral Small + 40 names, transcript only | 2.9% | 1 |
| **Voxtral Small + 40 names → Qwen** | **2.9%** | **9** |
| Voxtral Small + 40 names → Voxtral cleanup | 3.0% | 1 |
| Voxtral one pass (audio → cleaned log) + 40 names | 2.7% | 1 |

One pass also echoed `</output>` from the prompt examples and dropped "Persoonlijk logboek". Keeping the raw
transcript preserves the checkpoint used to diagnose every failure in this comparison.

### Voxtral as text model

With a Mistral prompt format, Voxtral passed categorize 4/4, filename 7/7 (3 exact, as Qwen) and enrich 4/4
after stripping a Markdown code fence it wrapped around YAML in 3 of 4 cases. Its enrichment tags matched the
reference more often (3/4 vs 1/4). Text stages took 691 s against Qwen's 290 s. The bartowski GGUF embeds an
unrelated Devstral chat template with its own system prompt and must not be rendered.

## Runtime findings

- **llama.cpp audio framing.** Homebrew llama.cpp 0.9.0 (build 12110, `cd959bae9`) produced 375 / 562 / 749
  audio tokens for 45 / 60 / 90 s clips; the Transformers reference produces 750 / 750 / 1,125. Sample rate
  had no effect and the projector metadata is standard. Results through this path (13.3–13.8% WER, dropped
  "niet", a skipped passage) are invalid and kept only as `*-INVALID` outputs. 4-bit and 8-bit GGUFs behaved
  the same.
- **MLX path.** `mlx-voxtral` 0.0.6 matched the reference framing exactly. Its default
  `repetition_penalty=1.2` must be set to 1.0. No repetition loops occurred in any MLX run.
- Rumble-2-Flash needs external chunking: whole-file decoding of 38 minutes lost 39% of the words.

## Limitations

- Four reviewed recordings; one English recording of 3 minutes. Long files repeat existing recordings.
  German audio and the TNG English script are unrecorded.
- No owner listening review of the new discrepancies yet.
- Cleanup variants ran with one seed; baselines with two.
- 16 GB behaviour was simulated, not measured on a 16 GB Mac.
- Rumble and Cohere ran through PyTorch, which the app would not ship; their speeds are indicative only.

## Provenance

| Component | Version |
|---|---|
| Whisper | `openai_whisper-large-v2` (WhisperKit Core ML), `cl` Debug build |
| Rumble-2-Flash | `Reson8/Rumble-2-Flash` `a0c3428`, BF16, Transformers 5.23, PyTorch 2.15 MPS |
| Cohere Transcribe | `CohereLabs/cohere-transcribe-03-2026` `d552dad`, BF16, Transformers 5.23 |
| Voxtral Small (MLX) | `MarkusKaemmerer/Voxtral-Small-24B-2507-4bit-dense-encoder` `f020da1` |
| Voxtral Mini (MLX) | `MarkusKaemmerer/Voxtral-Mini-3B-2507-8bit-dense-encoder` `e3cfdd7` |
| Voxtral Small (GGUF) | bartowski Q4_K_M `40f8b222…`, Q8_0 `f8946691…`, mmproj f16 `47fffe1b…` |
| Qwen | `Qwen_Qwen3.5-9B-Q4_K_M.gguf` `d784ce9e…` |
| Runtimes | MLX 0.32.4, mlx-voxtral 0.0.6, llama.cpp 0.9.0 (12110) |

## Files

- [`outputs/short/`](outputs/short): reviewed-fixture transcripts per model and mode.
- [`outputs/long-nl-38min/`](outputs/long-nl-38min), [`outputs/long-en-15min/`](outputs/long-en-15min): long-file
  transcripts and references.
- [`outputs/cleanup/`](outputs/cleanup): cleanup cases, inputs and outputs per run; `fair-cases` holds the
  Voxtral transcripts used for the two-stage comparison.
- [`outputs/one-pass/`](outputs/one-pass): audio → cleaned log outputs.
- [`tools/`](tools): scripts and name lists used to produce and score the outputs.
- Text-suite outputs behind [Voxtral as text model](#voxtral-as-text-model) were written by `make evals` to
  each stage's `history/generated/` folder as `2026-11-20_*_Qwen3.5-9B-Q4_K_M_*` and
  `2026-11-20_*_Voxtral-Small-24B-Q4_K_M_*`: [categorize](../../../../categorize/history/generated),
  [cleanup](../../../../cleanup/history/generated), [enrich](../../../../enrich/history/generated),
  [filename](../../../../filename/history/generated). The two `2026-11-20_*_Voxtral-Small-24B-4bit_durins-volk`
  transcripts in [`transcribe/history/generated/`](../../../generated) come from the same day's Voxtral Small runs.
