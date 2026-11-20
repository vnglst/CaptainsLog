import AVFoundation
import Foundation

struct RecorderAudioFormat: Sendable {
    let sampleRate: Double
    let channelCount: UInt32
}

final class RecorderAudioBuffer: @unchecked Sendable {
    let frameLength: Int
    let rootMeanSquare: Float?
    let nativeBuffer: AVAudioPCMBuffer?

    init(frameLength: Int, rootMeanSquare: Float?, nativeBuffer: AVAudioPCMBuffer? = nil) {
        self.frameLength = frameLength
        self.rootMeanSquare = rootMeanSquare
        self.nativeBuffer = nativeBuffer
    }
}

protocol RecorderAudioEngine: AnyObject, Sendable {
    var inputFormat: RecorderAudioFormat { get }
    func installTap(
        bufferSize: UInt32,
        handler: @escaping @Sendable (RecorderAudioBuffer) -> Void
    ) throws
    func start() throws
    func stop()
    func removeTap()
}

protocol RecorderAudioWriter: AnyObject, Sendable {
    func write(from buffer: RecorderAudioBuffer) throws
    func finish()
}

extension RecorderAudioWriter { func finish() {} }

struct RecorderOperations: Sendable {
    var listInputDevices: @Sendable () -> [AudioDevice]
    var makeEngine: @Sendable (AudioDevice?) throws -> any RecorderAudioEngine
    var makeWriter: @Sendable (URL, RecorderAudioFormat) throws -> any RecorderAudioWriter
    var waitForManualStop: @Sendable (TimeInterval?) async -> Void
    // Voxtral transcribes after recording; only Whisper can work on finished chunks.
    var makeEarlyTranscription: @Sendable () -> RecordingTranscription? = {
        TranscriptionEngine.current().supportsEarlyTranscription ? try? RecordingTranscription() : nil
    }
}

private final class RecorderErrorBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storedError: Error?

    var value: Error? {
        get { lock.withLock { storedError } }
        set { lock.withLock { storedError = newValue } }
    }
}

private let recorderCaptureLifecycle = NativeInferenceLifecycle()

extension Recorder {
    /// Reject new capture and wait until the audio writer has finalized its file.
    public static func stopCaptureAndWait() async {
        await recorderCaptureLifecycle.stopAndWait()
    }

    static func record(
        to url: URL,
        duration: TimeInterval?,
        deviceUID: String?,
        stopTrigger: AsyncStream<Void>?,
        levelCallback: (@Sendable (Float) -> Void)?,
        isPaused: @Sendable @escaping () -> Bool,
        earlyTranscription: Bool = false,
        operations: RecorderOperations
    ) async throws {
        try Task.checkCancellation()
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let selectedDevice = deviceUID.flatMap { uid in
            operations.listInputDevices().first { $0.uid == uid }
        }
        let engine = try operations.makeEngine(selectedDevice)
        await RecordingTranscription.discard(url.path)
        try recorderCaptureLifecycle.beginOperation(onlyIfIdle: true)
        let writer: any RecorderAudioWriter
        do { writer = try operations.makeWriter(url, engine.inputFormat) }
        catch { recorderCaptureLifecycle.endOperation(); throw error }
        var captureClosed = false
        func closeCapture() {
            guard !captureClosed else { return }
            writer.finish()
            recorderCaptureLifecycle.endOperation()
            captureClosed = true
        }
        defer { closeCapture() }
        // Only a caller that owns follow-up processing may retain native work
        // after capture stops. Standalone recording must remain audio-only.
        let early = earlyTranscription ? operations.makeEarlyTranscription() : nil

        // The audio callback is finished after stopping the engine and removing the tap.
        let tapError = RecorderErrorBox()
        do {
            try engine.installTap(bufferSize: 4096) { buffer in
                guard !isPaused() else { return }
                do {
                    try writer.write(from: buffer)
                    early?.append(buffer)
                }
                catch { tapError.value = error }

                if let levelCallback, let rms = buffer.rootMeanSquare {
                    levelCallback(rms)
                }
            }
        } catch {
            engine.stop()
            engine.removeTap()
            closeCapture()
            await early?.finish(audioPath: url.path, cancelled: true)
            throw error
        }

        do {
            try engine.start()
        } catch {
            engine.stop()
            engine.removeTap()
            closeCapture()
            await early?.finish(audioPath: url.path, cancelled: true)
            throw Recorder.RecorderError.engineStartFailed(error)
        }

        if stopTrigger == nil {
            if let duration {
                print("Recording for \(Int(duration))s... (Ctrl+C to stop early)")
            } else {
                print("Recording... (Ctrl+C to stop)")
            }
        }

        if let stopTrigger {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                Task {
                    for await _ in stopTrigger {
                        continuation.resume()
                        return
                    }
                    continuation.resume()
                }
            }
        } else {
            await operations.waitForManualStop(duration)
        }

        engine.stop()
        engine.removeTap()

        closeCapture()
        AppPerformanceTrace.mark("recording-capture-stopped")
        await early?.finish(audioPath: url.path, cancelled: Task.isCancelled || tapError.value != nil)
        AppPerformanceTrace.mark("recording-tail-handed-off")
        if let error = tapError.value { throw error }
        if stopTrigger == nil { print("Saved to \(url.path)") }
    }
}
