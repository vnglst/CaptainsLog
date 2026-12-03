import AVFoundation
import Foundation

public enum Pipeline {

    public enum Stage: String, Sendable {
        case recording
        case transcribing
        case cleaning
        case categorizing
        case naming
        case enriching
        case done

        /// The .pipeline folder that holds only this stage's outputs for every recording.
        /// Transcripts share `.pipeline` with legacy backups, and finished logs share
        /// logs/ with other files, so those are removed per recording instead.
        public var outputDirectory: Directory? {
            switch self {
            case .cleaning: .logs
            case .categorizing: .category
            case .naming: .rename
            default: nil
            }
        }
    }

    public enum Directory: String, CaseIterable, Sendable {
        case audio = "audio"
        case transcribed = ".pipeline/01-transcribed"
        case logs = ".pipeline/02-logs"
        case category = ".pipeline/03-category"
        case rename = ".pipeline/04-rename"
        case enriched = "logs"

        public var path: String { rawValue }
    }

    public enum ContextDirectory: String {
        case context = "context"

        public var path: String { rawValue }
    }

    public enum FileExt: String {
        case m4a = ".m4a"
        case md = ".md"
        case slug = ".slug.txt"

        public var path: String { rawValue }
    }

    private static let audioExtensions = ["m4a", "mov", "qt", "qta", "wav", "mp3"]

    /// Supported source recordings for an entry, in preferred playback/import order.
    public static func sourceAudioURLs(stem: String, dataDirURL: URL) -> [URL] {
        let directory = dataDirURL.appendingPathComponent(Directory.audio.path)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isRegularFileKey]
        )) ?? []
        // Keep paths rooted at the caller's directory (for example /var rather than
        // FileManager's resolved /private/var alias).
        return files.map { directory.appendingPathComponent($0.lastPathComponent) }.filter {
            $0.deletingPathExtension().lastPathComponent == stem
                && audioExtensions.contains($0.pathExtension.lowercased())
                && isRegularFile(atPath: $0.path)
        }.sorted {
            let left = audioExtensions.firstIndex(of: $0.pathExtension.lowercased())!
            let right = audioExtensions.firstIndex(of: $1.pathExtension.lowercased())!
            return left == right ? $0.lastPathComponent < $1.lastPathComponent : left < right
        }
    }

    private static func sourceAudioPath(stem: String, dataDirURL: URL) -> String {
        sourceAudioURLs(stem: stem, dataDirURL: dataDirURL).first?.path
            ?? dataDirURL.appendingPathComponent(Directory.audio.path).appendingPathComponent("\(stem).m4a").path
    }

    public enum PipelineError: LocalizedError {
        case promptNotFound(stage: String, path: String)
        case missingSlugMarker(path: String)
        case invalidSlug(value: String)
        case injectedOperationsRequireAudioInput

        public var errorDescription: String? {
            switch self {
            case .promptNotFound(let stage, let path):
                return "[\(stage)] Prompt file not found: \(path)"
            case .missingSlugMarker(let path):
                return "Slug marker missing or empty — re-run from naming stage. Path: \(path)"
            case .invalidSlug(let value):
                return "Filename output must be a single path-free name: \(value)"
            case .injectedOperationsRequireAudioInput:
                return "An audio input is required when pipeline operations are injected."
            }
        }
    }

    public struct Progress: Sendable {
        public let stem: String
        public let stage: Stage
        /// Completed share of the current stage (0...1), when the stage can measure it.
        public let fraction: Double?

        public init(stem: String, stage: Stage, fraction: Double? = nil) {
            self.stem = stem
            self.stage = stage
            self.fraction = fraction
        }
    }

    public struct Result: Sendable {
        public let audioPath: String
        public let transcriptPath: String
        public let cleanedPath: String
        public let renamedPath: String
        public let enrichedPath: String
        public let slug: String
        public let category: Categorize.Category
    }

    public typealias TranscribeOperation = @Sendable (_ audioPath: String, _ language: String?) async throws -> String
    public typealias CleanupOperation = @Sendable (_ transcript: String, _ config: CaptainsLogConfig) async throws -> String
    public typealias CategorizeOperation = @Sendable (
        _ cleaned: String,
        _ config: CaptainsLogConfig,
        _ diagnostic: @escaping @Sendable (String) async -> Void
    ) async throws -> Categorize.Category
    public typealias FilenameOperation = @Sendable (_ cleaned: String, _ date: String) async throws -> String
    public typealias EnrichOperation = @Sendable (
        _ cleaned: String,
        _ date: String,
        _ recordingTime: String,
        _ config: CaptainsLogConfig
    ) async throws -> String

    public struct Operations: Sendable {
        public let transcribe: TranscribeOperation
        public let cleanup: CleanupOperation
        public let categorize: CategorizeOperation
        public let filename: FilenameOperation
        public let enrich: EnrichOperation

        public init(
            transcribe: @escaping TranscribeOperation,
            cleanup: @escaping CleanupOperation,
            categorize: @escaping CategorizeOperation,
            filename: @escaping FilenameOperation,
            enrich: @escaping EnrichOperation
        ) {
            self.transcribe = transcribe
            self.cleanup = cleanup
            self.categorize = categorize
            self.filename = filename
            self.enrich = enrich
        }
    }

    public static func run(
        audioInput: String? = nil,
        dataDir: String,
        language: String? = nil,
        recordDuration: TimeInterval? = nil,
        modelId: String? = nil,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        try await run(audioInput: audioInput, dataDir: dataDir, language: language,
                      recordDuration: recordDuration, modelId: modelId,
                      combinedMetadata: false, progress: progress)
    }

    public static func run(
        audioInput: String? = nil,
        dataDir: String,
        language: String? = nil,
        recordDuration: TimeInterval? = nil,
        modelId: String? = nil,
        combinedMetadata: Bool,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        let dataDirURL = URL(fileURLWithPath: dataDir)

        try ensurePipelineDirectories(dataDirURL: dataDirURL)

        // Step 1: Record or copy audio
        let audioPath: String

        if let audioInput {
            print("[1/6] Copying audio...")
            audioPath = try copyAudioInput(audioInput, dataDirURL: dataDirURL)
        } else {
            print("[1/6] Recording...")
            let stem = try reserveStem(
                URL(fileURLWithPath: Recorder.defaultOutputPath()).deletingPathExtension().lastPathComponent,
                dataDirURL: dataDirURL)
            let audioDestURL = dataDirURL.appendingPathComponent(Directory.audio.path).appendingPathComponent("\(stem).m4a")
            try await Recorder.record(to: audioDestURL, duration: recordDuration)
            audioPath = audioDestURL.path
        }

        let finalStem = URL(fileURLWithPath: audioPath).deletingPathExtension().lastPathComponent
        return try await processStages(
            stem: finalStem,
            dataDir: dataDir,
            fromStage: .transcribing,
            language: language,
            modelId: modelId,
            combinedMetadata: combinedMetadata,
            progress: progress
        )
    }

    /// Runs a fresh fixture-backed pipeline without loading local inference models.
    /// The recorder path stays on the public production overload because it requires audio hardware.
    public static func run(
        audioInput: String,
        dataDir: String,
        language: String? = nil,
        operations: Operations,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        let dataDirURL = URL(fileURLWithPath: dataDir)
        try ensurePipelineDirectories(dataDirURL: dataDirURL)
        print("[1/6] Copying audio...")
        let audioPath = try copyAudioInput(audioInput, dataDirURL: dataDirURL)
        let stem = URL(fileURLWithPath: audioPath).deletingPathExtension().lastPathComponent
        return try await processStages(
            stem: stem,
            dataDir: dataDir,
            fromStage: .transcribing,
            language: language,
            progress: progress,
            operations: operations
        )
    }

    /// Routes the CLI pipeline command through the production path or injected fixture operations.
    public static func runCommand(
        audioInput: String? = nil,
        dataDir: String,
        language: String? = nil,
        recordDuration: TimeInterval? = nil,
        modelId: String? = nil,
        operations: Operations? = nil,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        try await runCommand(audioInput: audioInput, dataDir: dataDir, language: language,
                             recordDuration: recordDuration, modelId: modelId,
                             combinedMetadata: false, operations: operations, progress: progress)
    }

    public static func runCommand(
        audioInput: String? = nil,
        dataDir: String,
        language: String? = nil,
        recordDuration: TimeInterval? = nil,
        modelId: String? = nil,
        combinedMetadata: Bool,
        operations: Operations? = nil,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        if let operations {
            guard let audioInput else { throw PipelineError.injectedOperationsRequireAudioInput }
            return try await run(
                audioInput: audioInput,
                dataDir: dataDir,
                language: language,
                operations: operations,
                progress: progress
            )
        }
        return try await run(
            audioInput: audioInput,
            dataDir: dataDir,
            language: language,
            recordDuration: recordDuration,
            modelId: modelId,
            combinedMetadata: combinedMetadata,
            progress: progress
        )
    }

    private static func copyAudioInput(_ audioInput: String, dataDirURL: URL) throws -> String {
        let inputURL = URL(fileURLWithPath: audioInput)
        let audioDirectory = dataDirURL.appendingPathComponent(Directory.audio.path)
        let inPlace = audioDirectory.appendingPathComponent(inputURL.lastPathComponent)
        if inputURL.standardizedFileURL == inPlace.standardizedFileURL {
            return inPlace.path
        }
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: inputURL.path])
        }
        // Re-importing the same recording reuses it; a different file must not take
        // over an existing recording's stem and logs.
        if FileManager.default.contentsEqual(atPath: inputURL.path, andPath: inPlace.path) {
            return inPlace.path
        }
        let stem = try reserveStem(inputURL.deletingPathExtension().lastPathComponent, dataDirURL: dataDirURL)
        let destination = audioDirectory.appendingPathComponent(stem).appendingPathExtension(inputURL.pathExtension)
        try FileManager.default.copyItem(at: inputURL, to: destination)
        print("Audio copied to \(destination.path)")
        return destination.path
    }

    /// Returns `base`, or `base-2`, `base-3`, … when any audio file already uses that
    /// stem. Every audio extension shares one processing identity, so all are reserved.
    public static func reserveStem(_ base: String, dataDirURL: URL) throws -> String {
        let audioDirectory = dataDirURL.appendingPathComponent(Directory.audio.path)
        try FileManager.default.createDirectory(at: audioDirectory, withIntermediateDirectories: true)
        let existing = Set(try FileManager.default.contentsOfDirectory(atPath: audioDirectory.path)
            .map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent })
        return firstFreeName(base, isTaken: existing.contains)
    }

    /// `base`, or the first of `base-2`, `base-3`, … that is not taken.
    private static func firstFreeName(_ base: String, isTaken: (String) -> Bool) -> String {
        var name = base
        var suffix = 2
        while isTaken(name) {
            name = "\(base)-\(suffix)"
            suffix += 1
        }
        return name
    }

    /// Resume processing for an existing stem in `dataDir`. If `fromStage` is nil,
    /// auto-detects the next stage to run from files present on disk.
    public static func resume(
        stem: String,
        dataDir: String,
        fromStage: Stage? = nil,
        language: String? = nil,
        modelId: String? = nil,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        let dataDirURL = URL(fileURLWithPath: dataDir)
        try ensurePipelineDirectories(dataDirURL: dataDirURL)
        let detected = detectNextStage(stem: stem, dataDir: dataDir)
        let start = effectiveStartStage(preferred: fromStage, detected: detected)
        return try await processStages(
            stem: stem,
            dataDir: dataDir,
            fromStage: start,
            language: language,
            modelId: modelId,
            progress: progress
        )
    }

    public static func resume(
        stem: String,
        dataDir: String,
        fromStage: Stage? = nil,
        language: String? = nil,
        operations: Operations,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        let dataDirURL = URL(fileURLWithPath: dataDir)
        try ensurePipelineDirectories(dataDirURL: dataDirURL)
        let detected = detectNextStage(stem: stem, dataDir: dataDir)
        let start = effectiveStartStage(preferred: fromStage, detected: detected)
        return try await processStages(
            stem: stem,
            dataDir: dataDir,
            fromStage: start,
            language: language,
            progress: progress,
            operations: operations
        )
    }

    /// Routes a single-entry resume command through production inference or injected fixture operations.
    public static func resumeCommand(
        stem: String,
        dataDir: String,
        fromStage: Stage? = nil,
        language: String? = nil,
        modelId: String? = nil,
        operations: Operations? = nil,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> Result {
        if let operations {
            return try await resume(
                stem: stem,
                dataDir: dataDir,
                fromStage: fromStage,
                language: language,
                operations: operations,
                progress: progress
            )
        }
        return try await resume(
            stem: stem,
            dataDir: dataDir,
            fromStage: fromStage,
            language: language,
            modelId: modelId,
            progress: progress
        )
    }

    /// Resumes every pending CLI entry sequentially, with an injectable operation set for fixture tests.
    public static func resumePendingCommand(
        dataDir: String,
        language: String? = nil,
        modelId: String? = nil,
        operations: Operations? = nil,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> [Result] {
        let entries = listEntries(dataDir: dataDir).filter { $0.nextStage != .done }
        guard !entries.isEmpty else {
            print("No pending entries to resume.")
            return []
        }

        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .idleSystemSleepDisabled],
            reason: "Processing CaptainsLog pending recordings"
        )
        defer { ProcessInfo.processInfo.endActivity(activity) }

        print("Resuming \(entries.count) pending entr\(entries.count == 1 ? "y" : "ies")...\n")
        var results: [Result] = []
        for entry in entries {
            let detected = detectNextStage(stem: entry.stem, dataDir: dataDir)
            print("Processing \(entry.displayName) (starting at \(detected.rawValue))...")
            results.append(try await resumeCommand(
                stem: entry.stem,
                dataDir: dataDir,
                fromStage: detected,
                language: language,
                modelId: modelId,
                operations: operations,
                progress: progress
            ))
            print("✓ Completed \(entry.displayName)\n")
        }

        print("All entries processed!")
        return results
    }

    public struct EntryListing: Sendable {
        /// Display name. For pre-naming entries this is the stem; for post-naming, the slug stem.
        public let displayName: String
        /// Original timestamp-stem used to re-key audio through .pipeline/02-logs.
        public let stem: String
        /// Slug stem (filename without `.md`) if naming completed; nil otherwise.
        public let slug: String?
        /// Next stage to run. `.done` means fully processed.
        public let nextStage: Stage
        /// Absolute path to the most advanced artifact on disk (for reveal-in-finder).
        public let latestPath: String
        /// Metadata date, recording timestamp, or file creation date, in that order.
        public var sortDate: Date? = nil
    }

    /// Scan a data directory and return one entry per distinct recording, tagged
    /// with the next stage that needs to run. Used by the UI to show partial/paused
    /// entries and by `cl list`-style tools.
    public static func listEntries(dataDir: String) -> [EntryListing] {
        let fm = FileManager.default
        let dataDirURL = URL(fileURLWithPath: dataDir)
        var out: [EntryListing] = []
        var claimedStems = Set<String>()

        // Pass 1: named entries (have a slug marker in .pipeline/04-rename).
        // Stage detection is delegated to detectNextStage so missing prerequisite
        // files cause a fallback to the earliest incomplete step.
        let renameDirURL = dataDirURL.appendingPathComponent(Directory.rename.path)
        let enrichedDirURL = dataDirURL.appendingPathComponent(Directory.enriched.path)
        for stem in markedStems(dataDirURL: dataDirURL) {
            let markerURL = canonicalMarkerURL(stem: stem, dataDirURL: dataDirURL)
            guard let slug = readStoredSlug(markerPath: markerURL.path) else { continue }
            claimedStems.insert(stem)
            let nextStage = detectNextStage(stem: stem, dataDir: dataDir)
            let renamedPath = renameDirURL.appendingPathComponent("\(slug).md").path
            let cleanedPath = dataDirURL.appendingPathComponent(Directory.logs.path).appendingPathComponent("\(stem).md").path
            let transcriptPath = dataDirURL.appendingPathComponent(Directory.transcribed.path).appendingPathComponent("\(stem).md").path
            let category = (try? Categorize.loadManifest(stem: stem, dataDirURL: dataDirURL))?.category
            let enrichedPath = category.map {
                enrichedDirURL.appendingPathComponent($0.folderName).appendingPathComponent("\(slug).md").path
            } ?? enrichedDirURL.appendingPathComponent("\(slug).md").path
            let latestPath = fm.fileExists(atPath: enrichedPath)
                ? enrichedPath
                : fm.fileExists(atPath: renamedPath)
                    ? renamedPath
                    : fm.fileExists(atPath: cleanedPath)
                        ? cleanedPath
                        : fm.fileExists(atPath: transcriptPath)
                            ? transcriptPath
                            : sourceAudioPath(stem: stem, dataDirURL: dataDirURL)
            out.append(EntryListing(
                displayName: slug, stem: stem, slug: slug,
                nextStage: nextStage, latestPath: latestPath))
        }

        // Pass 2: un-named stems — discover from stage dirs, delegate stage to detectNextStage.
        let discoverDirs: [(URL, [String])] = [
            (dataDirURL.appendingPathComponent(Directory.logs.path),       [FileExt.md.path]),
            (dataDirURL.appendingPathComponent(Directory.transcribed.path), [FileExt.md.path]),
            (dataDirURL.appendingPathComponent(Directory.audio.path),      audioExtensions.map { "." + $0 }),
        ]
        for (dirURL, extensions) in discoverDirs {
            let files = (try? fm.contentsOfDirectory(atPath: dirURL.path)) ?? []
            for f in files {
                guard let ext = extensions.first(where: { f.lowercased().hasSuffix($0) }),
                      isRegularFile(atPath: dirURL.appendingPathComponent(f).path) else { continue }
                let stem = String(f.dropLast(ext.count))
                if claimedStems.contains(stem) { continue }
                claimedStems.insert(stem)
                let nextStage = detectNextStage(stem: stem, dataDir: dataDir)
                // latestPath: most advanced existing artifact for this stem.
                let latestPath: String
                let cleanedPath = dataDirURL.appendingPathComponent(Directory.logs.path).appendingPathComponent("\(stem).md").path
                let transcriptPath = dataDirURL.appendingPathComponent(Directory.transcribed.path).appendingPathComponent("\(stem).md").path
                if fm.fileExists(atPath: cleanedPath) {
                    latestPath = cleanedPath
                } else if fm.fileExists(atPath: transcriptPath) {
                    latestPath = transcriptPath
                } else {
                    latestPath = sourceAudioPath(stem: stem, dataDirURL: dataDirURL)
                }
                out.append(EntryListing(
                    displayName: stem, stem: stem, slug: nil,
                    nextStage: nextStage, latestPath: latestPath))
            }
        }

        return out.map { entry in
            var entry = entry
            entry.sortDate = EntryDate.resolve(
                stem: entry.stem,
                latestPath: entry.latestPath,
                audioPath: sourceAudioPath(stem: entry.stem, dataDirURL: dataDirURL)
            )
            return entry
        }.sorted {
            let lhs = $0.sortDate ?? .distantPast
            let rhs = $1.sortDate ?? .distantPast
            return lhs == rhs ? $0.stem > $1.stem : lhs > rhs
        }
    }

    /// Remove every recording's outputs from `stage` onwards, keeping earlier ones so
    /// processing can resume there. Unrecognized files in logs/ are kept unless deleting
    /// everything. From transcription this removes every intermediate
    /// and completed log, including orphaned outputs and previous bulk-reprocessing
    /// backups. Source audio and context stay intact.
    public static func deleteProcessingOutputs(dataDir: String, from stage: Stage = .transcribing) throws {
        let root = URL(fileURLWithPath: dataDir, isDirectory: true)
        let fm = FileManager.default
        if stage != .transcribing {
            // Finished logs sit beside files people may keep in logs/, so only the ones a
            // slug marker identifies are removed, before the markers themselves go.
            for stem in markedStems(dataDirURL: root) {
                let finished = artifactCandidatePaths(stem: stem, slug: nil, dataDir: dataDir, includeAudio: false, from: .enriching)
                try removeArtifacts(finished, stem: stem, dataDirURL: root)
            }
            // The .pipeline stage folders hold only pipeline outputs; remove them downstream first.
            let later: [Stage] = [.naming, .categorizing, .cleaning].filter { stageOrder(stage) <= stageOrder($0) }
            for directory in later.compactMap(\.outputDirectory) {
                let url = root.appendingPathComponent(directory.path, isDirectory: true)
                if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
            }
            return
        }
        for folder in [".pipeline", Directory.enriched.path] {
            let url = root.appendingPathComponent(folder, isDirectory: true)
            if fm.fileExists(atPath: url.path) {
                try fm.removeItem(at: url)
            }
        }
    }

    public static func deletionCandidatePaths(stem: String, slug: String?, dataDir: String) -> [String] {
        artifactCandidatePaths(stem: stem, slug: slug, dataDir: dataDir, includeAudio: true)
    }

    /// Start points offered for reprocessing one log, cheapest first. Each keeps the
    /// outputs of earlier stages; later stages always run again because the category
    /// decides the finished log's folder and the name comes from the same metadata call.
    public static let reprocessStarts: [Stage] = [.categorizing, .cleaning, .transcribing]

    /// Snapshot derived paths before invalidation removes the slug/category metadata.
    /// Only outputs of `from` and later stages are included.
    public static func processingResultPaths(stem: String, dataDir: String, from: Stage = .transcribing) -> [String] {
        artifactCandidatePaths(stem: stem, slug: nil, dataDir: dataDir, includeAudio: false, from: from)
    }

    /// Clear this recording's outputs from `from` onwards before running the shared pipeline again.
    /// Earlier outputs (for example the transcript) are kept and reused.
    /// Nothing is deleted unless the inputs of the start stage exist, so a later start
    /// never silently falls back to transcription after removing the current result.
    public static func prepareReprocessing(stem: String, dataDir: String, from: Stage = .transcribing) throws {
        let root = URL(fileURLWithPath: dataDir)
        let inputsPresent = stageOrder(from) <= stageOrder(.transcribing)
            ? !sourceAudioURLs(stem: stem, dataDirURL: root).isEmpty
            : stageOrder(detectNextStage(stem: stem, dataDir: dataDir)) >= stageOrder(from)
        guard inputsPresent else { throw CocoaError(.fileNoSuchFile) }
        try removeArtifacts(processingResultPaths(stem: stem, dataDir: dataDir, from: from), stem: stem, dataDirURL: root)
    }

    /// Removes outputs, leaving the slug marker and category manifest for last: they are
    /// the only record of where the finished log lives, so a failed removal can be retried.
    private static func removeArtifacts(_ paths: [String], stem: String, dataDirURL: URL) throws {
        let index: Set = [canonicalMarkerURL(stem: stem, dataDirURL: dataDirURL).path,
                          Categorize.manifestURL(stem: stem, dataDirURL: dataDirURL).path]
        let ordered = paths.filter { !index.contains($0) } + paths.filter(index.contains)
        for path in ordered where isRegularFile(atPath: path) {
            try FileManager.default.removeItem(atPath: path)
        }
    }

    private static func artifactCandidatePaths(
        stem: String,
        slug: String?,
        dataDir: String,
        includeAudio: Bool,
        from: Stage = .transcribing
    ) -> [String] {
        let dataDirURL = URL(fileURLWithPath: dataDir)
        let markerURL = canonicalMarkerURL(stem: stem, dataDirURL: dataDirURL)
        let storedSlug = slug.flatMap { isSafeSlug($0) ? $0 : nil }
            ?? readStoredSlug(markerPath: markerURL.path)
        func reruns(_ stage: Stage) -> Bool { stageOrder(from) <= stageOrder(stage) }
        var candidates: [String] = []

        if reruns(.transcribing) {
            candidates.append(dataDirURL.appendingPathComponent(Directory.transcribed.path).appendingPathComponent("\(stem).md").path)
        }
        if reruns(.cleaning) {
            candidates.append(dataDirURL.appendingPathComponent(Directory.logs.path).appendingPathComponent("\(stem).md").path)
        }
        if reruns(.categorizing) {
            candidates.append(Categorize.manifestURL(stem: stem, dataDirURL: dataDirURL).path)
            candidates.append(dataDirURL.appendingPathComponent(Directory.category.path).appendingPathComponent("\(stem).log").path)
        }
        if reruns(.naming) {
            candidates.append(markerURL.path)
            if let storedSlug {
                candidates.append(
                    dataDirURL.appendingPathComponent(Directory.rename.path).appendingPathComponent("\(storedSlug).md").path
                )
            }
        }
        if reruns(.enriching), let storedSlug {
            // Slugs are unique across every logs folder (see uniqueSlugStem), so a copy
            // left in an earlier category's folder belongs to this recording too.
            let enrichedRoot = dataDirURL.appendingPathComponent(Directory.enriched.path)
            candidates.append(enrichedRoot.appendingPathComponent("\(storedSlug).md").path)
            candidates.append(contentsOf: enrichedCategoryFolders(dataDirURL: dataDirURL)
                .map { $0.appendingPathComponent("\(storedSlug).md").path })
        }

        if includeAudio {
            candidates.append(sourceAudioPath(stem: stem, dataDirURL: dataDirURL))
            candidates.append(contentsOf: sourceAudioURLs(stem: stem, dataDirURL: dataDirURL).map(\.path))
        }

        // Only files are outputs; a directory that happens to share a name is never removed.
        return Array(Set(candidates)).filter(isRegularFile(atPath:)).sorted()
    }

    /// Recordings that have a slug marker, i.e. a name and possibly a finished log.
    private static func markedStems(dataDirURL: URL) -> [String] {
        let renameURL = dataDirURL.appendingPathComponent(Directory.rename.path)
        return ((try? FileManager.default.contentsOfDirectory(atPath: renameURL.path)) ?? [])
            .filter { $0.hasSuffix(FileExt.slug.path) }
            .map { String($0.dropLast(FileExt.slug.path.count)) }
    }

    /// Category folders that currently exist under the finished-logs folder.
    private static func enrichedCategoryFolders(dataDirURL: URL) -> [URL] {
        let root = dataDirURL.appendingPathComponent(Directory.enriched.path)
        return ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey])) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    /// Given a stem, find the next stage to run based on outputs present on disk.
    /// Falls back to earlier stages if prerequisite files are missing, so processStages
    /// never tries to load a file that doesn't exist.
    public static func detectNextStage(stem: String, dataDir: String) -> Stage {
        let dataDirURL = URL(fileURLWithPath: dataDir)
        let transcriptPath = dataDirURL.appendingPathComponent(Directory.transcribed.path).appendingPathComponent("\(stem).md").path
        let cleanedPath = dataDirURL.appendingPathComponent(Directory.logs.path).appendingPathComponent("\(stem).md").path
        let markerPath = canonicalMarkerURL(stem: stem, dataDirURL: dataDirURL).path

        if !isRegularFile(atPath: transcriptPath) { return .transcribing }
        if !isRegularFile(atPath: cleanedPath) { return .cleaning }

        guard let categoryManifest = try? Categorize.loadManifest(stem: stem, dataDirURL: dataDirURL) else {
            return .categorizing
        }

        guard let slug = readStoredSlug(markerPath: markerPath) else {
            return .naming
        }

        let renamedPath = dataDirURL.appendingPathComponent(Directory.rename.path).appendingPathComponent("\(slug).md").path
        if !isRegularFile(atPath: renamedPath) {
            return .naming
        }

        let enrichedPath = dataDirURL.appendingPathComponent(Directory.enriched.path).appendingPathComponent(categoryManifest.category.folderName).appendingPathComponent("\(slug).md").path
        if !isRegularFile(atPath: enrichedPath) {
            return .enriching
        }

        return .done
    }

    private static func processStages(
        stem: String,
        dataDir: String,
        fromStage: Stage,
        language: String?,
        modelId: String? = nil,
        combinedMetadata: Bool = false,
        progress: (@Sendable (Progress) -> Void)?,
        operations: Operations? = nil
    ) async throws -> Result {
        try await recorded(
            "pipeline.started", "pipeline.completed", "pipeline.failed",
            [("entry", .entry(stem)), ("from", .stage(fromStage))]
        ) { () async throws -> Result in
            try Task.checkCancellation()
            // Keep the system awake even when the session is locked, without keeping
            // the display lit. Release only after the processing worker has returned.
            let activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep, .idleSystemSleepDisabled],
                reason: "Processing CaptainsLog recording"
            )
            defer { ProcessInfo.processInfo.endActivity(activity) }

            let dataDirURL = URL(fileURLWithPath: dataDir)
            // Stages reuse an existing manifest, slug or log. When the caller forces an
            // earlier stage than the files on disk, those outputs describe the old text.
            if stageOrder(fromStage) < stageOrder(detectNextStage(stem: stem, dataDir: dataDir)) {
                try removeDerivedArtifacts(stem: stem, from: fromStage, dataDirURL: dataDirURL)
            }
            let categoryDiagnostics = DiagnosticLog(
                path: dataDirURL
                    .appendingPathComponent(Directory.category.path)
                    .appendingPathComponent("\(stem).log")
                    .path
                , label: "category"
            )
            await categoryDiagnostics.log("Pipeline processing began from \(fromStage.rawValue). Trace: \(categoryDiagnostics.path)")
            AppPerformanceTrace.mark("pipeline-diagnostics-ready")
            let date = extractDate(from: stem, dataDirURL: dataDirURL)
            let recordingTime = extractRecordingTime(stem: stem, dataDirURL: dataDirURL)
            AppPerformanceTrace.mark("pipeline-date-ready")
            let promptConfig = CaptainsLogConfig.load().withDataDir(dataDir)
            AppPerformanceTrace.mark("pipeline-config-ready")

            let transcribeOperation: TranscribeOperation
            if let operations {
                transcribeOperation = operations.transcribe
            } else {
                transcribeOperation = { audioPath, language in
                    try await Transcriber.transcribe(audioPath: audioPath, language: language) { fraction in
                        progress?(Progress(stem: stem, stage: .transcribing, fraction: fraction))
                    }
                }
            }

            let transcript = try await runTranscribe(
                stem: stem, dataDirURL: dataDirURL, fromStage: fromStage,
                language: language, progress: progress,
                operation: transcribeOperation)

            let textOperations: Operations
            if let operations {
                textOperations = operations
            } else {
                try Task.checkCancellation()
                let loadStarted = Date()
                let container = try await LLM.loadModel(modelId: modelId)
                ActivityLog.record("llm.model-loaded", [("elapsed", .seconds(Date().timeIntervalSince(loadStarted)))])
                // Older partially processed entries keep their existing category/name and
                // resume individual stages. Combining fresh metadata requires explicit CLI opt-in.
                let combined: PipelineMetadata? = combinedMetadata && (try? Categorize.loadManifest(stem: stem, dataDirURL: dataDirURL)) == nil
                    ? PipelineMetadata(container: container, date: date, recordingTime: recordingTime) : nil
                textOperations = Operations(
                    transcribe: { _, _ in "" },
                    cleanup: { transcript, config in
                        try await Cleanup.cleanup(transcript: transcript, container: container, config: config)
                    },
                    categorize: { cleaned, config, diagnostic in
                        if let combined {
                            await diagnostic("Generating category, filename and metadata together.")
                            let started = Date()
                            let metadata = try await combined.result(logText: cleaned, config: config)
                            await diagnostic("Combined metadata completed in \(String(format: "%.1f", Date().timeIntervalSince(started)))s.")
                            return metadata.category
                        }
                        return try await Categorize.categorize(
                            logText: cleaned,
                            container: container,
                            config: config,
                            diagnostic: diagnostic
                        )
                    },
                    filename: { cleaned, date in
                        if let combined { return try await combined.result(logText: cleaned, config: promptConfig).filename }
                        return try await Filename.generateFilename(logText: cleaned, date: date, container: container)
                    },
                    enrich: { cleaned, date, recordingTime, config in
                        if let combined { return try await combined.result(logText: cleaned, config: config).enriched(logText: cleaned) }
                        return try await Enrich.enrich(
                            logText: cleaned,
                            date: date,
                            recordingTime: recordingTime,
                            container: container,
                            config: config
                        )
                    }
                )
            }
            let cleaned = try await runCleanup(
                stem: stem, transcript: transcript, dataDirURL: dataDirURL,
                fromStage: fromStage, config: promptConfig,
                operation: textOperations.cleanup,
                progress: progress)

            let category = try await runCategorize(
                stem: stem, cleaned: cleaned, dataDirURL: dataDirURL,
                fromStage: fromStage, config: promptConfig,
                operation: textOperations.categorize,
                progress: progress, diagnostics: categoryDiagnostics)

            let slugStem = try await runFilename(
                stem: stem, cleaned: cleaned, date: date, dataDirURL: dataDirURL,
                fromStage: fromStage, operation: textOperations.filename, progress: progress)

            try await runEnrich(
                stem: stem, slugStem: slugStem, cleaned: cleaned, date: date,
                recordingTime: recordingTime, dataDirURL: dataDirURL,
                fromStage: fromStage, config: promptConfig, category: category,
                operation: textOperations.enrich,
                progress: progress)

            let audioPath = sourceAudioPath(stem: stem, dataDirURL: dataDirURL)
            let transcriptPath = dataDirURL.appendingPathComponent(Directory.transcribed.path).appendingPathComponent("\(stem).md").path
            let cleanedPath = dataDirURL.appendingPathComponent(Directory.logs.path).appendingPathComponent("\(stem).md").path
            let renamedPath = dataDirURL.appendingPathComponent(Directory.rename.path).appendingPathComponent("\(slugStem).md").path
            let enrichedPath = dataDirURL.appendingPathComponent(Directory.enriched.path).appendingPathComponent(category.folderName).appendingPathComponent("\(slugStem).md").path

            try Task.checkCancellation()
            AppPerformanceTrace.mark("pipeline-completed")
            progress?(Progress(stem: stem, stage: .done))
            print("Pipeline complete!")
            return Result(
                audioPath: audioPath,
                transcriptPath: transcriptPath,
                cleanedPath: cleanedPath,
                renamedPath: renamedPath,
                enrichedPath: enrichedPath,
                slug: "\(slugStem).md",
                category: category
            )
        }
    }

    /// Records one stage that actually runs; skipped stages write nothing.
    private static func recordingStage<T>(
        _ stage: Stage, stem: String, _ body: () async throws -> T
    ) async throws -> T {
        try await recorded(
            "stage.started", "stage.completed", "stage.failed",
            [("entry", .entry(stem)), ("stage", .stage(stage))], body)
    }

    /// Writes started, then completed or failed with the error type, each with elapsed time.
    private static func recorded<T>(
        _ startedEvent: StaticString, _ completedEvent: StaticString, _ failedEvent: StaticString,
        _ fields: [ActivityLog.Field], _ body: () async throws -> T
    ) async throws -> T {
        let started = Date()
        ActivityLog.record(startedEvent, fields)
        do {
            let value = try await body()
            ActivityLog.record(completedEvent, fields + [("elapsed", .seconds(Date().timeIntervalSince(started)))])
            return value
        } catch {
            ActivityLog.record(failedEvent, fields + [
                ("error", .error(error)), ("elapsed", .seconds(Date().timeIntervalSince(started))),
            ])
            throw error
        }
    }

    private static func runTranscribe(
        stem: String,
        dataDirURL: URL,
        fromStage: Stage,
        language: String?,
        progress: (@Sendable (Progress) -> Void)?,
        operation: TranscribeOperation
    ) async throws -> String {
        let transcriptPath = dataDirURL.appendingPathComponent(Directory.transcribed.path).appendingPathComponent("\(stem).md").path
        guard stageOrder(fromStage) <= stageOrder(.transcribing) else {
            return try String(contentsOfFile: transcriptPath, encoding: .utf8)
        }
        AppPerformanceTrace.mark("pipeline-transcribe-entered")
        progress?(Progress(stem: stem, stage: .transcribing))
        print("[2/6] Transcribing...")
        let audioPath = sourceAudioPath(stem: stem, dataDirURL: dataDirURL)
        try FileSystemGuard.requireFreeSpaceForTranscription(paths: [
            transcriptPath,
            CaptainsLogConfig.configURL.path,
            NSTemporaryDirectory(),
        ])
        AppPerformanceTrace.mark("pipeline-disk-ready")
        return try await recordingStage(.transcribing, stem: stem) {
            let transcript = try await operation(audioPath, language)
            try Task.checkCancellation()
            try FileSystemGuard.writeText(transcript, to: transcriptPath)
            AppPerformanceTrace.mark("pipeline-transcription-saved")
            return transcript
        }
    }

    private static func runCleanup(
        stem: String,
        transcript: String,
        dataDirURL: URL,
        fromStage: Stage,
        config: CaptainsLogConfig,
        operation: CleanupOperation,
        progress: (@Sendable (Progress) -> Void)?
    ) async throws -> String {
        let cleanedPath = dataDirURL.appendingPathComponent(Directory.logs.path).appendingPathComponent("\(stem).md").path
        guard stageOrder(fromStage) <= stageOrder(.cleaning) else {
            return try String(contentsOfFile: cleanedPath, encoding: .utf8)
        }
        progress?(Progress(stem: stem, stage: .cleaning))
        print("[3/6] Cleaning up...")
        return try await recordingStage(.cleaning, stem: stem) {
            let cleaned = try await operation(transcript, config)
            try Task.checkCancellation()
            try FileSystemGuard.writeText(cleaned, to: cleanedPath)
            return cleaned
        }
    }

    private static func runCategorize(
        stem: String,
        cleaned: String,
        dataDirURL: URL,
        fromStage: Stage,
        config: CaptainsLogConfig,
        operation: CategorizeOperation,
        progress: (@Sendable (Progress) -> Void)?,
        diagnostics: DiagnosticLog
    ) async throws -> Categorize.Category {
        if let existing = try? Categorize.loadManifest(stem: stem, dataDirURL: dataDirURL) {
            await diagnostics.log("Using existing category manifest: \(existing.category.rawValue).")
            return existing.category
        }

        guard stageOrder(fromStage) <= stageOrder(.categorizing) else {
            throw Categorize.CategorizeError.missingManifest(
                path: Categorize.manifestURL(stem: stem, dataDirURL: dataDirURL).path
            )
        }

        progress?(Progress(stem: stem, stage: .categorizing))
        print("[4/6] Categorizing...")
        await diagnostics.log("Category stage started for \(stem); cleaned source is \(cleaned.utf8.count) bytes.")
        let category: Categorize.Category
        do {
            category = try await recordingStage(.categorizing, stem: stem) {
                try await operation(
                    cleaned,
                    config,
                    { message in await diagnostics.log(message) }
                )
            }
        } catch {
            await diagnostics.log("Category stage failed (error type: \(String(reflecting: type(of: error)))).")
            throw error
        }
        try Task.checkCancellation()
        let manifest = Categorize.Manifest(sourceStem: stem, category: category)
        try Categorize.writeManifest(manifest, dataDirURL: dataDirURL)
        await diagnostics.log("Category manifest written to \(Categorize.manifestURL(stem: stem, dataDirURL: dataDirURL).path).")
        return category
    }

    private static func runFilename(
        stem: String,
        cleaned: String,
        date: String,
        dataDirURL: URL,
        fromStage: Stage,
        operation: FilenameOperation,
        progress: (@Sendable (Progress) -> Void)?
    ) async throws -> String {
        let markerPath = canonicalMarkerURL(stem: stem, dataDirURL: dataDirURL).path
        if let storedSlug = readStoredSlug(markerPath: markerPath) {
            let renamedPath = dataDirURL.appendingPathComponent(Directory.rename.path).appendingPathComponent("\(storedSlug).md").path
            if FileManager.default.fileExists(atPath: renamedPath) {
                return storedSlug
            }
        }

        guard stageOrder(fromStage) <= stageOrder(.naming) else {
            guard let storedSlug = readStoredSlug(markerPath: markerPath) else {
                throw PipelineError.missingSlugMarker(path: markerPath)
            }
            let renamedPath = dataDirURL.appendingPathComponent(Directory.rename.path).appendingPathComponent("\(storedSlug).md").path
            if !FileManager.default.fileExists(atPath: renamedPath) {
                try FileSystemGuard.writeText(cleaned, to: renamedPath)
            }
            return storedSlug
        }
        progress?(Progress(stem: stem, stage: .naming))
        print("[5/6] Generating filename...")
        let slug = try await recordingStage(.naming, stem: stem) {
            let generated = try await operation(cleaned, date)
            try Task.checkCancellation()
            return generated
        }
        let generated = URL(fileURLWithPath: slug).deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafeSlug(slug), isSafeSlug(generated), !generated.hasPrefix(".") else {
            throw PipelineError.invalidSlug(value: slug)
        }
        try FileManager.default.createDirectory(
            at: dataDirURL.appendingPathComponent(Directory.rename.path),
            withIntermediateDirectories: true
        )
        let slugStem = uniqueSlugStem(generated, ownedBy: readStoredSlug(markerPath: markerPath), dataDirURL: dataDirURL)
        try FileSystemGuard.writeText(slugStem, to: markerPath)
        let renamedPath = dataDirURL.appendingPathComponent(Directory.rename.path).appendingPathComponent("\(slugStem).md").path
        try FileSystemGuard.writeText(cleaned, to: renamedPath)
        return slugStem
    }

    /// Same-day memos can receive the same LLM name. Suffix the slug so each stem
    /// keeps its own rename file and enriched log instead of sharing one.
    private static func uniqueSlugStem(_ base: String, ownedBy owned: String?, dataDirURL: URL) -> String {
        let fm = FileManager.default
        let enrichedRoot = dataDirURL.appendingPathComponent(Directory.enriched.path)
        let categoryFolders = enrichedCategoryFolders(dataDirURL: dataDirURL)
        func isTaken(_ candidate: String) -> Bool {
            guard candidate != owned else { return false }
            let file = "\(candidate).md"
            return fm.fileExists(atPath: dataDirURL.appendingPathComponent(Directory.rename.path).appendingPathComponent(file).path)
                || fm.fileExists(atPath: enrichedRoot.appendingPathComponent(file).path)
                || categoryFolders.contains { fm.fileExists(atPath: $0.appendingPathComponent(file).path) }
        }
        return firstFreeName(base, isTaken: isTaken)
    }

    private static func runEnrich(
        stem: String,
        slugStem: String,
        cleaned: String,
        date: String,
        recordingTime: String,
        dataDirURL: URL,
        fromStage: Stage,
        config: CaptainsLogConfig,
        category: Categorize.Category,
        operation: EnrichOperation,
        progress: (@Sendable (Progress) -> Void)?
    ) async throws {
        let enrichedPath = dataDirURL.appendingPathComponent(Directory.enriched.path).appendingPathComponent(category.folderName).appendingPathComponent("\(slugStem).md").path
        if FileManager.default.fileExists(atPath: enrichedPath) { return }
        guard stageOrder(fromStage) <= stageOrder(.enriching) else { return }
        progress?(Progress(stem: stem, stage: .enriching))
        print("[6/6] Enriching...")
        try await recordingStage(.enriching, stem: stem) {
            let enriched = try await operation(cleaned, date, recordingTime, config)
            try Task.checkCancellation()
            try FileSystemGuard.writeText(enriched, to: enrichedPath)
        }
    }

    /// Removes the category, name and enriched outputs that `stage` will regenerate.
    private static func removeDerivedArtifacts(stem: String, from stage: Stage, dataDirURL: URL) throws {
        // The transcript and cleaned log are overwritten by their own stages; only the
        // metadata outputs that later stages would otherwise reuse are removed.
        // The category trace stays append-only so a failed retry can still be diagnosed.
        let start = stageOrder(stage) < stageOrder(.categorizing) ? Stage.categorizing : stage
        let trace = dataDirURL.appendingPathComponent(Directory.category.path).appendingPathComponent("\(stem).log").path
        let paths = artifactCandidatePaths(stem: stem, slug: nil, dataDir: dataDirURL.path, includeAudio: false, from: start)
            .filter { $0 != trace }
        try removeArtifacts(paths, stem: stem, dataDirURL: dataDirURL)
    }

    private static func stageOrder(_ s: Stage) -> Int {
        switch s {
        case .recording:    return 0
        case .transcribing: return 1
        case .cleaning:     return 2
        case .categorizing: return 3
        case .naming:       return 4
        case .enriching:    return 5
        case .done:         return 6
        }
    }

    private static func ensurePipelineDirectories(dataDirURL: URL) throws {
        for dir in Directory.allCases {
            try FileManager.default.createDirectory(
                at: dataDirURL.appendingPathComponent(dir.path),
                withIntermediateDirectories: true
            )
        }
        for category in CaptainsLogConfig.load().configuredCategories {
            try FileManager.default.createDirectory(
                at: dataDirURL
                    .appendingPathComponent(Directory.enriched.path)
                    .appendingPathComponent(category.folderName),
                withIntermediateDirectories: true
            )
        }
        try FileManager.default.createDirectory(
            at: dataDirURL.appendingPathComponent(ContextDirectory.context.path),
            withIntermediateDirectories: true
        )
    }

    private static func canonicalMarkerURL(stem: String, dataDirURL: URL) -> URL {
        dataDirURL
            .appendingPathComponent(Directory.rename.path)
            .appendingPathComponent("\(stem).slug.txt")
    }

    private static func readStoredSlug(markerPath: String) -> String? {
        guard let slug = try? String(contentsOfFile: markerPath, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), isSafeSlug(slug) else {
            return nil
        }
        return slug
    }

    private static func isSafeSlug(_ slug: String) -> Bool {
        !slug.isEmpty && !slug.contains("/") && !slug.contains("\\") && slug != "." && slug != ".."
    }

    private static func isRegularFile(atPath path: String) -> Bool {
        let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isRegularFileKey])
        return values?.isRegularFile == true
    }

    private static func effectiveStartStage(preferred: Stage?, detected: Stage) -> Stage {
        guard let preferred else { return detected }
        return stageOrder(preferred) > stageOrder(detected) ? detected : preferred
    }

    /// Uses the stem's date prefix, then the audio file's creation date, so names
    /// and metadata of imported recordings keep the recording day, not the processing day.
    static func extractDate(from stem: String, dataDirURL: URL) -> String {
        if let datePattern = try? Regex(#"^\d{4}-\d{2}-\d{2}"#),
           let match = stem.firstMatch(of: datePattern) {
            return String(stem[match.range])
        }
        let audioPath = sourceAudioPath(stem: stem, dataDirURL: dataDirURL)
        if let attrs = try? FileManager.default.attributesOfItem(atPath: audioPath),
           let creationDate = attrs[.creationDate] as? Date {
            return DateStamp.string(creationDate, format: "yyyy-MM-dd")
        }
        return DateStamp.string(format: "yyyy-MM-dd")
    }

    /// Reads the audio file's creation date for the canonical recording time.
    /// Falls back to parsing `HHmm` from the stem if the audio file is missing.
    static func extractRecordingTime(stem: String, dataDirURL: URL) -> String {
        let audioPath = sourceAudioPath(stem: stem, dataDirURL: dataDirURL)
        if let attrs = try? FileManager.default.attributesOfItem(atPath: audioPath),
           let creationDate = attrs[.creationDate] as? Date {
            return DateStamp.string(creationDate, format: "HH:mm")
        }
        // Fallback: parse HHmm from stem (yyyy-MM-dd-HHmm)
        let parts = stem.split(separator: "-")
        guard parts.count >= 4 else { return "00:00" }
        let fourth = String(parts[3])
        guard fourth.count == 4, fourth.allSatisfy(\.isNumber),
              let h = Int(fourth.prefix(2)), let m = Int(fourth.suffix(2)),
              h < 24, m < 60 else { return "00:00" }
        return "\(String(format: "%02d", h)):\(String(format: "%02d", m))"
    }
}
