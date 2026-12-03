import AppKit
import AVFoundation
import CaptainsLogCore
import Foundation
import SwiftUI

public enum AppStage: String {
    case idle
    case recording
    case transcribing
    case cleaning = "cleaning up"
    case categorizing
    case naming
    case enriching
    case done
    case error

    /// Sentence-case label for status text, e.g. "Cleaning up".
    var statusLabel: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

extension Pipeline.Stage {
    /// Sentence-case label for status text, matching `AppStage.statusLabel`.
    var statusLabel: String { self == .cleaning ? "Cleaning up" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// Central app state coordinating specialized managers. Provides unified interface for the UI.
@MainActor
@Observable
public final class AppState {
    // MARK: - Child Managers

    public let updates: UpdateManager
    public let config: ConfigManager
    public let recording: RecordingState
    public let processing: ProcessingCoordinator
    public let models: ModelManager
    public let directoryWatcher: DirectoryWatcher
    public let search: SearchManager
    private let moveToTrash: (URL) throws -> Void
    private let recycleInFinder: (URL) async throws -> Void
    private var deletingStem: String?
    private var entryLoadGeneration = 0
    private let entryLoader: @Sendable (String) -> [LogEntry]
    public var lifecycle: AppLifecycle { processing.lifecycle }

    private func configureLifecycle() {
        recording.useLifecycle(lifecycle)
        models.useLifecycle(lifecycle)
        updates.useLifecycle(lifecycle)
    }

    // MARK: - Entries

    var entries: [LogEntry] = []

    var allEntries: [LogEntry] {
        return entries.map { entry in
            var copy = entry
            copy.processingError = processing.failureMessage(for: entry.stem)
            copy.isQueued = processing.isQueued(stem: entry.stem)
            if entry.stem == processing.processingStem {
                copy.stage = processing.processingStage
                copy.stageFraction = lifecycle.processingFraction
                copy.isActive = true
            } else if entry.stem == recording.activeStem {
                copy.stage = .recording
                copy.isActive = true
            }
            return copy
        }
    }

    var pendingEntries: [LogEntry] {
        entries.filter { $0.stage != .done && $0.stem != recording.activeStem && $0.stem != deletingStem }
    }

    /// The pipeline owns the entry, or its audio file is still being recorded.
    private func isEntryBusy(stem: String) -> Bool {
        processing.ownsEntry(stem: stem) || stem == recording.activeStem
    }

    // MARK: - Computed Properties (passthroughs)

    public var stage: AppStage { processing.stage }
    public var audioLevel: Float { recording.audioLevel }
    public var recordingDuration: TimeInterval { recording.recordingDuration }
    /// Live work outranks the result of an earlier Trash action.
    public var statusMessage: String {
        (lifecycle.hasActivity ? nil : lifecycle.deletionError) ?? lifecycle.statusMessage
    }
    public var errorMessage: String? {
        lifecycle.deletionError ?? lifecycle.processingError ?? lifecycle.recordingError
    }
    public var modelState: ModelState { models.modelState }
    public var inputDevices: [AudioDevice] { recording.inputDevices }
    public var selectedDeviceUID: String? {
        get { recording.selectedDeviceUID }
        set { recording.selectedDeviceUID = newValue }
    }
    public var isProcessing: Bool { processing.isProcessing }
    public var isRecording: Bool { recording.isRecording }
    public var isRecordingPaused: Bool { recording.isRecordingPaused }
    public var dataDir: String { config.dataDir }
    public var needsFirstRun: Bool { needsFirstRunDisplay }
    public var modelsReady: Bool { models.modelsReady }

    public var versionString: String {
        "v\(Self.appVersion) · \(Self.gitCommitHash)"
    }

    private static let appVersion =
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"

    // Read from the app bundle's Info.plist (injected by build-app.sh at package time).
    // Falls back to "dev" in plain `swift build` or `swift run` invocations.
    private static let gitCommitHash: String =
        Bundle.main.infoDictionary?["GitCommitHash"] as? String ?? "dev"

    /// True when the app should show the first-run setup flow.
    private var needsFirstRunDisplay: Bool = false
    private var hasBootstrapped = false
    public var processingStem: String? { processing.processingStem }

    // Config passthroughs for SettingsView
    public var personalContext: String {
        get { config.personalContext }
        set { config.personalContext = newValue }
    }
    public var corrections: String {
        get { config.corrections }
        set { config.corrections = newValue }
    }
    public var qwenModelId: String {
        get { config.qwenModelId }
        set { config.qwenModelId = newValue }
    }
    public var qwenModelFolder: String {
        get { config.qwenModelFolder }
        set { config.qwenModelFolder = newValue }
    }

    // MARK: - Initialization

    public init() {
        // Context Markdown is settings-only UI state and the pipeline reads it
        // directly. Avoid touching those files before the recording UI appears.
        updates = UpdateManager()
        config = ConfigManager(loadContextFiles: false)
        recording = RecordingState()
        processing = ProcessingCoordinator()
        models = ModelManager()
        search = SearchManager()
        moveToTrash = { url in try FileManager.default.trashItem(at: url, resultingItemURL: nil) }
        recycleInFinder = Self.recycleUsingFinder
        entryLoader = AppState.defaultEntryLoader
        // Initialize with placeholder closure - will be configured after init
        directoryWatcher = DirectoryWatcher(onReload: { })
        // Set initial first-run state from config
        needsFirstRunDisplay = config.needsFirstRun
        configureLifecycle()
        ActivityLog.record("app.launched", [("build", .environment)])
    }

    init(
        updates: UpdateManager = UpdateManager(),
        config: ConfigManager = ConfigManager(),
        recording: RecordingState = RecordingState(),
        processing: ProcessingCoordinator = ProcessingCoordinator(),
        models: ModelManager = ModelManager(),
        search: SearchManager = SearchManager(),
        directoryWatcher: DirectoryWatcher = DirectoryWatcher(onReload: { }),
        moveToTrash: @escaping (URL) throws -> Void = {
            try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
        },
        recycleInFinder: @escaping (URL) async throws -> Void = AppState.recycleUsingFinder,
        entryLoader: @escaping @Sendable (String) -> [LogEntry] = AppState.defaultEntryLoader
    ) {
        self.updates = updates
        self.config = config
        self.recording = recording
        self.processing = processing
        self.models = models
        self.search = search
        self.directoryWatcher = directoryWatcher
        self.moveToTrash = moveToTrash
        self.recycleInFinder = recycleInFinder
        self.entryLoader = entryLoader
        needsFirstRunDisplay = config.needsFirstRun
        configureLifecycle()
    }

    /// Called by CaptainsLogApp after self is fully constructed
    public func configureDirectoryWatcher() {
        directoryWatcher.onReload = { [weak self] in
            self?.refreshEntries()
            guard let self else { return }
            self.search.invalidateIndex(dataDir: self.config.dataDir)
        }
        directoryWatcher.startWatching(dataDir: config.dataDir)
    }

    // MARK: - Actions

    public func completeFirstRun() {
        config.completeFirstRun()
        needsFirstRunDisplay = false
    }

    #if DEBUG
    /// Used only by the deterministic visual-fixture harness. Keeping this inside
    /// `AppState` preserves the production first-run encapsulation.
    func suppressFirstRunForDesignFixture() {
        needsFirstRunDisplay = false
    }

    func presentFirstRunForDesignFixture() {
        needsFirstRunDisplay = true
    }
    #endif

    func pickQwenModelFolder() {
        config.pickQwenModelFolder()
    }

    var canChangeDataDirectory: Bool { deletingStem == nil && lifecycle.canChangeDataDirectory }

    func pickDataDirectory() {
        guard canChangeDataDirectory else { return }
        config.pickDataDirectory()
        loadEntries()
        directoryWatcher.startWatching(dataDir: config.dataDir)
        search.updateQuery("", dataDir: config.dataDir)
    }

    public func refreshDevices() {
        recording.refreshDevices()
    }

    var canStartRecording: Bool { deletingStem == nil && lifecycle.canStartRecording }

    func startRecording() {
        guard canStartRecording else { return }
        recording.startRecording(
            dataDir: config.dataDir,
            onComplete: { [weak self] stem in
                self?.onRecordingComplete(stem: stem)
            },
            onError: { [weak self] error in
                self?.onRecordingError(error)
            }
        )
    }

    func onRecordingComplete(stem: String) {
        processing.queueProcessing(stem: stem)
        refreshEntries()
        startQueuedProcessingIfPossible()
    }

    private func startQueuedProcessingIfPossible() {
        guard modelsReady else {
            if models.needsDownload { ensureModelsDownloaded() }
            return
        }
        processing.startProcessing(
            dataDir: config.dataDir,
            isRecording: recording.isRecording,
            onProgress: { [weak self] in self?.refreshEntries() },
            onComplete: { [weak self] in
                self?.refreshEntries()
            },
            onError: { [weak self] _ in self?.refreshEntries() }
        )
    }

    private func onRecordingError(_ error: Error) {
        // The recorder has already sent the failure to the shared machine.
        refreshEntries()
    }

    func stopRecording() {
        recording.stopRecording()
    }

    public func pauseRecording() {
        recording.pauseRecording()
    }

    public func resumeRecording() {
        recording.resumeRecording()
    }

    public func pauseProcessing() {
        processing.pauseProcessing()
        refreshEntries()
    }

    func resumeProcessing(stem: String, fromStage: Pipeline.Stage? = nil) {
        guard lifecycle.canStartWork, stem != recording.activeStem, stem != deletingStem else { return }
        processing.resumeEntry(
            stem: stem,
            fromStage: fromStage,
            dataDir: config.dataDir,
            modelsReady: modelsReady,
            onComplete: { [weak self] in
                self?.refreshEntries()
            },
            onError: { [weak self] _ in
                self?.refreshEntries()
            }
        )
        if !modelsReady { ensureModelsDownloaded() }
    }

    var canDeleteProcessingOutputs: Bool {
        canChangeDataDirectory && lifecycle.canStartWork
    }

    func canReprocessEntry(stem: String) -> Bool {
        !isRecording && stem != deletingStem && lifecycle.canQueue(stem: stem)
    }

    /// Reruns `from` and every later stage; outputs of earlier stages are kept.
    func reprocessEntry(stem: String, from: Pipeline.Stage = .transcribing) {
        guard canReprocessEntry(stem: stem) else { return }
        let directory = dataDir
        // Preserve paths whose identifying metadata is about to be deleted.
        let resultPaths = Pipeline.processingResultPaths(stem: stem, dataDir: directory, from: from)
        let ready = models.modelsReady
        let accepted = processing.reprocessEntry(
            stem: stem, dataDir: directory, fromStage: from, modelsReady: ready,
            prepare: { [weak self] in
                defer {
                    self?.search.invalidateIndex(dataDir: directory)
                    self?.refreshEntries()
                }
                try Pipeline.prepareReprocessing(stem: stem, dataDir: directory, from: from)
                for path in resultPaths where FileManager.default.fileExists(atPath: path) {
                    try FileManager.default.removeItem(atPath: path)
                }
            },
            onComplete: { [weak self] in self?.refreshEntries() },
            onError: { [weak self] _ in self?.refreshEntries() }
        )
        if accepted && !ready { ensureModelsDownloaded() }
    }

    /// Deletes every recording's outputs from `from` onwards; logs then wait for Process pending.
    /// Returns false when nothing was attempted or a deletion failed; the list and search
    /// index are refreshed either way, because a failure can leave some outputs removed.
    @discardableResult
    func deleteProcessingOutputs(from: Pipeline.Stage = .transcribing) -> Bool {
        guard canDeleteProcessingOutputs else { return false }
        defer {
            loadEntries()
            search.invalidateIndex(dataDir: dataDir)
        }
        do {
            try Pipeline.deleteProcessingOutputs(dataDir: dataDir, from: from)
            processing.resetAfterDeletingOutputs()
            return true
        } catch {
            processing.errorMessage = error.localizedDescription
            return false
        }
    }

    public func batchResumePending() {
        guard lifecycle.canStartWork else { return }
        processing.batchResumePending(
            pendingEntries: pendingEntries,
            dataDir: config.dataDir,
            modelsReady: modelsReady,
            onProgress: { [weak self] in self?.refreshEntries() },
            onComplete: { [weak self] in
                self?.refreshEntries()
            },
            onError: { _ in }
        )
        if !modelsReady { ensureModelsDownloaded() }
    }

    func canDeleteEntry(stem: String) -> Bool { deletingStem == nil && !isEntryBusy(stem: stem) }

    public func deleteEntry(stem: String, slug: String?) async {
        guard canDeleteEntry(stem: stem) else { return }
        deletingStem = stem
        defer {
            deletingStem = nil
            loadEntries()
            search.invalidateIndex(dataDir: config.dataDir)
        }
        let candidates = Pipeline.deletionCandidatePaths(
            stem: stem,
            slug: slug,
            dataDir: config.dataDir
        )
        lifecycle.send(.deletionFailed(nil))
        let root = URL(fileURLWithPath: config.dataDir)
        // Keep the entry's identity until its content has moved successfully,
        // so a refused move can be retried without orphaning named artifacts.
        let metadata = [
            Categorize.manifestURL(stem: stem, dataDirURL: root).path,
            root.appendingPathComponent(Pipeline.Directory.rename.path)
                .appendingPathComponent("\(stem).slug.txt").path,
        ]
        // If the recording cannot be moved, keep its processing results available.
        let audioPrefix = root.appendingPathComponent(Pipeline.Directory.audio.path).path + "/"
        let ordered = candidates.filter { $0.hasPrefix(audioPrefix) }
            + candidates.filter { !$0.hasPrefix(audioPrefix) && !metadata.contains($0) }
            + metadata.filter(candidates.contains)
        for path in ordered {
            let url = URL(fileURLWithPath: path)
            do {
                try await trashArtifact(at: url)
            } catch {
                let error = error as NSError
                // Outputs may already have been moved or deleted outside the app.
                if error.domain == NSCocoaErrorDomain,
                   [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code),
                   !FileManager.default.fileExists(atPath: path) {
                    continue
                }
                lifecycle.send(.deletionFailed("Couldn’t move \(url.lastPathComponent) to the Trash: \(error.localizedDescription)"))
                return
            }
        }
        ActivityLog.record("entry.trashed", [("entry", .entry(stem))])
    }

    private func trashArtifact(at url: URL) async throws {
        do {
            try moveToTrash(url)
        } catch let error as CocoaError where [.fileWriteNoPermission, .fileReadNoPermission].contains(error.code) {
            try await recycleInFinder(url)
        }
    }

    /// Asks Finder to move the item. macOS lets only the app that created a file in
    /// iCloud Drive (its `com.apple.macl` grant) move it; Finder may move any of them.
    private static func recycleUsingFinder(_ url: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            let event = NSAppleEventDescriptor(
                eventClass: AEEventClass(kAECoreSuite),
                eventID: AEEventID(kAEDelete),
                targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder"),
                returnID: AEReturnID(kAutoGenerateReturnID),
                transactionID: AETransactionID(kAnyTransactionID)
            )
            event.setParam(NSAppleEventDescriptor(fileURL: url), forKeyword: keyDirectObject)
            var cause: Error?
            do {
                let reply = try event.sendEvent(options: [.waitForReply], timeout: 30)
                if let status = reply.paramDescriptor(forKeyword: keyErrorNumber), status.int32Value != 0 {
                    cause = NSError(domain: NSOSStatusErrorDomain, code: Int(status.int32Value))
                }
            } catch let error as NSError where error.code == Int(errAEEventNotPermitted) {
                throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [
                    NSLocalizedDescriptionKey: "Allow Captain’s Log to control Finder in System Settings › Privacy & Security › Automation, then try again.",
                ])
            } catch {
                // The reply can time out after Finder has moved the item.
                cause = error
            }
            // Finder's reply is not proof: the item counts as moved only once the
            // file system confirms it is gone (an unreadable path is not "gone").
            var info = stat()
            if lstat(url.path, &info) != 0, errno == ENOENT { return }
            var userInfo: [String: Any] = [NSFilePathErrorKey: url.path]
            userInfo[NSUnderlyingErrorKey] = cause
            throw CocoaError(.fileWriteNoPermission, userInfo: userInfo)
        }.value
    }

    /// Selects the speech model; a model that is not on disk downloads like any missing model.
    public func useTranscriptionEngine(_ engine: TranscriptionEngine) throws {
        try CaptainsLogConfig.update { $0.transcriptionEngine = engine.rawValue }
        ensureModelsDownloaded()
    }

    /// Moves an unused Voxtral model to the Trash.
    public func deleteSpeechModel(_ engine: TranscriptionEngine) throws {
        try VoxtralTranscriber.delete(engine.spec)
    }

    public func ensureModelsDownloaded() {
        models.ensureModelsDownloaded { [weak self] in
            self?.startQueuedProcessingIfPossible()
        }
    }

    var canInstallUpdate: Bool {
        deletingStem == nil && lifecycle.canInstallUpdate
    }

    public func installUpdate() async {
        guard canInstallUpdate else { return }
        await updates.install()
    }

    /// Starts nonessential launch work after the recording UI appears.
    public func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        // Publish model setup before yielding so the first visible state never
        // suggests readiness while a fresh installation still needs downloads.
        ensureModelsDownloaded()
        await Task.yield()
        // Register before the first snapshot so a device that connects during launch is not missed.
        Recorder.observeInputDeviceChanges { [weak self] in
            Task { @MainActor in await self?.recording.refreshDevicesInBackground() }
        }
        async let deviceRefresh: Void = recording.refreshDevicesInBackground()
        await reloadEntries()
        await deviceRefresh
        configureDirectoryWatcher()
        AppPerformanceTrace.mark("bootstrap-ready")
    }

    static let defaultEntryLoader: @Sendable (String) -> [LogEntry] = { dataDir in
        Pipeline.listEntries(dataDir: dataDir).map(LogEntry.from)
    }

    /// Synchronous reload for callers that need the result immediately. Reading
    /// the data folder can block on cloud-backed (dataless) files, so event
    /// handlers on the main thread use `refreshEntries()` instead.
    public func loadEntries() {
        entryLoadGeneration += 1
        entries = entryLoader(config.dataDir)
    }

    /// Reloads entries off the main thread; a newer reload supersedes older results.
    func refreshEntries() {
        Task { [weak self] in await self?.reloadEntries() }
    }

    private func reloadEntries() async {
        entryLoadGeneration += 1
        let generation = entryLoadGeneration
        let dataDir = config.dataDir
        let loader = entryLoader
        let loaded = await Task.detached(priority: .utility) { loader(dataDir) }.value
        guard entryLoadGeneration == generation else { return }
        entries = loaded
    }

}

struct LogEntry: Identifiable, Sendable {
    var id: String { stem }
    /// Original recording stem (timestamp-based, format `yyyy-MM-dd-HHmm`), stable across stages.
    let stem: String
    let slug: String?
    let displayName: String
    var title: String { LogTitle.make(from: displayName) }
    let path: String
    /// Every frontmatter field, in file order, for the detail view.
    var metadata = Frontmatter()
    var summary: String? { metadata.text("summary") }
    var tags: [String] { metadata.list("tags") }
    /// Category folder the entry lives in (`uncategorized` outside one), resolved once.
    var category: String
    /// Recording time from frontmatter, if present. Canonical over stem-based parsing.
    var frontmatterTime: String? { metadata.text("recording_time") }
    /// Resolved date shared with CLI ordering and calendar grouping.
    var sortDate: Date? = nil
    /// Next stage to run. `.done` means fully processed.
    var stage: Pipeline.Stage
    /// True when this entry is the one actively being processed (not paused).
    var isActive: Bool = false
    var isQueued: Bool = false
    /// Measured share of the active stage, when available.
    var stageFraction: Double?
    /// A recoverable processing error for this entry. Cleared when it is retried.
    var processingError: String?

    /// Time of recording: prefers frontmatter `recording_time`, falls back to stem `HHmm` parse.
    var recordingTime: String? {
        if let frontmatterTime { return frontmatterTime }
        let parts = stem.split(separator: "-")
        guard parts.count >= 4 else { return nil }
        let fourth = String(parts[3])
        guard fourth.count == 4, fourth.allSatisfy(\.isNumber),
              let h = Int(fourth.prefix(2)), let m = Int(fourth.suffix(2)),
              h < 24, m < 60 else { return nil }
        return "\(String(format: "%02d", h)):\(String(format: "%02d", m))"
    }

    /// Date component of the stem as a `Date` for grouping by day.
    /// All stem formats start with `yyyy-MM-dd`, so taking the first 10 characters
    /// works regardless of whether the rest is `-HHmm`, `-description`, or ` description`.
    var recordingDate: Date? {
        guard stem.count >= 10 else { return nil }
        return Self.stemDateFormatter.date(from: String(stem.prefix(10)))
    }

    private static let stemDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd"
        f.isLenient = false
        return f
    }()

    static func from(_ listing: Pipeline.EntryListing) -> LogEntry {
        let metadata = listing.nextStage == .done
            ? Frontmatter.parse(document: (try? String(contentsOfFile: listing.latestPath, encoding: .utf8)) ?? "")
            : Frontmatter()
        return LogEntry(
            stem: listing.stem,
            slug: listing.slug,
            displayName: listing.displayName,
            path: listing.latestPath,
            metadata: metadata,
            category: CategoryFilter.key(for: listing.latestPath),
            sortDate: listing.sortDate,
            stage: listing.nextStage
        )
    }

    /// Reads the entry's Markdown without its YAML frontmatter, ready for presentation.
    func readableBody() throws -> String {
        let content = try String(contentsOfFile: path, encoding: .utf8)
        guard content.hasPrefix("---") else {
            return content.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let afterOpeningDelimiter = content.dropFirst(3)
        guard let closingDelimiter = afterOpeningDelimiter.range(of: "\n---") else {
            return content.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return String(afterOpeningDelimiter[closingDelimiter.upperBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

}

extension LogEntry {
    /// Builds an entry from the commonly shown fields (previews and tests).
    init(stem: String, slug: String?, displayName: String, path: String, summary: String?,
         tags: [String], projects: [String], frontmatterTime: String?, sortDate: Date? = nil,
         stage: Pipeline.Stage, isActive: Bool = false, isQueued: Bool = false,
         processingError: String? = nil) {
        var fields: [Frontmatter.Field] = []
        if let frontmatterTime { fields.append(.init(key: "recording_time", value: .text(frontmatterTime))) }
        if !tags.isEmpty { fields.append(.init(key: "tags", value: .list(tags))) }
        if !projects.isEmpty { fields.append(.init(key: "projects", value: .list(projects))) }
        if let summary { fields.append(.init(key: "summary", value: .text(summary))) }
        self.init(stem: stem, slug: slug, displayName: displayName, path: path,
                  metadata: Frontmatter(fields: fields), category: CategoryFilter.key(for: path),
                  sortDate: sortDate, stage: stage,
                  isActive: isActive, isQueued: isQueued, processingError: processingError)
    }
}
