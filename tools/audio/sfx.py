"""Sound effects. Everything is tuned to D minor so that it sits on the music."""
import numpy as np
from dsp import *

FROST, ARCANE, FIRE, SHADOW, NATURE, LIGHTNING = range(6)
HI, MID, LOW = 32000, 24000, 22050


def noise(rng, n):
    return rng.standard_normal(n)


def thump(sr, a, b, dur, drive=1.5):
    n = int(sr * dur)
    t = np.arange(n) / sr
    return np.tanh(drive * tone(sr, b + (a - b) * np.exp(-t * 35), n) * np.exp(-t * 5 / dur)) * np.minimum(1, t / .002)


def crackle(sr, dur, rate, rng, lo=1500, hi=9000):
    """Random sparks: short ringing impulses, denser at the start."""
    n = int(sr * dur)
    x = np.zeros(n)
    for at in np.sort(rng.random(int(rate * dur)) ** 1.6 * n * .92).astype(int):
        m = int(sr * rng.uniform(.002, .008))
        t = np.arange(m) / sr
        f = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        place(x, rng.uniform(.3, 1) * np.sin(TAU * f * t + rng.uniform(0, 6)) * np.exp(-t * 5 * sr / m), at)
    return x * np.linspace(1, .25, n)


def knock(sr, f, dur=.09):
    t = secs(sr, dur)
    x = sum(a * np.sin(TAU * f * r * t) * np.exp(-t * d) for r, a, d in ((1, 1, 45), (2.57, .5, 80), (4.3, .2, 140)))
    return x * np.minimum(1, t / .001)


def breath(sr, dur, lo, hi, rng, flutter=0.35, q=1.1, peak=0.3):
    """Fire: noise through a rising then falling band, with a slow flutter."""
    n = int(sr * dur)
    p = np.linspace(0, 1, n)
    f = lo * (hi / lo) ** np.sin(np.pi * p ** .6)
    fl = shape(noise(rng, n), sr, 0, 28)
    env = np.interp(p, [0, .06, peak, 1], [0, .8, 1, 0]) ** 1.4 * (1 + flutter * fl / (np.std(fl) + 1e-9))
    return svf(noise(rng, n), sr, f, q) * env


def hollow(sr, f0, f1, dur, rng):
    """Shadow: odd harmonics through an 'oo' body, beating slightly."""
    n = int(sr * dur)
    f = sweep(f0, f1, n)
    x = tone(sr, f, n, ((1, .8), (3, .5), (5, .34), (7, .22), (9, .12))) + .7 * tone(sr, f * 1.012, n, ((1, .8), (3, .4), (5, .2)))
    return x + .8 * svf(noise(rng, n), sr, f * 6, 6)


def cast(el, rng):
    sr, dur = HI, (.32, .30, .30, .33, .24, .24)[el]
    x = np.zeros(int(sr * dur))
    t = np.arange(len(x)) / sr
    if el == FROST:
        for i, m in enumerate((93, 98, 101)):
            place(x, (.9, .6, .45)[i] * glass(sr, hz(m), .28, .16), sr * i * .022)
        x += .12 * shape(noise(rng, len(x)), sr, 5000) * np.exp(-t * 30)
    elif el == ARCANE:
        for i, m in enumerate((74, 81)):
            tt = t[:len(x) - int(sr * i * .045)]
            f = hz(m)
            y = np.sin(TAU * f * tt + 2.2 * np.exp(-tt * 22) * np.sin(TAU * f * 1.41 * tt))
            place(x, y * np.exp(-tt * 15) * np.minimum(1, tt / .003), sr * i * .045)
    elif el == FIRE:
        x += 1.6 * breath(sr, dur, 350, 1500, rng, peak=.22)
        place(x, .35 * thump(sr, 190, 80, .14), 0)
    elif el == SHADOW:
        x += hollow(sr, 233, 110, dur, rng) * np.interp(t / dur, [0, .15, .4, 1], [0, 1, .6, 0])
    elif el == NATURE:
        for at, m, g in ((0, 69, 1), (.055, 74, .8), (.1, 65, .5)):
            place(x, g * knock(sr, hz(m)), sr * at)
        x += .22 * shape(noise(rng, len(x)), sr, 2200, 6000) * np.exp(-t * 18) * (1 + np.sin(TAU * 38 * t)) / 2
    else:
        x += 1.1 * crackle(sr, dur, 260, rng, 1200, 7000)
        f = sweep(1900, 280, len(x), .5) * (1 + .12 * shape(noise(rng, len(x)), sr, 0, 400) * 3)
        x += .4 * svf(np.sign(tone(sr, f, len(x))), sr, 2600, 1, "lp") * np.exp(-t * 20)
    return sr, reverb(x, sr, .25, .16, rng, 0)


def blend(el, rng):
    sr, dur = MID, .95
    n = int(sr * dur)
    t = np.arange(n) / sr
    x = np.zeros(n)
    place(x, .8 * thump(sr, 260, 62, .28), 0)
    place(x, .5 * shape(noise(rng, int(sr * .05)), sr, 900, 6000) * np.linspace(1, 0, int(sr * .05)) ** 2, 0)
    if el == FROST:
        for i, m in enumerate((86, 89, 93, 98, 101)):
            place(x, .55 * glass(sr, hz(m), .7, .45), sr * (.01 + i * .035))
        for at in rng.random(14) * .4 + .03:
            place(x, .22 * glass(sr, rng.uniform(2500, 5500), .12, .08), sr * at)
    elif el == ARCANE:
        for i, m in enumerate((62, 69, 74, 77, 81)):
            tt = secs(sr, .8)
            f = hz(m)
            y = np.sin(TAU * f * tt + 3 * np.exp(-tt * 9) * np.sin(TAU * f * 1.41 * tt) + .4 * np.sin(TAU * 6 * tt))
            place(x, .42 * y * np.exp(-tt * 6) * np.minimum(1, tt / .003), sr * i * .03)
    elif el == FIRE:
        x += 2.4 * breath(sr, dur, 260, 1700, rng, .5, .9, .16)
        x += .5 * crackle(sr, dur, 70, rng, 900, 4000)
        place(x, .6 * thump(sr, 150, 45, .5, 2.5), sr * .02)
    elif el == SHADOW:
        for m, g in ((38, .8), (45, .5), (51, .35)):
            x += g * hollow(sr, hz(m) * 2, hz(m), dur, rng) * np.interp(t, [0, .05, .3, .9], [0, 1, .5, 0])
        x += .5 * tone(sr, 58, n) * np.exp(-t * 4)
    elif el == NATURE:
        for i, (at, m) in enumerate(((0, 57), (.05, 62), (.09, 65), (.14, 69), (.2, 74), (.29, 69), (.38, 62))):
            place(x, (1 - i * .09) * knock(sr, hz(m), .16), sr * at)
        creak = tone(sr, sweep(70, 150, n) * (1 + .1 * np.sin(TAU * 11 * t)), n, tuple((k, 1 / k) for k in range(1, 14)))
        x += .55 * svf(creak, sr, sweep(500, 1100, n), 5) * np.interp(t, [0, .04, .5], [0, 1, 0])
        x += .35 * shape(noise(rng, n), sr, 1800, 5500) * np.exp(-t * 6) * (1 + np.sin(TAU * 23 * t)) / 2
    else:
        x += 1.3 * crackle(sr, dur, 230, rng, 1000, 8000)
        for m in (62, 69, 74):
            f = hz(m) * (1 + .03 * np.sign(np.sin(TAU * 47 * t)))
            x += .28 * svf(np.sign(tone(sr, f, n)), sr, sweep(5000, 500, n, .6), 1.2, "lp") * np.exp(-t * 7)
    return sr, reverb(x, sr, .9, .4, rng, 0)


def voices(sr, notes, dur, vowel, rng, a=.08, r=.4):
    n = int(sr * dur)
    t = np.arange(n) / sr
    x = np.zeros(n)
    for m in notes:
        for d in (-.06, .05):
            vib = 1 + .004 * np.sin(TAU * rng.uniform(4.6, 5.6) * t + rng.uniform(0, 6))
            x += tone(sr, hz(m + d) * vib, n, choir_partials(hz(m), sr, vowel), rng.uniform(0, 6))
    return x / len(notes) * adsr(sr, n, a, r)


def horn(sr, m, dur, a=.05, r=.25):
    n = int(sr * dur)
    t = np.arange(n) / sr
    saw = tone(sr, hz(m) * (1 + .003 * np.sin(TAU * 5 * t)), n, tuple((k, 1 / k) for k in range(1, 18)))
    return svf(saw, sr, 300 + 1500 * np.interp(t / dur, [0, .2, 1], [0, 1, .3]), .8, "lp") * adsr(sr, n, a, r)


def explode(rng):
    sr, n = LOW, int(LOW * .95)
    t = np.arange(n) / sr
    x = 1.7 * svf(noise(rng, n), sr, sweep(3500, 130, n, .55), .7, "lp") * np.exp(-t * 6)
    place(x, 1.3 * thump(sr, 190, 38, .6, 3), 0)
    x += .4 * crackle(sr, .95, 60, rng, 500, 3000)
    return sr, reverb(np.tanh(1.4 * x), sr, .8, .3, rng, 0)


def foe_die(rng):
    sr, n = HI, int(HI * .36)
    t = np.arange(n) / sr
    x = np.zeros(n)
    for at in (0, .022, .05, .085, .13):
        place(x, (1 - at * 4) * knock(sr, rng.uniform(260, 640), .07), sr * at)
    x += .9 * svf(noise(rng, n), sr, sweep(2600, 350, n), 1.5) * np.exp(-t * 14)
    x += .45 * np.tanh(3 * tone(sr, sweep(240, 62, n), n)) * np.exp(-t * 13)
    return sr, reverb(x, sr, .3, .15, rng, 0)


def foe_block(rng):
    sr = HI
    t = secs(sr, .26)
    x = sum(a * np.sin(TAU * f * t) * np.exp(-t * d) for f, a, d in
            ((523, .8, 24), (1187, .8, 28), (1741, .6, 34), (2630, .4, 42), (3910, .22, 60)))
    x += .8 * shape(noise(rng, len(t)), sr, 1500, 7000) * np.exp(-t * 110)
    return sr, reverb(x, sr, .25, .15, rng, 0)


def hurt(rng):
    sr, n = HI, int(HI * .32)
    t = np.arange(n) / sr
    x = .55 * thump(sr, 240, 85, .32, 3)
    growl = tone(sr, sweep(175, 98, n) * (1 + .06 * np.sin(TAU * 31 * t)), n, tuple((k, 1 / k) for k in range(1, 16)))
    x += .9 * svf(growl, sr, sweep(1700, 600, n), 2.2) * np.exp(-t * 11)
    x += .9 * shape(noise(rng, n), sr, 500, 3500) * np.exp(-t * 45)
    return sr, reverb(x, sr, .25, .12, rng, 0)


def down(rng):
    sr, n = LOW, int(LOW * 1.3)
    t = np.arange(n) / sr
    x = .8 * bell(sr, hz(50), 1.3, 1.2)
    x += .8 * hollow(sr, 220, 55, 1.3, rng) * np.exp(-t * 2.5) * np.minimum(1, t / .01)
    place(x, thump(sr, 130, 42, .4, 2), 0)
    return sr, reverb(x, sr, 1.2, .35, rng, 0)


def revive(rng):
    sr, x = LOW, np.zeros(int(LOW * 1.35))
    for i, m in enumerate((62, 66, 69, 74, 78)):
        place(x, .5 * bell(sr, hz(m), .9, .8), sr * i * .085)
    place(x, .8 * voices(sr, (62, 66, 69), 1.15, "ah", rng, .3, .5), sr * .1)
    return sr, reverb(x, sr, 1.0, .4, rng, 0)


def wave(rng):
    sr, x = LOW, np.zeros(int(LOW * 1.6))
    place(x, 1.0 * bell(sr, hz(50), 1.6, 1.6), 0)
    for at, m, d in ((0, 50, .32), (.34, 57, 1.05)):
        place(x, 1.1 * horn(sr, m, d) + .7 * horn(sr, m - 12, d), sr * at)
    for at in (0, .34):
        place(x, .9 * thump(sr, 140, 48, .4, 2), sr * at)
    return sr, reverb(x, sr, 1.2, .3, rng, 0)


def clear(rng):
    sr, x = LOW, np.zeros(int(LOW * 1.7))
    for at, notes, d in ((0, (55, 62, 70), .3), (.3, (57, 64, 73), .3), (.6, (50, 62, 66, 69), 1.0)):
        place(x, 1.1 * voices(sr, notes, d, "ah", rng, .03, .12 if d < 1 else .6), sr * at)
        place(x, .5 * bell(sr, hz(notes[-1] + 12), .9, .7), sr * at)
    return sr, reverb(x, sr, 1.2, .35, rng, 0)


def boss(rng):
    sr, n = LOW, int(LOW * 2.6)
    x = np.zeros(n)
    t = np.arange(n) / sr
    for at, g in ((0, 1.2), (1.1, 1.0)):
        place(x, g * bell(sr, hz(38), 2.6, 2.4, 1.6) + .4 * g * bell(sr, hz(44), 2.6, 1.6), sr * at)
        place(x, .8 * thump(sr, 120, 40, .8, 3), sr * at)
    growl = tone(sr, 55 * (1 + .05 * np.sin(TAU * 17 * t)), n, tuple((k, 1 / k) for k in range(1, 24)))
    x += 1.3 * svf(growl, sr, 400 + 1200 * np.sin(np.pi * t / 2.6) ** 2, 3) * np.sin(np.pi * t / 2.6)
    place(x, .9 * voices(sr, (50, 51, 56), 1.5, "oo", rng, .5, .6), sr * 1.0)
    return sr, reverb(x, sr, 1.6, .3, rng, 0)


def pick(rng):
    sr, x = HI, np.zeros(int(HI * .5))
    for i, m in enumerate((74, 81, 86)):
        place(x, .7 * bell(sr, hz(m), .42, .4) + .3 * glass(sr, hz(m + 12), .42, .2), sr * i * .05)
    return sr, reverb(x, sr, .5, .25, rng, 0)


def reroll(rng):
    sr, x = HI, np.zeros(int(HI * .42))
    for i in range(9):
        at = .3 * (i / 9) ** 1.25
        place(x, (.5 + .05 * i) * knock(sr, rng.uniform(700, 1500), .05), sr * at)
        place(x, .35 * shape(noise(rng, 500), sr, 1800, 7000) * np.hanning(500), sr * at)
    place(x, .6 * bell(sr, hz(81), .11, .3), sr * .31)
    return sr, reverb(x, sr, .3, .15, rng, 0)


def hover(rng):
    sr = HI
    return sr, knock(sr, 740, .06) + .3 * glass(sr, 1480, .06, .05)


def dash(rng):
    sr, n = HI, int(HI * .27)
    p = np.linspace(0, 1, n)
    x = svf(noise(rng, n), sr, 500 + 2600 * np.sin(np.pi * p ** .7) ** 2, 1.4) * np.sin(np.pi * p ** .55) ** 1.5
    return sr, x + .15 * tone(sr, sweep(180, 420, n), n) * np.sin(np.pi * p)


def won(rng):
    sr, x = LOW, np.zeros(int(LOW * 2.7))
    seq = ((0, (62, 65, 70), .3), (.3, (64, 67, 72), .3), (.6, (62, 66, 69, 74), 1.9))
    for at, notes, d in seq:
        rel = .1 if d < 1 else 1.0
        place(x, 1.3 * voices(sr, notes, d, "ah", rng, .03, rel), sr * at)
        for m in notes:
            place(x, .4 * horn(sr, m - 12, d, .03, rel), sr * at)
        place(x, .8 * thump(sr, 140, 50, .4, 2), sr * at)
    for i, m in enumerate((74, 78, 81, 86, 90, 93)):
        place(x, .4 * bell(sr, hz(m), 1.4, .9), sr * (.65 + i * .11))
    return sr, reverb(x, sr, 1.5, .35, rng, 0)


def lost(rng):
    sr, x = LOW, np.zeros(int(LOW * 2.7))
    for at, notes, d in ((0, (57, 62, 65), .55), (.55, (55, 58, 63), .55), (1.1, (50, 53, 57), 1.5)):
        place(x, 1.2 * voices(sr, notes, d, "oo", rng, .05, .15 if d < 1 else 1.1), sr * at)
        place(x, .5 * horn(sr, notes[0] - 12, d, .05, .15 if d < 1 else 1.0), sr * at)
    place(x, 1.0 * bell(sr, hz(38), 1.6, 1.8), sr * 1.1)
    place(x, .9 * thump(sr, 110, 36, .7, 2), sr * 1.1)
    return sr, reverb(x, sr, 1.6, .35, rng, 0)


## name: (function, loudness target of the loudest 50 ms, A-weighted dBFS)
SOUNDS = {}
for _e in range(6):
    SOUNDS[f"cast_{_e}"] = (lambda rng, e=_e: cast(e, rng), -23)
    SOUNDS[f"blend_{_e}"] = (lambda rng, e=_e: blend(e, rng), -18)
SOUNDS |= {
    "explode": (explode, -17), "foe_die": (foe_die, -20), "foe_block": (foe_block, -22), "hurt": (hurt, -20),
    "down": (down, -20), "revive": (revive, -20), "wave": (wave, -19), "clear": (clear, -19), "boss": (boss, -18),
    "pick": (pick, -20), "reroll": (reroll, -21), "hover": (hover, -27), "dash": (dash, -23),
    "won": (won, -18), "lost": (lost, -19),
}


def a_weight(x, sr):
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / sr), 1) ** 2
    g = 12194 ** 2 * f ** 2 / ((f + 20.6 ** 2) * np.sqrt((f + 107.7 ** 2) * (f + 737.9 ** 2)) * (f + 12194 ** 2)) * 1.259
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def loudness(x, sr):
    w = min(len(x), int(sr * .05))
    p = np.convolve(a_weight(x, sr) ** 2, np.ones(w) / w, "valid")
    return db(np.sqrt(p.max()))


def finish(x, sr, target):
    """Trim DC and rumble, fade the ends, set loudness, then keep peaks below -3 dBFS."""
    x = np.concatenate([np.zeros(16), x])
    pad = np.zeros(sr // 4)
    x = shape(np.concatenate([pad, x, pad]), sr, 35)[len(pad):-len(pad)]
    fade = min(int(sr * .5), len(x) // 3)
    x = x * adsr(sr, len(x), .001, fade / sr)
    ceil = 10 ** (-3.2 / 20)
    for _ in range(4):
        x = x * 10 ** ((target - loudness(x, sr)) / 20)
        knee = ceil * .6
        over = np.abs(x) > knee
        x[over] = np.sign(x[over]) * (knee + (ceil - knee) * np.tanh((np.abs(x[over]) - knee) / (ceil - knee)))
    win = adsr(sr, len(x), .001, .01)
    return x - win * x.sum() / win.sum()
