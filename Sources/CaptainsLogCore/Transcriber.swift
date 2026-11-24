import AVFoundation
import Foundation

/// Speech-to-text entry point: Voxtral through MLX (ADR-031).
public enum Transcriber {

    public typealias CommandOperation = @Sendable (
        _ audioPath: String,
        _ language: String?
    ) async throws -> String

    /// `onProgress` receives the share of audio transcribed so far, after each chunk.
    public static func transcribe(
        audioPath: String,
        language: String? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> String {
        try Task.checkCancellation()
        AppPerformanceTrace.mark("transcription-input-ready")
        let inputURL = URL(fileURLWithPath: audioPath)
        let readableURL = try await prepareAudio(inputURL)
        defer { if readableURL != inputURL { try? FileManager.default.removeItem(at: readableURL) } }
        let text = try await VoxtralTranscriber.transcribe(audioPath: readableURL.path, language: language,
                                                           spec: TranscriptionEngine.current().spec,
                                                           onProgress: onProgress)
        guard !text.isEmpty else { throw TranscriberError.noOutput }
        return text
    }

    /// AVAudioFile cannot open QuickTime containers. Keep the original recording and
    /// export only the temporary transcription input.
    static func prepareAudio(_ input: URL) async throws -> URL {
        guard ["mov", "qt", "qta"].contains(input.pathExtension.lowercased()) else { return input }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("CaptainsLog-\(UUID().uuidString).m4a")
        let asset = AVURLAsset(url: input)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: input.path])
        }
        do {
            try await exporter.export(to: output, as: .m4a)
            return output
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
    }

    /// Runs the input validation, transcription, and output part of the transcribe CLI command with injectable inference.
    public static func runCommand(
        inputPath: String,
        outputPath: String? = nil,
        language: String? = nil,
        operation: CommandOperation
    ) async throws -> String {
        let resolvedOutputPath = outputPath ?? defaultOutputPath(for: inputPath)
        try FileSystemGuard.requireFreeSpaceForTranscription(paths: [
            resolvedOutputPath,
            CaptainsLogConfig.configURL.path,
            NSTemporaryDirectory(),
        ])
        let transcript = try await operation(inputPath, language)
        try FileSystemGuard.writeText(transcript, to: resolvedOutputPath)
        print("Transcript saved to \(resolvedOutputPath)")
        return transcript
    }

    private static func defaultOutputPath(for inputPath: String) -> String {
        let url = URL(fileURLWithPath: inputPath)
        return url.deletingPathExtension().appendingPathExtension("md").path
    }

    enum TranscriberError: LocalizedError {
        case noOutput

        var errorDescription: String? {
            switch self {
            case .noOutput: return "Voxtral produced no transcript for the given audio."
            }
        }
    }
}
