"""python tools/audio/check.py [folder for spectrogram PNGs]   Measures every sound; exits 1 on a violation."""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

import music
import sfx
from dsp import db

OUT = Path(__file__).resolve().parents[2] / "game/assets/audio"
bad, sheets = [], []


def centroid(x, sr):
    p = np.abs(np.fft.rfft(x)) ** 2
    return float((p * np.fft.rfftfreq(len(x), 1 / sr)).sum() / p.sum())


def need(ok, text):
    if not ok:
        bad.append(text)


print(f"{'name':12} {'rate':>5} {'sec':>6} {'peak':>6} {'rms':>6} {'loud':>6} {'dc':>8} {'centr':>6} {'ends':>7}")
for name, (_, target) in sfx.SOUNDS.items():
    with wave.open(str(OUT / f"{name}.wav")) as w:
        sr = w.getframerate()
        need(w.getnchannels() == 1 and w.getsampwidth() == 2 and sr <= 32000, f"{name}: format")
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768
    peak, ends, loud = db(np.abs(x).max()), max(abs(x[0]), abs(x[-1])), sfx.loudness(x, sr)
    print(f"{name:12} {sr:5} {len(x) / sr:6.2f} {peak:6.1f} {db(np.sqrt(np.mean(x ** 2))):6.1f} {loud:6.1f} {x.mean():8.5f} {centroid(x, sr):6.0f} {ends:7.4f}")
    need(peak <= -3, f"{name}: peak {peak:.1f}")
    need(ends < .002, f"{name}: click at the ends")
    need(abs(x.mean()) < .001, f"{name}: DC")
    need(abs(loud - target) < 1.5, f"{name}: loudness {loud:.1f}, wanted {target}")
    need(not name.startswith("cast") or len(x) / sr <= .35, f"{name}: too long")
    sheets.append((name, x, sr))
for name in music.TRACKS:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(OUT / f"{name}.ogg"), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").reshape(-1, 2).T
    m = x.mean(0)
    need(x.shape[1] == music.N, f"{name}: {x.shape[1]} samples, wanted {music.N}")
    # the rendered source wraps exactly, so any jump at the seam is the codec's error
    e = x - music.TRACKS[name]()
    jump = np.abs(e[:, 0] - e[:, -1]).max()
    bands = [np.sum(np.abs(np.fft.rfft(m)[int(a * len(m) / music.SR):int(b * len(m) / music.SR)]) ** 2) for a, b in ((20, 130), (130, 1000), (1000, 4000), (4000, 16000))]
    e0, e1 = (db(np.sqrt(np.mean(s ** 2))) for s in (x[:, -4410:], x[:, :4410]))
    kb = (OUT / f"{name}.ogg").stat().st_size * 8 / 1000 / (x.shape[1] / music.SR)
    print(f"{name:12} {music.SR} {x.shape[1] / music.SR:6.2f} {db(np.abs(x).max()):6.1f} {db(np.sqrt(np.mean(x ** 2))):6.1f} {'':6} {m.mean():8.5f} {centroid(m, music.SR):6.0f}"
          f"  {kb:.0f} kbps, codec jump at seam {jump:.4f} ({db(jump):.0f} dB), low/mid/high/air dB {' '.join(f'{db((b / sum(bands)) ** .5):.0f}' for b in bands)}, rms end/start {e0:.1f}/{e1:.1f}")
    need(jump < .006, f"{name}: seam")
    need(np.abs(x).max() < 1, f"{name}: clipping")
    sheets.append((name, m, music.SR))
if len(sys.argv) > 1:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    for part, group in (("sfx", sheets[:-3]), ("music", sheets[-3:])):
        cols = 7 if part == "sfx" else 1
        rows = -(-len(group) // cols)
        fig, axes = plt.subplots(rows, cols, figsize=(20, 3 * rows if cols > 1 else 13), squeeze=False)
        for ax, (name, x, sr) in zip(axes.flat, group):
            ax.specgram(x + 1e-7, NFFT=512 if cols > 1 else 4096, noverlap=384 if cols > 1 else 2048, Fs=sr, vmin=-130, vmax=-30, cmap="magma")
            ax.set_title(name, fontsize=9)
            if cols == 1:
                ax.set_ylim(20, 12000)
                ax.set_yscale("symlog", linthresh=200)
        fig.tight_layout()
        fig.savefig(Path(sys.argv[1]) / f"{part}.png", dpi=70)
total = sum(f.stat().st_size for f in OUT.iterdir() if f.suffix in (".wav", ".ogg")) / 1e6
need(total < 3, f"total {total:.2f} MB")
print(f"total {total:.2f} MB")
print("\n".join(["PROBLEMS"] + bad) if bad else "OK")
sys.exit(bool(bad))
