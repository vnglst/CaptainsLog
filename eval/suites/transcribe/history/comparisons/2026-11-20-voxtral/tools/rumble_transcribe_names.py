import sys, time, json, pathlib, torch, soundfile as sf
from transformers import AutoProcessor, AutoModelForMultimodalLM
wav_dir, out_dir, names_file, mode = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3], sys.argv[4]
n = json.load(open(names_file)); names = n["targets"] + (n["distractors"] if mode == "all" else [])
prompt = ", ".join(names)
langs = {"world-war-z": "English"}
mid = "Reson8/Rumble-2-Flash"; t0 = time.time()
proc = AutoProcessor.from_pretrained(mid)
model = AutoModelForMultimodalLM.from_pretrained(mid, dtype=torch.bfloat16).to("mps").eval()
meta = {"model": mid, "prompt": prompt, "prompt_tokens": len(proc.tokenizer(prompt)["input_ids"]), "load_s": round(time.time() - t0, 2), "cases": {}}
print("prompt tokens:", meta["prompt_tokens"], flush=True)
for wav in sorted(pathlib.Path(wav_dir).glob("*.wav")):
    audio, sr = sf.read(wav, dtype="float32"); t = time.time()
    inputs = proc.apply_transcription_request(audio=audio, language=langs.get(wav.stem, "Dutch"), prompt=prompt).to(model.device, dtype=model.dtype)
    with torch.inference_mode():
        o = model.generate(**inputs, max_new_tokens=8192, do_sample=False)
    text = proc.decode(o[:, inputs["input_ids"].shape[-1]:], return_format="transcription_only")[0].strip()
    (out_dir / f"{wav.stem}.md").write_text(text + "\n")
    meta["cases"][wav.stem] = {"decode_s": round(time.time() - t, 2), "words": len(text.split())}
    print(wav.stem, meta["cases"][wav.stem], flush=True)
(out_dir / "metadata.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False))
