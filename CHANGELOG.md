# Changelog

Concise changes to the app, CLI and development tools are recorded here. Related
work is combined; backlog updates and planned work stay out of the changelog and
release notes. New work goes under **Unreleased**.
Released sections use `## [MAJOR.MINOR.PATCH] - YYYY-MM-DD`, newest first.

The history below was reconstructed from Git commits and release tags. The
initial commit is the baseline; earlier development history is unavailable.
Automated cask version/checksum commits are covered by their release's packaging
entry. Git links provide the complete commit history for each release.

## [Unreleased]

## [0.11.1] - 2026-12-22

- Voxtral uses preferred spellings as hints. During cleanup, Qwen considers the full spelling list and uses the surrounding text to decide when a suggestion fits, so two people with similar names can stay distinct.
- Generated metadata no longer uses personal background information. The people list keeps only names that appear in the cleaned note.

### Release

- Publish the 0.11.1 app/CLI archive and matching Homebrew cask version and checksum.

## [0.11.0] - 2026-12-04

- Recording with AirPods or another input whose sample rate differs from the previous device no longer crashes the app. An unusable input format shows an error and leaves no empty audio file. Switching back from AirPods to the built-in microphone no longer fails to start recording, newly connected input devices appear without restarting the app, an earlier failed recording no longer shows a finished processing run as an error, and a run that ends with failed logs says "Done, N failed". The activity log now records the cause of a failed recording, without its message.
- Logs show readable titles instead of file names in the list, detail view, search and status text. Rows no longer repeat their status, unprocessed rows say why they have no note, and paused or failed logs have Resume or Retry on the row with the full error under Details.
- The status bar offers one action that fits the state: Pause processing, Process pending, Resume processing, Retry, Retry download, or none while recording or while models download. A paused queue says how many logs are waiting.
- Recording: Stop is amber instead of red, and Resume is the main control while paused. ⌘R and ⌘⇧P are in a new Recording menu and work on every screen, and the recording controls stay visible on every screen while recording.
- Reprocess and Clear activity log ask for confirmation, and a failed save in Context is shown with Retry.
- Smaller app: the bundled llama runtime is arm64-only without SDK headers, and the executables are stripped. Debug symbols are kept outside the bundle in `dist/dSYMs/<version>`.
- `make pipeline-timings LOG=...` summarizes per-stage timings from an isolated run's activity log.

### Release

- Publish the 0.11.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.10.3] - 2026-12-03

- Build and publish releases entirely on this Mac (ADR-033): `make release` builds the archive, pushes, creates the GitHub release and updates the Homebrew cask and tap; `make release-publish` retries. The GitHub release workflow is removed.

### Release

- Publish the 0.10.3 app/CLI archive and matching Homebrew cask version and checksum.

## [0.10.2] - 2026-12-03

- `make release` now pushes the release commit and tag by default; `ARGS=--no-publish` prepares it locally.

### Release

- Publish the 0.10.2 app/CLI archive and matching Homebrew cask version and checksum.

## [0.10.1] - 2026-12-03

- Fix the date in names and metadata of recordings without a date in their filename (such as imported Voice Memos): use the audio's creation date instead of the processing date.

### Release

- Publish the 0.10.1 app/CLI archive and matching Homebrew cask version and checksum.

## [0.10.0] - 2026-11-28

- Add category details to Context to help CaptainsLog categorize future logs. Categories are edited in a standard macOS list: + and − below it, drag to reorder, and the selected category's name and description underneath. Renaming applies to new logs; filed logs keep their folder. The built-in descriptions are shorter.
- Reprocess a single log from a chosen point: category, name and metadata only, from cleanup (keeps the transcript), or everything. Outdated results of the redone steps are removed, including copies in a previous category folder.
- Delete processing outputs from a chosen stage for all recordings, in Settings or with `cl delete-outputs --from cleanup|metadata`, to keep transcripts and redo only later stages.
- Move source audio to the Trash before removing a log’s processing results. When macOS refuses the move because another app created the file in iCloud Drive, ask Finder to move it (Captain’s Log asks once for permission to control Finder). Keep the log available if the audio still cannot be moved.
- Transcribe with Voxtral instead of Whisper (ADR-031): it detects the language automatically and uses the corrected words from the spelling list, which makes names and Dutch transcripts more accurate. Macs with 32 GB use Voxtral Small (15 GB download); 16 GB Macs use Voxtral Mini (6 GB). Settings → Models switches between them and can move the unused model to the Trash. Whisper, WhisperKit and transcription during recording are removed; transcription starts after recording.
- Build MLX without Xcode by supplying Apple's verified, precompiled MLX GPU library (ADR-032).
- Fix app state bugs: Restart app now works after an update installs; opening Context settings no longer overwrites unreadable context files; context edits are saved when quitting or switching folders; the log being recorded can no longer be processed or trashed early; a failed run no longer shows "Done"; a failed Trash move no longer hides later status; switching speech models during a download downloads the new model; a slow startup load no longer replaces a newer Logs list; and `~` data folders from `config.json` or `cl config set` resolve to absolute paths.
- Fix code review bugs: microphones with several input streams no longer corrupt memory when devices are listed; same-day logs that get the same name now keep separate files; enrichment tries up to three times, also when the model runs into its output limit, then reports an error, instead of saving a log without a summary; dates in new recordings and logs use the Gregorian calendar whatever the system calendar; re-running a CLI stage or importing audio with an existing name no longer keeps an old log or replaces another recording; an update installed outside the app during a recording waits until the app is idle before blocking new work; accented letters and emoji split across model tokens are no longer garbled; and editing spelling corrections no longer rewrites the personal context file.
- Improve the Logs list and log view: each log shows its category with a colour; the category filter stays open so several categories can be switched on or off, with one link to show them all again; returning from a log keeps your place in the list; log text is larger; a log shows all its metadata, including people, companies and other names; the title and metadata scroll with the text while the back, copy and reveal actions stay in place, and the metadata folds behind a one-line Details summary that starts closed; and transcription shows how much of the recording is done. Summaries written as multi-line YAML are no longer missing from the list and log view.
- Add an activity log for reporting problems: Settings → Diagnostics copies a record of what the app did and how each step ended (stages, timings, token counts, error types, and the structure of rejected enrichment output). It never contains recordings, transcripts, notes, filenames or model output. `cl activity` prints it.

### Release

- Publish the 0.10.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.9.0] - 2026-11-13

- Report refused Trash moves, tolerate outputs already removed outside the app, and preserve log identity so deletion can be retried.

- Add an animated README preview spanning the text column at the supplied video’s playback speed, linking to the full app walkthrough.

- Clarify the website’s file-based Markdown workflow and compatibility with Obsidian and other tools.

- Shorten the README and contributor quick start; move detailed operational references into linked agent guides.
- Refresh the website walkthrough video, poster and duration, fit the player to the new recording’s proportions, version the poster URL to prevent stale cached images, and autoplay the muted walkthrough on a loop.

### Release

- Publish the 0.9.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.8.0] - 2026-11-10

- Focus the README on app installation and use; move contributor instructions into a linked guide and update documentation links.

- Add an app walkthrough to the website with a responsive video player, explain how personal name and term corrections improve the final transcript, and document the shared hosting publication process.
- Show when paused processing is still stopping before Move to Trash becomes available.
- Keep log rows compact and the same height before summaries and tags are available.
- Remove model deletion from Settings and the CLI, show automatic model setup immediately at launch, and check startup performance with separate first-launch and warm-launch limits.
- Display quoted tags and project names without surrounding quotation marks.
- Add a step-by-step demo video recording scenario.
- Replace banking-themed demo and enrichment examples with an Enterprise engineer’s reflections on Darmok; rewrite the unrecorded English and German scripts around the encounter and align the log-loading checks with the updated fixture.

### Release

- Publish the 0.8.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.7.2] - 2026-11-08

- Keep book audio recordings in evaluation suites only, excluding them from the demo library.
- Show update installation progress in Settings.

### Release

- Publish the 0.7.2 app/CLI archive and matching Homebrew cask version and checksum.

## [0.7.1] - 2026-11-08

- Add a technical overview subpage to the website, with architecture, pipeline, processing lifecycle and search diagrams, plus model roles.

- Clarify on the website that the CLI works independently of the Mac app, using the same local models and processing pipeline.

- Remove a personal microphone device name from a repository screenshot.

- Organize production code, tests, local packages, resources and evaluation suites into conventional folders, remove source symlinks, and update development documentation.

- Coordinate recording, model setup and processing through one shared state machine, keeping activity and queue status consistent during downloads and errors in Logs and the menu.
- Use one canonical evaluation fixture library for the development demo and native UI harness, with TNG personal context and spelling corrections, and processing previews showing one active log and the remaining queue.
- Keep the current Logs design references directly in `design/` and remove the obsolete project prototype.
- Consolidate evaluation tools, native preview fixtures, review assets and workflows under `eval/`, and replace redundant script aliases with one command dispatcher.
- Keep recordings made in the same minute as separate logs, and process recordings after model setup without restarting.
- Show downloads, retryable errors, processing and queue notifications in one status strip above the logs.

### Release

- Publish the 0.7.1 app/CLI archive and matching Homebrew cask version and checksum.

## [0.7.0] - 2026-11-07

- Track app website visits in the existing self-hosted Plausible dashboard for koenvangilst.nl.

- Save storage choices immediately and allow quitting during onboarding. The isolated onboarding harness now supports folder selection and completion across relaunches.

### Release

- Publish the 0.7.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.6.3] - 2026-11-07

- Move Homebrew installation, updates, and release publication to `vnglst/tap/captainslog`.

### Release

- Publish the 0.6.3 app/CLI archive and matching Homebrew cask version and checksum.

## [0.6.2] - 2026-11-07

- Document the tested M4 MacBook Air baseline with 16 GB of unified memory, and explain which languages CaptainsLog was tuned for and how to adapt it.

### Release

- Publish the 0.6.2 app/CLI archive and matching Homebrew cask version and checksum.

## [0.6.1] - 2026-11-06

- Fix Swift compiler compatibility in the review audio tooling so the release build can package CaptainsLog. This release includes the changes listed in the [0.6.0 changelog](https://github.com/vnglst/CaptainsLog/blob/v0.6.1/CHANGELOG.md#060---2026-11-06).

### Release

- Publish the 0.6.1 app/CLI archive and matching Homebrew cask version and checksum.

## [0.6.0] - 2026-11-06

### Fixed

- Keep search progress tied to the current query, save settings atomically, and reopen a transcription review when a replacement range no longer matches the exported audio.
- Refresh logs after external changes in custom categories, keep model paths available if deletion fails, and reject `resume --from-stage` without a recording stem.

- Keep duplicated transcription sentences together in listening review so the full reference stays aligned with the audio. Use independently pinned word timing for unreliable clips, include full sentences where short clips are hard to verify, and let reviewers flag audio/text mismatches without an explanation.

- Generate transcription review clips from complete reference alignments of both Whisper models, pin comparison audio/output/timing evidence, use topic-and-issue passage titles, and keep pending review focused on the selected recordings while retaining completed history as passive overview cards. Matching text is excluded without a filter option. Preserve earlier review decisions and keep matching passages out of the differences queue.

### Changed

- Update the landing page with the app’s wording and origin story, and give the walkthrough video the main preview spot.

- Remove an unstructured recording and its derived examples from the evaluation fixtures.

- Organize evaluation results under each stage’s history folder and retain transcription review rounds and not-reviewed recordings outside active selection. Distinguish the reviewed audio-only baseline from deferred end-to-end evaluation.

### Added

- Preview the landing page locally with `make website`.

- Add the owner-reviewed Alle mensen zijn sterfelijk, Durins volk, and World War Z recordings to the transcription suite and record a fresh four-case WER baseline. Preserve the reviewed Enterprise end-to-end eval and its search readback.

- Resume the latest transcript review at its saved passage with `make evals-review` and open the browser automatically.

- Add transcription WER scoring and reusable local audio/text review, including replacement recording and consolidation, completed-review status and carried-forward checks. Use the reviewed Dutch recording as the single active transcription eval and in the development demo, with a preserved fresh WER baseline and semantic error review.

- Add reusable user scenarios for checking candidate builds before releases.

- Check the supported macOS, Apple Silicon and Metal requirements before startup and explain unmet requirements before loading models.

- Transcribe app and pipeline recording chunks while capacity is available to reduce processing after stop, with full-file fallback when another inference job is active or background transcription is unsafe or fails, and a bounded chunk queue that accommodates slow initial model loading.

- Remember the selected microphone across app restarts and fall back to an available input when disconnected.

- Restore Reprocess in processed log actions and the log detail view; rerun every stage for that recording through the shared pipeline while preserving its audio and other entries.
- Refresh the log's retry state if clearing its old outputs fails during reprocessing.

### Fixed

- Keep the first-log invitation readable with a centered, wrapping caption and side margins in narrow windows.
- Keep model deletion eligibility, model lifecycle updates and saved-path synchronization together outside Settings layout.

- Stop the app from freezing after a recording when reading log files stalls (for example cloud-evicted files); entry lists now refresh off the main thread, including after processing, pause, resume, reprocess and batch runs, and processing stage detection no longer blocks the UI.

- Finalize active recordings before quitting; bound shutdown when native model initialization cannot stop promptly, without racing Metal teardown.

- Use one serial queue for Resume, Process pending, Reprocess and new recordings. Keep requested restarts while cancelled work finishes, resume from the latest saved stage, and immediately clear derived results when Reprocess is clicked.

- Keep Logs, recording controls, Context and Settings at readable widths in large and full-screen windows.

- Restore microphone selection in Settings with a device picker shared with the recording dock's selected input.
- Make the All entries chevron, label and surrounding padding clickable; give log detail actions and icon-only search, correction and category controls explicit click targets.

- Cancel and drain all current and superseded search work, release the cached embedding model, and ignore late search callbacks before app termination so native Metal allocations are freed before backend static teardown; keep CLI and GUI inference on the same Core model lifecycle.

- Reject isolated test-bundle launches without a valid explicit configuration and data directory before app state can fall back to normal user settings, including release fixture bundles relaunched by automation.
- Bundle pipeline prompts in the isolated native UI harness so fixture processing can resolve cleanup, categorization, naming and enrichment instructions outside the repository working directory.
- Resolve SwiftPM product-directory symlinks when bundling the native runtime so app bundles do not retain absolute framework search paths into build output.
- Recover genuine Whisper initialization failures once by repairing download sidecars and the reported temporary compiled-model cache. Validate prepared model weights without scanning unrelated files; preserve settings on cancellation, discard canceled output and drain CoreML work before shutdown.

- Avoid the CoreML Metal prediction path that can abort Whisper transcription with an MPSGraph tensor shape/stride assertion: run the spectrogram on CPU and the unchanged Whisper Large-v2 encoder and decoder on CPU/Neural Engine; record all three compute selections in evaluation metadata.

### Changed

- Rewrite the three TNG reference scripts as personal logs aboard the Enterprise, about ten minutes each in English, Dutch and German, with natural spoken language, matching expected outputs and updated recording instructions.

- Add an experimental CLI option to generate filing categories, filenames and searchable metadata together.
- Keep backlog-only updates out of changelog coverage and release notes; remove backlog noise and duplicate context from the existing history.
- Let the category list scroll with the whole Context or setup page instead of inside a fixed-height panel.
- Introduce CaptainsLog through its uses and privacy in the README, sidebar, Logs, setup and search screens.



- Remove the duplicate Reprocess button from the individual log header while retaining Reprocess in the log row menu.

- Add isolated native startup and quit-during-decoding checks with optional Whisper loading diagnostics, recorded model/binary/fixture identities, validated configuration, watchdogs and shutdown markers.

- Update WhisperKit to 1.1.1, Transformers to 1.3.5, Hugging Face to 1.0.0, all resolved Swift transitive dependencies to their newest stable releases, Swift Jinja to 2.5.2 (with parser overflow checks and clearer errors), the checksum-pinned llama.cpp framework to b11723, and sqlite-vec to the newest published 0.1.10-alpha.4 amalgamation with the matching split sources omitted from its upstream archive. Retain complete upstream Transformers/Hugging Face sources with dependency-constraint patches for Swift Crypto 5.0.1 and yyjson 0.13.0; include their licenses when packaging and resolve their shared Hugging Face dependency through one local package identity. Pin the release workflow checkout action to the newest 7.0.1 release.
- Add isolated native cached-search/quit checks with eval-backed pipeline entries, verified search indexes and explicit source/process identity; bypass onboarding without changing saved defaults.

- Reuse the chronological date formatter when restoring entries to improve CLI and Logs startup, preserving strict date validation and time-zone semantics.

- Use the same 128-token Qwen prompt chunks in CLI and app processing so cancellation can interrupt between shorter Metal calls, with models, context and sampling unchanged.

- Allow dragging and dropping category rows in Context and initial setup to reorder them; save the chosen order for future processing.

- Reduce Qwen inference graph memory by reserving logits for only the final token of each batch; keep the same models, prompts, generation limits, GPU offload and batch sizes.
- Move personal context, name and term corrections, and categories into a separate Context destination using their existing editors; reorder Settings to audio input, storage, models, updates, processing outputs, and About without a submenu.
- Remove separate CLI and per-entry UI reprocessing, backup creation and saved batch resume; add confirmed `cl delete-outputs` and use existing pending processing after deletion. Remove the public `Reprocessing`, `Pipeline.resetForReprocessing` and `Pipeline.reprocessingCandidatePaths` interfaces; clients can delete outputs and use the existing pipeline resume APIs.

### Release

- The 0.6.0 tag was pushed. Its build failed before publishing the archive and Homebrew cask.

## [0.5.0] - 2026-10-11

### Fixed

- Prevent idle system sleep during single-entry, queued, pending and bulk processing, including with the screen locked; allow display sleep and release the activity after workers finish, fail or stop.
- Cancel active work on quit and close the recording without starting processing; wait for the current native call to release its resources before app teardown instead of finishing the pipeline. Keep paused processing reserved until its worker exits and discard cancelled model output before saving pipeline artifacts.

### Changed

- Replace Settings bulk reprocessing with confirmed deletion of intermediate results, finished logs and reprocessing backups while keeping source audio and settings; use the existing Logs processing controls to regenerate recordings.

### Release

- Publish the 0.5.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.4.0] - 2026-10-10

### Added

- Add a sticky saved-recording player in entry details with play, pause, elapsed time and seeking; stop playback when leaving the entry and show unavailable audio clearly. Cover native transport and unreadable recordings with eval fixtures, and seed matching audio in the isolated UI harness.
- Configure processing categories in Settings, initial setup, and the CLI; category removal preserves existing folders and logs.
- Add menu bar recording controls with recording time, processing status, brief errors, and actions to reopen or quit CaptainsLog. The Window menu can hide the app to the menu bar, and closing the main window keeps it available. Add isolated, labeled synthetic menu panel previews to the native UI harness for idle, recording, processing and error states.
- Filter Logs and search results by multiple categories with a checkbox menu beside search, including categories retained by existing logs; preserve selections when opening entries and apply category restrictions before search result limits.
- Add deliberate bulk audio reprocessing in Settings and `cl reprocess --confirm`, with sequential processing, previous-note backups, persistent resume checkpoints, per-recording failures and idle-sleep prevention for overnight runs.

### Changed

- Explain reprocessing backups in plain language and use singular wording for one saved recording.

- Match the menu panel to the Field Notes colors, typography, waveform identity and recording controls, without an idle label while recording; Open CaptainsLog focuses the main window when other windows are open.

- `Categorize.Category` is now a string-backed value supporting configured categories; downstream Swift clients with exhaustive switches over the three built-in enum cases must add a fallback branch. Legacy category manifest values remain compatible.

- Refresh evaluation, updater, demo and website documentation, isolate the manual updater example, document `.qta` Voice Memos imports, and distinguish historical verification from current commands and runtime evidence.

- Use fictional character names in correction tests.

### Removed

- Remove the explanatory category-removal text from Settings and onboarding.

- Remove legacy `.sh` and `.rb` automation aliases; use Make commands or the `.swift` helpers directly.

### Fixed

- Sort logs newest first by metadata date, falling back to recording date and source file creation date; use the same date for Logs day groups and entry details.

### Release

- Publish the 0.4.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.3.1] - 2026-10-09

### Added

- Add a short synthetic `.qta` memo and its spoken text to the demo audio, and include QuickTime audio when seeding the debug demo.

### Fixed

- Recognize Voice Memos `.qta` exports, including uppercase extensions, in audio discovery, import, reprocessing, deletion and QuickTime conversion.

### Changed

- Make release preparation use only Git, version and changelog checks. Streamline the GitHub release workflow to validate, build the release app and CLI, verify packaging and publish; keep tooling, runtime reproducibility and deterministic test suites as explicit development commands.

- Add source and tooling implementation maps, correct the Settings preview command and evaluation release guidance, and document updater test prerequisites and current runtime setup.

### Release

- Publish the 0.3.1 app/CLI archive and matching Homebrew cask version and checksum.

## [0.3.0] - 2026-10-09

### Added

- Pick up QuickTime audio exports (`.mov` and `.qt`) alongside M4A recordings in the app, preserving source extensions through CLI import, processing, reprocessing and deletion. Convert QuickTime audio to a temporary M4A for transcription while keeping the original recording.

### Removed

- Remove the legacy correction notes section from Settings and discard free-text notes from saved corrections when the app loads them. Keep structured spelling pairs and their CLI-readable format.

### Changed

### Release

- Publish the 0.3.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.2.1] - 2026-10-09

### Fixed

- Clear inherited Make arguments for release builds so `make release ARGS=--publish` does not pass `--publish` to Swift.

- Put the framework binary before `lipo -verify_arch` in runtime tests and packaging checks so Xcode's lipo does not parse its path as an architecture.

### Changed

- Restore local release builds and deterministic tests: build all debug products once, then run the built tests directly with isolated config/data, avoiding repeated SwiftPM and tooling-package compilation. Print check timings and disable model-backed search integration; keep evaluations separate.

### Release

- Publish the 0.2.1 app/CLI archive and matching Homebrew cask version and checksum.

## [0.2.0] - 2026-10-09

### Added

- Add `make dev` to launch the cached debug app directly with its isolated demo data, skipping SwiftPM when source and package inputs are unchanged; rebuild the app when missing or inputs change. Keep `make` and `make run` as aliases, without packaging, tests or evaluations.

### Removed

- Remove the unused legacy LCARS interface, onboarding and common controls, along with their Antonio font and resource bundle; retain active Field Notes UI, shared state/color helpers and debug fixtures. Update packaging, native UI harness and coverage inputs for the removed resources.

- Remove the rejected enrichment fixture and its presentation-related references; replace it with an unrelated, wholly fictional lantern-festival diary and reassess native behavior without transferring the old reproduction claim.

- Remove the obsolete startup benchmark and its debug recording hooks; document the retained build and verification scripts in `scripts/README.md`.

### Changed

- Keep local release preparation fast by running only Git, version and changelog checks; leave builds, deterministic test suites and runtime verification to the tag workflow before archive publication. Bypass external Git diff tools and pagers during the whitespace check. Keep model evaluations separate through `make evals`, so releases do not require local models.

- Implement repository automation helpers in Swift, preserving Make workflows, fixture validation, packaging and release checks with executable compatibility aliases; update the documented helper commands. Verify the full audio fixture pipeline, completed-artifact resume and search readback through the Swift helpers.

- Pin development and release inference to one checksum-verified llama.cpp/GGML XCFramework, remove Homebrew/OpenMP runtime resolution, verify packaged linkage and repeatable native artifact extraction, preserve the isolated UI launcher, and record framework identity in evaluation evidence.

- Settings now edits name and term corrections as spelling pairs with add and remove controls. Preserve existing corrections and legacy notes in the same CLI-readable Markdown file.

- Make now drives building, development launch, tests, fixture evaluations, packaging and releases, with standard variable options and supporting iteration targets. Plain `make` launches the development app; release checks and CI use the same commands, and test commands isolate configuration and data. Remove the unused legacy evaluation-validation wrapper.

- Move unused TNG reference scripts and fixtures to eval/tng-reference, separate from active evaluations and demo assets.
- Run GitHub Actions only for release tag pushes; remove branch-push and pull-request CI, move release-tooling checks into the release workflow, and document local testing and changelog coverage checks.

### Added

- Add a copy button in entry detail for the complete cleaned transcription, preserving paragraphs and Markdown while excluding summary and metadata; show copied confirmation.

- License CaptainsLog’s original source code under MIT, reference separate third-party terms in the license and README, include the project license in release app bundles, and preserve the resolved WhisperKit package’s plural NOTICES file.

- Add a compact, wholly fictional bedtime-story fixture that triggers native pre-fix context exhaustion while copying an invented name; record independent provenance, source fingerprint, runtime settings and verification limits.

- Add repeatable enrichment evaluation controls (`cl enrich --seed` and `--diagnostics`), per-case settings, an enrichment-only sequential suite, and saved-output checks for schema, duplicate names, metadata bounds, supplied date/time and exact transcript preservation. Include model-free validator and seed-boundary checks.
- Show Whisper, Qwen, and smart-search model disk usage in Settings, with confirmed deletion while idle and automatic downloads on next use. Add `cl models` and `cl models --delete <whisper|qwen|embeddings>`; preserve unrelated files in custom model folders and configured model identifiers.
- Add a static CaptainsLog website with an app-matched dark design, a documentation-based voice-journal description, local processing and Markdown/search details, install instructions, and a placeholder ready for owner-recorded app footage. Include ImageGen design references and synthetic fixture-backed illustrative logs.
- Add the Git-backed changelog and release checklist; validate and publish matching dated entries as GitHub release notes, including on reruns.
- Add a release command that infers the highest version bump from Conventional Commits since the latest release (fix/perf → patch, feat → minor, breaking → major or minor on 0.x), skips maintenance-only releases, supports manual overrides, rolls over notes and Git links, runs sequential checks, creates a commit/tag, and optionally publishes through an atomic Git push. Require Conventional Commits for new work and use `chore(release)` for generated release/cask commits. Implement release tooling in one standalone Swift script with Bash/Git fixture tests and document its commands; no additional runtime or package dependencies.

### Fixed

- Resolve llama.cpp and GGML headers through their versioned pkg-config include paths instead of the mutable global Homebrew header alias, preventing release builds from reusing a module compiled against an older header after an upgrade. Declare the existing GGML dependency explicitly because Homebrew's llama package metadata omits its include path.

- Prevent the reproduced enrichment entity-list loop with enrichment-only sequence repetition protection and a 4,096-token metadata budget. Reject unfinished output at explicit token limits, accept end-of-generation immediately after the budget, and remove duplicate sampler acceptance. Clarify work categories and unique metadata names; add budget-boundary regressions.

- Correct generation-exhaustion errors to report the actual allocated context rather than the model’s larger maximum. Tighten enrichment instructions to return one YAML mapping and stop after the summary; retain existing sampling settings after evaluation trials introduced metadata errors. Add deterministic generation-loop tests for the reported 8,115-input/8,269-output exhaustion and normal end-of-generation.

- Deliver app pipeline progress in order and finish consuming it before reporting completion, preventing delayed updates after completion or cancellation. Preserve a new retry when an earlier cancelled attempt exits.

- Route Homebrew updater Git calls for the public CaptainsLog tap through HTTPS with a temporary wrapper, avoiding SSH authentication failures without changing saved remotes or global Git configuration.

### Release

- Publish the 0.2.0 app/CLI archive and matching Homebrew cask version and checksum.

## [0.1.2] - 2026-10-01

### Added

- Add automatic Homebrew update checks and installation, Settings controls, and `cl update` commands. Wait for recording, processing, and model setup before installing; restart after automatic installation and offer manual restart after manual installation.
- Add deterministic coverage for pipeline recovery, recorder operations, model setup, settings, search, and entry interactions; add isolated CLI, model, UI, and hardware verification scripts and sequential fixture evaluation tooling.
- Add lightweight model-free unit tests in GitHub Actions and updater fixtures and controller tests.

### Changed

- Refine Settings controls and their design references; store update preferences in configuration and disable automatic checks in source builds and demos.
- Update `VERSION` to 0.1.2; release packaging publishes a versioned archive and updates Homebrew cask metadata.

### Fixed

- Harden pipeline stage recovery, failure reporting, configuration handling, and recorder cleanup through injectable operations and deterministic tests.

## [0.1.1] - 2026-09-25

### Added

- Publish through the separate `vnglst/homebrew-captainslog` tap, allowing direct qualified Homebrew installs.
- Add opt-in managed-model cleanup through `brew uninstall --cask --zap captainslog`, keeping logs, configuration, and custom model folders; record install and uninstall verification.
- Document Homebrew distribution, tag-driven releases, managed-model cleanup and isolated demos.

### Changed

- Update public install instructions and publication status, and update the release workflow checkout action.
- Update `VERSION` to 0.1.1 and publish the archive with matching Homebrew cask version and checksum.

## [0.1.0] - 2026-09-25

### Added

- Initial public app and CLI: local recording, Whisper Large-v2 transcription, Qwen cleanup/categorization/filenames/metadata, resumable pipeline stages, and keyword/semantic log search.
- Add the Logs workspace, entry details, recording controls, processing/recovery actions, first-run model setup, and file-backed configuration.
- Package the GUI and CLI with llama.cpp runtime libraries in an ad-hoc-signed macOS archive, with a Homebrew cask and automated tag-driven releases.
- Include isolated synthetic TNG demos, repository evaluation fixtures, framework-free tests, design references, architecture decisions, and publishing documentation.
- Add third-party notices and bundled license copies; strip creator metadata from design reference images.

### Changed

- Consolidate agent guidance and move stage evaluation workflows to agent-neutral skill paths.

### Fixed

- Make release tests work on clean runners without preinstalled inference models.

[Unreleased]: https://github.com/vnglst/CaptainsLog/compare/v0.11.1...HEAD
[0.11.1]: https://github.com/vnglst/CaptainsLog/compare/v0.11.0...v0.11.1
[0.11.0]: https://github.com/vnglst/CaptainsLog/compare/v0.10.3...v0.11.0
[0.10.3]: https://github.com/vnglst/CaptainsLog/compare/v0.10.2...v0.10.3
[0.10.2]: https://github.com/vnglst/CaptainsLog/compare/v0.10.1...v0.10.2
[0.10.1]: https://github.com/vnglst/CaptainsLog/compare/v0.10.0...v0.10.1
[0.10.0]: https://github.com/vnglst/CaptainsLog/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/vnglst/CaptainsLog/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/vnglst/CaptainsLog/compare/v0.7.2...v0.8.0
[0.7.2]: https://github.com/vnglst/CaptainsLog/compare/v0.7.1...v0.7.2
[0.7.1]: https://github.com/vnglst/CaptainsLog/compare/v0.7.0...v0.7.1
[0.7.0]: https://github.com/vnglst/CaptainsLog/compare/v0.6.3...v0.7.0
[0.6.3]: https://github.com/vnglst/CaptainsLog/compare/v0.6.2...v0.6.3
[0.6.2]: https://github.com/vnglst/CaptainsLog/compare/v0.6.1...v0.6.2
[0.6.1]: https://github.com/vnglst/CaptainsLog/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/vnglst/CaptainsLog/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/vnglst/CaptainsLog/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/vnglst/CaptainsLog/compare/v0.3.1...v0.4.0
[0.3.1]: https://github.com/vnglst/CaptainsLog/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/vnglst/CaptainsLog/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/vnglst/CaptainsLog/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/vnglst/CaptainsLog/compare/v0.1.2...v0.2.0
[0.1.2]: https://github.com/vnglst/CaptainsLog/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/vnglst/CaptainsLog/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/vnglst/CaptainsLog/commits/v0.1.0
