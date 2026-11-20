# usage: transcribe.py WAV_DIR OUT_DIR [NAMES_JSON MODE]   MODE: targets|all (names go in the undocumented <|startofcontext|> slot)
import sys, time, json, pathlib, torch, soundfile as sf
from transformers import AutoProcessor, CohereAsrForConditionalGeneration
wav_dir, out_dir = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]); out_dir.mkdir(parents=True, exist_ok=True)
names = None
if len(sys.argv) > 4:
    n = json.load(open(sys.argv[3])); names = n["targets"] + (n["distractors"] if sys.argv[4] == "all" else [])
langs = {"world-war-z": "en"}
mid = "CohereLabs/cohere-transcribe-03-2026"; t0 = time.time()
proc = AutoProcessor.from_pretrained(mid)
model = CohereAsrForConditionalGeneration.from_pretrained(mid, dtype=torch.bfloat16).to("mps").eval()
meta = {"model": mid, "device": "mps", "dtype": "bfloat16", "torch": torch.__version__, "names": names, "load_s": round(time.time() - t0, 2), "cases": {}}
ctx_id = proc.tokenizer.convert_tokens_to_ids("<|startofcontext|>")
for wav in sorted(wav_dir.glob("*.wav")):
    lang = langs.get(wav.stem, "nl")
    audio, sr = sf.read(wav, dtype="float32"); t = time.time()
    inputs = proc(audio, sampling_rate=16000, return_tensors="pt", language=lang)
    chunk_index = inputs.pop("audio_chunk_index", None)
    if names:
        ids = inputs["decoder_input_ids"][0].tolist(); k = ids.index(ctx_id) + 1
        ctx = proc.tokenizer(", ".join(names), add_special_tokens=False)["input_ids"]
        inputs["decoder_input_ids"] = torch.tensor([ids[:k] + ctx + ids[k:]] * inputs["decoder_input_ids"].shape[0])
        meta["context_tokens"] = len(ctx)
    inputs = inputs.to(model.device); inputs["input_features"] = inputs["input_features"].to(model.dtype)
    with torch.inference_mode():
        plen = inputs["decoder_input_ids"].shape[-1]
        out = model.generate(**inputs, max_new_tokens=min(512, 1024 - plen))
    out = out[:, plen:]
    texts = proc.decode(out, skip_special_tokens=True, audio_chunk_index=chunk_index, language=lang)
    text = (texts[0] if isinstance(texts, list) else texts).strip()
    torch.mps.synchronize(); dt = time.time() - t
    (out_dir / f"{wav.stem}.md").write_text(text + "\n")
    meta["cases"][wav.stem] = {"audio_s": round(len(audio) / sr, 1), "decode_s": round(dt, 2), "chunks": int(inputs["decoder_input_ids"].shape[0]), "words": len(text.split())}
    print(wav.stem, meta["cases"][wav.stem], flush=True)
(out_dir / "metadata.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False))
