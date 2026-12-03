import AVFoundation
import CObjCException
import Foundation

public struct AudioDevice: Identifiable, Hashable, Sendable {
    public let id: AudioDeviceID
    public let name: String
    public let uid: String

    public init(id: AudioDeviceID, name: String, uid: String) {
        self.id = id
        self.name = name
        self.uid = uid
    }
}

private final class AVRecorderAudioEngine: RecorderAudioEngine, @unchecked Sendable {
    private let engine: AVAudioEngine

    init(engine: AVAudioEngine) {
        self.engine = engine
    }

    // The hardware side of the input node. After switching to another device
    // (e.g. AirPods in headset mode at 16 or 24 kHz) the node's output format can
    // still report the previous device, and a tap with that format raises an
    // Objective-C exception that Swift cannot catch.
    private var hardwareFormat: AVAudioFormat { engine.inputNode.inputFormat(forBus: 0) }

    var inputFormat: RecorderAudioFormat {
        let format = hardwareFormat
        return RecorderAudioFormat(sampleRate: format.sampleRate, channelCount: format.channelCount)
    }

    func installTap(
        bufferSize: UInt32,
        handler: @escaping @Sendable (RecorderAudioBuffer) -> Void
    ) throws {
        let inputNode = engine.inputNode
        let format = hardwareFormat
        var exception: NSError?
        let installed = CLCatchObjCException({
            inputNode.installTap(onBus: 0, bufferSize: bufferSize, format: format) { buffer, _ in
                let frames = Int(buffer.frameLength)
                var rms: Float?
                if let data = buffer.floatChannelData?[0], frames > 0 {
                    rms = AudioLevel.rootMeanSquare(
                        of: UnsafeBufferPointer(start: data, count: frames)
                    )
                }
                handler(RecorderAudioBuffer(
                    frameLength: frames,
                    rootMeanSquare: rms,
                    nativeBuffer: buffer
                ))
            }
        }, &exception)
        if !installed {
            throw Recorder.RecorderError.tapRejected(exception?.localizedDescription ?? "unknown reason")
        }
    }

    func start() throws { try engine.start() }
    func stop() { engine.stop() }
    func removeTap() { engine.inputNode.removeTap(onBus: 0) }
}

private final class AVRecorderAudioWriter: RecorderAudioWriter, @unchecked Sendable {
    private var file: AVAudioFile?

    init(file: AVAudioFile) { self.file = file }

    func write(from buffer: RecorderAudioBuffer) throws {
        guard let nativeBuffer = buffer.nativeBuffer else {
            throw Recorder.RecorderError.missingNativeAudioBuffer
        }
        try file?.write(from: nativeBuffer)
    }

    func finish() { file = nil }
}

extension RecorderOperations {
    static let live = RecorderOperations(
        listInputDevices: { Recorder.listInputDevices() },
        makeEngine: { selectedDevice in
            #if DEBUG
            if let fixture = try FixtureRecordingEngine.configured() { return fixture }
            #endif
            let engine = AVAudioEngine()
            if let selectedDevice, let audioUnit = engine.inputNode.audioUnit {
                var deviceID = selectedDevice.id
                let status = AudioUnitSetProperty(
                    audioUnit,
                    kAudioOutputUnitProperty_CurrentDevice,
                    kAudioUnitScope_Global,
                    0,
                    &deviceID,
                    UInt32(MemoryLayout<AudioDeviceID>.size)
                )
                if status != noErr {
                    Logger.recorder.warning("Could not set input device (status \(status)), using default")
                } else {
                    // After a switch between devices with different sample rates (e.g.
                    // AirPods at 24 kHz back to the built-in mic at 48 kHz) the input chain
                    // keeps the old format until the graph is prepared again, and
                    // engine.start() then intermittently fails with -10868.
                    engine.prepare()
                }
            } else if selectedDevice != nil {
                Logger.recorder.warning("Audio unit unavailable, using default input device")
            }
            return AVRecorderAudioEngine(engine: engine)
        },
        makeWriter: { url, format in
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            return AVRecorderAudioWriter(file: try AVAudioFile(forWriting: url, settings: settings))
        },
        waitForManualStop: { duration in
            let stopSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
            signal(SIGINT, SIG_IGN)

            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                var resumed = false

                stopSource.setEventHandler {
                    guard !resumed else { return }
                    resumed = true
                    print("\nStopping recording...")
                    continuation.resume()
                }
                stopSource.resume()

                if let duration {
                    Task {
                        try? await Task.sleep(for: .seconds(duration))
                        guard !resumed else { return }
                        resumed = true
                        continuation.resume()
                    }
                }
            }

            stopSource.cancel()
            signal(SIGINT, SIG_DFL)
        }
    )
}

public enum Recorder {

    /// Calls `onChange` on the main queue when an audio device connects or
    /// disconnects, or when the system default input changes. The listener stays
    /// registered for the life of the process.
    public static func observeInputDeviceChanges(_ onChange: @escaping @Sendable () -> Void) {
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice] {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let status = AudioObjectAddPropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject), &address, .main
            ) { _, _ in onChange() }
            if status != noErr {
                Logger.recorder.warning("Could not observe audio device changes (status \(status))")
            }
        }
    }

    public static func listInputDevices() -> [AudioDevice] {
        var propSize: UInt32 = 0
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &propSize)
        let count = Int(propSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &propSize, &deviceIDs)

        var results: [AudioDevice] = []
        for deviceID in deviceIDs {
            var inputAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreamConfiguration,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var bufSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(deviceID, &inputAddress, 0, nil, &bufSize) == noErr,
                  Int(bufSize) >= MemoryLayout<AudioBufferList>.size
            else { continue }
            // Multi-stream devices need more than one AudioBuffer, so size the
            // allocation from the HAL rather than from AudioBufferList.
            let raw = UnsafeMutableRawPointer.allocate(
                byteCount: Int(bufSize), alignment: MemoryLayout<AudioBufferList>.alignment)
            defer { raw.deallocate() }
            let bufferList = raw.bindMemory(to: AudioBufferList.self, capacity: 1)
            guard AudioObjectGetPropertyData(deviceID, &inputAddress, 0, nil, &bufSize, bufferList) == noErr
            else { continue }
            let channelCount = UnsafeMutableAudioBufferListPointer(bufferList)
                .reduce(0) { $0 + Int($1.mNumberChannels) }
            guard channelCount > 0 else { continue }

            let name = getDeviceString(deviceID, selector: kAudioDevicePropertyDeviceNameCFString)
            let uid = getDeviceString(deviceID, selector: kAudioDevicePropertyDeviceUID)
            guard let name, let uid else { continue }

            results.append(AudioDevice(id: deviceID, name: name, uid: uid))
        }
        return results
    }

    public static func defaultInputDevice() -> AudioDevice? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        guard status == noErr else { return nil }
        return listInputDevices().first { $0.id == deviceID }
    }

    public static func record(
        to url: URL,
        duration: TimeInterval? = nil,
        deviceUID: String? = nil,
        stopTrigger: AsyncStream<Void>? = nil,
        levelCallback: (@Sendable (Float) -> Void)? = nil,
        isPaused: @Sendable @escaping () -> Bool = { false }
    ) async throws {
        try await record(
            to: url,
            duration: duration,
            deviceUID: deviceUID,
            stopTrigger: stopTrigger,
            levelCallback: levelCallback,
            isPaused: isPaused,
            operations: .live
        )
    }

    private static func getDeviceString(
        _ deviceID: AudioDeviceID, selector: AudioObjectPropertySelector
    ) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value)
        guard status == noErr, let cf = value?.takeRetainedValue() else { return nil }
        return cf as String
    }

    public static func defaultOutputPath() -> String {
        "\(DateStamp.string(format: "yyyy-MM-dd-HHmm")).m4a"
    }

    public enum RecorderError: LocalizedError, ActivityDescribable {
        case engineStartFailed(Error)
        case missingNativeAudioBuffer
        case unsupportedInputFormat(sampleRate: Double, channelCount: UInt32)
        case tapRejected(String)

        /// Content-free detail for the activity log: the Core Audio cause and the
        /// rejected format, never a message or device name.
        public var activityFields: [ActivityLog.Field] {
            switch self {
            case .engineStartFailed(let underlying): return [("cause", .error(underlying))]
            case .unsupportedInputFormat(let sampleRate, let channelCount):
                return [("sample_rate", .int(Int(sampleRate))), ("channels", .int(Int(channelCount)))]
            case .missingNativeAudioBuffer, .tapRejected: return []
            }
        }

        public var errorDescription: String? {
            switch self {
            case .engineStartFailed(let underlying):
                return "Failed to start audio engine: \(underlying.localizedDescription)"
            case .missingNativeAudioBuffer:
                return "Audio buffer is unavailable to the native file writer."
            case .unsupportedInputFormat(let sampleRate, let channelCount):
                return "The input device reports an unusable audio format (\(Int(sampleRate)) Hz, \(channelCount) channels). Choose another input device."
            case .tapRejected(let reason):
                return "The input device could not be recorded (\(reason)). Choose another input device."
            }
        }
    }
}
