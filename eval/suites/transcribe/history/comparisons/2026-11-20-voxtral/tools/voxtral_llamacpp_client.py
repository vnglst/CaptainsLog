# usage: client.py WAV_DIR OUT_DIR MODE [NAMES_JSON NAMESMODE] [--chunk SECONDS]
# MODE: transcribe (official lang:xx[TRANSCRIBE] prompt) | chat (instruction, optionally with names)
import sys, io, json, time, base64, pathlib, urllib.request, numpy as np, soundfile as sf
args = sys.argv[1:]; chunk = None
if "--chunk" in args: i = args.index("--chunk"); chunk = int(args[i + 1]); del args[i:i + 2]
wav_dir, out_dir, mode = pathlib.Path(args[0]), pathlib.Path(args[1]), args[2]; out_dir.mkdir(parents=True, exist_ok=True)
names = None
if len(args) > 4:
    n = json.load(open(args[3])); names = n["targets"] + (n["distractors"] if args[4] == "all" else [])
URL = "http://127.0.0.1:9931"
MARK = json.load(urllib.request.urlopen(URL + "/props"))["media_marker"]
langs = {"world-war-z": "en"}
def post(path, body):
    req = urllib.request.Request(URL + path, json.dumps(body).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=3600) as r: return json.load(r)
def b64(x):
    buf = io.BytesIO(); sf.write(buf, x, 16000, format="WAV", subtype="PCM_16"); return base64.b64encode(buf.getvalue()).decode()
def cuts_for(audio, target, search=15, sr=16000):
    frame = sr // 2; cuts, pos = [0], 0
    while len(audio) - pos > (target + search) * sr:
        lo, hi = pos + (target - search) * sr, min(pos + (target + search) * sr, len(audio) - frame)
        best = min(range(lo, hi, sr // 10), key=lambda s: float(np.mean(audio[s:s + frame] ** 2)))
        pos = best + frame // 2; cuts.append(pos)
    return cuts + [len(audio)]
def run(x, lang):
    if mode == "transcribe":
        r = post("/completion", {"prompt": {"prompt_string": f"[INST]{MARK}[/INST]lang:{lang}[TRANSCRIBE]", "multimodal_data": [b64(x)]},
                                 "n_predict": 8192, "temperature": 0, "cache_prompt": False})
        return r["content"].strip(), r.get("timings", {}), r.get("stop_type") or r.get("stopping_word") or r.get("stop")
    language = {"nl": "Dutch", "en": "English"}[lang]
    text = f"Transcribe this audio verbatim in {language}. Output only the transcript, with punctuation."
    if names: text += " Names and terms that may occur; spell them exactly like this: " + ", ".join(names) + "."
    r = post("/v1/chat/completions", {"messages": [{"role": "user", "content": [
        {"type": "input_audio", "input_audio": {"data": b64(x), "format": "wav"}}, {"type": "text", "text": text}]}],
        "max_tokens": 8192, "temperature": 0})
    return r["choices"][0]["message"]["content"].strip(), r.get("timings", {}), r["choices"][0].get("finish_reason")
meta = {"mode": mode, "names": names, "chunk_s": chunk, "cases": {}}
for wav in sorted(wav_dir.glob("*.wav")):
    audio, sr = sf.read(wav, dtype="float32"); lang = langs.get(wav.stem, "nl")
    cuts = cuts_for(audio, chunk) if chunk else [0, len(audio)]
    t = time.time(); texts, parts = [], []
    for a, b in zip(cuts, cuts[1:]):
        text, timings, stop = run(audio[a:b], lang); texts.append(text)
        parts.append({"start_s": round(a / sr, 1), "end_s": round(b / sr, 1), "words": len(text.split()), "stop": stop,
                      "prompt_n": timings.get("prompt_n"), "predicted_n": timings.get("predicted_n")})
    text = "\n\n".join(texts); (out_dir / f"{wav.stem}.md").write_text(text + "\n")
    meta["cases"][wav.stem] = {"audio_s": round(len(audio) / sr, 1), "wall_s": round(time.time() - t, 2), "words": len(text.split()), "parts": parts}
    print(wav.stem, {k: v for k, v in meta["cases"][wav.stem].items() if k != "parts"}, parts if len(parts) < 3 else f"{len(parts)} parts", flush=True)
(out_dir / "metadata.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False))
