import sys, numpy as np, soundfile as sf, pathlib
wav, ref, out = map(pathlib.Path, sys.argv[1:4])
a, b, c = "tng-nl01-vrije-dag-enterprise-corrected", "alle-mensen-zijn-sterfelijk", "durins-volk"
order = [a, b, c, b, c, a, c, a, b]
gap = np.zeros(32000, dtype="float32")
audio, text = [], []
for n in order:
    x, sr = sf.read(wav / f"{n}.wav", dtype="float32"); assert sr == 16000
    audio += [x, gap]; text.append((ref / f"{n}.md").read_text().strip())
sf.write(out / "wav" / "long-dutch-38min.wav", np.concatenate(audio), 16000)
(out / "expected.md").write_text("\n\n".join(text) + "\n")
print("order:", order, "seconds:", round(sum(len(x) for x in audio) / 16000, 1), "ref words:", len(" ".join(text).split()))
