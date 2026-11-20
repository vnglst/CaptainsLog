import AVFoundation
import Foundation
import MLX
import MLXFFT

/// Whisper-style log-mel features as computed by the mlx-voxtral reference:
/// 16 kHz audio padded to whole 30-second windows, one spectrogram with a global
/// maximum, then split into windows of 3,000 frames.
enum VoxtralAudio {
    static let sampleRate = 16_000
    static let fftSize = 400
    static let hopLength = 160
    static let melBins = 128
    static let windowSeconds = 30
    static let framesPerWindow = windowSeconds * sampleRate / hopLength
    static let audioTokensPerWindow = 375

    /// Decodes any AVFoundation-readable file to 16 kHz mono samples.
    static func loadSamples(url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(sampleRate),
                                         channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: file.processingFormat, to: target) else {
            throw VoxtralError.audio("unsupported format in \(url.lastPathComponent)")
        }
        let chunk: AVAudioFrameCount = 65_536
        var samples: [Float] = []
        samples.reserveCapacity(Int(Double(file.length) * Double(sampleRate) / file.processingFormat.sampleRate) + 1)
        var finished = false
        while !finished {
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: chunk) else { break }
            var error: NSError?
            var readError: Error?
            let status = converter.convert(to: out, error: &error) { _, inputStatus in
                // AVAudioFile throws when reading past the end, so the end is detected by position.
                guard file.framePosition < file.length,
                      let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunk) else {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                do { try file.read(into: input) } catch {
                    // A damaged file must fail, not silently end the transcript early.
                    readError = error
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                guard input.frameLength > 0 else { inputStatus.pointee = .endOfStream; return nil }
                inputStatus.pointee = .haveData
                return input
            }
            if let readError { throw VoxtralError.audio("could not read \(url.lastPathComponent): \(readError.localizedDescription)") }
            if let error { throw VoxtralError.audio(error.localizedDescription) }
            if let data = out.floatChannelData, out.frameLength > 0 {
                samples.append(contentsOf: UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
            }
            finished = status == .endOfStream || status == .error || out.frameLength == 0
        }
        return samples
    }

    /// Returns features shaped `[windows, 128, 3000]`.
    static func features(samples: [Float]) -> MLXArray {
        let windowSamples = windowSeconds * sampleRate
        let windows = max(1, Int((Double(samples.count) / Double(windowSamples)).rounded(.up)))
        var padded = samples
        padded.append(contentsOf: [Float](repeating: 0, count: windows * windowSamples - samples.count))

        // Centre the frames with reflection padding of half the FFT size.
        let half = fftSize / 2
        var signal = [Float]()
        signal.reserveCapacity(padded.count + fftSize)
        signal.append(contentsOf: padded[1...half].reversed())
        signal.append(contentsOf: padded)
        signal.append(contentsOf: padded[(padded.count - half - 1)...(padded.count - 2)].reversed())

        let frameCount = (signal.count - fftSize) / hopLength + 1
        let x = MLXArray(signal)
        let frames = asStrided(x, [frameCount, fftSize], strides: [hopLength, 1])
        let windowed = frames * MLXArray(hann)
        let spectrum = MLXFFT.rfft(windowed, axis: -1)[0 ..< (frameCount - 1)]
        let power = square(abs(spectrum))
        let filters = MLXArray(melFilters, [melBins, fftSize / 2 + 1])
        let mel = matmul(power, filters.transposed())
        var logSpec = log10(maximum(mel, MLXArray(Float(1e-10))))
        logSpec = maximum(logSpec, logSpec.max() - 8.0)
        logSpec = (logSpec + 4.0) / 4.0
        // [frames, mels] → [windows, mels, framesPerWindow]
        return logSpec.transposed().reshaped(melBins, windows, framesPerWindow).transposed(1, 0, 2)
    }

    /// Periodic Hann window, as `np.hanning(n + 1)[:-1]`.
    static let hann: [Float] = (0..<fftSize).map { n in
        Float(0.5 - 0.5 * cos(2 * Double.pi * Double(n) / Double(fftSize)))
    }

    /// Slaney-scale mel filters with Slaney normalization, 0–8 kHz.
    static let melFilters: [Float] = {
        func hzToMel(_ f: Double) -> Double { f >= 1000 ? 15 + log(f / 1000) * (27 / log(6.4)) : 3 * f / 200 }
        func melToHz(_ m: Double) -> Double { m >= 15 ? 1000 * exp(log(6.4) / 27 * (m - 15)) : 200 * m / 3 }
        let bins = fftSize / 2 + 1
        let low = hzToMel(0), high = hzToMel(8000)
        let hz = (0..<(melBins + 2)).map { melToHz(low + (high - low) * Double($0) / Double(melBins + 1)) }
        let fftFreqs = (0..<bins).map { Double(sampleRate) / 2 * Double($0) / Double(bins - 1) }
        var filters = [Float](repeating: 0, count: melBins * bins)
        for i in 0..<melBins {
            let enorm = 2 / (hz[i + 2] - hz[i])
            for j in 0..<bins {
                let rising = min(1, max(0, (fftFreqs[j] - hz[i]) / (hz[i + 1] - hz[i])))
                let falling = min(1, max(0, (hz[i + 2] - fftFreqs[j]) / (hz[i + 2] - hz[i + 1])))
                filters[i * bins + j] = Float(rising * falling * enorm)
            }
        }
        return filters
    }()
}
