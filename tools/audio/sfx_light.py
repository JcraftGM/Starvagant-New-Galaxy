"""Efectos de «Luz capturada»: llenar y soltar un frasco, y las salas de luz.

    python tools/audio/sfx_light.py assets/audio/sfx [nombre…]
"""
import sys
import numpy as np

import synth as S
import instruments as I
import sfx
from synth import SR, n_, tt, midi_hz, noise, lp, hp, bp, env_ar, env_perc, rng_
from sfx import _sweep, _verb, _place, _whoosh


def _ping(f, decay, seed=0, bright=1.0):
    """Cristal corto con el golpe de la uña al principio."""
    n = n_(decay * 5 + 0.05)
    t = tt(n)
    y = np.zeros(n)
    for k, a, d in ((1.0, 1.0, 1.0), (2.01, 0.4 * bright, 0.55), (3.98, 0.22 * bright, 0.22), (6.7, 0.1 * bright, 0.1)):
        y += a * np.sin(2 * np.pi * f * k * t) * env_perc(n, 0.002, decay * d)
    m = n_(0.02)
    _place(y, hp(noise(m, seed), 4000) * env_perc(m, 0.0003, 0.003) * 0.25 * bright, 0.0)
    return y * 0.5


def light_in():
    """Dos segundos de luz que llena un frasco: el tono sube como el agua en una botella."""
    dur = 2.05
    n = n_(dur)
    t = tt(n)
    u = t / dur
    fr = midi_hz(62) * 2 ** (u ** 1.5 * 1.0)
    ph = np.cumsum(fr) / SR
    y = (np.sin(2 * np.pi * ph) + 0.5 * np.sin(2 * np.pi * 2 * ph) + 0.22 * np.sin(2 * np.pi * 3.01 * ph)) * 0.5
    y *= (0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(_sweep(5, 13, n)) / SR)) * env_ar(n, 0.25, 0.18) * (0.35 + 0.65 * u)
    air = S.stft_filter(noise(n, 201), lambda f, tq: np.exp(-(np.log2(np.maximum(f, 20) / (700 * 2 ** (2.6 * tq / dur))) / 0.5) ** 2))
    y += air * env_ar(n, 0.3, 0.2) * (0.4 + 0.6 * u) * 0.9
    r = rng_(202)
    scale = [74, 76, 78, 81, 83, 86, 88, 90]
    for i in range(26):      # chispitas, cada vez más seguidas y más altas
        at = dur * (1 - (1 - i / 26) ** 1.0) * 0.96
        k = int(np.clip(i / 26 * len(scale) + r.integers(-1, 2), 0, len(scale) - 1))
        _place(y, _ping(midi_hz(scale[k] + 12), 0.07, 210 + i) * r.uniform(0.1, 0.24), at)
    return _verb(y, 1.1, 0.3, 0.9)


def light_full():
    """El tapón que entra y el frasco que suena lleno."""
    y = np.zeros(n_(1.3))
    m = n_(0.09)
    tm = tt(m)
    cork = np.sin(2 * np.pi * np.cumsum(_sweep(230, 520, m)) / SR) * env_perc(m, 0.001, 0.022)
    cork += bp(noise(m, 221), 700, 2600) * env_perc(m, 0.0005, 0.008) * 0.7
    _place(y, cork * 0.9, 0.0)
    for i, k in enumerate((81, 86, 90)):
        _place(y, _ping(midi_hz(k), 0.3 - 0.05 * i, 222 + i) * (0.7 - 0.12 * i), 0.07 + 0.055 * i)
    return _verb(y, 1.2, 0.3, 0.9)


def light_out():
    """El frasco se abre y la luz sale disparada."""
    dur = 1.1
    n = n_(dur)
    y = np.zeros(n)
    m = n_(0.06)
    pop = np.sin(2 * np.pi * np.cumsum(_sweep(620, 240, m)) / SR) * env_perc(m, 0.0006, 0.016)
    _place(y, pop, 0.0)
    w = _whoosh(n_(0.55), 900, 5200, 231) * env_ar(n_(0.55), 0.03, 0.4) * 0.55
    _place(y, w, 0.02)
    k = n_(0.5)
    glow = np.sin(2 * np.pi * np.cumsum(_sweep(midi_hz(74), midi_hz(86), k)) / SR) * env_perc(k, 0.01, 0.16) * 0.4
    _place(y, glow, 0.02)
    r = rng_(232)
    for i in range(12):
        _place(y, _ping(midi_hz([86, 90, 93, 98][i % 4]), 0.08, 240 + i) * r.uniform(0.12, 0.3), 0.12 + 0.045 * i)
    return _verb(y, 1.3, 0.35, 0.9)


def _stone(n, seed, f=88.0):
    """Piedra uriana que se despierta: grave, con el roce de la losa."""
    t = tt(n)
    y = np.sin(2 * np.pi * f * t) * 0.8 + 0.4 * np.sin(2 * np.pi * f * 1.5 * t) + 0.2 * np.sin(2 * np.pi * f * 2.76 * t)
    rub = bp(S.brown(n, seed), 120, 900)
    return y * 0.5 + rub / (np.abs(rub).max() + 1e-9) * 0.35


def lamp_on():
    """Una lámpara uriana recibe la luz: piedra que vibra y una quinta de cristal."""
    n = n_(1.9)
    t = tt(n)
    y = _stone(n, 251) * np.clip(t / 0.12, 0, 1) * np.exp(-t / 0.55)
    for i, k in enumerate((62, 69, 74, 81)):
        _place(y, _ping(midi_hz(k), 0.55 - 0.08 * i, 252 + i, 0.8) * (0.8 - 0.1 * i), 0.05 + 0.07 * i)
    return _verb(y, 1.8, 0.35, 0.7)


def lamp_off():
    """La lámpara se queda a oscuras: lo mismo, hacia abajo y sin brillo."""
    n = n_(1.2)
    t = tt(n)
    y = _stone(n, 261, 82.0) * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.3) * 0.9
    for i, k in enumerate((81, 74, 69, 62)):
        _place(y, _ping(midi_hz(k), 0.24, 262 + i, 0.4) * 0.5, 0.05 * i)
    return _verb(lp(y, 3800), 1.3, 0.3, 0.4)


def bridge():
    """Un puente de luz se tiende losa a losa."""
    n = n_(1.7)
    y = np.zeros(n)
    for i, k in enumerate((62, 66, 69, 74, 78, 81, 86)):
        _place(y, _ping(midi_hz(k), 0.24, 271 + i, 0.9) * (0.5 + 0.06 * i), 0.085 * i)
        m = n_(0.1)
        _place(y, np.sin(2 * np.pi * (150 + 14 * i) * tt(m)) * env_perc(m, 0.001, 0.03) * 0.5, 0.085 * i)
    t = tt(n)
    hum = (np.sin(2 * np.pi * midi_hz(50) * t) + 0.5 * np.sin(2 * np.pi * midi_hz(57) * t)) * np.clip(t / 0.5, 0, 1) * np.exp(-np.maximum(t - 0.6, 0) / 0.35) * 0.3
    return _verb(y + hum, 1.6, 0.35, 0.8)


def roots():
    """Raíces que crecen: madera que cruje, tierra que se abre y hojas."""
    dur = 2.0
    n = n_(dur)
    t = tt(n)
    y = np.zeros(n)
    r = rng_(281)
    at = 0.0
    i = 0
    while at < 1.5:      # crujidos, primero seguidos y luego sueltos
        m = n_(0.11)
        f = r.uniform(130, 420)
        k = np.sin(2 * np.pi * np.cumsum(_sweep(f, f * r.uniform(0.6, 1.5), m)) / SR) * env_perc(m, 0.0008, 0.018)
        k += bp(noise(m, 282 + i), 350, 2400) * env_perc(m, 0.0006, 0.012) * 0.9
        _place(y, k * r.uniform(0.25, 0.8), at)
        at += r.uniform(0.025, 0.06) + at * 0.07
        i += 1
    groan = lp(sfx._osc(_sweep(62, 104, n) * (1 + 0.03 * np.sin(2 * np.pi * 11 * t)), "saw"), 520) * env_ar(n, 0.2, 0.7) * 0.4
    earth = bp(S.brown(n, 300), 60, 420)
    earth = earth / (np.abs(earth).max() + 1e-9) * env_ar(n, 0.1, 1.0) * 0.5
    leaves = hp(noise(n, 301), 3800) * np.clip((t - 0.7) / 0.5, 0, 1) * np.exp(-np.maximum(t - 1.2, 0) / 0.25) * 0.16
    y += groan + earth + leaves
    for j, k in enumerate((69, 74, 78)):
        _place(y, _ping(midi_hz(k), 0.35, 302 + j, 0.6) * 0.3, 1.15 + 0.08 * j)
    return _verb(y, 1.1, 0.2, 0.5)


def room_won():
    """Sala resuelta: la melodía de la luz sube por las cuatro lámparas y se abre en re mayor."""
    dur = 3.4
    n = n_(dur)
    y = np.zeros(n)
    for i, k in enumerate((62, 69, 74, 78)):
        _place(y, _ping(midi_hz(k + 12), 0.7, 311 + i) * 0.8, 0.16 * i)
        _place(y, I.bell(midi_hz(k), 0.5, 2.0, 1.0) * 0.45, 0.16 * i)
    for k in (50, 57, 62, 66, 69, 74):
        x = I.pad_voice(midi_hz(k), 1.5, "glass", 1.0, 0.5, 1.2, 7, seed=k).mean(axis=0)
        _place(y, x * 0.42, 0.6)
    r = rng_(320)
    for i in range(16):
        _place(y, _ping(midi_hz([86, 90, 93, 98, 102][int(r.integers(0, 5))]), 0.12, 321 + i) * r.uniform(0.08, 0.22), 0.7 + 0.09 * i)
    return _verb(y, 2.2, 0.4, 0.8)


def _grind(dur, seed, lo=90, hi=1500, rough=17.0):
    """Piedra que se arrastra sobre piedra: el roce va a tirones."""
    n = n_(dur)
    t = tt(n)
    r = rng_(seed)
    k = max(4, int(dur * rough))
    jerk = np.interp(np.linspace(0, k, n), np.arange(k + 1), r.uniform(0.35, 1.0, k + 1))
    y = bp(S.brown(n, seed), lo, hi)
    y = y / (np.abs(y).max() + 1e-9) * jerk
    y += bp(noise(n, seed + 1), 1800, 5200) * jerk ** 2 * 0.10
    return y + 0.35 * np.sin(2 * np.pi * np.cumsum(46 + 9 * jerk) / SR) * jerk


def gate():
    """Una losa de piedra enorme se hunde en su ranura y toca fondo."""
    n = n_(2.5)
    y = np.zeros(n)
    m = n_(1.55)
    _place(y, _grind(1.55, 331) * env_ar(m, 0.08, 0.12) * np.linspace(0.6, 1.0, m), 0.05)
    k = n_(0.8)
    thud = np.sin(2 * np.pi * np.cumsum(_sweep(92, 38, k)) / SR) * env_perc(k, 0.002, 0.17) * 1.5
    thud += lp(noise(k, 333), 700) * env_perc(k, 0.001, 0.05) * 1.1
    _place(y, thud, 1.58)
    r = rng_(334)
    for i in range(9):      # piedrecitas que caen después
        q = n_(0.05)
        _place(y, bp(noise(q, 335 + i), 1200, 5200) * env_perc(q, 0.0005, 0.007) * r.uniform(0.1, 0.35), 1.68 + r.uniform(0, 0.6))
    return _verb(y, 1.9, 0.3, 0.4)


def slab():
    """Una losa sale de la niebla y encaja."""
    n = n_(0.75)
    y = np.zeros(n)
    m = n_(0.3)
    _place(y, _grind(0.3, 351, 140, 1900, 30) * env_ar(m, 0.06, 0.05) * 0.55, 0.0)
    k = n_(0.3)
    knock = np.sin(2 * np.pi * np.cumsum(_sweep(210, 118, k)) / SR) * env_perc(k, 0.001, 0.05)
    knock += bp(noise(k, 353), 500, 2600) * env_perc(k, 0.0005, 0.012) * 0.7
    _place(y, knock, 0.29)
    _place(y, _ping(midi_hz(74), 0.18, 354, 0.4) * 0.22, 0.3)
    return _verb(y, 1.2, 0.3, 0.5)


def mirror():
    """El aro de un espejo gira en su pie: tres dientes y el cristal que canta al pararse."""
    n = n_(1.1)
    y = np.zeros(n)
    for i, at in enumerate((0.0, 0.075, 0.16)):
        m = n_(0.08)
        t = tt(m)
        tick = (np.sin(2 * np.pi * (820 + 130 * i) * t) + 0.6 * np.sin(2 * np.pi * (2310 + 190 * i) * t)) * env_perc(m, 0.0006, 0.012)
        tick += bp(noise(m, 361 + i), 1500, 6500) * env_perc(m, 0.0004, 0.006) * 0.8
        _place(y, tick * (0.5 + 0.14 * i), at)
    w = n_(0.24)
    _place(y, _whoosh(w, 1200, 3400, 365) * env_ar(w, 0.05, 0.12) * 0.18, 0.0)
    for i, k in enumerate((81, 88)):
        _place(y, _ping(midi_hz(k), 0.26, 366 + i, 0.9) * (0.55 - 0.15 * i), 0.18 + 0.03 * i)
    return _verb(y, 1.4, 0.3, 0.8)


MINE = {f.__name__: f for f in (light_in, light_full, light_out, lamp_on, lamp_off, bridge, roots, room_won, gate, slab, mirror)}
sfx.SFX.update(MINE)
sfx.MAXLEN.update({"light_in": (2.6, 0.5), "light_full": (1.5, 0.5), "light_out": (1.5, 0.5), "lamp_on": (2.4, 0.8),
                   "lamp_off": (1.5, 0.5), "bridge": (2.0, 0.6), "roots": (2.3, 0.5), "room_won": (4.2, 1.2),
                   "gate": (2.9, 0.8), "slab": (1.0, 0.35), "mirror": (1.3, 0.5)})

if __name__ == "__main__":
    for nm in (sys.argv[2:] or list(MINE)):
        y = sfx.build(nm, sys.argv[1], -16.0 if nm.startswith("light") else -15.0)
        print(f"{nm}: {y.shape[-1] / SR:.2f} s · pico {20 * np.log10(np.abs(y).max()):.1f} dB")
