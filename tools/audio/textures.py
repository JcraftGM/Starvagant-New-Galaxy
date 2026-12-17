"""Texturas continuas (ruido modelado) para música y ambientes. Devuelven estéreo (2, N)."""
import numpy as np

from synth import (SR, n_, tt, pink, brown, noise, lp, hp, bp, stft_filter, rng_, env_perc)


def _lfo(t, Lsec, cycles, ph=0.0):
    return np.sin(2 * np.pi * cycles * t / Lsec + ph)


def wind(N, Lsec, seed=0, center=450, depth=0.9, bw=0.55, gust=0.45, cycles=(3, 5)):
    r = rng_(seed)
    out = []
    for c in range(2):
        x = pink(N, seed + 11 * c)
        ph1, ph2 = r.uniform(0, 6.28, 2)

        def g(f, t, ph1=ph1, ph2=ph2):
            fc = center * 2 ** (depth * (0.6 * _lfo(t, Lsec, cycles[0], ph1) + 0.4 * _lfo(t, Lsec, cycles[1], ph2)))
            fl = np.log2(np.maximum(f, 20) / fc)
            amp = 1 - gust + gust * (0.5 + 0.5 * _lfo(t, Lsec, cycles[1] + 2, ph2 * 1.7))
            return np.exp(-(fl / bw) ** 2) * amp
        out.append(stft_filter(x, g))
    y = np.stack(out)
    return y / (np.std(y) + 1e-9) * 0.25


def whistle(N, Lsec, seed=0, center=1400):
    """Viento helado silbante: banda estrecha que se mueve."""
    return wind(N, Lsec, seed, center=center, depth=0.5, bw=0.12, gust=0.8, cycles=(4, 7))


def rumble(N, Lsec, seed=0, fc=110):
    r = rng_(seed)
    t = tt(N)
    y = np.stack([lp(brown(N, seed + c), fc, 2) for c in range(2)])
    sw = 0.65 + 0.35 * _lfo(t, Lsec, 2, r.uniform(0, 6.28))
    y = y * sw
    return y / (np.std(y) + 1e-9) * 0.3


def rain(N, Lsec, seed=0, density=1500, heavy=0.6):
    r = rng_(seed)
    t = tt(N)
    base = np.stack([bp(noise(N, seed + c), 700, 9000, 2) for c in range(2)])
    base *= 0.8 + 0.2 * _lfo(t, Lsec, 3, r.uniform(0, 6))
    base = base / (np.std(base) + 1e-9) * 0.18 * heavy
    drops = np.zeros((2, N))
    k = int(density * N / SR)
    pos = r.integers(0, N - 600, k)
    ch = r.integers(0, 2, k)
    dn = n_(0.008)
    dt = tt(dn)
    for i in range(k):
        f = r.uniform(1800, 6500)
        a = r.uniform(0.01, 0.06)
        drops[ch[i], pos[i]:pos[i] + dn] += a * np.sin(2 * np.pi * f * dt) * np.exp(-dt / 0.0018)
    return base + drops


def embers(N, Lsec, seed=0, rate=6.0):
    r = rng_(seed)
    hiss = np.stack([hp(noise(N, seed + c), 3500) for c in range(2)]) * 0.015
    y = hiss
    k = int(rate * N / SR)
    for _ in range(k):
        p = r.integers(0, N - SR // 10)
        c = r.integers(0, 2)
        burst = int(r.integers(1, 5))
        for b in range(burst):
            q = p + int(r.uniform(0, 0.05) * SR)
            m = n_(0.004)
            y[c, q:q + m] += r.uniform(0.05, 0.25) * hp(noise(m, int(r.integers(1e9))), 1500) * np.linspace(1, 0, m)
    return y


def crickets(N, Lsec, seed=0, voices=5):
    """Insectos alienígenas: trinos pulsados a diferentes ritmos."""
    r = rng_(seed)
    t = tt(N)
    y = np.zeros((2, N))
    for v in range(voices):
        f = r.uniform(3200, 6800)
        rate = r.uniform(18, 45)
        chirp_rate = r.uniform(0.3, 1.2)
        duty = r.uniform(0.25, 0.6)
        tr = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * rate * t))
        ch = (np.sin(2 * np.pi * chirp_rate * t + r.uniform(0, 6)) > (1 - 2 * duty)).astype(float)
        ch = lp(ch, 30, 1)
        car = np.sin(2 * np.pi * f * t) * lp(tr, 400, 1) * ch
        p = r.uniform(-0.8, 0.8)
        a = (p + 1) * np.pi / 4
        g = r.uniform(0.01, 0.03)
        y[0] += car * np.cos(a) * g
        y[1] += car * np.sin(a) * g
    return y


def bubbling(N, Lsec, seed=0, rate=5.0):
    """Burbujeo de lava: gotas graves de tono ascendente."""
    r = rng_(seed)
    y = np.zeros((2, N))
    k = int(rate * N / SR)
    for _ in range(k):
        d = r.uniform(0.06, 0.2)
        m = n_(d)
        tq = tt(m)
        f0 = r.uniform(60, 220)
        fr = f0 * (1 + 2.5 * tq / d)
        b = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.sin(np.pi * tq / d) ** 2
        p = r.integers(0, N - m)
        c = r.uniform(-0.7, 0.7)
        a = (c + 1) * np.pi / 4
        g = r.uniform(0.05, 0.2)
        y[0, p:p + m] += b * g * np.cos(a)
        y[1, p:p + m] += b * g * np.sin(a)
    return y


TEXTURES = dict(wind=wind, whistle=whistle, rumble=rumble, rain=rain, embers=embers,
                crickets=crickets, bubbling=bubbling)
