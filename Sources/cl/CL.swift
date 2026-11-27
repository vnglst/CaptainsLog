import ArgumentParser
import CaptainsLogCore
import Foundation

@main
struct CL: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "cl",
        abstract: "CaptainsLog command-line interface.",
        subcommands: [EvalBatch.self, Ping.self, Record.self, Warm.self, Transcribe.self, CleanupCommand.self, CategorizeCommand.self, FilenameCommand.self, EnrichCommand.self, PipelineCommand.self, ResumeCommand.self, DeleteOutputsCommand.self, ListCommand.self, SearchIndexCommand.self, SearchCommand.self, ConfigCommand.self, ModelsCommand.self, UpdateCommand.self, VoxtralCheckCommand.self, ActivityCommand.self]
    )
}

/// Resolves the pipeline data directory: explicit arg > config > env > "processed".
func resolveDataDir(_ explicit: String? = nil) -> String {
    CaptainsLogConfig.resolveDataDir(
        explicit: explicit,
        configured: CaptainsLogConfig.load().dataDir,
        environment: ProcessInfo.processInfo.environment["CAPTAINS_LOG_DATA_DIR"]
    )
}

private func defaultDate() -> String {
    DateStamp.string(format: "yyyy-MM-dd")
}

struct Ping: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Smoke test that core is wired up."
    )

    func run() async throws {
        print("captains log core v\(CaptainsLogCore.version)")
    }
}

struct Record: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Record audio from the default input device."
    )

    @Option(help: "Duration in seconds (default: record until Ctrl+C).")
    var duration: Int?

    @Option(help: "Output file path (default: YYYY-MM-DD-HHMM.m4a in current directory).")
    var output: String?

    func validate() throws {
        if let duration, duration <= 0 {
            throw ValidationError("--duration must be greater than zero.")
        }
    }

    func run() async throws {
        let outputPath = output ?? Recorder.defaultOutputPath()
        let url = URL(fileURLWithPath: outputPath)
        try await Recorder.record(to: url, duration: duration.map { TimeInterval($0) })
    }
}

struct Transcribe: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Transcribe an audio file using Voxtral."
    )

    @Argument(help: "Path to the audio file (.m4a, .mov, .qt, .qta, .wav, .mp3).")
    var input: String

    @Option(help: "Output file path (default: same name with .md extension).")
    var output: String?

    @Option(help: "ISO-639-1 language code to pin (e.g. 'nl'). Default: auto-detect.")
    var language: String?

    func run() async throws {
        _ = try await Transcriber.runCommand(
            inputPath: input,
            outputPath: output,
            language: language
        ) { audioPath, language in
            try await Transcriber.transcribe(audioPath: audioPath, language: language)
        }
    }
}

struct CleanupCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "cleanup",
        abstract: "Clean up a transcript using the LLM."
    )

    @Option(help: "Input transcript file.")
    var input: String

    @Option(help: "Output file path (default: input filename in current directory).")
    var output: String?

    @Option(help: "Path to cleanup prompt (default: \(Cleanup.defaultPromptPath)).")
    var prompt: String?

    @Option(help: "Hugging Face model ID (default: \(LLM.defaultModelId)).")
    var model: String?

    @Flag(help: "Print the fully rendered prompt and exit.")
    var printPrompt = false

    func run() async throws {
        _ = try await Cleanup.runCommand(
            inputPath: input,
            outputPath: output,
            promptPath: prompt ?? Cleanup.defaultPromptPath,
            printPrompt: printPrompt
        ) { transcript, config, promptPath in
            let container = try await LLM.loadModel(modelId: model)
            return try await Cleanup.cleanup(
                transcript: transcript,
                container: container,
                config: config,
                promptPath: promptPath
            )
        }
    }
}

struct FilenameCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "filename",
        abstract: "Generate a descriptive filename slug for a log entry."
    )

    @Option(help: "Input log file.")
    var input: String

    @Option(help: "Date in YYYY-MM-DD format (default: today).")
    var date: String?

    @Option(help: "Path to filename prompt (default: \(Filename.defaultPromptPath)).")
    var prompt: String?

    @Option(help: "Hugging Face model ID (default: \(LLM.defaultModelId)).")
    var model: String?

    @Flag(help: "Print the fully rendered prompt and exit.")
    var printPrompt = false

    func run() async throws {
        let dateStr = date ?? defaultDate()
        _ = try await Filename.runCommand(
            inputPath: input,
            date: dateStr,
            promptPath: prompt ?? Filename.defaultPromptPath,
            printPrompt: printPrompt
        ) { logText, date, promptPath in
            let container = try await LLM.loadModel(modelId: model)
            return try await Filename.generateFilename(
                logText: logText,
                date: date,
                container: container,
                promptPath: promptPath
            )
        }
    }
}

struct CategorizeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "categorize",
        abstract: "Choose one destination category for a cleaned log entry."
    )

    @Option(help: "Input cleaned log file.") var input: String
    @Option(help: "Output category manifest JSON file.") var output: String
    @Option(help: "Path to category prompt (default: \(Categorize.defaultPromptPath)).") var prompt: String?
    @Option(help: "Hugging Face model ID (default: \(LLM.defaultModelId)).") var model: String?
    @Flag(help: "Print the fully rendered prompt and exit.") var printPrompt = false

    func run() async throws {
        _ = try await Categorize.runCommand(
            inputPath: input,
            outputPath: output,
            promptPath: prompt ?? Categorize.defaultPromptPath,
            printPrompt: printPrompt
        ) { text, config, promptPath, diagnostic in
            let container = try await LLM.loadModel(modelId: model)
            return try await Categorize.categorize(
                logText: text,
                container: container,
                config: config,
                promptPath: promptPath,
                diagnostic: diagnostic
            )
        }
    }
}

struct EnrichCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "enrich",
        abstract: "Add YAML frontmatter metadata to a log entry."
    )

    @Option(help: "Input log file.")
    var input: String

    @Option(help: "Output file path (default: input filename in current directory).")
    var output: String?

    @Option(help: "Date in YYYY-MM-DD format (default: today).")
    var date: String?

    @Option(help: "Recording time in HH:MM format.")
    var recordingTime: String?

    @Option(help: "Path to enrich prompt (default: \(Enrich.defaultPromptPath)).")
    var prompt: String?

    @Option(help: "Hugging Face model ID (default: \(LLM.defaultModelId)).")
    var model: String?

    @Flag(help: "Print the fully rendered prompt and exit.")
    var printPrompt = false

    @Option(help: "Sampling seed for repeatable evaluations (0...4294967294; default: random).")
    var seed: UInt32?

    @Flag(help: "Print token counts and generation progress to stderr.")
    var diagnostics = false

    func validate() throws {
        if seed == UInt32.max {
            throw ValidationError("Seed 4294967295 is reserved for random sampling. Choose 0...4294967294.")
        }
    }

    func run() async throws {
        let dateStr = date ?? defaultDate()
        _ = try await Enrich.runCommand(
            inputPath: input,
            outputPath: output,
            date: dateStr,
            recordingTime: recordingTime,
            promptPath: prompt ?? Enrich.defaultPromptPath,
            printPrompt: printPrompt
        ) { logText, date, recordingTime, config, promptPath in
            let container = try await LLM.loadModel(modelId: model)
            let diagnostic: (@Sendable (String) -> Void)?
            if diagnostics {
                diagnostic = { message in
                    FileHandle.standardError.write(Data("\(message)\n".utf8))
                }
            } else {
                diagnostic = nil
            }
            return try await Enrich.enrich(
                logText: logText,
                date: date,
                recordingTime: recordingTime,
                container: container,
                config: config,
                promptPath: promptPath,
                seed: seed,
                diagnostic: diagnostic
            )
        }
    }
}

struct PipelineCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "pipeline",
        abstract: "Record and process a voice memo end-to-end. Records until Ctrl+C, then transcribes → cleans up → categorizes → generates a filename → enriches."
    )

    @Option(help: "Path to an existing audio file (default: record from mic).")
    var input: String?

    @Option(name: .long, help: "Data directory for pipeline output (default: ./processed).")
    var dataDir: String?

    @Option(help: "Max recording duration in seconds (default: unlimited, stop with Ctrl+C).")
    var duration: Int?

    @Option(help: "Hugging Face model ID for text processing (default: config value or \(LLM.defaultModelId)).")
    var model: String?

    @Option(help: "ISO-639-1 language code to pin (e.g. 'nl'). Default: auto-detect.")
    var language: String?

    @Flag(help: "Experimental: generate category, filename and metadata together. Default keeps stages separate.")
    var combinedMetadata = false

    func validate() throws {
        if let duration, duration <= 0 {
            throw ValidationError("--duration must be greater than zero.")
        }
    }

    func run() async throws {
        let dir = resolveDataDir(dataDir)
        let result = try await Pipeline.runCommand(
            audioInput: input,
            dataDir: dir,
            language: language,
            recordDuration: duration.map { TimeInterval($0) },
            modelId: model,
            combinedMetadata: combinedMetadata,
            progress: { p in
                print("[stage:\(p.stage.rawValue)] \(p.stem)")
            }
        )
        print("\nOutput files:")
        print("  Audio:      \(result.audioPath)")
        print("  Transcript: \(result.transcriptPath)")
        print("  Cleaned:    \(result.cleanedPath)")
        print("  Renamed:    \(result.renamedPath)")
        print("  Enriched:   \(result.enrichedPath)")
        print("  Category:   \(result.category.rawValue)")
    }
}

struct ResumeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "resume",
        abstract: "Resume pipeline processing for unprocessed entries. Resumes a specific entry if stem is provided, or all pending entries if omitted."
    )

    @Argument(help: "Stem of the partial entry (e.g. '2026-04-17-1258' — no extension). If omitted, resumes all pending entries.")
    var stem: String?

    @Option(name: .long, help: "Data directory for pipeline output.")
    var dataDir: String?

    @Option(help: "Force starting from a specific stage (transcribing, cleaning, categorizing, naming, enriching).")
    var fromStage: String?

    @Option(help: "Hugging Face model ID for text processing (default: config value or \(LLM.defaultModelId)).")
    var model: String?

    @Option(help: "ISO-639-1 language code to pin (e.g. 'nl'). Default: auto-detect.")
    var language: String?

    func validate() throws {
        guard let fromStage else { return }
        guard stem != nil else { throw ValidationError("--from-stage requires a recording stem.") }
        switch Pipeline.Stage(rawValue: fromStage) {
        case .transcribing, .cleaning, .categorizing, .naming, .enriching: break
        default:
            throw ValidationError(
                "--from-stage must be one of transcribing, cleaning, categorizing, naming, or enriching."
            )
        }
    }

    func run() async throws {
        let dir = resolveDataDir(dataDir)
        let progress: @Sendable (Pipeline.Progress) -> Void = {
            print("[stage:\($0.stage.rawValue)] \($0.stem)")
        }

        if let singleStem = stem {
            // Resume single entry
            let stage = fromStage.flatMap { Pipeline.Stage(rawValue: $0) }
            let result = try await Pipeline.resumeCommand(
                stem: singleStem,
                dataDir: dir,
                fromStage: stage,
                language: language,
                modelId: model,
                progress: progress
            )
            print("\nOutput files:")
            print("  Transcript: \(result.transcriptPath)")
            print("  Cleaned:    \(result.cleanedPath)")
            print("  Renamed:    \(result.renamedPath)")
            print("  Enriched:   \(result.enrichedPath)")
            print("  Category:   \(result.category.rawValue)")
        } else {
            _ = try await Pipeline.resumePendingCommand(
                dataDir: dir,
                language: language,
                modelId: model,
                progress: progress
            )
        }
    }
}

struct ActivityCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "activity",
        abstract: "Print the content-free activity log that Settings > Diagnostics copies."
    )

    @Flag(help: "Delete the activity log instead of printing it.")
    var clear = false

    func run() throws {
        if clear {
            try ActivityLog.clear()
            print("Cleared \(ActivityLog.fileURL.path)")
        } else {
            print(ActivityLog.contents(), terminator: "")
        }
    }
}

struct DeleteOutputsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "delete-outputs",
        abstract: "Delete processing outputs from a stage onwards, keeping source audio and settings."
    )
    @Option(name: .long, help: "Data directory. Quit the app before deleting outputs.")
    var dataDir: String?
    @Option(name: .long, help: "First stage whose outputs are deleted; earlier outputs are kept. metadata = category, name and metadata.")
    var from: DeleteFrom = .transcription
    @Flag(help: "Confirm permanent deletion of intermediate results, finished logs and legacy backups.")
    var confirm = false

    enum DeleteFrom: String, ExpressibleByArgument, CaseIterable {
        case transcription, cleanup, metadata
        var stage: Pipeline.Stage {
            switch self {
            case .transcription: .transcribing
            case .cleanup: .cleaning
            case .metadata: .categorizing
            }
        }
    }

    func validate() throws {
        guard confirm else {
            throw ValidationError("This permanently deletes processing outputs. Pass --confirm to delete them. Source audio and settings are kept.")
        }
    }
    func run() throws {
        try Pipeline.deleteProcessingOutputs(dataDir: resolveDataDir(dataDir), from: from.stage)
        print("Deleted outputs from \(from.rawValue) onwards; audio, settings and earlier outputs kept. Use resume to reprocess.")
    }
}

struct ListCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List all entries in a data dir, tagged with the next pipeline stage."
    )

    @Option(name: .long, help: "Data directory.")
    var dataDir: String?

    func run() async throws {
        let dir = resolveDataDir(dataDir)
        let entries = Pipeline.listEntries(dataDir: dir)
        for e in entries {
            print("[\(e.nextStage.rawValue)]  \(e.displayName)  (stem: \(e.stem))")
        }
    }
}

struct Warm: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Load the LLM and generate a few tokens to verify it works."
    )

    @Option(help: "Hugging Face model ID (default: \(LLM.defaultModelId)).")
    var model: String?

    func run() async throws {
        try await LLM.warm(modelId: model)
    }
}

struct SearchIndexCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "search-index",
        abstract: "Build or update the local semantic-search index."
    )

    @Option(help: "Pipeline data directory (default: config value).")
    var dataDir: String?

    @Flag(help: "Discard and rebuild the existing search index.")
    var rebuild = false

    func run() async throws {
        let resolvedDataDir = resolveDataDir(dataDir)
        let downloadProgress = CLIDownloadProgressPrinter()
        print("Preparing multilingual search model…")
        let search = try await SemanticSearch.live(
            dataDir: resolvedDataDir,
            downloadProgress: { downloadProgress.report($0) }
        )
        let summary = try await search.synchronize(rebuild: rebuild) { progress in
            if progress.phase == .indexing {
                print("[\(progress.completed)/\(progress.total)] \(progress.message)")
            }
        }
        print(
            "Index ready: \(summary.added) added, \(summary.updated) updated, "
                + "\(summary.unchanged) unchanged, \(summary.removed) removed, "
                + "\(summary.chunks) chunks written."
        )
    }
}

struct SearchCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "search",
        abstract: "Search completed entries by meaning."
    )

    @Argument(help: "Natural-language search query.")
    var query: String

    @Option(help: "Maximum number of entries to return.")
    var limit: Int = 10

    @Option(help: "Pipeline data directory (default: config value).")
    var dataDir: String?

    func validate() throws {
        guard limit > 0 else { throw ValidationError("--limit must be greater than zero.") }
    }

    func run() async throws {
        let downloadProgress = CLIDownloadProgressPrinter()
        let search = try await SemanticSearch.live(
            dataDir: resolveDataDir(dataDir),
            downloadProgress: { downloadProgress.report($0) }
        )
        let results = try await search.search(query, limit: limit)
        if results.isEmpty {
            print("No matching entries.")
            return
        }
        for (offset, result) in results.enumerated() {
            let title = cliHighlighted(
                result.displayName.replacingOccurrences(of: "-", with: " "),
                terms: result.matchedTerms
            )
            let excerpt = cliHighlighted(result.excerpt, terms: result.matchedTerms)
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let kind = result.matchKind == .keyword ? "keyword match" : "related passage"
            print("\(offset + 1). \(title) [\(kind)]")
            print("   \(result.path)")
            print("   \(excerpt.prefix(240))")
        }
    }
}

private func cliHighlighted(_ text: String, terms: [String]) -> String {
    terms.reduce(text) { highlighted, term in
        let escaped = NSRegularExpression.escapedPattern(for: term)
        guard let expression = try? NSRegularExpression(
            pattern: "(?i)(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])")
        else { return highlighted }
        let range = NSRange(location: 0, length: (highlighted as NSString).length)
        return expression.stringByReplacingMatches(
            in: highlighted,
            range: range,
            withTemplate: "\u{001B}[1;33m$0\u{001B}[0m"
        )
    }
}

private final class CLIDownloadProgressPrinter: @unchecked Sendable {
    private let lock = NSLock()
    private var lastReportedBucket = -1

    func report(_ progress: Progress) {
        guard progress.totalUnitCount > 0 else { return }
        let percentage = min(100, max(0, Int(progress.fractionCompleted * 100)))
        let bucket = percentage == 100 ? 10 : percentage / 10
        lock.lock()
        defer { lock.unlock() }
        guard bucket > lastReportedBucket else { return }
        lastReportedBucket = bucket
        print("Embedding model: \(bucket * 10)%")
    }
}

struct ConfigCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "config",
        abstract: "Show or update CaptainsLog configuration.",
        subcommands: [ConfigShow.self, ConfigSet.self]
    )
}

struct ConfigShow: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "show",
        abstract: "Print current configuration."
    )

    func run() async throws {
        let cfg = CaptainsLogConfig.load()
        print("Config file: \(CaptainsLogConfig.configURL.path)")
        print("  automaticUpdates: \(cfg.automaticUpdates ?? true)")
        print("  automaticUpdateChecks: \(cfg.automaticUpdateChecks ?? true)")
        print("  categories:          \(cfg.configuredCategories.map(\.rawValue).joined(separator: ", "))")
        print("  dataDir:             \(cfg.dataDir ?? "(unset)")")
        print("  transcriptionEngine: \(cfg.transcriptionEngine ?? "(unset, using \(TranscriptionEngine.current(config: cfg).rawValue))")")
        print("  qwenModelId:         \(cfg.qwenModelId ?? "(unset, default: \(LLM.defaultModelId))")")
        print("  qwenModelFolder:     \(cfg.qwenModelFolder ?? "(unset — local GGUF required)")")
        print("  personalContext:     \(cfg.readPersonalInfo() ?? "(unset — edit \(cfg.contextDir().path)/personal_info.md)")")
        print("  corrections:         \(cfg.readCorrections() ?? "(unset — edit \(cfg.contextDir().path)/corrections.md)")")
    }
}

struct ConfigSet: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "set",
        abstract: "Set a config value."
    )

    @Argument(help: "Key (categories, dataDir, transcriptionEngine, voxtralModelsDirectory, qwenModelId, qwenModelFolder, automaticUpdateChecks, automaticUpdates).")
    var key: String

    @Argument(help: "Value (use 'unset' to clear; categories are comma-separated names).")
    var value: String

    func run() async throws {
        let v: String? = (value == "unset") ? nil : value
        var cfg = CaptainsLogConfig.load()
        switch key {
        case "categories":
            let names = v?.split(separator: ",")
            let categories = names?.compactMap { Categorize.Category(name: String($0))?.rawValue }
            guard categories?.count == names?.count else {
                throw ValidationError("Each category must contain letters or numbers.")
            }
            cfg.categories = categories
        case "automaticUpdates", "automaticUpdateChecks":
            guard v == nil || v == "true" || v == "false" else {
                throw ValidationError("\(key) must be true, false, or unset.")
            }
            let enabled = v.map { $0 == "true" }
            if key == "automaticUpdates" { cfg.automaticUpdates = enabled }
            else { cfg.automaticUpdateChecks = enabled }
        case "dataDir": cfg.dataDir = v.map(CaptainsLogConfig.absolutePath)
        case "transcriptionEngine":
            guard v == nil || v.flatMap(TranscriptionEngine.init(rawValue:)) != nil else {
                throw ValidationError("transcriptionEngine must be one of \(TranscriptionEngine.allCases.map(\.rawValue).joined(separator: ", ")), or unset.")
            }
            cfg.transcriptionEngine = v
        case "voxtralModelsDirectory": cfg.voxtralModelsDirectory = v
        case "qwenModelId": cfg.qwenModelId = v
        case "qwenModelFolder": cfg.qwenModelFolder = v
        default:
            throw ValidationError(
                """
                Unknown key: \(key)
                Valid keys: categories, dataDir, transcriptionEngine, voxtralModelsDirectory, qwenModelId, qwenModelFolder, automaticUpdateChecks, automaticUpdates
                Edit context files directly:
                  personal_info: \(cfg.contextDir().path)/personal_info.md
                  corrections:   \(cfg.contextDir().path)/corrections.md
                """
            )
        }
        try cfg.save()
        print("Saved.")
    }
}

struct UpdateCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "update", abstract: "Check for or install a CaptainsLog Homebrew update.")

    @Flag(help: "Only check for an update; do not install it.")
    var check = false

    @Option(help: "Homebrew executable path.")
    var brewPath = "/opt/homebrew/bin/brew"

    func run() async throws {
        let updater = AppUpdater(brewURL: URL(fileURLWithPath: brewPath))
        let status = try await updater.check()
        print("Installed: \(status.installedVersion); available: \(status.availableVersion)")
        guard status.updateAvailable else {
            print("CaptainsLog is up to date.")
            return
        }
        if check {
            print("Update available. Run cl update to install it when CaptainsLog is idle.")
        } else {
            print("Installing update… CaptainsLog must be closed.")
            try await updater.install()
            print("Update installed. Quit and reopen CaptainsLog to use the new version.")
        }
    }
}

struct ModelsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "models", abstract: "Show model disk usage."
    )

    func run() throws {
        for usage in try ModelStorage.usage() {
            print("\(usage.model.rawValue): \(usage.installed ? ByteCountFormatter.string(fromByteCount: usage.bytes, countStyle: .file) : "Not downloaded")")
        }
    }
}

struct VoxtralCheckCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "voxtral-check",
        abstract: "Compare the Voxtral port with reference data from the Python implementation.",
        shouldDisplay: false
    )

    @Option(help: "Converted MLX Voxtral model directory.") var model: String
    @Option(help: "Directory with golden.json and golden.safetensors.") var golden: String
    @Option(help: "Audio file the golden data was made from.") var audio: String
    @Option(help: "Chat instruction used for the golden prompt.") var instruction: String

    func run() async throws {
        let ok = try VoxtralParity.run(model: URL(fileURLWithPath: model), golden: URL(fileURLWithPath: golden),
                                       audio: URL(fileURLWithPath: audio), instruction: instruction)
        if !ok { throw ExitCode.failure }
    }
}
