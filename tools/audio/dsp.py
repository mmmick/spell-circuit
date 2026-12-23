"""Small numpy synth shared by the sound effects and the music."""
import numpy as np

TAU = 2 * np.pi


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def db(x):
    return 20 * np.log10(max(float(x), 1e-9))


def secs(sr, d):
    return np.arange(int(sr * d)) / sr


def sweep(a, b, n, curve=1.0):
    """Exponential glide from a to b."""
    return a * (b / a) ** (np.linspace(0, 1, n) ** curve)


def tone(sr, freq, n, partials=((1, 1),), phase=0.0):
    ph = TAU * np.cumsum(np.broadcast_to(freq, n)) / sr + phase
    return sum(a * np.sin(k * ph) for k, a in partials)


def adsr(sr, n, a, r, hold=1.0):
    e = np.full(n, hold)
    na, nr = max(1, int(a * sr)), max(1, int(r * sr))
    na, nr = min(na, n), min(nr, n)
    e[:na] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(na) / na)
    e[-nr:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(1, nr + 1) / nr)
    return e


def shape(x, sr, lo=0.0, hi=1e9, order=2):
    """Zero-phase band filter. Circular, so it is safe on loops."""
    f = np.fft.rfftfreq(x.shape[-1], 1 / sr)
    g = 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    if lo > 0:
        g = g / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * g, x.shape[-1])


def svf(x, sr, freq, q=2.0, mode="bp"):
    """State variable filter with a moving cutoff."""
    freq = np.broadcast_to(freq, len(x))
    g = np.tan(np.pi * np.minimum(freq, sr * 0.45) / sr)
    k, s1, s2 = 1 / q, 0.0, 0.0
    out = np.empty(len(x))
    pick = {"lp": 0, "bp": 1, "hp": 2}[mode]
    for i, (v, w) in enumerate(zip(x.tolist(), g.tolist())):
        h = (v - (k + w) * s1 - s2) / (1 + w * (w + k))
        b = w * h + s1
        s1 = w * h + b
        lo = w * b + s2
        s2 = w * b + lo
        out[i] = (lo, b * k, h)[pick]
    return out


def impulse(sr, length, rng, lo=200, hi=6000):
    """Chapel impulse: decaying noise, darker and denser towards the end."""
    t = secs(sr, length)
    n = rng.standard_normal(len(t))
    bright, dark = shape(n, sr, lo, hi), shape(n, sr, lo, hi / 4)
    ir = bright * np.exp(-9 * t / length) + 1.2 * dark * np.exp(-6 * t / length)
    ir *= np.minimum(1, t / 0.008)
    return ir / np.sqrt(np.sum(ir ** 2))


def reverb(x, sr, length, wet, rng, tail=None):
    """Bake a tail into a one-shot. `tail` is the extra time kept."""
    n = len(x) + int(sr * (length if tail is None else tail))
    size = len(x) + int(sr * length)
    w = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(impulse(sr, length, rng), size), size)
    out = np.zeros(size)
    out[:len(x)] = x
    return (out + wet * w)[:n]


def place(buf, x, at):
    at = int(at)
    end = min(len(buf), at + len(x))
    if end > at:
        buf[at:end] += x[:end - at]
    return buf


def bell(sr, f, dur, decay=1.0, bright=1.0):
    """Church bell: hum, prime, minor third, fifth, octave and upper partials."""
    t = secs(sr, dur)
    parts = ((0.5, .5, 1.0), (1, .8, .8), (1.19, .55, .65), (1.5, .3, .55), (2, .7, .5),
             (2.67, .3 * bright, .3), (3.01, .3 * bright, .25), (4.1, .2 * bright, .18), (5.43, .12 * bright, .12))
    x = sum(a * np.sin(TAU * f * r * t + r) * np.exp(-t * 4 / (decay * d)) for r, a, d in parts if f * r < sr * .45)
    return x * np.minimum(1, t / 0.002)


def glass(sr, f, dur, decay=0.2):
    t = secs(sr, dur)
    parts = ((1, 1, 1), (2.76, .5, .6), (5.4, .22, .35), (1.007, .6, .9))
    x = sum(a * np.sin(TAU * f * r * t) * np.exp(-t * 4 / (decay * d)) for r, a, d in parts if f * r < sr * .45)
    return x * np.minimum(1, t / 0.0015)


def choir_partials(f, sr, vowel="ah"):
    """Harmonics weighted by vowel formants."""
    form = {"ah": ((700, 130, 1), (1150, 160, .6), (2700, 250, .2)),
            "oo": ((320, 90, 1), (800, 130, .35), (2300, 250, .06))}[vowel]
    out = []
    for k in range(1, int(min(5000, sr * .45) / f) + 1):
        g = sum(a * np.exp(-((k * f - c) / (2 * w)) ** 2) for c, w, a in form)
        out.append((k, (g + 0.12 / k) / k ** 0.35))
    return out
