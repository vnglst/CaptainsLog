import Foundation
import HuggingFace
import MLX
import NaturalLanguage

/// The Voxtral model used for speech to text (ADR-031).
public enum TranscriptionEngine: String, CaseIterable, Sendable {
    case voxtralSmall = "voxtral-small"
    case voxtralMini = "voxtral-mini"

    /// The configured engine; without a choice, Small on Macs with 32 GB or more, otherwise Mini.
    public static func current(config: CaptainsLogConfig = CaptainsLogConfig.load(),
                               physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> TranscriptionEngine {
        if let configured = config.transcriptionEngine.flatMap(TranscriptionEngine.init(rawValue:)) { return configured }
        return physicalMemory >= 30 * 1_073_741_824 ? .voxtralSmall : .voxtralMini
    }

    public var spec: VoxtralTranscriber.ModelSpec {
        switch self {
        case .voxtralSmall: VoxtralTranscriber.small
        case .voxtralMini: VoxtralTranscriber.mini
        }
    }
}

/// Transcribes recordings with Voxtral (ADR-031): the language is detected from the
/// opening, then each ~5-minute chunk is transcribed in chat mode with the language
/// named and the corrected words from the spelling list as a names hint.
public enum VoxtralTranscriber {
    public struct ModelSpec: Sendable, Equatable {
        public let repo: String
        public let revision: String
        public let folderName: String
        public let files: [File]
        public let label: String
        /// Chunk length; shorter chunks keep Mini within a 16 GB Mac's GPU memory.
        let chunkSeconds: Int
        /// MLX allocation cap and no buffer cache, validated at 9.7 GB for Mini.
        let memoryLimitBytes: Int?

        public struct File: Sendable, Equatable { public let name: String; public let bytes: Int64 }
        public static func == (a: ModelSpec, b: ModelSpec) -> Bool { a.repo == b.repo && a.revision == b.revision }
    }

    public static let small = ModelSpec(
        repo: "MarkusKaemmerer/Voxtral-Small-24B-2507-4bit-dense-encoder",
        revision: "f020da1a3f038b14e255ecaf5e365deb144642a1",
        folderName: "voxtral-small-24b-2507-4bit-dense-encoder",
        files: [.init(name: "config.json", bytes: 67_358), .init(name: "params.json", bytes: 732),
                .init(name: "preprocessor_config.json", bytes: 357), .init(name: "model.safetensors.index.json", bytes: 131_335),
                .init(name: "tekken.json", bytes: 14_894_206), .init(name: "model-00001-of-00003.safetensors", bytes: 5_319_135_482),
                .init(name: "model-00002-of-00003.safetensors", bytes: 5_314_710_740),
                .init(name: "model-00003-of-00003.safetensors", bytes: 4_382_681_304)],
        label: "Voxtral Small (speech-to-text)", chunkSeconds: 300, memoryLimitBytes: nil)

    public static let mini = ModelSpec(
        repo: "MarkusKaemmerer/Voxtral-Mini-3B-2507-8bit-dense-encoder",
        revision: "e3cfdd77fe9e39640028ac3a93075bbcdf1c281d",
        folderName: "voxtral-mini-3b-2507-8bit-dense-encoder",
        files: [.init(name: "config.json", bytes: 51_057), .init(name: "params.json", bytes: 731),
                .init(name: "preprocessor_config.json", bytes: 357), .init(name: "model.safetensors.index.json", bytes: 109_513),
                .init(name: "tekken.json", bytes: 14_894_206), .init(name: "model-00001-of-00002.safetensors", bytes: 5_161_788_491),
                .init(name: "model-00002-of-00002.safetensors", bytes: 855_638_608)],
        label: "Voxtral Mini (speech-to-text)", chunkSeconds: 120, memoryLimitBytes: 10_000_000_000)

    public static let all = [small, mini]

    static let chunkSearchSeconds = 15
    static let minimumTailSeconds = 30
    static let detectionSeconds = 30
    static let maxTokensPerChunk = 4_096

    // MARK: Model files

    /// Models live in one folder per model under `voxtralModelsDirectory` (default: the app's models folder).
    public static func modelFolder(_ spec: ModelSpec, config: CaptainsLogConfig = CaptainsLogConfig.load()) -> URL {
        let base = config.voxtralModelsDirectory.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? LLM.defaultModelsDirectory()
        return base.appendingPathComponent(spec.folderName, isDirectory: true)
    }

    /// Every file is present with the size of the pinned revision; truncated files count as missing.
    public static func isDownloaded(_ spec: ModelSpec, config: CaptainsLogConfig = CaptainsLogConfig.load()) -> Bool {
        let folder = modelFolder(spec, config: config)
        return spec.files.allSatisfy { isComplete($0, at: folder.appendingPathComponent($0.name)) }
    }

    static func isComplete(_ file: ModelSpec.File, at url: URL) -> Bool {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
        return size == file.bytes
    }

    /// Moves a model that is not in use to the Trash to free disk space.
    public static func delete(_ spec: ModelSpec, config: CaptainsLogConfig = CaptainsLogConfig.load()) throws {
        guard TranscriptionEngine.current(config: config).spec != spec else {
            throw VoxtralError.modelInUse(spec.label)
        }
        let folder = modelFolder(spec, config: config)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.trashItem(at: folder, resultingItemURL: nil)
    }

    /// Downloads the pinned revision file by file; existing files are kept.
    public static func download(_ spec: ModelSpec, config: CaptainsLogConfig = CaptainsLogConfig.load(),
                                progressCallback: (@Sendable (Progress) -> Void)? = nil) async throws {
        let folder = modelFolder(spec, config: config)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let repo = Repo.ID(rawValue: spec.repo) else { throw VoxtralError.invalidModel("invalid repository \(spec.repo)") }
        let total = Progress(totalUnitCount: spec.files.reduce(0) { $0 + $1.bytes })
        let client = HubClient()
        let reporter = Task.detached {
            while !Task.isCancelled {
                progressCallback?(total)
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        defer { reporter.cancel() }
        for file in spec.files {
            let destination = folder.appendingPathComponent(file.name)
            if !isComplete(file, at: destination) {
                // A unique name keeps concurrent downloads (Settings and a queued job) from sharing a file.
                let partial = folder.appendingPathComponent(".\(file.name).\(UUID().uuidString).partial")
                defer { try? FileManager.default.removeItem(at: partial) }
                let fileProgress = Progress(totalUnitCount: 1)
                total.addChild(fileProgress, withPendingUnitCount: file.bytes)
                _ = try await client.downloadFile(at: file.name, from: repo, to: partial, kind: .model,
                                                  revision: spec.revision, progress: fileProgress)
                guard isComplete(file, at: partial) else {
                    throw VoxtralError.invalidModel("\(file.name) downloaded with an unexpected size; try again")
                }
                if isComplete(file, at: destination) { continue }  // another download finished first
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: partial, to: destination)
            } else {
                total.completedUnitCount += file.bytes
            }
            progressCallback?(total)
        }
    }

    // MARK: Transcription

    public static func transcribe(audioPath: String, language: String? = nil, spec: ModelSpec,
                                  config: CaptainsLogConfig = CaptainsLogConfig.load(),
                                  onProgress: (@Sendable (Double) -> Void)? = nil) async throws -> String {
        if !isDownloaded(spec, config: config) { try await download(spec, config: config) }
        let samples = try VoxtralAudio.loadSamples(url: URL(fileURLWithPath: audioPath))
        guard !samples.isEmpty else { return "" }
        let names = correctedWords(config.readCorrections())

        let lifecycle = NativeInferenceLifecycle.shared
        try lifecycle.beginOperation()
        defer { lifecycle.endOperation() }
        let previousLimits = (cache: Memory.cacheLimit, memory: Memory.memoryLimit)
        if let limit = spec.memoryLimitBytes { Memory.cacheLimit = 0; Memory.memoryLimit = limit }
        // Runs after `run()` returns, when the engine and its ~15 GB of weights are already released,
        // so clearing the cache returns that memory before Qwen loads.
        defer { Memory.cacheLimit = previousLimits.cache; Memory.memoryLimit = previousLimits.memory; Memory.clearCache() }

        func run() throws -> String {
            AppPerformanceTrace.mark("voxtral-loading")
            let engine = try VoxtralEngine(directory: modelFolder(spec, config: config))
            let shouldStop = {
                AppPerformanceTrace.firstDecode("voxtral-decode")
                return !shouldContinueDecoding(lifecycle: lifecycle)
            }
            let languageName = language.map(languageName(forCode:))
                ?? detectLanguage(samples: samples, engine: engine, shouldStop: shouldStop)
            Logger.transcriber.info("Voxtral transcribing in \(languageName ?? "the spoken language") with \(names.count) names")
            let instruction = instruction(language: languageName, names: names)
            var parts: [String] = []
            let ranges = chunkRanges(samples, chunkSeconds: spec.chunkSeconds)
            onProgress?(0)
            for range in ranges {
                try lifecycle.checkCancellation()
                let text = engine.run(samples: Array(samples[range]), prompt: { engine.chatPromptIDs(audioWindows: $0, instruction: instruction) },
                                      maxNewTokens: maxTokensPerChunk, shouldStop: shouldStop)
                try lifecycle.checkCancellation()
                if !text.isEmpty { parts.append(text) }
                onProgress?(transcribedFraction(through: range, totalSamples: samples.count))
            }
            return parts.joined(separator: "\n\n")
        }
        return try run()
    }

    /// Share of the recording covered once the chunk ending at `range` is transcribed.
    static func transcribedFraction(through range: Range<Int>, totalSamples: Int) -> Double {
        guard totalSamples > 0 else { return 1 }
        return min(1, max(0, Double(range.upperBound) / Double(totalSamples)))
    }

    /// False once Quit or Pause cancels native work; checked after every generated token.
    static func shouldContinueDecoding(lifecycle: NativeInferenceLifecycle = .shared) -> Bool {
        (try? lifecycle.checkCancellation()) != nil
    }

    /// The chat instruction validated in the 2026-11-20 comparison.
    static func instruction(language: String?, names: [String]) -> String {
        var text = language.map { "Transcribe this audio verbatim in \($0)." }
            ?? "Transcribe this audio verbatim in the language that is spoken. Do not translate."
        text += " Output only the transcript, with punctuation."
        if !names.isEmpty {
            text += " Names and terms that may occur; spell them exactly like this: " + names.joined(separator: ", ") + "."
        }
        return text
    }

    /// The corrected side of each `wrong → right` line in the spelling list.
    static func correctedWords(_ text: String?) -> [String] {
        var seen = Set<String>()
        return (text ?? "").split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let raw = String(line)
            let right = raw.components(separatedBy: "→").last ?? raw
            let word = (right.contains("->") ? right.components(separatedBy: "->").last ?? right : right)
                .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "-*•")))
            guard !word.isEmpty, !word.hasPrefix("#"), seen.insert(word.lowercased()).inserted else { return nil }
            return word
        }
    }

    /// Transcribes the opening without a language tag and identifies its language.
    static func detectLanguage(samples: [Float], engine: VoxtralEngine, shouldStop: () -> Bool) -> String? {
        let opening = Array(samples.prefix(detectionSeconds * VoxtralAudio.sampleRate))
        let text = engine.run(samples: opening, prompt: { engine.transcriptionPromptIDs(audioWindows: $0, language: nil) },
                              maxNewTokens: 512, shouldStop: shouldStop)
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text.split(separator: " ").prefix(60).joined(separator: " "))
        guard let code = recognizer.dominantLanguage?.rawValue else { return nil }
        return languageName(forCode: code)
    }

    static func languageName(forCode code: String) -> String {
        let base = String(code.prefix(2)).lowercased()
        return Locale(identifier: "en").localizedString(forLanguageCode: base) ?? base
    }

    /// Chunks of about `chunkSeconds`, each cut at the quietest half second within ±15 s of the target.
    static func chunkRanges(_ samples: [Float], chunkSeconds: Int = small.chunkSeconds) -> [Range<Int>] {
        let rate = VoxtralAudio.sampleRate, frame = rate / 2, hop = rate / 10
        var cuts = [0], position = 0
        // Cut only when at least `minimumTailSeconds` remain after the latest possible cut, so the
        // last chunk is never a near-silent fragment the model could fill with invented text.
        while samples.count - position > (chunkSeconds + chunkSearchSeconds + minimumTailSeconds) * rate {
            let low = position + (chunkSeconds - chunkSearchSeconds) * rate
            let high = min(position + (chunkSeconds + chunkSearchSeconds) * rate, samples.count - frame)
            var best = low, bestEnergy = Float.greatestFiniteMagnitude
            var start = low
            while start < high {
                var energy: Float = 0
                for i in start..<(start + frame) { energy += samples[i] * samples[i] }
                if energy < bestEnergy { bestEnergy = energy; best = start }
                start += hop
            }
            position = best + frame / 2
            cuts.append(position)
        }
        cuts.append(samples.count)
        return zip(cuts, cuts.dropFirst()).map { $0 ..< $1 }
    }
}
