import Foundation

/// Mistral's Tekken tokenizer (`tekken.json`): regex pre-tokenization followed by
/// byte-level BPE. Normal token ids are offset by the number of special tokens.
public struct TekkenTokenizer: Sendable {
    public let numSpecialTokens: Int
    private let ranks: [Data: Int]
    private let tokenBytes: [Data]
    private let specialTokens: [Int: String]
    private let pattern: NSRegularExpression

    public init(url: URL) throws {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
        guard let config = json["config"] as? [String: Any],
              let regex = config["pattern"] as? String,
              let vocab = json["vocab"] as? [[String: Any]],
              let specials = json["special_tokens"] as? [[String: Any]] else {
            throw VoxtralError.invalidModel("tekken.json is missing config, vocab or special tokens")
        }
        let numSpecial = config["default_num_special_tokens"] as? Int ?? specials.count
        let vocabSize = config["default_vocab_size"] as? Int ?? (vocab.count + numSpecial)
        let usable = min(vocab.count, vocabSize - numSpecial)
        var ranks = [Data: Int](minimumCapacity: usable)
        var bytes = [Data](repeating: Data(), count: usable)
        for entry in vocab.prefix(usable) {
            guard let rank = entry["rank"] as? Int, let encoded = entry["token_bytes"] as? String,
                  let data = Data(base64Encoded: encoded), rank < usable else { continue }
            ranks[data] = rank
            bytes[rank] = data
        }
        var specialMap: [Int: String] = [:]
        for entry in specials {
            if let rank = entry["rank"] as? Int, let text = entry["token_str"] as? String { specialMap[rank] = text }
        }
        self.numSpecialTokens = numSpecial
        self.ranks = ranks
        self.tokenBytes = bytes
        self.specialTokens = specialMap
        self.pattern = try NSRegularExpression(pattern: regex)
    }

    /// The id of a control token such as `[INST]`.
    public func specialTokenID(_ text: String) -> Int? {
        specialTokens.first { $0.value == text }?.key
    }

    /// Encodes plain text without adding special tokens.
    public func encode(_ text: String) -> [Int] {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var ids: [Int] = []
        for match in pattern.matches(in: text, range: range) {
            guard let pieceRange = Range(match.range, in: text) else { continue }
            let piece = Data(text[pieceRange].utf8)
            if let rank = ranks[piece] {
                ids.append(rank + numSpecialTokens)
            } else {
                ids.append(contentsOf: bytePairEncode(piece).map { $0 + numSpecialTokens })
            }
        }
        return ids
    }

    /// Decodes token ids; control tokens are skipped.
    public func decode(_ ids: [Int]) -> String {
        var data = Data()
        for id in ids where id >= numSpecialTokens {
            let rank = id - numSpecialTokens
            if rank < tokenBytes.count { data.append(tokenBytes[rank]) }
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// tiktoken's merge loop: repeatedly join the adjacent pair with the lowest rank.
    private func bytePairEncode(_ piece: Data) -> [Int] {
        let bytes = [UInt8](piece)
        var parts = bytes.map { Data([$0]) }
        while parts.count > 1 {
            var best: (index: Int, rank: Int)?
            for i in 0..<(parts.count - 1) {
                if let rank = ranks[parts[i] + parts[i + 1]], rank < (best?.rank ?? Int.max) {
                    best = (i, rank)
                }
            }
            guard let merge = best else { break }
            parts[merge.index] = parts[merge.index] + parts[merge.index + 1]
            parts.remove(at: merge.index + 1)
        }
        return parts.compactMap { ranks[$0] }
    }
}

public enum VoxtralError: Error, LocalizedError {
    case invalidModel(String)
    case modelInUse(String)
    case missingMetalLibrary(String)
    case audio(String)

    public var errorDescription: String? {
        switch self {
        case .invalidModel(let detail): return "Invalid Voxtral model: \(detail)"
        case .modelInUse(let label): return "\(label) is in use. Switch to the other model before deleting it."
        case .missingMetalLibrary(let detail): return "MLX GPU library not found: \(detail)"
        case .audio(let detail): return "Audio could not be prepared for Voxtral: \(detail)"
        }
    }
}
