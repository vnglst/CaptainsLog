import Foundation
import MLX

/// Loads a Voxtral checkpoint once and runs transcription requests on it.
public final class VoxtralEngine: @unchecked Sendable {
    let model: VoxtralModel
    public let tokenizer: TekkenTokenizer
    private let bos, inst, instEnd, audio, beginAudio, transcribe: Int

    public init(directory: URL) throws {
        try VoxtralRuntime.requireMetalLibrary()
        let tokenizer = try TekkenTokenizer(url: directory.appendingPathComponent("tekken.json"))
        let special = { (text: String) throws -> Int in
            guard let id = tokenizer.specialTokenID(text) else { throw VoxtralError.invalidModel("tokenizer lacks \(text)") }
            return id
        }
        self.tokenizer = tokenizer
        bos = try special("<s>"); inst = try special("[INST]"); instEnd = try special("[/INST]")
        audio = try special("[AUDIO]"); beginAudio = try special("[BEGIN_AUDIO]"); transcribe = try special("[TRANSCRIBE]")
        model = try VoxtralModel.load(directory: directory)
    }

    /// `<s>[INST][BEGIN_AUDIO][AUDIO]…{instruction}[/INST]`
    public func chatPromptIDs(audioWindows: Int, instruction: String) -> [Int] {
        [bos, inst, beginAudio] + [Int](repeating: audio, count: audioWindows * VoxtralAudio.audioTokensPerWindow)
            + tokenizer.encode(instruction) + [instEnd]
    }

    /// `<s>[INST][BEGIN_AUDIO][AUDIO]…[/INST]lang:xx[TRANSCRIBE]`; no language lets the model detect it.
    public func transcriptionPromptIDs(audioWindows: Int, language: String?) -> [Int] {
        [bos, inst, beginAudio] + [Int](repeating: audio, count: audioWindows * VoxtralAudio.audioTokensPerWindow)
            + [instEnd] + (language.map { tokenizer.encode("lang:\($0)") } ?? []) + [transcribe]
    }

    /// Runs one prompt over 16 kHz samples and returns the decoded text.
    public func run(samples: [Float], prompt: (Int) -> [Int], maxNewTokens: Int,
                    shouldStop: () -> Bool = { false }) -> String {
        let features = VoxtralAudio.features(samples: samples)
        let ids = prompt(features.dim(0))
        let generated = model.generate(promptIDs: ids, features: features, maxNewTokens: maxNewTokens, shouldStop: shouldStop)
        Memory.clearCache()
        return tokenizer.decode(generated).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Exposed for parity checks against the reference implementation.
    func features(samples: [Float]) -> MLXArray { VoxtralAudio.features(samples: samples) }
    func encoderOutput(_ window: MLXArray) -> MLXArray { model.audioTower(window) }
    func audioEmbeddings(_ features: MLXArray) -> MLXArray { model.audioEmbeddings(features) }
    func generate(ids: [Int], features: MLXArray, maxNewTokens: Int) -> [Int] {
        model.generate(promptIDs: ids, features: features, maxNewTokens: maxNewTokens)
    }
}

/// Locates the MLX GPU library before MLX would abort on a missing file.
public enum VoxtralRuntime {
    public static let metalLibraryName = "mlx.metallib"

    public static func requireMetalLibrary() throws {
        let candidates = [Bundle.main.executableURL?.deletingLastPathComponent(),
                          Bundle.main.resourceURL,
                          URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()]
            .compactMap { $0?.appendingPathComponent(metalLibraryName) }
        guard candidates.contains(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            throw VoxtralError.missingMetalLibrary("expected \(metalLibraryName) next to the executable; run `make build`")
        }
    }
}
