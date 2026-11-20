# usage: metrics.py CASES_DIR RUN_DIR [RUN_DIR...]   (RUN_DIR/<case>/seed*.md)
import sys, re, glob, os, difflib, json
CONNECT = r"(And|So|But|En|Dus|Want|Maar|Toch|Und|Also|Aber)\b"
FILLER = r"\b(um+|uh+|uhm|ehm?|nou|yeah|äh+m?|ähm)\b"
norm = lambda t: re.sub(r"[^\w\s'-]", " ", t.lower()).split()
sents = lambda t: [s.strip() for s in re.split(r"(?<=[.!?])\s+|\n+", t) if len(s.strip()) > 3]
def ed(a, b):
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        cur = [i] + [0] * len(b)
        for j, y in enumerate(b, 1): cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x != y))
        prev = cur
    return prev[-1]
def match(s, pool): return max((difflib.SequenceMatcher(None, s.lower(), p.lower()).ratio() for p in pool), default=0)
def score(out, ref):
    o, r = sents(out), sents(ref)
    return {"err": ed(norm(out), norm(ref)) / max(1, len(norm(ref))), "omit": sum(match(s, o) < 0.6 for s in r), "add": sum(match(s, r) < 0.6 for s in o),
            "conn": len(re.findall(r"(?:^|[.!?]\s+|\n)" + CONNECT, out)), "fill": len(re.findall(FILLER, out, re.I)),
            "paras": len([p for p in re.split(r"\n\s*\n", out.strip()) if p.strip()]), "ref_paras": len([p for p in re.split(r"\n\s*\n", ref.strip()) if p.strip()]),
            "len": len(norm(out)) / max(1, len(norm(ref)))}
cases_dir = sys.argv[1]; summary = {}
for run in sys.argv[2:]:
    rows = []
    for case in sorted(os.listdir(cases_dir)):
        ref = open(f"{cases_dir}/{case}/expected.md").read()
        for f in sorted(glob.glob(f"{run}/{case}/seed*.md")):
            s = score(open(f).read(), ref); s["case"] = case; rows.append(s)
    name = os.path.basename(run.rstrip("/")); print(f"\n=== {name}")
    print(f"{'case':22s} {'err%':>6} {'omit':>5} {'add':>4} {'conn':>5} {'fill':>5} {'paras':>9} {'len':>5}")
    for case in sorted({r['case'] for r in rows}):
        rs = [r for r in rows if r["case"] == case]; avg = lambda k: sum(r[k] for r in rs) / len(rs)
        print(f"{case:22s} {100*avg('err'):6.1f} {avg('omit'):5.1f} {avg('add'):4.1f} {avg('conn'):5.1f} {avg('fill'):5.1f} {avg('paras'):5.1f}/{rs[0]['ref_paras']:<3d} {avg('len'):5.2f}")
    dev = [r for r in rows if r["case"].startswith("dev")]; hold = [r for r in rows if r["case"].startswith("hold")]
    for label, rs in (("DEV", dev), ("HOLD", hold)):
        if rs: print(f"{label:22s} {100*sum(r['err'] for r in rs)/len(rs):6.1f} {sum(r['omit'] for r in rs)/len(rs):5.1f} {sum(r['add'] for r in rs)/len(rs):4.1f} {sum(r['conn'] for r in rs)/len(rs):5.1f} {sum(r['fill'] for r in rs)/len(rs):5.1f}")
