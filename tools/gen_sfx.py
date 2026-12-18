#!/usr/bin/env python3
"""Offline sound designer for CONFLICT.

Renders every sound effect, ambience loop and music track to
assets/audio/ (WAV for effects, OGG for loops and music). The game loads
these files automatically (Audio._load_override); if a file is missing the
old in-code synth is used, so nothing ever breaks.

Run:  python3 tools/gen_sfx.py            (everything)
      python3 tools/gen_sfx.py sfx|amb|music
"""
import os
import subprocess
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(7)


# ------------------------------------------------------------------ basics
def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return rng.uniform(-1, 1, int(dur * SR))


def pink(dur):
    n = int(dur * SR)
    w = np.fft.rfft(rng.standard_normal(n))
    f = np.arange(len(w))
    f[0] = 1
    w /= np.sqrt(f)
    x = np.fft.irfft(w, n)
    return x / (np.abs(x).max() + 1e-9)


def brown(dur):
    x = np.cumsum(rng.standard_normal(int(dur * SR)))
    x = hp(x, 20)
    return x / (np.abs(x).max() + 1e-9)


def _sos(kind, f, order=2):
    nyq = SR / 2
    if isinstance(f, (list, tuple)):
        f = [min(max(v, 10), nyq * 0.95) / nyq for v in f]
    else:
        f = min(max(f, 10), nyq * 0.95) / nyq
    return signal.butter(order, f, btype=kind, output="sos")


def lp(x, f, order=2):
    return signal.sosfilt(_sos("lowpass", f, order), x)


def hp(x, f, order=2):
    return signal.sosfilt(_sos("highpass", f, order), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("bandpass", [lo, hi], order), x)


def env_exp(dur, decay, attack=0.002):
    t = t_axis(dur)
    return np.minimum(1, t / max(attack, 1e-5)) * np.exp(-t / decay)


def env_ad(dur, attack, power=2.0):
    t = t_axis(dur)
    k = t / dur
    return np.minimum(1, t / max(attack, 1e-5)) * (1 - k) ** power


def sweep(f0, f1, dur, curve=1.0, wave="sine"):
    t = t_axis(dur)
    k = (t / dur) ** curve
    f = f0 * (f1 / f0) ** k if f0 > 0 and f1 > 0 else f0 + (f1 - f0) * k
    ph = np.cumsum(f) / SR
    return osc(ph, wave)


def osc(ph, wave="sine"):
    fr = ph - np.floor(ph)
    if wave == "square":
        return np.where(fr < 0.5, 1.0, -1.0)
    if wave == "saw":
        return 2 * fr - 1
    if wave == "tri":
        return 4 * np.abs(fr - 0.5) - 1
    return np.sin(2 * np.pi * ph)


def tone(f, dur, wave="sine"):
    return osc(f * t_axis(dur), wave)


def mix(*parts):
    """parts: (signal, offset_seconds, gain) tuples or bare arrays."""
    items = []
    for p in parts:
        if isinstance(p, tuple):
            s, off, g = (p + (1.0,))[:3] if len(p) == 2 else p
        else:
            s, off, g = p, 0.0, 1.0
        items.append((np.asarray(s, float), int(off * SR), g))
    n = max(len(s) + o for s, o, _ in items)
    out = np.zeros(n)
    for s, o, g in items:
        out[o:o + len(s)] += s * g
    return out


def pad(x, dur):
    n = int(dur * SR)
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])


def impulse_response(dur, decay, bright=6000, predelay=0.0, stereo=False, seed=0):
    r = np.random.default_rng(seed)
    n = int(dur * SR)
    t = np.arange(n) / SR
    chans = []
    for c in range(2 if stereo else 1):
        x = r.standard_normal(n) * np.exp(-t / decay)
        # high frequencies die faster: blend in a darker copy over time
        dark = lp(x, bright * 0.25)
        k = np.clip(t / dur, 0, 1)
        x = lp(x, bright) * (1 - k) + dark * k
        # sparse early reflections
        for i in range(6):
            p = int(r.uniform(0.004, 0.05) * SR)
            if p < n:
                x[p] += r.uniform(0.3, 0.7) * (1 if r.random() > 0.5 else -1)
        x = np.concatenate([np.zeros(int(predelay * SR)), x])
        chans.append(x / np.sqrt(np.sum(x ** 2)))
    return chans if stereo else chans[0]


_IR = {}


def reverb(x, wet=0.25, size=1.2, decay=0.35, bright=6000):
    key = (size, decay, bright)
    if key not in _IR:
        _IR[key] = impulse_response(size, decay, bright, seed=int(size * 100 + decay * 10))
    w = signal.fftconvolve(x, _IR[key])
    out = np.zeros(len(w))
    out[:len(x)] += x * (1 - wet * 0.5)
    out += w * wet
    return out


def stereo_reverb(L, R, wet=0.25, size=2.5, decay=0.8, bright=5000):
    irl, irr = impulse_response(size, decay, bright, stereo=True, seed=99)
    wl = signal.fftconvolve(L, irl)[:len(L)]
    wr = signal.fftconvolve(R, irr)[:len(R)]
    return L * (1 - wet * 0.5) + wl * wet, R * (1 - wet * 0.5) + wr * wet


def softclip(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def fade_tail(x, dur=0.01):
    n = min(len(x), int(dur * SR))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def trim(x, thresh=1.5e-3):
    idx = np.where(np.abs(x) > thresh * np.abs(x).max())[0]
    if len(idx) == 0:
        return x
    return fade_tail(x[:idx[-1] + 1], 0.02)


def norm(x, peak_db=-1.0):
    m = np.abs(x).max()
    if m < 1e-9:
        return x
    return x / m * 10 ** (peak_db / 20)


# ------------------------------------------------------------------ writers
def write_wav(name, x, level_db=-1.0, keep_level=False):
    x = trim(np.asarray(x, float))
    if not keep_level:
        x = norm(x, level_db)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def write_ogg(name, L, R, level_db=-1.5, quality=4):
    m = max(np.abs(L).max(), np.abs(R).max())
    g = 10 ** (level_db / 20) / (m + 1e-9)
    st = np.stack([L * g, R * g], 1)
    data = (np.clip(st, -1, 1) * 32767).astype("<i2")
    tmp = os.path.join("/tmp", name + ".wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    path = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis",
                    "-q:a", str(quality), path], check=True)
    os.remove(tmp)


def loopify(x, xfade):
    """Make x (len L + xfade) loop seamlessly: crossfade the tail into the head."""
    n = int(xfade * SR)
    body = x[:-n].copy()
    k = np.linspace(0, 1, n)
    body[:n] = body[:n] * np.sqrt(k) + x[-n:] * np.sqrt(1 - k)
    return body


# ================================================================== SFX
def outdoor(x, wet=0.18, size=0.9, decay=0.22):
    return reverb(x, wet, size, decay, 7000)


def sfx():
    S = {}
    # ---------------------------------------------------------- weapons
    def blaster():
        click = hp(noise(0.012), 2500) * env_exp(0.012, 0.003)
        zap = sweep(2400, 260, 0.14, 0.45) * env_exp(0.14, 0.05)
        fm = np.sin(2 * np.pi * np.cumsum(np.linspace(1700, 300, int(0.12 * SR))) / SR
                    + 2.2 * np.sin(2 * np.pi * np.cumsum(np.linspace(3400, 600, int(0.12 * SR))) / SR))
        fm *= env_exp(0.12, 0.035)
        body = lp(noise(0.08), 1800) * env_exp(0.08, 0.02)
        thump = sweep(160, 55, 0.12) * env_exp(0.12, 0.04)
        x = mix((click, 0, 0.8), (zap, 0, 0.45), (fm, 0, 0.35), (body, 0, 0.6), (thump, 0, 0.9))
        return outdoor(softclip(x, 1.8), 0.22, 1.0, 0.25)
    S["shoot_blaster"] = blaster()

    def scatter():
        blast = lp(noise(0.5), 3200) * env_exp(0.5, 0.07)
        crack = hp(noise(0.03), 1500) * env_exp(0.03, 0.006)
        sub = sweep(95, 38, 0.35) * env_exp(0.35, 0.11)
        mid = bp(noise(0.25), 300, 900) * env_exp(0.25, 0.05)
        pump1 = hp(noise(0.03), 900) * env_exp(0.03, 0.006) + bp(tone(1800, 0.03), 1200, 2400) * env_exp(0.03, 0.01) * 0.3
        pump2 = hp(noise(0.035), 700) * env_exp(0.035, 0.008)
        x = mix((crack, 0, 1.0), (blast, 0, 1.0), (sub, 0, 1.3), (mid, 0, 0.7))
        x = softclip(x, 2.4)
        x = outdoor(x, 0.3, 1.4, 0.35)
        return mix((x, 0, 1.0), (pump1, 0.42, 0.25), (pump2, 0.55, 0.28))
    S["shoot_scatter"] = scatter()

    def rail():
        charge = sweep(400, 3800, 0.07, 0.6, "saw") * np.linspace(0.1, 1, int(0.07 * SR))
        charge = bp(charge, 600, 6000)
        crack = hp(noise(0.04), 2000) * env_exp(0.04, 0.008)
        boom = sweep(140, 34, 0.6) * env_exp(0.6, 0.18)
        ring = sum(np.sin(2 * np.pi * f * t_axis(0.9)) * a for f, a in ((1870, 0.5), (2711, 0.3), (4120, 0.2)))
        ring *= env_exp(0.9, 0.22)
        zap = sweep(3200, 180, 0.4, 0.4) * env_exp(0.4, 0.12)
        x = mix((charge, 0, 0.35), (crack, 0.07, 1.0), (boom, 0.07, 1.2), (ring, 0.07, 0.18), (zap, 0.07, 0.35),
                (lp(noise(0.4), 2500) * env_exp(0.4, 0.09), 0.07, 0.6))
        return reverb(softclip(x, 2.0), 0.35, 2.2, 0.6, 6000)
    S["shoot_rail"] = rail()

    def nova():
        pop = sweep(220, 70, 0.18, 0.5) * env_exp(0.18, 0.06)
        air = bp(noise(0.3), 300, 2500) * env_ad(0.3, 0.02, 2.5)
        tube = sum(np.sin(2 * np.pi * f * t_axis(0.25)) for f in (310, 470)) * env_exp(0.25, 0.05)
        clk = hp(noise(0.02), 2000) * env_exp(0.02, 0.004)
        x = mix((pop, 0, 1.2), (air, 0, 0.5), (tube, 0, 0.15), (clk, 0, 0.4))
        return outdoor(softclip(x, 1.6), 0.25, 1.2, 0.3)
    S["shoot_nova"] = nova()

    def boom():
        sub = sweep(70, 26, 1.6, 0.7) * env_exp(1.6, 0.45)
        body = lp(noise(1.8), 900) * env_exp(1.8, 0.35)
        crack = hp(noise(0.08), 1200) * env_exp(0.08, 0.02)
        mid = bp(noise(1.0), 200, 1500) * env_exp(1.0, 0.18)
        debris = np.zeros(int(1.6 * SR))
        for _ in range(45):
            p = int(rng.uniform(0.08, 1.4) * SR)
            d = hp(noise(0.012), rng.uniform(1500, 5000)) * env_exp(0.012, 0.003) * rng.uniform(0.1, 0.35) * np.exp(-p / SR * 1.5)
            debris[p:p + len(d)] += d[:len(debris) - p]
        x = mix((crack, 0, 1.0), (sub, 0, 1.6), (body, 0, 1.2), (mid, 0, 0.8), (debris, 0, 0.6))
        return reverb(softclip(x, 2.8), 0.35, 3.0, 0.9, 4000)
    S["nova_boom"] = boom()

    def arc():
        n = int(0.12 * SR)
        x = np.zeros(n)
        for _ in range(26):
            p = int(rng.uniform(0, 0.1) * SR)
            d = hp(noise(0.006), 1200) * env_exp(0.006, 0.0015) * rng.uniform(0.4, 1)
            x[p:p + len(d)] += d[:n - p]
        buzz = osc(np.cumsum(120 + 40 * rng.standard_normal(n).cumsum() / 400) / SR, "saw")
        buzz = bp(buzz, 200, 3000) * env_ad(0.12, 0.005, 1.5)
        hiss = bp(noise(0.12), 3000, 9000) * env_ad(0.12, 0.003, 2)
        return outdoor(softclip(mix((x, 0, 1.0), (buzz, 0, 0.5), (hiss, 0, 0.3)), 2.0), 0.12, 0.6, 0.15)
    S["shoot_arc"] = arc()

    S["shot_far"] = reverb(lp(mix((noise(0.06) * env_exp(0.06, 0.012), 0, 1.0),
                                  (sweep(110, 50, 0.2) * env_exp(0.2, 0.06), 0, 0.8)), 1400), 0.7, 2.5, 0.8, 2500)
    S["boom_far"] = reverb(lp(mix((brown(1.5) * env_exp(1.5, 0.35), 0, 1.0),
                                  (sweep(55, 25, 1.2) * env_exp(1.2, 0.4), 0, 1.0)), 500), 0.7, 3.5, 1.2, 1500)

    def clack(f=2500, dur=0.025, decay=0.004):
        return hp(noise(dur), f) * env_exp(dur, decay) + \
            bp(tone(f * 0.9, dur), f * 0.6, f * 1.4) * env_exp(dur, decay * 2) * 0.35

    def thunk(f=180, dur=0.08):
        return sweep(f * 1.6, f, dur) * env_exp(dur, dur * 0.25) + lp(noise(dur), f * 6) * env_exp(dur, dur * 0.15) * 0.6

    S["dry_fire"] = outdoor(mix((clack(3000, 0.02, 0.003), 0, 1.0), (clack(1800, 0.02, 0.004), 0.035, 0.5)), 0.1)
    S["weapon_switch"] = outdoor(mix((bp(noise(0.18), 800, 5000) * env_ad(0.18, 0.04, 2), 0, 0.35),
                                     (clack(2200, 0.03), 0.12, 0.8), (thunk(220, 0.06), 0.13, 0.6),
                                     (clack(3400, 0.02, 0.003), 0.2, 0.4)), 0.1)
    S["reload_blaster"] = outdoor(mix((clack(1800), 0.0, 0.7), (bp(noise(0.25), 1000, 4000) * env_ad(0.25, 0.05), 0.12, 0.25),
                                      (thunk(160, 0.09), 0.75, 0.8), (clack(2600), 0.77, 0.7),
                                      (sweep(500, 1800, 0.25, 1, "tri") * env_ad(0.25, 0.1, 1) * 0.25, 1.05, 1.0),
                                      (clack(3200, 0.025, 0.003), 1.35, 0.9), (thunk(240, 0.06), 1.36, 0.5)), 0.12)
    parts = [(clack(1500), 0.0, 0.6)]
    for i in range(4):
        parts += [(thunk(260 + 20 * i, 0.07), 0.25 + i * 0.32, 0.7), (clack(2600, 0.02), 0.26 + i * 0.32, 0.4)]
    parts += [(clack(1600, 0.04, 0.01), 1.6, 0.9), (thunk(120, 0.1), 1.62, 0.7), (clack(2100, 0.04, 0.008), 1.78, 0.9)]
    S["reload_scatter"] = outdoor(mix(*parts), 0.12)
    S["reload_rail"] = outdoor(mix((thunk(110, 0.12), 0.0, 0.8), (clack(1400, 0.05, 0.012), 0.02, 0.6),
                                   (sweep(200, 2600, 1.2, 1.6, "saw") * env_ad(1.2, 0.9, 0.3) * 0.18, 0.5, 1.0),
                                   (lp(sweep(100, 300, 1.2, 1.0, "square"), 900) * env_ad(1.2, 0.9, 0.3) * 0.2, 0.5, 1.0),
                                   (clack(2800, 0.04, 0.006), 1.85, 1.0), (thunk(90, 0.15), 1.86, 1.0),
                                   (np.sin(2 * np.pi * 3100 * t_axis(0.3)) * env_exp(0.3, 0.06) * 0.25, 1.9, 1.0)), 0.15)
    parts = [(thunk(150, 0.08), 0.0, 0.7)]
    for i in range(6):
        parts.append((clack(2000 + (i % 2) * 600, 0.02, 0.004), 0.3 + i * 0.13, 0.55))
    parts += [(thunk(90, 0.14), 1.3, 1.0), (clack(1400, 0.05, 0.01), 1.32, 0.7), (clack(2500, 0.03), 1.9, 0.9)]
    S["reload_nova"] = outdoor(mix(*parts), 0.12)
    S["reload_arc"] = outdoor(mix((clack(1700), 0.0, 0.7),
                                  (bp(noise(0.3), 2000, 8000) * env_ad(0.3, 0.01, 3), 0.1, 0.3),
                                  (sweep(150, 1700, 1.3, 2.0, "saw") * env_ad(1.3, 1.1, 0.2) * 0.2, 0.3, 1.0),
                                  (sweep(150 * 1.01, 1700 * 1.01, 1.3, 2.0, "saw") * env_ad(1.3, 1.1, 0.2) * 0.2, 0.3, 1.0),
                                  (hp(noise(0.05), 3000) * env_exp(0.05, 0.01), 1.6, 1.0), (thunk(200, 0.07), 1.62, 0.8)), 0.15)

    for i in range(3):
        f = rng.uniform(700, 1100)
        S["impact_%d" % (i + 1)] = outdoor(mix((hp(noise(0.03), 1500) * env_exp(0.03, 0.006), 0, 0.8),
                                               (bp(noise(0.12), f * 0.5, f * 2) * env_exp(0.12, 0.025), 0, 1.0),
                                               (thunk(rng.uniform(120, 200), 0.08), 0, 0.5)), 0.2)
        f = rng.uniform(2200, 3600)
        ring = sum(np.sin(2 * np.pi * f * m * t_axis(0.5)) * a for m, a in ((1, 0.6), (1.47, 0.3), (2.09, 0.2)))
        S["impact_metal_%d" % (i + 1)] = outdoor(mix((hp(noise(0.015), 3000) * env_exp(0.015, 0.003), 0, 0.8),
                                                     (ring * env_exp(0.5, 0.09), 0, 0.5)), 0.2)
        n = int(0.35 * SR)
        k = np.linspace(-1, 1, n)
        amp = np.exp(-(k * 2.4) ** 2)
        dop = np.cumsum(np.where(k < 0, rng.uniform(1300, 1700), rng.uniform(700, 900))) / SR
        wh = bp(noise(0.35), 1200, 6000) * amp * 0.8 + np.sin(2 * np.pi * dop) * amp * 0.25
        S["whiz_%d" % (i + 1)] = wh

    # ---------------------------------------------------------- movement
    def footstep(surface, i):
        r = np.random.default_rng(100 + i + hash(surface) % 1000)
        if surface == "concrete":
            heel = lp(noise(0.05), r.uniform(1800, 2600)) * env_exp(0.05, 0.008)
            toe = hp(noise(0.06), 1500) * env_exp(0.06, 0.012)
            grit = bp(noise(0.08), 3000, 9000) * env_ad(0.08, 0.01, 2) * 0.25
            x = mix((thunk(r.uniform(90, 130), 0.06), 0, 0.6), (heel, 0, 1.0), (toe, r.uniform(0.03, 0.05), 0.45), (grit, 0.02, 1.0))
            return outdoor(x, 0.15, 0.6, 0.12)
        if surface == "metal":
            f = r.uniform(380, 520)
            ring = sum(np.sin(2 * np.pi * f * m * t_axis(0.35)) * a for m, a in ((1, 0.5), (2.31, 0.3), (3.7, 0.2)))
            x = mix((thunk(r.uniform(80, 110), 0.08), 0, 0.9), (hp(noise(0.03), 1200) * env_exp(0.03, 0.006), 0, 0.8),
                    (ring * env_exp(0.35, 0.07), 0, 0.22), (hp(noise(0.03), 2000) * env_exp(0.03, 0.006), 0.04, 0.35))
            return outdoor(x, 0.2, 0.8, 0.2)
        if surface == "sand":
            x = mix((bp(noise(0.16), 400, 4500) * env_ad(0.16, 0.02, 2.2), 0, 1.0),
                    (lp(noise(0.08), 500) * env_exp(0.08, 0.02), 0, 0.6),
                    (bp(noise(0.1), 2500, 8000) * env_ad(0.1, 0.03, 2), 0.05, 0.35))
            return outdoor(x, 0.08, 0.5, 0.1)
        if surface == "grass":
            crunch = np.zeros(int(0.18 * SR))
            for _ in range(18):
                p = int(r.uniform(0, 0.12) * SR)
                d = bp(noise(0.01), 1500, 7000) * env_exp(0.01, 0.002) * r.uniform(0.3, 1)
                crunch[p:p + len(d)] += d[:len(crunch) - p]
            x = mix((crunch * env_ad(0.18, 0.005, 1.5), 0, 1.0), (lp(noise(0.08), 400) * env_exp(0.08, 0.02), 0, 0.7))
            return outdoor(x, 0.08, 0.5, 0.1)
        if surface == "wet":
            x = np.zeros(int(0.25 * SR))
            for _ in range(10):
                p = int(r.uniform(0, 0.12) * SR)
                f0 = r.uniform(900, 2400)
                d = sweep(f0, f0 * 1.8, 0.03) * env_exp(0.03, 0.008) * r.uniform(0.2, 0.6)
                x[p:p + len(d)] += d[:len(x) - p]
            x += bp(noise(0.25), 1500, 8000) * env_ad(0.25, 0.01, 3) * 0.5
            return x
        return np.zeros(10)

    for s in ("concrete", "metal", "sand", "grass", "wet"):
        for i in range(4):
            S["step_%s_%d" % (s, i + 1)] = footstep(s, i)

    cloth = lambda d, lo=600, hi=5000: bp(noise(d), lo, hi) * env_ad(d, d * 0.3, 1.5)
    S["jump"] = outdoor(mix((cloth(0.22), 0, 0.7), (footstep("concrete", 9), 0, 0.6),
                            (sweep(180, 260, 0.15) * env_ad(0.15, 0.02) * 0.15, 0, 1.0)), 0.1)
    S["land"] = outdoor(mix((thunk(70, 0.18), 0, 1.2), (lp(noise(0.12), 1500) * env_exp(0.12, 0.03), 0, 0.9),
                            (cloth(0.2, 1000, 6000), 0.02, 0.35),
                            (clack(2400, 0.02, 0.004), 0.06, 0.25), (clack(3100, 0.02, 0.004), 0.09, 0.15)), 0.15)
    S["crouch"] = cloth(0.25, 400, 4000) * 0.6
    S["slide"] = bp(noise(0.5), 300, 3000) * env_ad(0.5, 0.05, 1.2)

    # ---------------------------------------------------------- combat feedback
    S["hit"] = mix((np.sin(2 * np.pi * 2900 * t_axis(0.06)) * env_exp(0.06, 0.015), 0, 0.6),
                   (np.sin(2 * np.pi * 4350 * t_axis(0.05)) * env_exp(0.05, 0.01), 0, 0.3),
                   (hp(noise(0.012), 5000) * env_exp(0.012, 0.002), 0, 0.5))
    S["hit_head"] = mix((S["hit"], 0, 0.8), (np.sin(2 * np.pi * 1450 * t_axis(0.2)) * env_exp(0.2, 0.05), 0.0, 0.4))
    S["hurt"] = mix((lp(noise(0.25), 500) * env_exp(0.25, 0.05), 0, 1.0), (sweep(140, 50, 0.25) * env_exp(0.25, 0.07), 0, 1.2),
                    (bp(noise(0.2), 1500, 4000) * env_exp(0.2, 0.03), 0, 0.2))
    beat = mix((sweep(70, 45, 0.12) * env_exp(0.12, 0.04), 0, 1.0), (sweep(65, 42, 0.12) * env_exp(0.12, 0.04), 0.22, 0.7))
    S["heartbeat"] = lp(pad(beat, 0.95), 300)

    def sparkle(freqs, step, vol=1.0, decay=0.08):
        parts = []
        for i, f in enumerate(freqs):
            d = 0.6
            s = sum(np.sin(2 * np.pi * f * m * t_axis(d)) * a for m, a in ((1, 0.7), (2.0, 0.2), (3.01, 0.1)))
            parts.append((s * env_exp(d, decay * (3 if i == len(freqs) - 1 else 1)), i * step, vol))
        return mix(*parts)

    S["tag"] = reverb(mix((sparkle([1318.5, 1760, 2093, 2637], 0.045, 0.5), 0, 1.0),
                          (sweep(300, 90, 0.3) * env_exp(0.3, 0.08), 0, 0.8),
                          (hp(noise(0.06), 4000) * env_exp(0.06, 0.015), 0, 0.4)), 0.3, 1.5, 0.4)
    S["tagged"] = reverb(lp(mix((sweep(900, 110, 0.6, 0.6, "saw") * env_exp(0.6, 0.2), 0, 0.5),
                                (sweep(120, 40, 0.8) * env_exp(0.8, 0.3), 0, 1.0),
                                (brown(0.8) * env_exp(0.8, 0.2), 0, 0.5)), 1800), 0.35, 2.0, 0.6)
    S["respawn"] = reverb(mix((bp(noise(0.6), 500, 6000) * env_ad(0.6, 0.45, 0.8), 0, 0.5),
                              (sweep(200, 900, 0.5, 1.5) * env_ad(0.5, 0.4, 0.5), 0, 0.35),
                              (sparkle([1046.5, 1568], 0.06, 0.25), 0.45, 1.0)), 0.3, 1.5, 0.4)
    S["shield_break"] = reverb(mix((sparkle([2637, 1975, 1568, 1318], 0.025, 0.4, 0.05), 0, 1.0),
                                   (hp(noise(0.2), 3000) * env_exp(0.2, 0.05), 0, 0.5)), 0.25, 1.2, 0.3)
    S["miss"] = mix((sweep(620, 360, 0.12, 1, "tri") * env_ad(0.12, 0.005), 0, 0.6))

    # ---------------------------------------------------------- UI
    def ui_click(f=1500):
        return mix((np.sin(2 * np.pi * f * t_axis(0.05)) * env_exp(0.05, 0.012), 0, 0.6),
                   (hp(noise(0.01), 4000) * env_exp(0.01, 0.002), 0, 0.5),
                   (np.sin(2 * np.pi * f * 1.5 * t_axis(0.04)) * env_exp(0.04, 0.008), 0.012, 0.25))
    S["click"] = reverb(ui_click(1500), 0.15, 0.5, 0.1)
    S["hover"] = mix((np.sin(2 * np.pi * 2400 * t_axis(0.03)) * env_exp(0.03, 0.006), 0, 0.4), (hp(noise(0.006), 6000) * env_exp(0.006, 0.001), 0, 0.2))
    S["back"] = reverb(mix((ui_click(1100), 0, 1.0), (ui_click(800), 0.05, 0.7)), 0.15, 0.5, 0.1)
    S["tick"] = np.sin(2 * np.pi * 3200 * t_axis(0.015)) * env_exp(0.015, 0.003)
    S["whoosh"] = reverb(bp(noise(0.35), 400, 5000) * env_ad(0.35, 0.12, 1.6) +
                         sweep(300, 1200, 0.35, 1.5) * env_ad(0.35, 0.15, 2) * 0.12, 0.2, 0.8, 0.2)
    S["locked"] = mix((lp(tone(150, 0.12, "square"), 1500) * env_ad(0.12, 0.005, 1), 0, 0.5),
                      (lp(tone(150, 0.12, "square"), 1500) * env_ad(0.12, 0.005, 1), 0.15, 0.5))
    S["unlock"] = reverb(mix((sparkle([1046.5, 1318.5, 1568, 2093, 2637], 0.06, 0.5, 0.12), 0, 1.0),
                             (bp(noise(0.8), 3000, 10000) * env_ad(0.8, 0.3, 1.5), 0, 0.15)), 0.35, 2.0, 0.6)
    S["medal"] = reverb(mix((thunk(300, 0.08), 0, 0.5), (clack(4000, 0.03, 0.005), 0, 0.6),
                            (sum(np.sin(2 * np.pi * f * t_axis(1.0)) * a for f, a in ((2093, 0.5), (3136, 0.3), (4186, 0.2))) * env_exp(1.0, 0.25), 0.01, 0.5),
                            (sparkle([1568, 2093], 0.08, 0.3, 0.1), 0.12, 1.0)), 0.3, 1.8, 0.5)
    S["achievement"] = reverb(sparkle([783.99, 1046.5, 1318.5, 1568, 2093], 0.07, 0.5, 0.15), 0.35, 2.0, 0.6)

    def chord_hit(freqs, dur, vol=0.3, decay=0.5, wave="saw"):
        x = sum(lp(osc(f * t_axis(dur), wave) + osc(f * 1.006 * t_axis(dur), wave), 2500) for f in freqs)
        return x * env_exp(dur, decay, 0.01) * vol

    S["level_up"] = reverb(mix((chord_hit([523.25, 659.25, 783.99], 0.18, 0.2, 0.1), 0, 1.0),
                               (chord_hit([587.33, 739.99, 880], 0.18, 0.2, 0.1), 0.16, 1.0),
                               (chord_hit([659.25, 830.61, 987.77, 1318.5], 1.4, 0.25, 0.5), 0.32, 1.0),
                               (sparkle([1318.5, 1975.5, 2637], 0.05, 0.25), 0.32, 1.0)), 0.35, 2.2, 0.7)
    S["beep"] = reverb(mix((np.sin(2 * np.pi * 880 * t_axis(0.16)) * env_ad(0.16, 0.003, 1), 0, 0.6),
                           (lp(tone(880, 0.16, "square"), 3000) * env_ad(0.16, 0.003, 1.5), 0, 0.2)), 0.25, 1.0, 0.3)
    S["go"] = reverb(mix((chord_hit([880, 1108.7, 1318.5], 0.6, 0.25, 0.25), 0, 1.0),
                         (sweep(80, 40, 0.4) * env_exp(0.4, 0.15), 0, 0.8),
                         (bp(noise(0.5), 1000, 8000) * env_ad(0.5, 0.01, 2), 0, 0.2)), 0.35, 1.6, 0.5)
    S["win"] = reverb(mix((chord_hit([523.25, 659.25, 783.99], 0.2, 0.2, 0.12), 0, 1.0),
                          (chord_hit([587.33, 739.99, 880], 0.2, 0.2, 0.12), 0.2, 1.0),
                          (chord_hit([659.25, 830.61, 987.77], 0.2, 0.2, 0.12), 0.4, 1.0),
                          (chord_hit([698.46, 880, 1046.5, 1396.9], 2.2, 0.28, 0.8), 0.6, 1.0),
                          (sweep(60, 35, 0.6) * env_exp(0.6, 0.2), 0.6, 1.0),
                          (sparkle([2093, 2637, 3136, 4186], 0.06, 0.15), 0.6, 1.0)), 0.4, 2.5, 0.9)
    S["lose"] = reverb(mix((chord_hit([392, 466.16, 587.33], 0.45, 0.2, 0.3, "tri"), 0, 1.0),
                           (chord_hit([349.23, 415.3, 523.25], 0.45, 0.2, 0.3, "tri"), 0.4, 1.0),
                           (chord_hit([293.66, 349.23, 440], 2.0, 0.22, 0.8, "tri"), 0.8, 1.0),
                           (sweep(55, 30, 1.5) * env_exp(1.5, 0.5), 0.8, 0.8)), 0.4, 2.5, 0.9)
    S["capture"] = reverb(mix((sparkle([523.25, 659.25, 783.99, 1046.5], 0.08, 0.5, 0.1), 0, 1.0),
                              (chord_hit([523.25, 783.99], 0.8, 0.15, 0.3), 0.24, 1.0)), 0.3, 1.8, 0.5)
    S["zone_lost"] = reverb(mix((chord_hit([659.25, 783.99], 0.18, 0.2, 0.1, "square"), 0, 1.0),
                                (chord_hit([523.25, 622.25], 0.18, 0.2, 0.1, "square"), 0.18, 1.0),
                                (chord_hit([392, 466.16], 0.6, 0.2, 0.2, "square"), 0.36, 1.0)), 0.3, 1.5, 0.4)
    S["objective"] = reverb(sparkle([587.33, 880, 1174.66], 0.07, 0.5, 0.1), 0.3, 1.5, 0.4)
    S["pickup"] = reverb(mix((sparkle([659.25, 987.77, 1318.5], 0.05, 0.5, 0.08), 0, 1.0),
                             (sweep(400, 1600, 0.15) * env_ad(0.15, 0.01) * 0.2, 0, 1.0)), 0.25, 1.0, 0.3)
    S["chat"] = reverb(mix((np.sin(2 * np.pi * 1318.5 * t_axis(0.12)) * env_exp(0.12, 0.03), 0, 0.5),
                           (np.sin(2 * np.pi * 1760 * t_axis(0.15)) * env_exp(0.15, 0.04), 0.07, 0.5)), 0.2, 0.8, 0.2)
    S["thunder_1"] = reverb(lp(mix((brown(3.5) * env_ad(3.5, 0.05, 1.5), 0, 1.0),
                                 (hp(noise(0.15), 800) * env_exp(0.15, 0.04), 0, 0.3),
                                 (brown(2.0) * env_ad(2.0, 0.4, 2), 0.5, 0.8)), 700), 0.5, 4.0, 1.5, 1500)
    S["thunder_2"] = reverb(lp(mix((brown(4.5) * env_ad(4.5, 1.2, 1.8), 0, 1.0),
                                   (brown(1.5) * env_ad(1.5, 0.05, 2), 1.1, 0.7)), 500), 0.5, 4.0, 1.5, 1200)

    levels = {"hover": -14, "tick": -12, "heartbeat": -2, "whiz_1": -3, "whiz_2": -3, "whiz_3": -3}
    for name, x in S.items():
        write_wav(name, x, levels.get(name, -1.0))
    print("sfx:", len(S))


# ================================================================== AMBIENCE (stereo loops)
def ambience():
    L0 = 24.0
    XF = 2.0
    D = L0 + XF

    def bed(lo, hi, amp, slow=0.08):
        a = bp(pink(D), lo, hi)
        mod = 1 + 0.35 * np.sin(2 * np.pi * slow * t_axis(D) + rng.uniform(0, 6))
        return a * mod * amp

    def events(make, count, pan_spread=0.8, vol=(0.3, 1.0)):
        L = np.zeros(int(D * SR))
        R = np.zeros(int(D * SR))
        for _ in range(count):
            s = make()
            p = int(rng.uniform(0, L0 - 0.1) * SR)
            pan = rng.uniform(-pan_spread, pan_spread)
            g = rng.uniform(*vol)
            n = min(len(s), len(L) - p)
            L[p:p + n] += s[:n] * g * np.sqrt((1 - pan) / 2)
            R[p:p + n] += s[:n] * g * np.sqrt((1 + pan) / 2)
        return L, R

    def wind(amp=1.0, lo=150, hi=900):
        return bed(lo, hi, amp, 0.05), bed(lo, hi, amp, 0.07)

    def gull():
        d = rng.uniform(0.35, 0.6)
        f = rng.uniform(1300, 1700)
        k = t_axis(d) / d
        fr = f * (1 + 0.45 * np.sin(np.pi * k) - 0.3 * k)
        s = osc(np.cumsum(fr) / SR, "saw") * 0.5 + np.sin(2 * np.pi * np.cumsum(fr * 2) / SR) * 0.3
        s = bp(s, 900, 5000) * np.sin(np.pi * k) ** 1.5
        out = s
        for _ in range(int(rng.integers(0, 3))):
            out = mix((out, 0, 1.0), (s * 0.8, len(out) / SR + rng.uniform(0.05, 0.15), 1.0))
        return reverb(out, 0.4, 2.0, 0.7) * 0.25

    def wave_wash():
        d = rng.uniform(3, 5)
        return lp(pink(d), rng.uniform(1500, 3000)) * np.sin(np.pi * t_axis(d) / d) ** 2

    def creak():
        d = rng.uniform(0.6, 1.4)
        f = rng.uniform(90, 160)
        fr = f * (1 + 0.3 * np.sin(2 * np.pi * rng.uniform(0.5, 1.5) * t_axis(d)))
        s = bp(osc(np.cumsum(fr) / SR, "saw") * (1 + 0.5 * rng.standard_normal(int(d * SR)) * 0.2), 200, 2000)
        return s * np.sin(np.pi * t_axis(d) / d) * 0.15

    def horn():
        d = 3.0
        s = sum(osc(f * t_axis(d), "saw") for f in (98, 98.6, 147))
        s = lp(s, 600) * env_ad(d, 0.4, 1.2)
        return reverb(s, 0.6, 4.0, 1.6, 1200) * 0.12

    def car():
        d = rng.uniform(4, 6)
        k = t_axis(d) / d
        f = 55 * (1.2 - 0.4 * k)
        s = lp(osc(np.cumsum(f) / SR, "saw") + pink(d) * 0.6, 500) * np.exp(-((k - 0.5) * 3.5) ** 2)
        return s * 0.4

    def siren():
        d = 6.0
        k = t_axis(d)
        f = 700 + 250 * np.sin(2 * np.pi * 0.5 * k)
        s = bp(osc(np.cumsum(f) / SR, "tri"), 400, 3000) * np.sin(np.pi * k / d) ** 2
        return reverb(lp(s, 1400), 0.6, 3.0, 1.2) * 0.05

    def clank():
        f = rng.uniform(300, 900)
        d = 1.2
        ring = sum(np.sin(2 * np.pi * f * m * t_axis(d)) * a for m, a in ((1, 0.5), (2.76, 0.3), (5.4, 0.15)))
        s = mix((hp(noise(0.02), 1500) * env_exp(0.02, 0.004), 0, 0.6), (ring * env_exp(d, 0.2), 0, 0.4))
        return reverb(lp(s, 3500), 0.6, 3.0, 1.2, 3000) * 0.35

    def steam():
        d = rng.uniform(1.5, 3)
        return hp(noise(d), 2500) * env_ad(d, 0.1, 1.5) * 0.12

    def bird():
        d = rng.uniform(0.6, 1.4)
        out = np.zeros(int(d * SR))
        notes = int(rng.integers(3, 8))
        base = rng.uniform(2500, 4200)
        for i in range(notes):
            nd = rng.uniform(0.05, 0.12)
            f0 = base * rng.uniform(0.8, 1.25)
            s = sweep(f0, f0 * rng.uniform(0.7, 1.4), nd) * np.sin(np.pi * t_axis(nd) / nd)
            p = int(i * d / notes * SR)
            out[p:p + len(s)] += s[:len(out) - p]
        return reverb(out, 0.3, 1.5, 0.4) * 0.15

    def cricket():
        d = rng.uniform(1.5, 3)
        f = rng.uniform(3800, 4800)
        t = t_axis(d)
        chirp = (np.sin(2 * np.pi * 30 * t) > 0.2) * (np.sin(2 * np.pi * 2.2 * t + rng.uniform(0, 6)) > 0)
        return lp(np.sin(2 * np.pi * f * t) * chirp, 8000) * np.sin(np.pi * t / d) * 0.08

    def crowd():
        L = np.zeros(int(D * SR))
        R = np.zeros(int(D * SR))
        for i in range(16):
            v = bp(pink(D), rng.uniform(250, 400), rng.uniform(1200, 2200))
            v *= 0.6 + 0.4 * np.sin(2 * np.pi * rng.uniform(0.1, 0.4) * t_axis(D) + rng.uniform(0, 6))
            pan = rng.uniform(-0.9, 0.9)
            L += v * np.sqrt((1 - pan) / 2)
            R += v * np.sqrt((1 + pan) / 2)
        return L * 0.15, R * 0.15

    def hum(f, amp):
        t = t_axis(D)
        s = sum(np.sin(2 * np.pi * f * m * t) * a for m, a in ((1, 1), (2, 0.5), (3, 0.25), (4, 0.15)))
        s *= 1 + 0.1 * np.sin(2 * np.pi * 0.2 * t)
        return s * amp

    def finish(name, L, R, level=-6.0):
        L, R = stereo_reverb(L, R, 0.2, 2.0, 0.8, 4000)
        write_ogg(name, loopify(L, XF), loopify(R, XF), level, 3)

    # HARBOR: waves, gulls, creaking boats, distant horn
    wl, wr = wind(0.5, 100, 700)
    el, er = events(wave_wash, 10, 0.9, (0.4, 0.9))
    gl, gr = events(gull, 4, 0.9, (0.6, 1.0))
    cl, cr = events(creak, 5, 0.7)
    hl, hr = events(horn, 1, 0.4, (1, 1))
    finish("amb_harbor", wl + el * 0.35 + gl + cl + hl, wr + er * 0.35 + gr + cr + hr)
    # CITY: traffic rumble, cars passing, siren, wind between buildings
    wl, wr = wind(0.35, 200, 1200)
    rl, rr = bed(40, 300, 1.0, 0.03), bed(40, 300, 1.0, 0.04)
    cl, cr = events(car, 6, 0.9, (0.5, 1.0))
    sl, sr = events(siren, 1, 0.8, (1, 1))
    bl, br = events(bird, 3, 0.9)
    finish("amb_city", wl + rl * 0.5 + cl + sl + bl, wr + rr * 0.5 + cr + sr + br)
    # INDUSTRIAL: electric hum, machinery, distant metal clanks, steam
    t = t_axis(D)
    mach = lp(osc(np.cumsum(np.full(len(t), 46.0)) / SR, "saw"), 300) * (0.7 + 0.3 * (np.sin(2 * np.pi * 1.3 * t) > 0))
    hl = hum(50, 0.05) + mach * 0.15
    kl, kr = events(clank, 7, 0.9, (0.4, 1.0))
    sl, sr = events(steam, 3, 0.9)
    wl, wr = wind(0.3, 150, 800)
    finish("amb_industrial", hl + kl + sl + wl, hl * 0.9 + kr + sr + wr)
    # DESERT: strong gusty wind, sand hiss, rare distant bird
    t = t_axis(D)
    gust = 0.5 + 0.5 * np.sin(2 * np.pi * 0.06 * t) ** 2
    wl, wr = bed(120, 1100, 1.0, 0.05) * gust, bed(120, 1100, 1.0, 0.06) * gust
    hiss = bp(noise(D), 4000, 10000) * gust * 0.08
    bl, br = events(bird, 1, 0.9, (0.5, 0.7))
    finish("amb_desert", wl + hiss + bl, wr + hiss * 0.9 + br)
    # TRAINING BASE: birds, leaves rustle, light wind, distant generator
    wl, wr = wind(0.3, 300, 2500)
    bl, br = events(bird, 12, 0.95)
    gen = hum(60, 0.012)
    finish("amb_base", wl + bl + gen, wr + br + gen)
    # NIGHT layer: crickets
    nl, nr = events(cricket, 22, 0.95, (0.5, 1.0))
    finish("amb_night", nl, nr, -9.0)
    # MENU: arena crowd murmur + low electric hum + occasional cheer swell
    cl, cr = crowd()
    t = t_axis(D)
    swell = np.exp(-((t - 9) / 1.5) ** 2) + 0.7 * np.exp(-((t - 19) / 1.2) ** 2)
    hl = hum(55, 0.02)
    finish("amb_menu", cl * (1 + swell * 1.5) + hl, cr * (1 + swell * 1.5) + hl, -8.0)
    # RAIN: dense hiss + drips + gutter
    base = bp(pink(D), 400, 9000)
    dl, dr = events(lambda: sweep(rng.uniform(1500, 3500), rng.uniform(2500, 5000), 0.02) * env_exp(0.02, 0.005), 700, 1.0, (0.05, 0.25))
    finish("rain", base * 0.6 + dl, bp(pink(D), 400, 9000) * 0.6 + dr, -7.0)
    print("ambience done")


# ================================================================== MUSIC
def music():
    def midi(n):
        return 440.0 * 2 ** ((n - 69) / 12)

    def track(name, bpm, prog, bars, style):
        beat = 60 / bpm
        total = bars * 4 * beat
        tail = 3.0
        n = int((total + tail) * SR)
        L = np.zeros(n)
        R = np.zeros(n)
        side = np.ones(n)
        drums = np.zeros(n)

        def put(buf, s, t0, g=1.0):
            p = int(t0 * SR)
            if p >= n:
                return
            m = min(len(s), n - p)
            buf[p:p + m] += s[:m] * g

        def put_st(s, t0, g, pan):
            put(L, s, t0, g * np.sqrt((1 - pan) / 2) * 1.41)
            put(R, s, t0, g * np.sqrt((1 + pan) / 2) * 1.41)

        def supersaw(f, d, cutoff, voices=5, detune=0.012):
            s = np.zeros(int(d * SR))
            for v in range(voices):
                dv = (v - (voices - 1) / 2) * detune
                s += osc(f * (1 + dv) * t_axis(d) + rng.uniform(0, 1), "saw")
            return lp(s / voices, cutoff, 2)

        def kick():
            d = 0.35
            t = t_axis(d)
            f = 48 + 140 * np.exp(-t * 35)
            return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9) + hp(noise(d), 3000) * np.exp(-t * 200) * 0.2

        def snare():
            d = 0.25
            t = t_axis(d)
            return (bp(noise(d), 1500, 8000) * np.exp(-t * 18) * 0.7 +
                    np.sin(2 * np.pi * 190 * t) * np.exp(-t * 25) * 0.5)

        def clap():
            d = 0.25
            out = np.zeros(int(d * SR))
            for i in range(3):
                s = bp(noise(0.02), 900, 5000) * env_exp(0.02, 0.006)
                p = int(i * 0.011 * SR)
                out[p:p + len(s)] += s
            out += bp(noise(d), 900, 5000) * env_exp(d, 0.05) * 0.6
            return out

        def hat(open_=False):
            d = 0.25 if open_ else 0.05
            return hp(noise(d), 7000) * env_exp(d, 0.08 if open_ else 0.012)

        def tom(f):
            d = 0.3
            t = t_axis(d)
            return np.sin(2 * np.pi * np.cumsum(f * (1 + 0.6 * np.exp(-t * 20))) / SR) * np.exp(-t * 8)

        K, SN, CL, HC, HO = kick(), snare(), clap(), hat(), hat(True)
        energetic = style in ("game", "tension")
        for bar in range(bars):
            chord = prog[bar % len(prog)]
            t0 = bar * 4 * beat
            section = bar // 8   # 0 intro, 1 build, 2 full, 3 break...
            full = section in (2, 3) if style != "tension" else section >= 1
            intro = section == 0
            # ---- pad
            cutoff = 1200 + 1800 * (bar % 8) / 8 if intro else 3200
            for i, note in enumerate(chord):
                s = supersaw(midi(note + 12), 4 * beat, cutoff, 5, 0.01) * env_ad(4 * beat, 0.4, 0.4)
                put_st(s, t0, 0.07 if style == "menu" else 0.05, (-0.5, 0.0, 0.5)[i % 3])
            # ---- bass
            root = midi(chord[0] - 12)
            steps = 8 if energetic else 4
            for k in range(steps):
                d = 4 * beat / steps
                f = root * (2 if (style == "game" and k % 4 == 3) else 1)
                s = lp(osc(f * t_axis(d * 0.9), "saw") + osc(f * 0.5 * t_axis(d * 0.9), "square") * 0.5, 380 + (300 if full else 0))
                s *= env_ad(d * 0.9, 0.005, 0.8)
                if not (intro and style != "menu" and bar < 4):
                    put_st(s, t0 + k * d, 0.22, 0.0)
            # ---- arp / lead
            if not (intro and bar < 4):
                arp = [chord[0], chord[1], chord[2], chord[1] + 12, chord[2] + 12, chord[1] + 12, chord[2], chord[1]]
                sub = 16 if energetic else 8
                for k in range(sub):
                    d = 4 * beat / sub
                    note = arp[k % len(arp)] + 24
                    s = osc(midi(note) * t_axis(d), "square") * 0.5 + osc(midi(note) * 1.003 * t_axis(d), "saw") * 0.5
                    s = lp(s, 2500 if full else 1600) * env_exp(d, d * 0.35, 0.002)
                    put_st(s, t0 + k * d, 0.045, -0.4 if k % 2 else 0.4)
            # lead melody in full sections
            if full and style != "menu":
                mel = [chord[2] + 12, chord[1] + 12, chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[0] + 24, chord[2] + 12, chord[1] + 12]
                for k, nn in enumerate(mel):
                    d = beat / 2
                    f = midi(nn + 12)
                    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t_axis(d * 1.8))
                    ph = np.cumsum(f * vib) / SR
                    s = lp(osc(ph, "saw") * 0.6 + osc(ph * 1.005, "saw") * 0.4, 3000) * env_ad(d * 1.8, 0.01, 1.2)
                    put_st(s, t0 + k * d, 0.05, 0.15)
            if style == "menu" and full:
                for k, nn in enumerate([chord[2] + 24, chord[1] + 24, chord[0] + 24]):
                    d = beat * 1.3
                    s = sum(np.sin(2 * np.pi * midi(nn) * m * t_axis(d)) * a for m, a in ((1, 0.6), (2, 0.25), (3, 0.1)))
                    put_st(s * env_exp(d, 0.4), t0 + k * beat * 1.33, 0.05, 0.3)
            # ---- drums
            if style == "menu" and intro:
                continue
            for b in range(4):
                tb = t0 + b * beat
                if energetic or b % 2 == 0 or full:
                    put(drums, K, tb, 0.85)
                    put(side, -0.55 * np.exp(-t_axis(beat * 0.9) * 7), tb)
                if b in (1, 3) and (full or style == "tension" or section == 1):
                    put(drums, SN if style != "menu" else CL, tb, 0.45)
                    if full:
                        put(drums, CL, tb, 0.2)
                for h in range(4 if energetic else 2):
                    put(drums, HO if (h == 2 and full) else HC, tb + h * beat / (4 if energetic else 2), 0.14 if h % 2 else 0.09)
            if bar % 8 == 7 and energetic:
                for k, f in enumerate((180, 150, 120, 95)):
                    put(drums, tom(f), t0 + 3 * beat + k * beat / 4, 0.4)
            if bar % 8 == 0 and bar > 0:
                put_st(reverb(hp(noise(2.0), 3000) * env_exp(2.0, 0.6), 0.4, 2.0, 0.8), t0, 0.12, 0.0)
            if bar % 8 == 6 and energetic:
                rise = bp(noise(4 * beat), 500, 8000) * np.linspace(0, 1, int(4 * beat * SR)) ** 2
                put_st(rise, t0 + 4 * beat, 0.07, 0.0)
        # tension: ticking clock pulse
        if style == "tension":
            for k in range(int(total / (beat / 2))):
                put(drums, hp(np.sin(2 * np.pi * 2400 * t_axis(0.02)) * env_exp(0.02, 0.004), 1500), k * beat / 2, 0.08)
        side = np.clip(side, 0.35, 1.0)
        L *= side
        R *= side
        L, R = stereo_reverb(L, R, 0.25, 2.5, 0.9, 5000)
        # stereo ping-pong delay (dotted 8th)
        dly = int(beat * 0.75 * SR)
        Ld, Rd = L.copy(), R.copy()
        L[dly:] += Rd[:-dly] * 0.18
        R[2 * dly:] += Ld[:-2 * dly] * 0.14
        L += drums
        R += drums
        # wrap the tail into the start so the loop is seamless
        m = int(total * SR)
        Lw, Rw = L[:m].copy(), R[:m].copy()
        Lw[:n - m] += L[m:]
        Rw[:n - m] += R[m:]
        Lw, Rw = softclip(Lw, 1.2), softclip(Rw, 1.2)
        write_ogg(name, Lw, Rw, -1.5, 4)
        print("music", name, round(total, 1), "s")

    # Am F C G  (menu, chill-heroic)
    track("music_menu", 100, [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]], 32, "menu")
    # Dm Bb F C  (match, driving)
    track("music_game", 126, [[50, 53, 57], [46, 50, 53], [53, 57, 60], [48, 52, 55]], 32, "game")
    # Em C Am B (final minute)
    track("music_tension", 140, [[52, 55, 59], [48, 52, 55], [45, 48, 52], [47, 51, 54]], 16, "tension")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("all", "sfx"):
        sfx()
    if what in ("all", "amb"):
        ambience()
    if what in ("all", "music"):
        music()
