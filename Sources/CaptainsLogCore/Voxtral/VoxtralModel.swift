import Foundation
import MLX
import MLXFast
import MLXNN

// Port of mlx-voxtral 0.0.6 (MIT, Anchen Li, github.com/mzbac/mlx.voxtral):
// a Whisper-style audio encoder, a projector and a Llama language model.

struct VoxtralConfig {
    struct Audio { let hiddenSize, intermediateSize, heads, layers, melBins, maxPositions: Int }
    struct Text { let hiddenSize, intermediateSize, heads, kvHeads, headDim, layers, vocabSize: Int; let ropeTheta, rmsEps: Float }
    let audio: Audio
    let text: Text
    let audioTokenID: Int
    let quantization: (groupSize: Int, bits: Int)?

    init(url: URL) throws {
        guard let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any],
              let a = json["audio_config"] as? [String: Any], let t = json["text_config"] as? [String: Any] else {
            throw VoxtralError.invalidModel("config.json lacks audio_config or text_config")
        }
        func int(_ d: [String: Any], _ k: String) throws -> Int {
            guard let v = d[k] as? Int else { throw VoxtralError.invalidModel("missing \(k)") }
            return v
        }
        audio = Audio(hiddenSize: try int(a, "hidden_size"), intermediateSize: try int(a, "intermediate_size"),
                      heads: try int(a, "num_attention_heads"), layers: try int(a, "num_hidden_layers"),
                      melBins: try int(a, "num_mel_bins"), maxPositions: try int(a, "max_source_positions"))
        let hidden = try int(t, "hidden_size"), heads = try int(t, "num_attention_heads")
        text = Text(hiddenSize: hidden, intermediateSize: try int(t, "intermediate_size"), heads: heads,
                    kvHeads: try int(t, "num_key_value_heads"), headDim: (t["head_dim"] as? Int) ?? hidden / heads,
                    layers: try int(t, "num_hidden_layers"), vocabSize: try int(t, "vocab_size"),
                    ropeTheta: Float((t["rope_theta"] as? Double) ?? 1_000_000), rmsEps: Float((t["rms_norm_eps"] as? Double) ?? 1e-5))
        audioTokenID = (json["audio_token_id"] as? Int) ?? 24
        if let q = json["quantization"] as? [String: Any], let g = q["group_size"] as? Int, let b = q["bits"] as? Int {
            quantization = (g, b)
        } else {
            quantization = nil
        }
    }
}

// MARK: Audio encoder

final class EncoderAttention: Module {
    let heads: Int
    let scale: Float
    @ModuleInfo(key: "q_proj") var qProj: Linear
    @ModuleInfo(key: "k_proj") var kProj: Linear
    @ModuleInfo(key: "v_proj") var vProj: Linear
    @ModuleInfo(key: "out_proj") var outProj: Linear

    init(dim: Int, heads: Int) {
        self.heads = heads
        scale = pow(Float(dim / heads), -0.5)
        _qProj.wrappedValue = Linear(dim, dim, bias: true)
        _kProj.wrappedValue = Linear(dim, dim, bias: false)
        _vProj.wrappedValue = Linear(dim, dim, bias: true)
        _outProj.wrappedValue = Linear(dim, dim, bias: true)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let (b, l, d) = (x.dim(0), x.dim(1), x.dim(2))
        func heads(_ t: MLXArray) -> MLXArray { t.reshaped(b, l, self.heads, -1).transposed(0, 2, 1, 3) }
        let out = MLXFast.scaledDotProductAttention(queries: heads(qProj(x)), keys: heads(kProj(x)), values: heads(vProj(x)),
                                                    scale: scale, mask: .none)
        return outProj(out.transposed(0, 2, 1, 3).reshaped(b, l, d))
    }
}

final class EncoderLayer: Module {
    @ModuleInfo(key: "self_attn") var selfAttn: EncoderAttention
    @ModuleInfo(key: "self_attn_layer_norm") var attnNorm: LayerNorm
    @ModuleInfo(key: "fc1") var fc1: Linear
    @ModuleInfo(key: "fc2") var fc2: Linear
    @ModuleInfo(key: "final_layer_norm") var finalNorm: LayerNorm

    init(_ c: VoxtralConfig.Audio) {
        _selfAttn.wrappedValue = EncoderAttention(dim: c.hiddenSize, heads: c.heads)
        _attnNorm.wrappedValue = LayerNorm(dimensions: c.hiddenSize)
        _fc1.wrappedValue = Linear(c.hiddenSize, c.intermediateSize)
        _fc2.wrappedValue = Linear(c.intermediateSize, c.hiddenSize)
        _finalNorm.wrappedValue = LayerNorm(dimensions: c.hiddenSize)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let h = x + selfAttn(attnNorm(x))
        return h + fc2(gelu(fc1(finalNorm(h))))
    }
}

final class AudioEncoder: Module {
    @ModuleInfo(key: "conv1") var conv1: Conv1d
    @ModuleInfo(key: "conv2") var conv2: Conv1d
    @ModuleInfo(key: "embed_positions") var positions: Embedding
    @ModuleInfo(key: "layers") var layers: [EncoderLayer]
    @ModuleInfo(key: "layer_norm") var norm: LayerNorm

    init(_ c: VoxtralConfig.Audio) {
        _conv1.wrappedValue = Conv1d(inputChannels: c.melBins, outputChannels: c.hiddenSize, kernelSize: 3, padding: 1)
        _conv2.wrappedValue = Conv1d(inputChannels: c.hiddenSize, outputChannels: c.hiddenSize, kernelSize: 3, stride: 2, padding: 1)
        _positions.wrappedValue = Embedding(embeddingCount: c.maxPositions, dimensions: c.hiddenSize)
        _layers.wrappedValue = (0..<c.layers).map { _ in EncoderLayer(c) }
        _norm.wrappedValue = LayerNorm(dimensions: c.hiddenSize)
    }

    /// `features`: `[1, mels, frames]` → `[1, frames / 2, hidden]`.
    func callAsFunction(_ features: MLXArray) -> MLXArray {
        var h = gelu(conv1(features.transposed(0, 2, 1)))
        h = gelu(conv2(h))
        h = h + positions.weight[0 ..< h.dim(1)]
        for layer in layers { h = layer(h) }
        return norm(h)
    }
}

final class Projector: Module {
    @ModuleInfo(key: "linear_1") var linear1: Linear
    @ModuleInfo(key: "linear_2") var linear2: Linear

    init(inputSize: Int, hiddenSize: Int) {
        _linear1.wrappedValue = Linear(inputSize, hiddenSize, bias: false)
        _linear2.wrappedValue = Linear(hiddenSize, hiddenSize, bias: false)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray { linear2(gelu(linear1(x))) }
}

// MARK: Language model

final class KVCache {
    private(set) var keys: MLXArray?
    private(set) var values: MLXArray?
    private(set) var offset = 0
    private let step = 256

    func update(keys k: MLXArray, values v: MLXArray) -> (MLXArray, MLXArray) {
        let count = k.dim(2)
        if keys == nil || offset + count > keys!.dim(2) {
            let capacity = ((offset + count + step - 1) / step) * step
            let shapeK = [k.dim(0), k.dim(1), capacity, k.dim(3)], shapeV = [v.dim(0), v.dim(1), capacity, v.dim(3)]
            let newK = MLXArray.zeros(shapeK, dtype: k.dtype), newV = MLXArray.zeros(shapeV, dtype: v.dtype)
            if let oldK = keys, let oldV = values, offset > 0 {
                newK[0..., 0..., 0 ..< offset, 0...] = oldK[0..., 0..., 0 ..< offset, 0...]
                newV[0..., 0..., 0 ..< offset, 0...] = oldV[0..., 0..., 0 ..< offset, 0...]
            }
            keys = newK; values = newV
        }
        keys![0..., 0..., offset ..< (offset + count), 0...] = k
        values![0..., 0..., offset ..< (offset + count), 0...] = v
        offset += count
        return (keys![0..., 0..., 0 ..< offset, 0...], values![0..., 0..., 0 ..< offset, 0...])
    }
}

final class TextAttention: Module {
    let heads, kvHeads, headDim: Int
    let scale: Float
    let ropeTheta: Float
    @ModuleInfo(key: "q_proj") var qProj: Linear
    @ModuleInfo(key: "k_proj") var kProj: Linear
    @ModuleInfo(key: "v_proj") var vProj: Linear
    @ModuleInfo(key: "o_proj") var oProj: Linear

    init(_ c: VoxtralConfig.Text) {
        heads = c.heads; kvHeads = c.kvHeads; headDim = c.headDim; ropeTheta = c.ropeTheta
        scale = pow(Float(c.headDim), -0.5)
        _qProj.wrappedValue = Linear(c.hiddenSize, c.heads * c.headDim, bias: false)
        _kProj.wrappedValue = Linear(c.hiddenSize, c.kvHeads * c.headDim, bias: false)
        _vProj.wrappedValue = Linear(c.hiddenSize, c.kvHeads * c.headDim, bias: false)
        _oProj.wrappedValue = Linear(c.heads * c.headDim, c.hiddenSize, bias: false)
    }

    func callAsFunction(_ x: MLXArray, cache: KVCache) -> MLXArray {
        let (b, l) = (x.dim(0), x.dim(1))
        var q = qProj(x).reshaped(b, l, heads, -1).transposed(0, 2, 1, 3)
        var k = kProj(x).reshaped(b, l, kvHeads, -1).transposed(0, 2, 1, 3)
        let v = vProj(x).reshaped(b, l, kvHeads, -1).transposed(0, 2, 1, 3)
        q = MLXFast.RoPE(q, dimensions: headDim, traditional: false, base: ropeTheta, scale: 1, offset: cache.offset)
        k = MLXFast.RoPE(k, dimensions: headDim, traditional: false, base: ropeTheta, scale: 1, offset: cache.offset)
        let (keys, values) = cache.update(keys: k, values: v)
        let out = MLXFast.scaledDotProductAttention(queries: q, keys: keys, values: values, scale: scale,
                                                    mask: l > 1 ? .causal : .none)
        return oProj(out.transposed(0, 2, 1, 3).reshaped(b, l, -1))
    }
}

final class TextLayer: Module {
    @ModuleInfo(key: "self_attn") var selfAttn: TextAttention
    @ModuleInfo(key: "mlp") var mlp: TextMLP
    @ModuleInfo(key: "input_layernorm") var inputNorm: RMSNorm
    @ModuleInfo(key: "post_attention_layernorm") var postNorm: RMSNorm

    init(_ c: VoxtralConfig.Text) {
        _selfAttn.wrappedValue = TextAttention(c)
        _mlp.wrappedValue = TextMLP(c)
        _inputNorm.wrappedValue = RMSNorm(dimensions: c.hiddenSize, eps: c.rmsEps)
        _postNorm.wrappedValue = RMSNorm(dimensions: c.hiddenSize, eps: c.rmsEps)
    }

    func callAsFunction(_ x: MLXArray, cache: KVCache) -> MLXArray {
        let h = x + selfAttn(inputNorm(x), cache: cache)
        return h + mlp(postNorm(h))
    }
}

final class TextMLP: Module {
    @ModuleInfo(key: "gate_proj") var gate: Linear
    @ModuleInfo(key: "up_proj") var up: Linear
    @ModuleInfo(key: "down_proj") var down: Linear

    init(_ c: VoxtralConfig.Text) {
        _gate.wrappedValue = Linear(c.hiddenSize, c.intermediateSize, bias: false)
        _up.wrappedValue = Linear(c.hiddenSize, c.intermediateSize, bias: false)
        _down.wrappedValue = Linear(c.intermediateSize, c.hiddenSize, bias: false)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray { down(silu(gate(x)) * up(x)) }
}

final class TextModel: Module {
    @ModuleInfo(key: "embed_tokens") var embedTokens: Embedding
    @ModuleInfo(key: "layers") var layers: [TextLayer]
    @ModuleInfo(key: "norm") var norm: RMSNorm

    init(_ c: VoxtralConfig.Text) {
        _embedTokens.wrappedValue = Embedding(embeddingCount: c.vocabSize, dimensions: c.hiddenSize)
        _layers.wrappedValue = (0..<c.layers).map { _ in TextLayer(c) }
        _norm.wrappedValue = RMSNorm(dimensions: c.hiddenSize, eps: c.rmsEps)
    }

    func callAsFunction(_ embeddings: MLXArray, caches: [KVCache]) -> MLXArray {
        var h = embeddings
        for (layer, cache) in zip(layers, caches) { h = layer(h, cache: cache) }
        return norm(h)
    }
}

// MARK: Full model

final class VoxtralModel: Module {
    let config: VoxtralConfig
    @ModuleInfo(key: "audio_tower") var audioTower: AudioEncoder
    @ModuleInfo(key: "multi_modal_projector") var projector: Projector
    @ModuleInfo(key: "language_model") var languageModel: TextModel
    @ModuleInfo(key: "lm_head") var lmHead: Linear

    init(_ config: VoxtralConfig) {
        self.config = config
        _audioTower.wrappedValue = AudioEncoder(config.audio)
        _projector.wrappedValue = Projector(inputSize: config.audio.intermediateSize, hiddenSize: config.text.hiddenSize)
        _languageModel.wrappedValue = TextModel(config.text)
        _lmHead.wrappedValue = Linear(config.text.hiddenSize, config.text.vocabSize, bias: false)
    }

    /// Loads a converted MLX checkpoint (config.json + *.safetensors).
    static func load(directory: URL) throws -> VoxtralModel {
        let config = try VoxtralConfig(url: directory.appendingPathComponent("config.json"))
        let model = VoxtralModel(config)
        if let q = config.quantization {
            quantize(model: model, groupSize: q.groupSize, bits: q.bits) { path, _ in
                path.hasPrefix("language_model") || path == "lm_head"
            }
        }
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "safetensors" && !$0.lastPathComponent.hasPrefix("consolidated") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { throw VoxtralError.invalidModel("no safetensors in \(directory.path)") }
        var weights: [String: MLXArray] = [:]
        for file in files {
            for (key, value) in try loadArrays(url: file) where !key.hasPrefix("embed_tokens.") {
                weights[key] = value  // top-level embed_tokens duplicates language_model.embed_tokens
            }
        }
        try model.update(parameters: ModuleParameters.unflattened(weights), verify: [.all])
        eval(model)
        return model
    }

    /// Audio embeddings for every 30-second window, `[windows * 375, hidden]`.
    func audioEmbeddings(_ features: MLXArray) -> MLXArray {
        let windows = (0..<features.dim(0)).map { i -> MLXArray in
            let encoded = audioTower(features[i ..< (i + 1)])
            return projector(encoded.reshaped(-1, config.audio.intermediateSize))
        }
        return concatenated(windows, axis: 0)
    }

    /// Greedy decoding as in the reference (repetition penalty 1.0).
    func generate(promptIDs: [Int], features: MLXArray, maxNewTokens: Int,
                  stopTokens: Set<Int> = [2, 4, 11], shouldStop: () -> Bool = { false }) -> [Int] {
        let ids = MLXArray(promptIDs.map(Int32.init)).reshaped(1, -1)
        var embeddings = languageModel.embedTokens(ids)
        let audio = audioEmbeddings(features)
        if embeddings.dtype != audio.dtype { embeddings = embeddings.asType(audio.dtype) }
        let audioPositions = promptIDs.indices.filter { promptIDs[$0] == config.audioTokenID }
        if !audioPositions.isEmpty {
            precondition(audioPositions.count == audio.dim(0), "audio token count must match the audio windows")
            let first = audioPositions[0]
            embeddings[0..., first ..< (first + audioPositions.count), 0...] = audio.expandedDimensions(axis: 0)
        }
        let caches = languageModel.layers.map { _ in KVCache() }
        var logits = lmHead(languageModel(embeddings, caches: caches)[0..., -1, 0...])
        var output: [Int] = []
        var repeats = 0
        for _ in 0..<maxNewTokens {
            let token = logits.argMax(axis: -1).item(Int.self)
            output.append(token)
            if stopTokens.contains(token) || shouldStop() { break }
            repeats = output.count > 1 && output[output.count - 2] == token ? repeats + 1 : 0
            if repeats >= 10 { break }
            let next = languageModel.embedTokens(MLXArray([Int32(token)]).reshaped(1, 1))
            logits = lmHead(languageModel(next, caches: caches)[0..., -1, 0...])
        }
        return output
    }
}
