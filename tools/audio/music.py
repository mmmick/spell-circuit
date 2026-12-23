"""Three loops with the same key, tempo, length and chords, so that they can be
crossfaded at the same playback position. Notes and reverb wrap around the end,
which makes the seam exact."""
import numpy as np
from dsp import *

SR = 44100
BPM = 132
BARS = 24
N = round(BARS * 4 * 60 / BPM * SR)
BEAT = N / (BARS * 4)

VOICING = {"Dm": (57, 62, 65), "Bb": (58, 62, 65), "Gm": (58, 62, 67), "F": (57, 60, 65),
           "A": (57, 61, 64), "C": (55, 60, 64), "Eb": (58, 63, 67)}
ROOT = {"Dm": 38, "Bb": 34, "Gm": 31, "F": 41, "A": 33, "C": 36, "Eb": 39}
THIRD = {"Dm": 3, "Bb": 4, "Gm": 3, "F": 4, "A": 4, "C": 4, "Eb": 4}
CHORDS = ("Dm Dm Bb Gm Dm F Gm A " "Dm C Bb F Gm Dm Eb A " "Bb C Dm Dm Gm Eb A A").split()
## (note, beats) per bar; 0 is a rest
THEME = [
    ((69, 3), (67, 1)), ((65, 2), (64, 1), (65, 1)), ((62, 3), (65, 1)), ((67, 2), (70, 2)),
    ((69, 3), (74, 1)), ((72, 2), (69, 2)), ((70, 1), (69, 1), (67, 2)), ((69, 2), (73, 2)),
    ((74, 3), (72, 1)), ((76, 2), (72, 2)), ((74, 2), (77, 1), (74, 1)), ((72, 3), (69, 1)),
    ((70, 2), (74, 2)), ((69, 3), (65, 1)), ((67, 2), (70, 2)), ((69, 2), (64, 2)),
    ((77, 3), (74, 1)), ((76, 2), (79, 2)), ((77, 2), (76, 1), (74, 1)), ((69, 4),),
    ((67, 1), (69, 1), (70, 1), (74, 1)), ((75, 2), (70, 2)), ((73, 2), (76, 1), (73, 1)), ((69, 3), (0, 1)),
]


def tilt(x):
    """Less weight below 130 Hz, more air above 1.8 kHz: small speakers and Vorbis both profit."""
    f = np.fft.rfftfreq(N, 1 / SR)
    g = (.62 + .38 / (1 + (130 / np.maximum(f, 1)) ** 2)) * (1 + .9 / (1 + (1800 / np.maximum(f, 1)) ** 2))
    return np.fft.irfft(np.fft.rfft(x) * g, N)


class Mix:
    def __init__(self, seed):
        self.dry = np.zeros((2, N))
        self.send = np.zeros((2, N))
        self.rng = np.random.default_rng(seed)

    def add(self, x, beat, gain=1.0, pan=0.0, wet=0.2):
        i = (int(round(beat * BEAT)) + np.arange(len(x))) % N
        a = (pan + 1) * np.pi / 4
        for ch, g in enumerate((np.cos(a), np.sin(a))):
            np.add.at(self.dry[ch], i, x * g * gain)
            np.add.at(self.send[ch], i, x * g * gain * wet)

    def render(self, room, level, drive):
        out = np.empty((2, N))
        for ch in range(2):
            ir = np.zeros(N)
            h = impulse(SR, room, self.rng, 180, 5500)
            ir[:len(h)] = h
            out[ch] = self.dry[ch] + np.fft.irfft(np.fft.rfft(self.send[ch]) * np.fft.rfft(ir), N)
            out[ch] = tilt(shape(out[ch], SR, 32, 15000))
        out *= drive / np.sqrt(np.mean(out ** 2)) * .12
        out = np.tanh(out)
        out *= 10 ** (level / 20) / np.sqrt(np.mean(out ** 2))
        ceil = .84
        out = np.where(np.abs(out) > .6, np.sign(out) * (.6 + (ceil - .6) * np.tanh((np.abs(out) - .6) / (ceil - .6))), out)
        # start 20 ms before the first beat, so that the seam is not under a drum hit
        return np.roll(out, 882, axis=1)


_tables = {}


def wave(m, beats, partials, key, a=.01, r=.1, vib=0.0, detune=(0,), rng=None):
    """Wavetable note. The table holds one period, band-limited by the caller."""
    k = (key, m)
    if k not in _tables:
        p = np.arange(4096) / 4096 * TAU
        tab = sum(g * np.sin(n * p) for n, g in partials(hz(m)))
        _tables[k] = np.append(tab, tab[0]) / np.sqrt(np.mean(tab ** 2))
    tab = _tables[k]
    n = int(beats * BEAT + r * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for d in detune:
        f = hz(m + d) * (1 + vib * np.sin(TAU * 5.2 * t + d * 40) * np.minimum(1, t / .4))
        ph = (np.cumsum(f) / SR + (rng.random() if rng else 0)) % 1 * 4096
        i = ph.astype(int)
        out += tab[i] + (tab[i + 1] - tab[i]) * (ph - i)
    return out / np.sqrt(len(detune)) * adsr(SR, n, a, r)


def limited(f, top, slope=1.0):
    return [(k, k ** -slope) for k in range(1, int(top / f) + 1)]


def choir(m, beats, rng, vowel="ah", a=.35, r=.6):
    return wave(m, beats, lambda f: choir_partials(f, SR, vowel), "ch" + vowel, a, r, .004, (-.09, .02, .1), rng)


def organ(m, beats, a=.02, r=.12):
    return wave(m, beats, lambda f: [(k, g) for k, g in ((1, 1), (2, .8), (3, .45), (4, .5), (6, .25), (8, .3), (12, .1)) if k * f < 7000],
                "org", a, r, 0, (0, .04))


def strings(m, beats, top=4200, a=.012, r=.06):
    return wave(m, beats, lambda f: limited(f, top, 1.1), f"st{top}", a, r, 0, (-.07, .07))


def bass(m, beats, drive=2.0):
    x = wave(m, beats * .9, lambda f: limited(f, 1400, 1.0), "bs", .005, .03)
    t = np.arange(len(x)) / SR
    return np.tanh(drive * x * (.55 + .45 * np.exp(-t * 9))) / np.tanh(drive)


def brass(m, beats, top=2600):
    return wave(m, beats, lambda f: limited(f, top, .85), f"br{top}", .05, .15, .004, (-.05, 0, .06))


def harp(m, dur=1.6):
    t = secs(SR, dur)
    f = hz(m)
    x = sum(np.sin(TAU * f * k * t * (1 + .0003 * k * k)) * np.exp(-t * (2.2 + 1.8 * k)) / k ** 1.3 for k in range(1, 8))
    return x * np.minimum(1, t / .003) * adsr(SR, len(t), .001, .2)


def celesta(m, dur=2.2):
    t = secs(SR, dur)
    f = hz(m)
    x = np.sin(TAU * f * t) * np.exp(-t * 2.4) + .35 * np.sin(TAU * f * 4 * t) * np.exp(-t * 9) + .3 * np.sin(TAU * f * 1.003 * t) * np.exp(-t * 2)
    return x * np.minimum(1, t / .002) * adsr(SR, len(t), .001, .3)


class Drums:
    def __init__(self, rng):
        def ns(d, lo, hi, dec):
            t = secs(SR, d)
            return shape(rng.standard_normal(len(t)), SR, lo, hi) * np.exp(-t * dec) * adsr(SR, len(t), .0008, d * .3)

        def drum(f0, f1, d, dec, drive):
            t = secs(SR, d)
            return np.tanh(drive * tone(SR, f1 + (f0 - f1) * np.exp(-t * 40), len(t)) * np.exp(-t * dec)) * adsr(SR, len(t), .001, d * .3)

        self.kick = place(drum(170, 47, .34, 9, 2.4), .35 * ns(.02, 1200, 6000, 150), 0)
        self.snare = place(.8 * ns(.24, 900, 7500, 19), .7 * drum(280, 185, .15, 22, 1.5), 0)
        self.hat = ns(.06, 7000, 14000, 75)
        self.ohat = ns(.25, 6000, 13000, 16)
        self.crash = ns(1.9, 3500, 12000, 2.6)
        self.taiko = place(drum(120, 58, .6, 6.5, 2.2), .3 * ns(.05, 300, 2500, 70), 0)
        self.toms = [place(drum(f * 1.7, f, .36, 9, 1.8), .15 * ns(.03, 800, 4000, 90), 0) for f in (150, 115, 86)]


def theme(first=0, last=BARS, shift=0):
    for bar in range(first, last):
        at = bar * 4
        for m, d in THEME[bar]:
            if m:
                yield at, m + shift, d
            at += d


def calm():
    mx = Mix(11)
    rng = mx.rng
    for bar, c in enumerate(CHORDS):
        b, sec = bar * 4, bar // 8
        for i, m in enumerate(VOICING[c]):
            mx.add(choir(m, 4, rng, "ah" if sec == 2 else "oo", .5, .8), b, .26, (-.5, .1, .5)[i], .5)
        mx.add(organ(ROOT[c] + 12 if ROOT[c] < 34 else ROOT[c], 4, .15, .4), b, .30, 0, .25)
        r, th = ROOT[c] + 24, THIRD[c]
        up = (0, 7, 12, 12 + th, 19, 12 + th, 12, 7)
        fig = up if sec != 1 else (0, 7, 12 + th, 19, 24, 19, 12 + th, 12)
        for i, s in enumerate(fig):
            if sec == 2 and i % 2:
                continue
            mx.add(harp(r + s), b + i / 2, .30 + .06 * (i == 0), -.45 + .13 * i, .45)
    for at, m, d in theme(0, 16):
        mx.add(celesta(m + 12), at, .34, .2, .6)
    for at, m, d in theme(8, 24):
        mx.add(wave(m, d, lambda f: ((1, 1), (2, .3), (3, .16), (4, .04)), "flute", .09, .2, .006), at, .24, -.2, .6)
    for b, m in ((0, 50), (32, 50), (64, 46), (88, 45)):
        mx.add(bell(SR, hz(m), 5, 4.5, .7), b, .28, .3, .8)
    return mx.render(3.2, -21, .9)


def kit(mx, dr, bar, pattern, gain=1.0):
    """16 steps per bar. K kick, S snare, h hat, o open hat, T taiko, 1-3 toms, X crash."""
    lib = {"K": (dr.kick, .95, 0, .05), "S": (dr.snare, .62, .05, .22), "h": (dr.hat, .26, .35, .05), "o": (dr.ohat, .2, .35, .1),
           "T": (dr.taiko, .85, -.15, .35), "1": (dr.toms[0], .6, -.4, .25), "2": (dr.toms[1], .65, 0, .25),
           "3": (dr.toms[2], .7, .4, .25), "X": (dr.crash, .32, -.3, .3)}
    for lane in pattern.split("/"):
        for i, ch in enumerate(lane):
            if ch in lib:
                x, g, pan, wet = lib[ch]
                accent = 1 if i % 4 == 0 else .8 if i % 2 == 0 else .55
                mx.add(x, bar * 4 + i / 4, g * gain * (accent if ch in "hT123" else 1), pan, wet)


def fight():
    mx = Mix(22)
    rng = mx.rng
    dr = Drums(rng)
    for bar, c in enumerate(CHORDS):
        b, sec, r, th = bar * 4, bar // 8, ROOT[c], THIRD[c]
        low = r + 12 if r < 33 else r
        # gallop bass, longer notes under the third part
        steps = ((0, 2, 0), (2, 1, 0), (3, 1, 0), (4, 2, 0), (6, 1, 0), (7, 1, 12), (8, 2, 0), (10, 1, 0), (11, 1, 0), (12, 2, 7), (14, 2, 12))
        if sec == 2:
            steps = ((0, 6, 0), (6, 6, 0), (12, 2, 7), (14, 2, 12))
        for s, d, up in steps:
            mx.add(bass(low + up, d / 4), b + s / 4, .40, 0, .05)
        mx.add(wave(low - 12 if low > 40 else low, 4, lambda f: ((1, 1),), "sub", .01, .05), b, .16, 0, 0)
        fig = ((0, 12, 7, 12, 12 + th, 12, 7, 12) * 2, (12, 7, 12, 12 + th, 19, 12 + th, 12, 7) * 2,
               (0, 7, 12, 12 + th, 19, 12 + th, 24, 19) * 2)[sec]
        for i, s in enumerate(fig):
            mx.add(strings(r + 24 + s, .2), b + i / 4, .19 * (1.25 if i % 4 == 0 else .85), (-.55, .55)[i % 2], .25)
        for i, m in enumerate(VOICING[c]):
            if sec == 2:
                mx.add(choir(m, 4, rng, "ah", .12, .4), b, .22, (-.6, 0, .6)[i], .5)
            else:
                for s in (0, 6, 12) if bar % 2 == 0 else (0, 3, 6, 10):
                    mx.add(organ(m, .35), b + s / 4, .13, (-.4, .1, .5)[i], .35)
        beat = ("K--K--K-K--K----/----S-------S---/h-h-h-h-h-h-h-h-", "K--K--K-K-K---K-/----S--S----S---/hhh-hhh-hhh-hho-",
                "K-----K-----K---/--------S-------/T--T--T-T--T--T-/h---h---h---h---")[sec]
        if bar % 8 == 7:
            beat = "K---K---K---K---/----S-----S-S-SS/1-11--22-223-3-3"
        if bar % 8 == 0:
            beat += "/X"
        kit(mx, dr, bar, beat, .8)
    for at, m, d in theme(8, 16, -12):
        mx.add(brass(m, d * .92), at, .30, -.15, .35)
    for at, m, d in theme(16, 24):
        mx.add(brass(m, d * .95, 3600), at, .24, .15, .4)
        mx.add(strings(m + 12, d * .95, 5200, .04, .15), at, .12, -.3, .5)
    # answer figure over the first part, so that it is not only riff
    for bar, notes in ((1, (62, 65, 69)), (3, (62, 67, 70)), (5, (65, 69, 72)), (7, (64, 69, 73))):
        for i, m in enumerate(notes):
            mx.add(brass(m, (.4, .4, 1.8)[i]), bar * 4 + (1, 1.5, 2)[i], .28, .1, .4)
    return mx.render(1.8, -18, 1.5)


def boss():
    mx = Mix(33)
    rng = mx.rng
    dr = Drums(rng)
    for bar, c in enumerate(CHORDS):
        b, sec, r, th = bar * 4, bar // 8, ROOT[c], THIRD[c]
        low = r + 12 if r < 33 else r
        # sixteenth bass with a flat second push into the next bar
        for i, up in enumerate((0, 0, 12, 0, 0, 12, 0, 0, 0, 0, 12, 0, 7, 6, 1, 1)):
            if sec == 1 and i % 4 == 3:
                continue
            mx.add(bass(low + up, .25, 3.5), b + i / 4, .36 if i % 4 == 0 else .29, 0, .05)
        mx.add(wave(low - 12 if low > 40 else low, 4, lambda f: ((1, 1),), "sub", .01, .05), b, .16, 0, 0)
        neigh = ((12, 11, 12, 12 + th, 12, 11, 7, 12) * 2, (12, 12 + th, 19, 18, 19, 12 + th, 12, 11) * 2,
                 (24, 23, 24, 19, 12 + th, 19, 12, 11) * 2)[sec]
        for i, s in enumerate(neigh):
            mx.add(strings(r + 24 + s, .19, 5200), b + i / 4, .17 * (1.3 if i % 4 == 0 else .85), (-.6, .6)[i // 2 % 2], .25)
        for i, m in enumerate(VOICING[c]):
            mx.add(choir(m + (12 if sec == 2 and i == 0 else 0), 4, rng, "ah", .08, .3), b, .24, (-.7, 0, .7)[i], .5)
            for s in ((0, 3, 6, 8, 11, 14), (0, 6, 12), (0, 2, 4, 6, 8, 10, 12, 14))[sec]:
                mx.add(organ(m + 12, .22), b + s / 4, .10, (-.3, .2, .6)[i], .4)
        beat = ("K-KKK-KKK-KKK-KK/----S-------S---/T-----T---T-T---/h-h-h-h-h-h-h-h-",
                "K-----K-K-----K-/--------S-------/T-TT--T-T-TT--TT/o---o---o---o---",
                "KKK-KKK-KKK-KKKK/----S--S----S-S-/T---T---T---T---/hhhhhhhhhhhhhhhh")[sec]
        if bar % 8 == 7:
            beat = "KKKKKKKKKKKKKKKK/S---S---S-S-SSSS/1-1-2-2-3-3-3333"
        if bar % 4 == 0:
            beat += "/X"
        kit(mx, dr, bar, beat, .8)
        if bar % 4 == 0:
            mx.add(bell(SR, hz(50), 5, 4, 1.5), b, .42, .25, .6)
            mx.add(bell(SR, hz(38), 5, 5, 1.2), b, .30, -.1, .4)
    for at, m, d in theme(0, 24, -12):
        mx.add(brass(m, d * .95, 3200), at, .33, -.1, .35)
        if at >= 64:
            mx.add(brass(m + 12, d * .95, 4500), at, .2, .2, .4)
    for at, m, d in theme(8, 16, 12):
        mx.add(choir(m, d, rng, "ah", .06, .3), at, .24, .25, .7)
    return mx.render(2.0, -17, 1.8)


TRACKS = {"music_calm": calm, "music_fight": fight, "music_boss": boss}
