import sys, time, json, pathlib, numpy as np, torch, soundfile as sf
from transformers import AutoProcessor, AutoModelForMultimodalLM
wav, out = map(pathlib.Path, sys.argv[1:3]); target, search, sr = 300, 15, 16000
audio, _ = sf.read(wav, dtype="float32")
frame = sr // 2  # 0.5 s energy windows, hop 0.1 s
def cut_near(t):
    lo, hi = int((t - search) * sr), min(int((t + search) * sr), len(audio) - frame)
    starts = range(lo, hi, sr // 10)
    best = min(starts, key=lambda s: float(np.mean(audio[s:s + frame] ** 2)))
    return best + frame // 2
cuts, pos = [0], 0
while len(audio) - pos > (target + search) * sr:
    pos = cut_near(pos / sr + target); cuts.append(pos)
cuts.append(len(audio))
mid = "Reson8/Rumble-2-Flash"; t0 = time.time()
proc = AutoProcessor.from_pretrained(mid)
model = AutoModelForMultimodalLM.from_pretrained(mid, dtype=torch.bfloat16).to("mps").eval()
load = time.time() - t0; texts, chunks = [], []
for a, b in zip(cuts, cuts[1:]):
    t = time.time()
    inputs = proc.apply_transcription_request(audio=audio[a:b], language="Dutch").to(model.device, dtype=model.dtype)
    with torch.inference_mode():
        o = model.generate(**inputs, max_new_tokens=4096, do_sample=False)
    text = proc.decode(o[:, inputs["input_ids"].shape[-1]:], return_format="transcription_only")[0].strip()
    texts.append(text); chunks.append({"start_s": round(a / sr, 1), "end_s": round(b / sr, 1), "decode_s": round(time.time() - t, 2), "words": len(text.split())})
    print(chunks[-1], flush=True)
(out / f"{wav.stem}.md").write_text("\n\n".join(texts) + "\n")
(out / "metadata.json").write_text(json.dumps({"model": mid, "load_s": round(load, 2), "target_s": target, "search_s": search, "chunks": chunks}, indent=2))
