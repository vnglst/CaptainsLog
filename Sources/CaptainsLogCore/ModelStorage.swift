import Foundation

/// Read-only model disk usage shared by Settings and the CLI.
public enum ModelStorage {
    public enum Model: String, CaseIterable, Sendable, Identifiable {
        case voxtralSmall, voxtralMini, whisper, qwen, embeddings
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .voxtralSmall: "Voxtral Small · Speech to text"
            case .voxtralMini: "Voxtral Mini · Speech to text"
            case .whisper: "Whisper · Speech to text"
            case .qwen: "Qwen · Text processing"
            case .embeddings: "E5 · Smart search"
            }
        }

        /// The transcription engine this speech model provides, if any.
        public var engine: TranscriptionEngine? {
            switch self {
            case .voxtralSmall: .voxtralSmall
            case .voxtralMini: .voxtralMini
            case .whisper: .whisper
            case .qwen, .embeddings: nil
            }
        }
    }

    /// Both Voxtral models (to switch or delete) with Qwen and E5; Whisper only when it is selected.
    public static func models(config: CaptainsLogConfig = CaptainsLogConfig.load()) -> [Model] {
        let speech: [Model] = TranscriptionEngine.current(config: config) == .whisper ? [.whisper] : [.voxtralSmall, .voxtralMini]
        return speech + [.qwen, .embeddings]
    }

    public struct Usage: Sendable, Identifiable {
        public let model: Model
        public let bytes: Int64
        public let installed: Bool
        public var id: Model { model }
    }

    private static func targets(
        for model: Model, config: CaptainsLogConfig, embeddingURL: URL
    ) -> [URL] {
        switch model {
        case .voxtralSmall, .voxtralMini:
            let spec = model == .voxtralSmall ? VoxtralTranscriber.small : VoxtralTranscriber.mini
            let folder = VoxtralTranscriber.modelFolder(spec, config: config)
            return spec.files.map { folder.appendingPathComponent($0.name) }
        case .whisper:
            guard let folder = config.whisperModelFolder, !folder.isEmpty else { return [] }
            let root = URL(fileURLWithPath: folder, isDirectory: true)
            let bundles = ["AudioEncoder.mlmodelc", "MelSpectrogram.mlmodelc", "TextDecoder.mlmodelc"]
                .map { root.appendingPathComponent($0) }
            guard bundles.contains(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return [] }
            return ["config.json", "generation_config.json"].map { root.appendingPathComponent($0) } + bundles
        case .qwen:
            return LLM.configuredModelFile(in: config.qwenModelFolder).map { [URL(fileURLWithPath: $0)] } ?? []
        case .embeddings:
            return [embeddingURL]
        }
    }

    public static func usage(
        config: CaptainsLogConfig = CaptainsLogConfig.load(),
        embeddingURL: URL = E5EmbeddingModel.modelURL()
    ) throws -> [Usage] {
        try models(config: config).map { model in
            let files = targets(for: model, config: config, embeddingURL: embeddingURL)
                .filter { FileManager.default.fileExists(atPath: $0.path) }
            return Usage(model: model, bytes: try files.reduce(0) { try $0 + diskSize($1) },
                         installed: !files.isEmpty)
        }
    }

    /// Counts allocated file bytes, including compiled Core ML bundle contents.
    private static func diskSize(_ url: URL) throws -> Int64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey,
                                      .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        func size(_ file: URL) throws -> Int64 {
            let values = try file.resourceValues(forKeys: keys)
            guard values.isRegularFile == true, values.isSymbolicLink != true else { return 0 }
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        let rootValues = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard rootValues.isSymbolicLink != true else { return 0 }
        var total = try size(url)
        guard rootValues.isDirectory == true else { return total }
        var failure: Error?
        if let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: Array(keys), options: [],
            errorHandler: { _, error in failure = error; return false }
        ) {
            for case let file as URL in enumerator { total += try size(file) }
        }
        if let failure { throw failure }
        return total
    }

}
