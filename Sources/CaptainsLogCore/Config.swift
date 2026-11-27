import Foundation

public struct CaptainsLogConfig: Codable, Sendable {
    public static let defaultDataDirName = "Documents/CaptainsLog"
    public static let currentSchemaVersion = 1

    public static func resolveDataDir(
        explicit: String?, configured: String?, environment: String?
    ) -> String {
        explicit ?? configured ?? environment ?? "processed"
    }

    /// Missing in older config files means enabled.
    public var automaticUpdates: Bool?
    public var automaticUpdateChecks: Bool?
    public var schemaVersion: Int
    public var categories: [String]? {
        didSet {
            if categoryDescriptions != nil { categoryDescriptions = prunedCategoryDescriptions(categoryDescriptions) }
        }
    }
    public var categoryDescriptions: [String: String]?

    /// Drops details of categories that are no longer configured; nil when none remain.
    public func prunedCategoryDescriptions(_ descriptions: [String: String]?) -> [String: String]? {
        let retained = Set(configuredCategories.map(\.rawValue))
        let kept = (descriptions ?? [:]).filter { retained.contains($0.key) }
        return kept.isEmpty ? nil : kept
    }
    /// Renames a category in place and keeps its details under the new name. New logs use
    /// the new folder; filed logs stay where they are. Returns the new raw value, or nil
    /// when the name is invalid or taken.
    public mutating func renameCategory(_ raw: String, to name: String) -> String? {
        var renamedCategories = configuredCategories.map(\.rawValue)
        guard let renamed = Categorize.Category(name: name)?.rawValue,
              let index = renamedCategories.firstIndex(of: raw) else { return nil }
        guard renamed != raw else { return raw }
        guard !renamedCategories.contains(renamed) else { return nil }
        var descriptions = categoryDescriptions ?? [:]
        descriptions[renamed] = Categorize.effectiveDescription(for: raw, in: descriptions)
            .flatMap { Categorize.descriptionOverride($0, for: renamed) }
        renamedCategories[index] = renamed
        categories = renamedCategories
        categoryDescriptions = prunedCategoryDescriptions(descriptions)
        return renamed
    }
    public var configuredCategories: [Categorize.Category] {
        let parsed = (categories ?? Categorize.Category.allCases.map(\.rawValue))
            .compactMap { Categorize.Category(name: $0) }
        var seen = Set<Categorize.Category>()
        return parsed.filter { seen.insert($0).inserted }
    }
    public var preferredRecordingDeviceUID: String?
    public var dataDir: String?
    public var qwenModelId: String?
    public var qwenModelFolder: String?
    /// `voxtral-small` or `voxtral-mini`; unset picks one by the Mac's memory.
    public var transcriptionEngine: String?
    /// Parent folder for Voxtral models (default: the app's models folder).
    public var voxtralModelsDirectory: String?
    public init(
        schemaVersion: Int = currentSchemaVersion,
        automaticUpdateChecks: Bool? = nil,
        automaticUpdates: Bool? = nil,
        dataDir: String? = nil,
        preferredRecordingDeviceUID: String? = nil,
        categories: [String]? = nil,
        categoryDescriptions: [String: String]? = nil,
        qwenModelId: String? = nil,
        qwenModelFolder: String? = nil
    ) {
        self.automaticUpdates = automaticUpdates
        self.automaticUpdateChecks = automaticUpdateChecks
        self.schemaVersion = schemaVersion
        self.preferredRecordingDeviceUID = preferredRecordingDeviceUID
        self.dataDir = dataDir
        self.categories = categories
        self.categoryDescriptions = categoryDescriptions
        self.qwenModelId = qwenModelId
        self.qwenModelFolder = qwenModelFolder
    }

    public func withDataDir(_ dataDir: String?) -> CaptainsLogConfig {
        var copy = self
        copy.dataDir = dataDir
        return copy
    }

    public func contextDir() -> URL {
        let base = dataDir ?? {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            return "\(home)/\(Self.defaultDataDirName)"
        }()
        return URL(fileURLWithPath: base).appendingPathComponent("context")
    }

    public func personalInfoURL() -> URL {
        contextDir().appendingPathComponent("personal_info.md")
    }

    public func correctionsURL() -> URL {
        contextDir().appendingPathComponent("corrections.md")
    }

    public static func migrate(from oldVersion: Int, to config: inout CaptainsLogConfig) {
        if oldVersion == 0 {
            config.schemaVersion = currentSchemaVersion
        }
    }

    public func readPersonalInfo() -> String? { readContextFile(personalInfoURL()) }

    public func readCorrections() -> String? { readContextFile(correctionsURL()) }

    private func readContextFile(_ url: URL) -> String? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch {
            Logger.config.warning("Failed to read \(url.lastPathComponent) at \(url.path): \(error.localizedDescription)")
            return nil
        }
    }

    public func writePersonalInfo(_ text: String) throws { try writeContextFile(text, to: personalInfoURL()) }

    public func writeCorrections(_ text: String) throws { try writeContextFile(text, to: correctionsURL()) }

    private func writeContextFile(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    public static var configURL: URL {
        if let override = ProcessInfo.processInfo.environment["CAPTAINS_LOG_CONFIG_PATH"],
            !override.isEmpty
        {
            return URL(fileURLWithPath: override)
        }
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "CaptainsLog/config.json")
    }

    /// Stored folders may be hand-written as `~/...`; the app has no meaningful working directory.
    public static func absolutePath(_ path: String) -> String {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.path
    }

    public static func load() -> CaptainsLogConfig {
        let url = configURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            return CaptainsLogConfig()
        }
        do {
            let data = try Data(contentsOf: url)
            var config = try JSONDecoder().decode(CaptainsLogConfig.self, from: data)
            if config.schemaVersion < currentSchemaVersion {
                migrate(from: config.schemaVersion, to: &config)
                try? config.save()
            }
            config.dataDir = config.dataDir.map(absolutePath)
            if let dataDir = config.dataDir, !FileManager.default.fileExists(atPath: dataDir) {
                Logger.config.warning("Configured dataDir does not exist: \(dataDir)")
            }
            return config
        } catch {
            Logger.config.error("Failed to load config at \(url.path): \(error.localizedDescription)")
            return CaptainsLogConfig()
        }
    }

    public func save() throws {
        let url = Self.configURL
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(self)
        try data.write(to: url, options: .atomic)
    }

    /// Serializes in-process read–modify–write cycles so concurrent writers
    /// (Settings, model downloads) cannot overwrite each other's fields.
    private static let updateLock = NSLock()

    public static func update(_ mutator: (inout CaptainsLogConfig) -> Void) throws {
        updateLock.lock()
        defer { updateLock.unlock() }
        var config = load()
        mutator(&config)
        try config.save()
    }
}
