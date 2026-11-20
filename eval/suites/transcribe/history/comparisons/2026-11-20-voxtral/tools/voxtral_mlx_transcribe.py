# usage: transcribe.py WAV_DIR OUT_DIR MODE [NAMES_JSON NAMESMODE] [--chunk SECONDS]   MODE: transcribe | chat
import sys, json, time, pathlib, re, numpy as np, soundfile as sf, mlx.core as mx
from mlx_voxtral import load_voxtral_model, VoxtralProcessor
args = sys.argv[1:]; chunk = None
if "--chunk" in args: i = args.index("--chunk"); chunk = int(args[i + 1]); del args[i:i + 2]
wav_dir, out_dir, mode = pathlib.Path(args[0]), pathlib.Path(args[1]), args[2]; out_dir.mkdir(parents=True, exist_ok=True)
names = None
if len(args) > 4:
    n = json.load(open(args[3])); names = n["targets"] + (n["distractors"] if args[4] == "all" else [])
import os; lim = os.environ.get("MLX_MEM_LIMIT_GB")
if lim:  # simulate a smaller Mac: hard cap on MLX allocations and no buffer cache
    mx.set_memory_limit(int(float(lim) * 1e9)); mx.set_cache_limit(0)
repo = os.environ.get("VOXTRAL_REPO", "MarkusKaemmerer/Voxtral-Small-24B-2507-4bit-dense-encoder"); t0 = time.time()
model, _ = load_voxtral_model(repo, dtype=mx.bfloat16); proc = VoxtralProcessor.from_pretrained(repo)
load_s = time.time() - t0; langs = {"world-war-z": "en", "long-english-15min": "en"}
def cuts_for(audio, target, search=15, sr=16000):
    frame = sr // 2; cuts, pos = [0], 0
    while len(audio) - pos > (target + search) * sr:
        lo, hi = pos + (target - search) * sr, min(pos + (target + search) * sr, len(audio) - frame)
        best = min(range(lo, hi, sr // 10), key=lambda s: float(np.mean(audio[s:s + frame] ** 2)))
        pos = best + frame // 2; cuts.append(pos)
    return cuts + [len(audio)]
def loops(text):  # longest run of an immediately repeated 1-4 word unit
    w = text.split(); best = 0
    for k in range(1, 5):
        i = 0
        while i + k <= len(w):
            j = i + k; reps = 1
            while w[j:j + k] == w[i:i + k]: reps += 1; j += k
            best = max(best, reps if reps > 2 else 0); i += 1
    return best
def run(x, lang):
    if mode == "transcribe":
        inp = proc.apply_transcrition_request(audio=x, language=None if os.environ.get("LANG_AUTO") else lang, sampling_rate=16000)
    elif mode == "clean":
        instr = open(os.environ["CLEAN_PROMPT"]).read().strip()
        if names: instr += "\n\nNames and terms that may occur; spell them exactly like this: " + ", ".join(names) + "."
        text = instr + "\n\nThe transcript is the attached audio recording. Listen to it, then return the cleaned log entry following the instructions above."
        inp = proc.apply_chat_template([{"role": "user", "content": [{"type": "audio", "audio": x}, {"type": "text", "text": text}]}],
                                       add_generation_prompt=True, return_tensors="mlx")
        inp = type("I", (), inp)() if isinstance(inp, dict) else inp
    else:
        language = {"nl": "Dutch", "en": "English"}[lang]
        text = ("Transcribe this audio verbatim in the language that is spoken. Do not translate." if os.environ.get("LANG_AUTO") else f"Transcribe this audio verbatim in {language}.") + " Output only the transcript, with punctuation."
        if names: text += " Names and terms that may occur; spell them exactly like this: " + ", ".join(names) + "."
        inp = proc.apply_chat_template([{"role": "user", "content": [{"type": "audio", "audio": x}, {"type": "text", "text": text}]}],
                                       add_generation_prompt=True, return_tensors="mlx")
        inp = type("I", (), inp)() if isinstance(inp, dict) else inp
    out = model.generate(input_ids=inp.input_ids, input_features=inp.input_features, max_new_tokens=6144, temperature=0.0, repetition_penalty=1.0)
    gen = out[0, inp.input_ids.shape[1]:]
    return proc.decode(gen, skip_special_tokens=True).strip(), int(inp.input_ids.shape[1]), int(gen.shape[0])
meta = {"lang_auto": bool(os.environ.get("LANG_AUTO")), "mem_limit_gb": lim, "model": repo, "runtime": "mlx-voxtral", "mode": mode, "names": names, "chunk_s": chunk, "repetition_penalty": 1.0, "load_s": round(load_s, 1), "cases": {}}
for wav in sorted(wav_dir.glob("*.wav")):
    audio, sr = sf.read(wav, dtype="float32"); assert sr == 16000; lang = langs.get(wav.stem, "nl")
    cuts = cuts_for(audio, chunk) if chunk else [0, len(audio)]; t = time.time(); texts, parts = [], []
    for a, b in zip(cuts, cuts[1:]):
        text, n_in, n_out = run(audio[a:b], lang); texts.append(text)
        parts.append({"start_s": round(a / sr, 1), "end_s": round(b / sr, 1), "prompt_tokens": n_in, "new_tokens": n_out, "words": len(text.split()), "max_repeat": loops(text)})
    text = "\n\n".join(texts); (out_dir / f"{wav.stem}.md").write_text(text + "\n")
    meta["cases"][wav.stem] = {"audio_s": round(len(audio) / sr, 1), "wall_s": round(time.time() - t, 2), "words": len(text.split()), "peak_gb": round(mx.get_peak_memory() / 1e9, 1), "parts": parts}
    print(wav.stem, {k: v for k, v in meta["cases"][wav.stem].items() if k != "parts"}, parts if len(parts) < 3 else f"{len(parts)} parts, max_repeat {max(p['max_repeat'] for p in parts)}", flush=True)
(out_dir / "metadata.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False))
