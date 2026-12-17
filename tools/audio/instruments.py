"""Instrumentos sintéticos (cada función devuelve un array mono)."""
import numpy as np

from synth import (SR, n_, tt, midi_hz, sine, phase_of, harm_amps, wavetable, wt_osc,
                   env_ar, env_perc, env_adsr, lp, hp, bp, noise, rng_)


def pad_voice(f, dur, kind="saw", bright=1.0, attack=1.5, release=2.0, detune_c=7, seed=0,
              vib=0.0):
    """Nota de pad con 3 voces desafinadas. Devuelve (L, R)."""
    r = rng_(seed)
    n = n_(dur + release)
    t = tt(n)
    tab = wavetable(harm_amps(f, kind, bright))
    out = np.zeros((2, n))
    for i, dc in enumerate((-detune_c, 0, detune_c)):
        ff = f * 2 ** (dc / 1200)
        if vib:
            fr = ff * (1 + vib * np.sin(2 * np.pi * r.uniform(0.15, 0.4) * t + r.uniform(0, 6.28)))
            ph = (phase_of(fr, n) + r.uniform()) % 1.0
        else:
            ph = (phase_of(ff, n) + r.uniform()) % 1.0
        v = wt_osc(tab, ph)
        g = (0.7, 1.0, 0.7)[i]
        p = (-0.6, 0.0, 0.6)[i]
        a = (p + 1) * np.pi / 4
        out[0] += v * g * np.cos(a)
        out[1] += v * g * np.sin(a)
    e = env_ar(n, attack, release)
    # respiración lenta de amplitud
    e *= 1 + 0.12 * np.sin(2 * np.pi * r.uniform(0.07, 0.2) * t + r.uniform(0, 6.28))
    return out * e * 0.35


def bell(f, decay=2.0, ratio=3.5, index=2.2, bright=1.0, seed=0):
    n = n_(decay * 4.5)
    t = tt(n)
    ie = index * bright * np.exp(-t / (decay * 0.35))
    m = np.sin(2 * np.pi * f * ratio * t)
    y = np.sin(2 * np.pi * f * t + ie * m) * env_perc(n, 0.002, decay)
    y += 0.35 * np.sin(2 * np.pi * f * 2.756 * t) * env_perc(n, 0.001, decay * 0.3)
    y += 0.15 * np.sin(2 * np.pi * f * 5.404 * t) * env_perc(n, 0.001, decay * 0.12) * bright
    return y * 0.5


def glass(f, decay=2.5, seed=0):
    """Campana cristalina, casi pura, con un parcial inarmónico brillante."""
    n = n_(decay * 4.5)
    t = tt(n)
    y = np.sin(2 * np.pi * f * t) * env_perc(n, 0.004, decay)
    y += 0.25 * np.sin(2 * np.pi * f * 2.0 * t) * env_perc(n, 0.002, decay * 0.5)
    y += 0.18 * np.sin(2 * np.pi * f * 4.07 * t) * env_perc(n, 0.001, decay * 0.15)
    y += 0.08 * np.sin(2 * np.pi * f * 6.83 * t) * env_perc(n, 0.001, decay * 0.07)
    # leve batido
    y *= 1 + 0.05 * np.sin(2 * np.pi * 3.1 * t)
    return y * 0.5


def pluck(f, decay=0.9, bright=1.0, seed=0):
    """Pulsado tipo kalimba orgánica."""
    n = n_(decay * 4)
    t = tt(n)
    y = np.zeros(n)
    for k, (h, a) in enumerate(((1, 1), (2, .3), (3, .2), (5.95, .25 * bright), (8.2, .08 * bright))):
        if f * h > 16000:
            continue
        y += a * np.sin(2 * np.pi * f * h * t + k) * np.exp(-t / (decay / (1 + 1.2 * k)))
    nz = hp(noise(n_(0.01), seed), 2000) * np.linspace(1, 0, n_(0.01)) * 0.15 * bright
    y[:len(nz)] += nz
    na = n_(0.002)
    y[:na] *= np.linspace(0, 1, na)
    return y * 0.5


def marimba(f, decay=0.6, seed=0):
    n = n_(decay * 4)
    t = tt(n)
    y = np.sin(2 * np.pi * f * t) * np.exp(-t / decay)
    y += 0.4 * np.sin(2 * np.pi * f * 3.93 * t) * np.exp(-t / (decay * 0.2))
    y += 0.12 * np.sin(2 * np.pi * f * 9.2 * t) * np.exp(-t / (decay * 0.06))
    na = n_(0.002)
    y[:na] *= np.linspace(0, 1, na)
    return y * 0.55


def lead(f, dur, kind="flute", seed=0, glide_from=None):
    """Voz solista sin palabras (flauta/ocarina sintética)."""
    r = rng_(seed)
    rel = 0.35
    n = n_(dur + rel)
    t = tt(n)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.25) / 0.4, 0, 1)
    fr = np.full(n, f) * vib
    if glide_from:
        g = n_(0.08)
        fr[:g] *= np.geomspace(glide_from / f, 1, g)
    ph = phase_of(fr, n)
    if kind == "flute":
        y = np.sin(2 * np.pi * ph) + 0.18 * np.sin(4 * np.pi * ph) + 0.06 * np.sin(6 * np.pi * ph)
        br = bp(noise(n, seed), f * 1.5, min(f * 4, 16000)) * 0.05
        y = y + br
        e = env_adsr(n, 0.07, 0.3, 0.8, rel)
    elif kind == "syn":
        tab = wavetable(harm_amps(f, "tri", 1.5))
        y = wt_osc(tab, ph)
        e = env_adsr(n, 0.04, 0.4, 0.7, rel)
    elif kind == "alien":  # timbre vocal-ish sin voz: armónicos con formante
        tab = wavetable(harm_amps(f, "saw", 1.2) * (1 + 2.5 * np.exp(-((np.arange(1, 41) * f - 900) / 350) ** 2)))
        y = wt_osc(tab, ph)
        y = lp(y, 3000)
        e = env_adsr(n, 0.12, 0.3, 0.75, rel)
    else:
        raise ValueError(kind)
    return y * e * 0.4


def bass(f, dur, kind="sine", seed=0):
    rel = 0.6
    n = n_(dur + rel)
    t = tt(n)
    if kind == "sine":
        y = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t) + 0.08 * np.sin(6 * np.pi * f * t)
        y = np.tanh(1.3 * y)
        e = env_adsr(n, 0.4, 0.5, 0.85, rel)
    elif kind == "pulse":
        tab = wavetable(harm_amps(f, "saw", 0.6))
        y = wt_osc(tab, phase_of(f, n))
        e = env_adsr(n, 0.008, 0.18, 0.3, 0.15)
    elif kind == "sub":
        y = np.sin(2 * np.pi * f * t)
        e = env_adsr(n, 0.6, 0.5, 0.9, rel)
    else:
        raise ValueError(kind)
    return y * e * 0.5


def sparkle(f, seed=0):
    n = n_(0.6)
    t = tt(n)
    y = np.sin(2 * np.pi * f * t) * env_perc(n, 0.003, 0.12)
    y += 0.3 * np.sin(2 * np.pi * f * 2.01 * t) * env_perc(n, 0.002, 0.05)
    return y * 0.4


# ------------------------------------------------------------ percusión
def kick(seed=0, f=52):
    n = n_(0.5)
    t = tt(n)
    fr = f * (1 + 1.4 * np.exp(-t / 0.04))
    y = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / 0.22)
    y += lp(noise(n, seed), 1500) * np.exp(-t / 0.01) * 0.3
    return np.tanh(1.5 * y) * 0.6


def tom(f=90, decay=0.4, seed=0):
    n = n_(decay * 3)
    t = tt(n)
    fr = f * (1 + 0.6 * np.exp(-t / 0.05))
    y = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / decay)
    y += 0.3 * np.sin(2 * np.pi * np.cumsum(fr * 1.58) / SR) * np.exp(-t / (decay * 0.4))
    y += bp(noise(n, seed), 200, 1500) * np.exp(-t / 0.03) * 0.4
    return y * 0.6


def shaker(seed=0, decay=0.04):
    n = n_(0.15)
    t = tt(n)
    y = hp(noise(n, seed), 5000) * env_perc(n, 0.006, decay)
    return y * 0.25


def rim(seed=0):
    n = n_(0.12)
    t = tt(n)
    y = (np.sin(2 * np.pi * 1700 * t) + 0.5 * np.sin(2 * np.pi * 2730 * t)) * np.exp(-t / 0.02)
    y += bp(noise(n, seed), 2000, 6000) * np.exp(-t / 0.008) * 0.5
    return y * 0.3


def thunder(dur=6.0, seed=0, dist=0.5):
    r = rng_(seed)
    n = n_(dur)
    t = tt(n)
    x = noise(n, seed)
    low = lp(x, 120 + 200 * (1 - dist), 2) * 4
    crack = bp(x, 600, 3500) * np.exp(-t / (0.15 + 0.2 * dist)) * (1 - dist) * 1.5
    # rodar: varios golpes de amplitud
    rollenv = np.zeros(n)
    for _ in range(int(r.integers(3, 7))):
        c = r.uniform(0.0, dur * 0.5)
        w = r.uniform(0.3, 1.5)
        rollenv += r.uniform(0.3, 1.0) * np.exp(-((t - c) / w) ** 2)
    env = env_perc(n, 0.05 + 0.3 * dist, dur * 0.35) * (0.5 + rollenv)
    return (low * env + crack) * 0.5
