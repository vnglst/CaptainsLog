import CaptainsLogCore
import Foundation
import SwiftUI

enum FirstRunPresentationPolicy {
    static func shouldPresent(hasLaunched: Bool, demoMode: Bool) -> Bool {
        !demoMode && !hasLaunched
    }
}

/// Manages app configuration, settings persistence, and user data directory selection.
@MainActor
@Observable
public final class ConfigManager {
    public var dataDir: String {
        // Pending context edits belong to the folder they were typed for.
        willSet { flushContextSave() }
        didSet {
            // A folder choice must survive an immediate setup completion and quit.
            // Merge only this field so background model downloads keep their settings.
            do { try CaptainsLogConfig.update { $0.dataDir = dataDir } }
            catch { logWarning("Failed to save data folder: \(error.localizedDescription)") }
            reloadContextFiles()
        }
    }
    public var categories: [String] {
        didSet {
            guard !isApplyingRename else { return }
            let retained = Set(categories)
            categoryDescriptions = categoryDescriptions.filter { retained.contains($0.key) }
            // Category changes must be visible to processing started immediately afterwards.
            do { try CaptainsLogConfig.update { $0.categories = categories } }
            catch { logWarning("Failed to save categories: \(error.localizedDescription)") }
        }
    }
    public var categoryDescriptions: [String: String] {
        didSet {
            guard categoryDescriptions != oldValue, !isApplyingRename else { return }
            // Only categories edited here are written; others keep what is on disk.
            for key in Set(categoryDescriptions.keys).union(oldValue.keys)
            where categoryDescriptions[key] != oldValue[key] {
                pendingDescriptionKeys.insert(key)
            }
            categoryDescriptionsSaveTask?.cancel()
            categoryDescriptionsSaveTask = Self.debounced { [weak self] in self?.flushCategoryDescriptionsSave() }
        }
    }
    /// Set while a rename copies its saved result into memory, so the setters do not save again.
    private var isApplyingRename = false

    /// See `CaptainsLogConfig.renameCategory`. Saves the name and its details in one write,
    /// so processing never reads the new name without its details.
    @discardableResult
    public func renameCategory(_ raw: String, to name: String) -> String? {
        // Pending detail edits must be on disk before the rename carries them over.
        flushCategoryDescriptionsSave()
        var renamed: String?
        var details: String?
        do {
            try CaptainsLogConfig.update { cfg in
                renamed = cfg.renameCategory(raw, to: name)
                details = renamed.flatMap { cfg.categoryDescriptions?[$0] }
            }
        } catch {
            logWarning("Failed to rename category: \(error.localizedDescription)")
            return nil
        }
        guard let renamed, renamed != raw, let index = categories.firstIndex(of: raw) else { return renamed }
        isApplyingRename = true
        defer { isApplyingRename = false }
        categories[index] = renamed
        categoryDescriptions[raw] = nil
        categoryDescriptions[renamed] = details
        return renamed
    }

    // Only changed fields are saved: views echo reloaded values back, and a reload
    // that failed to read one file must not overwrite it when the other is edited.
    public var personalContext: String {
        didSet { if !isReloadingContext, personalContext != oldValue { scheduleContextSave() } }
    }
    public var corrections: String {
        didSet { if !isReloadingContext, corrections != oldValue { scheduleContextSave() } }
    }
    public var qwenModelId: String { didSet { scheduleConfigSave() } }
    public var qwenModelFolder: String { didSet { scheduleConfigSave() } }

    public var needsFirstRun: Bool {
        FirstRunPresentationPolicy.shouldPresent(
            hasLaunched: UserDefaults.standard.bool(forKey: "CaptainsLogHasLaunched"),
            demoMode: ProcessInfo.processInfo.environment["CAPTAINSLOG_DEMO_MODE"] == "1"
        )
    }

    private var categoryDescriptionsSaveTask: Task<Void, Never>?
    private var pendingDescriptionKeys: Set<String> = []
    private var configSaveTask: Task<Void, Never>?
    private var contextSaveTask: Task<Void, Never>?
    private var contextFilesLoaded: Bool
    private var isReloadingContext = false
    /// The text last read from or written to each file; only differing fields are saved.
    private var savedPersonalContext = ""
    private var savedCorrections = ""
    private let dataDirectoryPicker: (URL?) -> URL?

    public convenience init(loadContextFiles: Bool = true) {
        self.init(
            loadContextFiles: loadContextFiles,
            dataDirectoryPicker: Self.presentDataDirectoryPicker
        )
    }

    init(
        loadContextFiles: Bool = true,
        dataDirectoryPicker: @escaping (URL?) -> URL?
    ) {
        self.dataDirectoryPicker = dataDirectoryPicker
        let cfg = CaptainsLogConfig.load()
        if let saved = cfg.dataDir {
            dataDir = saved
        } else {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            dataDir = "\(home)/Documents/CaptainsLog"
        }
        let configuredCategories = cfg.configuredCategories.map(\.rawValue)
        categories = configuredCategories
        categoryDescriptions = cfg.prunedCategoryDescriptions(cfg.categoryDescriptions) ?? [:]
        let personal = loadContextFiles ? (cfg.readPersonalInfo() ?? "") : ""
        let pairs = loadContextFiles ? Self.loadSpellingPairs(cfg) : ""
        personalContext = personal
        corrections = pairs
        savedPersonalContext = personal
        savedCorrections = pairs
        contextFilesLoaded = loadContextFiles
        qwenModelId = cfg.qwenModelId ?? ""
        qwenModelFolder = cfg.qwenModelFolder ?? ""
    }

    public func completeFirstRun() {
        guard ProcessInfo.processInfo.environment["CAPTAINSLOG_DEMO_MODE"] != "1" else { return }
        UserDefaults.standard.set(true, forKey: "CaptainsLogHasLaunched")
    }

    private func logWarning(_ message: String) {
        fputs("Warning: \(message)\n", stderr)
    }

    /// Writes debounced edits now; termination calls this so the last keystrokes survive quitting.
    public func flushPendingSaves() {
        flushConfigSave()
        flushCategoryDescriptionsSave()
        flushContextSave()
    }

    /// Trailing-edge debounce: the task only delays the flush.
    private static func debounced(_ flush: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        Task { @MainActor in
            do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            flush()
        }
    }

    private func scheduleConfigSave() {
        configSaveTask?.cancel()
        configSaveTask = Self.debounced { [weak self] in self?.flushConfigSave() }
    }

    private func flushConfigSave() {
        guard let task = configSaveTask else { return }
        task.cancel()
        configSaveTask = nil
        do {
            try CaptainsLogConfig.update { cfg in
                cfg.dataDir = dataDir
                cfg.categories = categories
                cfg.qwenModelId = qwenModelId.isEmpty ? nil : qwenModelId
                cfg.qwenModelFolder = qwenModelFolder.isEmpty ? nil : qwenModelFolder
            }
        } catch {
            logWarning("Failed to save config: \(error.localizedDescription)")
        }
    }

    private func flushCategoryDescriptionsSave() {
        guard let task = categoryDescriptionsSaveTask else { return }
        task.cancel()
        categoryDescriptionsSaveTask = nil
        let keys = pendingDescriptionKeys
        pendingDescriptionKeys = []
        do {
            try CaptainsLogConfig.update { cfg in
                var descriptions = cfg.categoryDescriptions ?? [:]
                for raw in keys {
                    descriptions[raw] = categoryDescriptions[raw].flatMap { Categorize.descriptionOverride($0, for: raw) }
                }
                cfg.categoryDescriptions = cfg.prunedCategoryDescriptions(descriptions)
            }
        } catch {
            logWarning("Failed to save category details: \(error.localizedDescription)")
        }
    }

    private func scheduleContextSave() {
        contextSaveTask?.cancel()
        contextSaveTask = Self.debounced { [weak self] in self?.flushContextSave() }
    }

    /// Set when the last write of personal context or corrections failed; the
    /// unsaved text stays in the editor until a retry succeeds.
    public private(set) var contextSaveError: String?

    public func retryContextSave() {
        scheduleContextSave()
        flushContextSave()
    }

    private func flushContextSave() {
        guard let task = contextSaveTask else { return }
        task.cancel()
        contextSaveTask = nil
        let cfg = CaptainsLogConfig().withDataDir(dataDir)
        do {
            if personalContext != savedPersonalContext {
                try cfg.writePersonalInfo(personalContext)
                savedPersonalContext = personalContext
            }
            if corrections != savedCorrections {
                try cfg.writeCorrections(corrections)
                savedCorrections = corrections
            }
            contextSaveError = nil
        } catch {
            contextSaveError = error.localizedDescription
            logWarning("Failed to save context files in \(cfg.contextDir().path): \(error.localizedDescription)")
        }
    }

    /// Reload context fields from the markdown files at the current dataDir.
    public func reloadContextFiles() {
        flushContextSave()
        let cfg = CaptainsLogConfig().withDataDir(dataDir)
        isReloadingContext = true
        defer { isReloadingContext = false }
        personalContext = cfg.readPersonalInfo() ?? ""
        corrections = Self.loadSpellingPairs(cfg)
        contextSaveError = nil
        savedPersonalContext = personalContext
        savedCorrections = corrections
        contextFilesLoaded = true
    }

    public func loadContextFilesIfNeeded() {
        guard !contextFilesLoaded else { return }
        reloadContextFiles()
    }

    private static func loadSpellingPairs(_ cfg: CaptainsLogConfig) -> String {
        let stored = cfg.readCorrections() ?? ""
        let pairs = CorrectionDocument(stored).text
        if pairs != stored {
            do {
                try cfg.writeCorrections(pairs)
            } catch {
                fputs("Warning: Failed to remove legacy correction notes: \(error.localizedDescription)\n", stderr)
            }
        }
        return pairs
    }

    public func pickQwenModelFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose local text model folder"
        panel.message = "Select a folder containing Qwen 3.5 9B 4-bit GGUF (llama.cpp)."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            qwenModelFolder = url.path
        }
    }

    public func pickDataDirectory() {
        guard ProcessInfo.processInfo.environment["CAPTAINSLOG_DEMO_MODE"] != "1" else { return }
        var isDirectory: ObjCBool = false
        let currentDirectory = URL(fileURLWithPath: dataDir, isDirectory: true)
        let initialDirectory: URL? =
            FileManager.default.fileExists(atPath: currentDirectory.path, isDirectory: &isDirectory)
                && isDirectory.boolValue
                ? currentDirectory
                : nil
        if let url = dataDirectoryPicker(initialDirectory) {
            dataDir = url.path
        }
    }

    private static func presentDataDirectoryPicker(initialDirectory: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose data folder"
        panel.message = "Select the folder where CaptainsLog stores audio, transcripts, and enriched logs."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = initialDirectory
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}
