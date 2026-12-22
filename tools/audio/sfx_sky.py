"""Efectos de «El cielo manda»: fumarola que estalla, ráfaga helada, nota de hielo y trueno.

    python tools/audio/sfx_sky.py assets/audio/sfx [nombre…]
"""
import sys
import numpy as np

import synth as S
import instruments as I
import sfx
from synth import SR, n_, tt, midi_hz, noise, lp, hp, bp, env_perc, rng_
from sfx import _sweep, _verb, _place, _whoosh


def _rumble(n, seed, top):
    """Retumbe grave sin lo que ya no se oye (por debajo de 34 Hz solo roba volumen)."""
    x = hp(lp(S.brown(n, seed), top, 2), 34, 4)
    return x / (np.abs(x).max() + 1e-9)


def eruption():
    """Golpe grave, chorro de gas a presión y piedras que caen."""
    dur = 3.6
    n = n_(dur)
    t = tt(n)
    y = np.zeros(n)
    _place(y, I.kick(31, 38) * 1.7, 0.0)
    _place(y, I.kick(32, 46) * 0.9, 0.09)
    boom = np.sin(2 * np.pi * np.cumsum(_sweep(74, 27, n)) / SR) * env_perc(n, 0.004, 0.55) * 1.3
    jet = S.stft_filter(noise(n, 33), lambda f, tq: np.exp(-(np.log2(np.maximum(f, 20) / (1500 * 2 ** (-2.6 * tq / dur))) / 1.25) ** 2))
    jet *= np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.95) * 1.5
    rumble = _rumble(n, 34, 150) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 1.1) * 1.5
    y += boom + jet + rumble
    r = rng_(35)
    for i in range(16):      # piedras
        at = 0.75 + r.random() * 1.9
        m = n_(0.09)
        f = r.uniform(240, 900)
        k = (np.sin(2 * np.pi * f * tt(m)) + bp(noise(m, 40 + i), 500, 3200) * 0.8) * env_perc(m, 0.0008, 0.016)
        _place(y, k * r.uniform(0.12, 0.4), at)
    return _verb(np.stack([y, np.roll(y, n_(0.004))]), 2.2, 0.32, 0.35)


def gust():
    """Viento que cruza de un lado a otro, con silbido y granos de hielo."""
    dur = 4.6
    n = n_(dur)
    t = tt(n)
    swell = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.6
    body = S.stft_filter(noise(n, 51), lambda f, tq: np.exp(-(np.log2(np.maximum(f, 20) / (380 * 2 ** (1.7 * np.sin(np.pi * np.clip(tq / dur, 0, 1))))) / 0.95) ** 2))
    whistle = S.stft_filter(noise(n, 52), lambda f, tq: np.exp(-((f - (900 + 700 * np.sin(np.pi * np.clip(tq / dur, 0, 1)) + 90 * np.sin(5.2 * tq))) / 55.0) ** 2))
    y = (body * 1.5 + whistle * 1.5) * swell
    y += _rumble(n, 53, 120) * swell * 0.6
    r = rng_(54)
    for i in range(34):      # hielo que golpea
        m = n_(0.12)
        f = r.uniform(3200, 7600)
        k = np.sin(2 * np.pi * f * tt(m)) * env_perc(m, 0.0005, 0.018)
        _place(y, k * r.uniform(0.02, 0.1), 0.9 + abs(r.normal(1.3, 0.7)))
    p = np.linspace(-0.75, 0.75, n)
    a = (p + 1) * np.pi / 4
    return _verb(np.stack([y * np.cos(a), y * np.sin(a)]), 1.8, 0.25, 0.6)


def ice_note():
    """Re5 de hielo: a tono 1 suena la nota de partida; el juego la sube y la baja."""
    f = float(midi_hz(74))
    n = n_(1.9)
    t = tt(n)
    y = np.zeros(n)
    for k, a, d in ((1.0, 1.0, 0.62), (2.0, 0.34, 0.4), (2.76, 0.26, 0.24), (5.4, 0.14, 0.1), (8.93, 0.06, 0.05)):
        y += a * np.sin(2 * np.pi * f * k * t + 0.6 * np.sin(2 * np.pi * 4.6 * t) * (k == 1.0) * 0.12) * env_perc(n, 0.002, d)
    _place(y, I.glass(f, 1.2, 61)[:n] * 0.35, 0.0)
    m = n_(0.05)
    _place(y, hp(noise(m, 62), 3500) * env_perc(m, 0.0004, 0.006) * 0.4, 0.0)      # crujido al pisar
    _place(y, np.sin(2 * np.pi * 180 * tt(m)) * env_perc(m, 0.001, 0.014) * 0.4, 0.0)
    return _verb(y, 1.7, 0.4, 0.9)


def thunder():
    """Rayo cercano: chasquido seco, desgarro y retumbe."""
    dur = 3.4
    n = n_(dur)
    t = tt(n)
    y = np.zeros(n)
    r = rng_(71)
    m = n_(0.02)
    for i in range(12):      # el desgarro son muchos chasquidos seguidos
        _place(y, hp(noise(m, 72 + i), 900) * env_perc(m, 0.0002, 0.005) * r.uniform(0.6, 1.5), abs(r.normal(0.0, 0.055)))
    tear = S.stft_filter(noise(n, 90), lambda f, tq: np.exp(-(np.log2(np.maximum(f, 20) / (2600 * 2 ** (-3.6 * np.clip(tq / 1.1, 0, 1)))) / 1.3) ** 2))
    y += tear * env_perc(n, 0.002, 0.26) * 1.9
    y += np.sin(2 * np.pi * np.cumsum(_sweep(95, 30, n)) / SR) * env_perc(n, 0.003, 0.4) * 1.1
    roll = _rumble(n, 91, 210) * (0.6 + 0.4 * np.sin(2 * np.pi * 2.3 * t + 1.0) * np.sin(2 * np.pi * 0.7 * t))
    y += roll * np.clip(t / 0.08, 0, 1) * np.exp(-t / 1.0) * 1.7
    return _verb(np.stack([y, np.roll(y, n_(0.006))]), 2.6, 0.35, 0.35)


MINE = {"eruption": eruption, "gust": gust, "ice_note": ice_note, "thunder": thunder}
sfx.SFX.update(MINE)
sfx.MAXLEN.update({"eruption": (4.4, 0.8), "gust": (5.0, 0.6), "ice_note": (2.2, 0.5), "thunder": (4.2, 0.9)})

if __name__ == "__main__":
    for nm in (sys.argv[2:] or list(MINE)):
        y = sfx.build(nm, sys.argv[1], -20.0 if nm == "ice_note" else -14.0)
        print(f"{nm}: {y.shape[-1] / SR:.2f} s · pico {20 * np.log10(np.abs(y).max()):.1f} dB")
