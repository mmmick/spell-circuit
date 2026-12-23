"""python tools/audio/build.py [name ...]   Writes game/assets/audio. No arguments = everything."""
import subprocess
import sys
import wave
import zlib
from pathlib import Path

import numpy as np

import music
import sfx

OUT = Path(__file__).resolve().parents[2] / "game/assets/audio"


def ffmpeg(args, data):
    return subprocess.run(["ffmpeg", "-v", "error", *args], input=data, check=True, capture_output=True).stdout


def encode(x):
    """The source loops exactly, but Vorbis leaves a small step at the seam.
    Measure it, bend the last 6 ms of the source the other way, and repeat."""
    best = None
    fix, ramp = np.zeros((2, 1)), np.linspace(0, 1, 256) ** 2
    raw = ["-f", "f32le", "-ar", str(music.SR), "-ac", "2"]
    for i in range(24):
        y = x.copy()
        y[:, -256:] += fix * ramp
        ogg = ffmpeg([*raw, "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
                      "-c:a", "libvorbis", "-b:a", f"{96 + i % 5}k", "-f", "ogg", "-"], y.T.astype("<f4").tobytes())
        err = np.frombuffer(ffmpeg(["-i", "-", "-f", "f32le", "-"], ogg), "<f4").reshape(-1, 2).T - x
        step = err[:, :1] - err[:, -1:]
        if best is None or np.abs(step).max() < best[0]:
            best = np.abs(step).max(), ogg
        if best[0] < .003:
            break
        fix = np.clip(fix + .5 * step, -.03, .03)
    return best[1]


def main(names):
    unknown = [n for n in names if n not in sfx.SOUNDS and n not in music.TRACKS]
    if unknown:
        sys.exit(f"unknown: {unknown}")
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (make, target) in sfx.SOUNDS.items():
        if names and name not in names:
            continue
        sr, x = make(np.random.default_rng(zlib.crc32(name.encode())))
        pcm = np.round(sfx.finish(x, sr, target) * 32767).astype("<i2")
        with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
            w.setparams((1, 2, sr, 0, "NONE", ""))
            w.writeframes(pcm.tobytes())
    for name, make in music.TRACKS.items():
        if names and name not in names:
            continue
        (OUT / f"{name}.ogg").write_bytes(encode(make()))
    files = [f for f in OUT.iterdir() if f.suffix in (".wav", ".ogg")]
    print(f"{len(files)} files, {sum(f.stat().st_size for f in files) / 1e6:.2f} MB")


main(sys.argv[1:])
