# usage: run.py SYSTEM_PROMPT_FILE FORMAT OUT_DIR CASES_DIR SEEDS(comma) [PORT]
import sys, json, os, time, urllib.request
sysf, fmt, out, cases, seeds = sys.argv[1:6]; port = sys.argv[6] if len(sys.argv) > 6 else "9931"
system = open(sysf).read().strip()
def prompt(user):
    if fmt == "qwen": return f"<|im_start|>system\n{system}<|im_end|>\n<|im_start|>user\n{user}<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n"
    if fmt == "mistral-user": return f"[INST]{system}\n\n{user}[/INST]"
    if fmt == "mistral-user-after": return f"[INST]{user}\n\n{system}[/INST]"
    if fmt == "mistral-system": return f"[SYSTEM_PROMPT]{system}[/SYSTEM_PROMPT][INST]{user}[/INST]"
    if fmt == "mistral-turns":  # system file holds instructions, then "=====" separated example in/out pairs
        parts = system.split("\n=====\n"); instr, ex = parts[0], parts[1:]
        p = f"[SYSTEM_PROMPT]{instr}[/SYSTEM_PROMPT]"
        for pair in ex:
            i, o = pair.split("\n-----\n"); p += f"[INST]<transcript>\n{i.strip()}\n</transcript>[/INST]{o.strip()}</s>"
        return p + f"[INST]{user}[/INST]"
    raise SystemExit("unknown format " + fmt)
meta = {}
for case in sorted(os.listdir(cases)):
    user = f"<transcript>\n{open(f'{cases}/{case}/input.md').read().strip()}\n</transcript>"
    os.makedirs(f"{out}/{case}", exist_ok=True)
    for seed in seeds.split(","):
        body = {"prompt": prompt(user), "n_predict": 4096, "temperature": 0.6, "top_k": 40, "top_p": 0.9, "min_p": 0.0,
                "repeat_penalty": 1.0, "seed": int(seed), "cache_prompt": False}
        t = time.time()
        r = json.load(urllib.request.urlopen(urllib.request.Request(f"http://127.0.0.1:{port}/completion", json.dumps(body).encode(), {"Content-Type": "application/json"}), timeout=3600))
        open(f"{out}/{case}/seed{seed}.md", "w").write(r["content"].strip() + "\n")
        meta[f"{case}/seed{seed}"] = {"s": round(time.time() - t, 1), "prompt_n": r["timings"]["prompt_n"], "predicted_n": r["timings"]["predicted_n"], "stop": r.get("stop_type")}
        print(case, seed, meta[f"{case}/seed{seed}"], flush=True)
json.dump(meta, open(f"{out}/meta.json", "w"), indent=1)
