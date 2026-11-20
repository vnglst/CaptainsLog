import Foundation
import MLX

/// Compares each Voxtral stage with golden data produced by the Python reference.
public enum VoxtralParity {
    public static func run(model: URL, golden: URL, audio: URL, instruction: String) throws -> Bool {
        guard let json = try JSONSerialization.jsonObject(with: Data(contentsOf: golden.appendingPathComponent("golden.json"))) as? [String: Any] else {
            throw VoxtralError.invalidModel("golden.json unreadable")
        }
        let reference = try loadArrays(url: golden.appendingPathComponent("golden.safetensors"))
        var ok = true
        func report(_ name: String, _ pass: Bool, _ detail: String) {
            ok = ok && pass
            print("\(pass ? "PASS" : "FAIL") \(name): \(detail)")
        }
        func maxDiff(_ a: MLXArray, _ b: MLXArray) -> Float {
            abs(a.asType(.float32) - b.asType(.float32)).max().item(Float.self)
        }

        let tokenizer = try TekkenTokenizer(url: model.appendingPathComponent("tekken.json"))
        for (text, expected) in (json["encode_samples"] as? [String: [Int]]) ?? [:] {
            let got = tokenizer.encode(text)
            report("encode \(text.debugDescription)", got == expected, got == expected ? "\(got.count) tokens" : "got \(got) expected \(expected)")
        }

        let samples = try VoxtralAudio.loadSamples(url: audio)
        let features = VoxtralAudio.features(samples: samples)
        let melDiff = maxDiff(features, reference["mel"]!)
        report("mel features", features.shape == reference["mel"]!.shape && melDiff < 1e-3, "shape \(features.shape), max |Δ| \(melDiff)")

        let engine = try VoxtralEngine(directory: model)
        let ids = engine.chatPromptIDs(audioWindows: features.dim(0), instruction: instruction)
        let expectedIDs = json["chat_ids"] as? [Int] ?? []
        report("chat prompt ids", ids == expectedIDs, "\(ids.count) vs \(expectedIDs.count)")
        let transcribeIDs = engine.transcriptionPromptIDs(audioWindows: features.dim(0), language: "nl")
        report("transcription prompt ids", transcribeIDs == (json["transcribe_ids"] as? [Int] ?? []), "\(transcribeIDs.count) tokens")

        // Compare with the reference features so later stages are tested in isolation.
        let refFeatures = reference["mel"]!
        let enc = engine.encoderOutput(refFeatures[0 ..< 1])[0]
        let encDiff = maxDiff(enc, reference["enc0"]!)
        report("encoder window 0", encDiff < 0.1, "max |Δ| \(encDiff), scale \(abs(reference["enc0"]!).max().item(Float.self))")
        let embeds = engine.audioEmbeddings(refFeatures)
        let embDiff = maxDiff(embeds, reference["audio_embeds"]!)
        report("audio embeddings", embDiff < 0.1, "max |Δ| \(embDiff), scale \(abs(reference["audio_embeds"]!).max().item(Float.self))")

        let generated = engine.generate(ids: expectedIDs, features: refFeatures, maxNewTokens: 400)
        let expectedGen = json["generated_ids"] as? [Int] ?? []
        let common = zip(generated, expectedGen).prefix { $0 == $1 }.count
        report("greedy tokens", generated == expectedGen, "\(common)/\(expectedGen.count) identical prefix, generated \(generated.count)")
        let text = engine.tokenizer.decode(generated)
        report("decoded text", text.trimmingCharacters(in: .whitespacesAndNewlines) == (json["generated_text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
               String(text.prefix(140)))
        return ok
    }
}
