import CaptainsLogCore
import Foundation

public enum ModelState: Equatable {
    case downloading(model: String, progress: Double)
    case ready
    case error(String)
}

/// Manages ML model downloads and readiness state.
@MainActor
@Observable
public final class ModelManager {
    typealias DownloadOperation = @Sendable (
        _ progress: @escaping @Sendable (Progress) -> Void
    ) async throws -> Void

    struct Dependencies: Sendable {
        let speechIsDownloaded: @Sendable () -> Bool
        let qwenIsDownloaded: @Sendable () -> Bool
        let downloadSpeech: DownloadOperation
        let downloadQwen: DownloadOperation
        var speechModelName: @Sendable () -> String = { VoxtralTranscriber.small.label }
    }

    var lifecycle = AppLifecycle()
    public var modelState: ModelState {
        get { lifecycle.modelState }
        set { lifecycle.send(.modelState(newValue)) }
    }

    func useLifecycle(_ shared: AppLifecycle) {
        let state = modelState
        let missing = needsDownload
        lifecycle = shared
        lifecycle.send(.modelState(state))
        lifecycle.send(.modelsMissing(missing))
    }
    private let dependencies: Dependencies
    private var readyCallbacks: [@MainActor () -> Void] = []

    public private(set) var needsDownload: Bool {
        get { lifecycle.needsModels }
        set { lifecycle.send(.modelsMissing(newValue)) }
    }
    public var modelsReady: Bool { lifecycle.modelsReady }

    public init() {
        self.dependencies = Dependencies(
            speechIsDownloaded: { VoxtralTranscriber.isDownloaded(TranscriptionEngine.current().spec) },
            qwenIsDownloaded: { Self.qwenModelIsDownloaded() },
            downloadSpeech: { progress in
                try await VoxtralTranscriber.download(TranscriptionEngine.current().spec, progressCallback: progress)
            },
            downloadQwen: { progress in try await LLM.download(progressHandler: progress) },
            speechModelName: { TranscriptionEngine.current().spec.label }
        )
    }

    init(dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    func ensureModelsDownloaded(onReady: (@MainActor () -> Void)? = nil) {
        if let onReady { readyCallbacks.append(onReady) }
        if case .downloading = modelState { return }
        modelState = .downloading(model: "Initializing…", progress: 0)
        Task {
            // A speech model selected mid-run was not part of this run's availability check.
            var selected: String
            repeat {
                selected = dependencies.speechModelName()
                await downloadModelsIfNeeded()
            } while dependencies.speechModelName() != selected
            let callbacks = readyCallbacks
            readyCallbacks.removeAll()
            if modelsReady { callbacks.forEach { $0() } }
        }
    }

    func downloadModelsIfNeeded() async {
        modelState = .downloading(model: "Initializing…", progress: 0)
        // These checks read model folders. Running them on the main actor used to
        // make the freshly-rendered record dock unresponsive.
        let dependencies = dependencies
        let availability = await Task.detached(priority: .utility) {
            (speech: dependencies.speechIsDownloaded(), qwen: dependencies.qwenIsDownloaded())
        }.value

        needsDownload = !availability.speech || !availability.qwen
        if !needsDownload {
            modelState = .ready
            return
        }
        do {
            if !availability.speech {
                try await downloadModel(dependencies.speechModelName(), operation: dependencies.downloadSpeech)
            }

            if !availability.qwen {
                try await downloadModel("Qwen 3.5 (text processing)", operation: dependencies.downloadQwen)
            }

            needsDownload = false
            modelState = .ready
        } catch {
            if error is CancellationError || error.isNetworkCancellation {
                modelState = .error("Model download was interrupted. Check your connection and try again.")
            } else {
                modelState = .error(error.localizedDescription)
            }
        }
    }

    private func downloadModel(_ name: String, operation: DownloadOperation) async throws {
        let downloadID = UUID()
        lifecycle.send(.modelDownloadStarted(downloadID, name))
        defer { lifecycle.send(.modelDownloadFinished(downloadID)) }
        try await operation { [weak self] progress in
            let fraction = progress.fractionCompleted
            Task { @MainActor [weak self] in
                // Download libraries can deliver a final callback after returning or
                // failing. It must not hide an error, readiness, or the next model.
                self?.lifecycle.send(.modelDownloadProgress(downloadID, fraction))
            }
        }
    }

    nonisolated static func qwenModelIsDownloaded(
        config: CaptainsLogConfig = CaptainsLogConfig.load()
    ) -> Bool {
        guard let folder = config.qwenModelFolder,
              (try? URL(fileURLWithPath: folder).resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        else { return false }
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: folder),
              files.contains(where: { $0.hasSuffix(".gguf") })
        else { return false }
        return true
    }
}
