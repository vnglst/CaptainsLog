import sys, time, json, pathlib, torch, soundfile as sf
from transformers import AutoProcessor, AutoModelForMultimodalLM
wav_dir, out_dir = map(pathlib.Path, sys.argv[1:3])
langs = {"world-war-z": "English"}
t0 = time.time()
mid = "Reson8/Rumble-2-Flash"
proc = AutoProcessor.from_pretrained(mid)
model = AutoModelForMultimodalLM.from_pretrained(mid, dtype=torch.bfloat16).to("mps").eval()
meta = {"model": mid, "device": "mps", "dtype": "bfloat16", "torch": torch.__version__,
        "load_s": round(time.time() - t0, 2), "cases": {}}
for wav in sorted(wav_dir.glob("*.wav")):
    name = wav.stem
    audio, sr = sf.read(wav, dtype="float32")
    t = time.time()
    inputs = proc.apply_transcription_request(audio=audio, language=langs.get(name, "Dutch")).to(model.device, dtype=model.dtype)
    with torch.inference_mode():
        out = model.generate(**inputs, max_new_tokens=8192, do_sample=False)
    gen = out[:, inputs["input_ids"].shape[-1]:]
    text = proc.decode(gen, return_format="transcription_only")[0].strip()
    torch.mps.synchronize()
    dt = time.time() - t
    (out_dir / f"{name}.md").write_text(text + "\n")
    meta["cases"][name] = {"audio_s": round(len(audio) / sr, 1), "decode_s": round(dt, 2),
                           "tokens": gen.shape[-1], "words": len(text.split())}
    print(name, meta["cases"][name], flush=True)
(out_dir / "metadata.json").write_text(json.dumps(meta, indent=2))
