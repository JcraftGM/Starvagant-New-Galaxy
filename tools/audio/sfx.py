"""Efectos de sonido de Starvagant New Galaxy (sintetizados, sin samples)."""
import sys
import numpy as np

import synth as S
import instruments as I
from synth import SR, n_, tt, midi_hz, noise, lp, hp, bp, reson, env_perc, env_ar, rng_


def _sweep(f0, f1, n, curve="exp"):
    u = np.linspace(0, 1, n)
    return f0 * (f1 / f0) ** u if curve == "exp" else f0 + (f1 - f0) * u


def _osc(fr, kind="sine"):
    ph = np.cumsum(fr) / SR
    if kind == "sine":
        return np.sin(2 * np.pi * ph)
    if kind == "tri":
        return 2 * np.abs(2 * (ph % 1) - 1) - 1
    if kind == "saw":
        return 2 * (ph % 1) - 1
    if kind == "square":
        return np.sign(np.sin(2 * np.pi * ph))


def _verb(x, rt=0.6, mix=0.2, bright=0.6, seed=3):
    x = S.fade_edges(x, fin=0.0, fout=0.02)
    ir = S.reverb_ir(rt, 0.005, bright, seed)
    w = S.convolve(x, ir)
    if x.ndim == 1:
        w = w.mean(axis=0)
        y = np.zeros(len(w))
        y[:len(x)] += x
    else:
        y = np.zeros_like(w)
        y[:, :x.shape[1]] += x
    return y + w * mix


def _place(buf, x, t):
    i = n_(t)
    m = min(len(x), len(buf) - i)
    buf[i:i + m] += x[:m]


# ------------------------------------------------------------- movimiento / recolección
def step():
    n = n_(0.25)
    t = tt(n)
    thump = np.sin(2 * np.pi * np.cumsum(_sweep(140, 70, n)) / SR) * env_perc(n, 0.002, 0.03)
    crunch = bp(noise(n, 1), 700, 2600) * env_perc(n, 0.004, 0.035)
    squelch = reson(noise(n, 2), 450, 6) * env_perc(n, 0.01, 0.05) * 0.6
    ping = np.sin(2 * np.pi * 2350 * t + 2.0 * np.sin(2 * np.pi * 6345 * t)) * env_perc(n, 0.001, 0.02) * 0.12
    return thump * 0.9 + crunch * 0.6 + squelch + ping


def pop():
    n = n_(0.18)
    fr = _sweep(280, 1100, n_(0.05))
    fr = np.concatenate([fr, np.full(n - len(fr), 1100.0)])
    y = np.sin(2 * np.pi * np.cumsum(fr) / SR) * env_perc(n, 0.001, 0.045)
    y[:n_(0.003)] += hp(noise(n_(0.003), 3), 2000) * 0.3
    return _verb(y, 0.3, 0.12)


def harvest_wood():
    n = n_(0.45)
    t = tt(n)
    y = np.zeros(n)
    for f, a, d in ((205, 1.0, 0.09), (530, 0.6, 0.06), (985, 0.35, 0.035), (1620, 0.2, 0.02)):
        y += a * np.sin(2 * np.pi * f * t) * env_perc(n, 0.001, d)
    knock = bp(noise(n, 4), 300, 1200) * env_perc(n, 0.001, 0.02) * 1.2
    crack = hp(noise(n, 5), 2500) * env_perc(n, 0.001, 0.012) * 0.5
    # astilla secundaria
    sp = np.zeros(n)
    _place(sp, bp(noise(n_(0.06), 6), 1500, 5000) * env_perc(n_(0.06), 0.001, 0.015) * 0.35, 0.07)
    return _verb(y + knock + crack + sp, 0.35, 0.15, 0.4)


def harvest_stone():
    n = n_(0.5)
    t = tt(n)
    y = np.zeros(n)
    for f, a, d in ((1230, 1.0, 0.05), (2910, 0.6, 0.035), (4370, 0.4, 0.02), (6120, 0.2, 0.012)):
        y += a * np.sin(2 * np.pi * f * t) * env_perc(n, 0.0005, d)
    hit = bp(noise(n, 7), 1500, 8000) * env_perc(n, 0.0005, 0.008)
    r = rng_(8)
    peb = np.zeros(n)
    for i in range(7):
        m = n_(0.02)
        c = bp(noise(m, 20 + i), r.uniform(2000, 4000), 9000) * env_perc(m, 0.0005, 0.004) * r.uniform(0.15, 0.4)
        _place(peb, c, 0.05 + i * r.uniform(0.02, 0.05))
    return _verb(y * 0.6 + hit + peb, 0.4, 0.15, 0.7)


def harvest_soft():
    n = n_(0.38)
    t = tt(n)
    nz = noise(n, 9)
    fc = _sweep(300, 1400, n)
    y = np.zeros(n)
    blk = 256
    for i in range(0, n, blk):  # formante que barre (squish)
        seg = nz[max(0, i - 2048):i + blk]
        y[i:i + blk] = reson(seg, fc[i], 5)[-len(nz[i:i + blk]):]
    y *= env_ar(n, 0.03, 0.2) * np.exp(-t / 0.15)
    pfr = _sweep(200, 600, n_(0.06))
    p = np.sin(2 * np.pi * np.cumsum(pfr) / SR) * env_perc(len(pfr), 0.001, 0.03)
    out = y * 0.6
    _place(out, p * 0.7, 0.16)
    return _verb(out, 0.3, 0.12, 0.4)


# ------------------------------------------------------------- interfaz
def click():
    n = n_(0.045)
    t = tt(n)
    y = np.sin(2 * np.pi * 2600 * t) * env_perc(n, 0.0003, 0.006)
    y += 0.6 * np.sin(2 * np.pi * 1300 * t) * env_perc(n, 0.0003, 0.012)
    y += hp(noise(n, 10), 4000) * env_perc(n, 0.0002, 0.002) * 0.4
    return y


def deny():
    n1, gap = n_(0.11), n_(0.03)
    a = lp(_osc(np.full(n1, 233.0), "square"), 2200) * env_ar(n1, 0.004, 0.03)
    b = lp(_osc(_sweep(196, 170, n1 + n_(0.06)), "square"), 1800) * env_ar(n1 + n_(0.06), 0.004, 0.08)
    y = np.concatenate([a, np.zeros(gap), b])
    y *= 1 + 0.3 * np.sin(2 * np.pi * 35 * tt(len(y)))
    return _verb(y * 0.6, 0.25, 0.1)


def pulse():
    n = n_(0.7)
    t = tt(n)
    sub = np.sin(2 * np.pi * np.cumsum(_sweep(110, 55, n)) / SR) * env_perc(n, 0.01, 0.25)
    sh = np.sin(2 * np.pi * 880 * t + 3 * np.exp(-t / 0.1) * np.sin(2 * np.pi * 1231 * t)) * env_perc(n, 0.005, 0.15) * 0.35
    air = bp(noise(n, 11), 1500, 7000) * env_ar(n, 0.05, 0.5) * np.exp(-t / 0.15) * 0.3
    return _verb(sub + sh + air, 0.9, 0.25)


def scan():
    n = n_(1.2)
    t = tt(n)
    fr = _sweep(420, 2400, n)
    car = np.sin(2 * np.pi * np.cumsum(fr) / SR)
    ring = np.sin(2 * np.pi * 47 * t)
    trem = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 14 * t))
    y = car * (0.6 + 0.4 * ring) * lp(trem, 300, 1) * env_ar(n, 0.02, 0.25)
    blips = np.zeros(n)
    for i in range(6):
        m = n_(0.03)
        blips[n_(0.15 * i + 0.1):n_(0.15 * i + 0.1) + m] += np.sin(2 * np.pi * (1800 + 300 * i) * tt(m)) * env_perc(m, 0.001, 0.01) * 0.4
    return _verb((y * 0.5 + blips), 0.6, 0.2, 0.8)


def build():
    n = n_(1.25)
    out = np.zeros(n)
    r = rng_(12)
    # servo
    sv_n = n_(0.75)
    fr = _sweep(180, 420, sv_n)
    sv = lp(_osc(fr, "saw"), 2000) * env_ar(sv_n, 0.05, 0.1) * 0.22
    sv *= 1 + 0.2 * np.sin(2 * np.pi * 23 * tt(sv_n))
    _place(out, sv, 0.0)
    # trinquetes
    for i in range(3):
        m = n_(0.08)
        tm = tt(m)
        c = (np.sin(2 * np.pi * 1450 * tm) + 0.7 * np.sin(2 * np.pi * 2380 * tm)) * env_perc(m, 0.0005, 0.012)
        c += bp(noise(m, 30 + i), 2000, 7000) * env_perc(m, 0.0005, 0.006) * 0.6
        _place(out, c * 0.6, 0.12 + 0.2 * i + r.uniform(-0.01, 0.01))
    # golpe final
    m = n_(0.4)
    tm = tt(m)
    th = np.sin(2 * np.pi * np.cumsum(_sweep(150, 70, m)) / SR) * env_perc(m, 0.001, 0.08)
    th += (np.sin(2 * np.pi * 620 * tm) + 0.5 * np.sin(2 * np.pi * 1570 * tm)) * env_perc(m, 0.0005, 0.06) * 0.4
    _place(out, th, 0.82)
    return _verb(out, 0.5, 0.18, 0.5)


def done():
    n = n_(1.1)
    out = np.zeros(n)
    _place(out, I.glass(midi_hz(76), 0.5), 0.0)
    _place(out, I.glass(midi_hz(83), 0.6), 0.09)
    return _verb(out, 1.0, 0.25, 0.8)


def part_found():
    n = n_(1.6)
    out = np.zeros(n)
    for i, m in enumerate((72, 76, 79, 84)):
        _place(out, I.bell(midi_hz(m), 0.55, 2.0, 1.2) * (0.7 + 0.1 * i), 0.07 * i)
    r = rng_(13)
    for i in range(10):
        _place(out, I.sparkle(midi_hz(r.integers(91, 100))) * 0.5, 0.25 + 0.06 * i)
    return _verb(out, 1.2, 0.3, 0.9)


def unlock():
    n = n_(1.7)
    out = np.zeros(n)
    m = n_(0.1)
    tm = tt(m)
    latch = (np.sin(2 * np.pi * 980 * tm) + 0.6 * np.sin(2 * np.pi * 2210 * tm)) * env_perc(m, 0.0005, 0.02)
    latch += bp(noise(m, 14), 1500, 6000) * env_perc(m, 0.0005, 0.006)
    _place(out, latch * 0.6, 0.0)
    for i, mm in enumerate((62, 69, 74, 78, 81)):
        x = I.pad_voice(midi_hz(mm), 0.6, "glass", 1.2, 0.25, 0.7, 6, seed=mm).mean(axis=0)
        _place(out, x * 0.5, 0.08 + 0.05 * i)
    _place(out, I.glass(midi_hz(86), 0.7) * 0.5, 0.35)
    return _verb(out, 1.3, 0.3, 0.8)


def chispa():
    n = n_(0.42)
    t = tt(n)
    hum = lp(_osc(np.full(n, 120.0) * (1 + 0.02 * np.sin(2 * np.pi * 9 * t)), "saw"), 3500)
    r = rng_(15)
    gate = np.zeros(n)
    for _ in range(14):
        p = r.integers(0, n - n_(0.02))
        gate[p:p + int(r.integers(n_(0.004), n_(0.02)))] = 1
    gate = lp(gate, 600, 1)
    crackle = hp(noise(n, 16), 3000) * gate
    y = (hum * (0.4 + 0.6 * gate) * 0.5 + crackle * 0.6) * env_ar(n, 0.005, 0.08)
    return np.tanh(2 * y)


def zap():
    n = n_(0.35)
    t = tt(n)
    fr = _sweep(3200, 180, n)
    car = np.sin(2 * np.pi * np.cumsum(fr) / SR + 2.5 * np.sin(2 * np.pi * np.cumsum(fr * 1.5) / SR))
    y = car * env_perc(n, 0.001, 0.12)
    y += hp(noise(n, 17), 3000) * env_perc(n, 0.001, 0.02) * 0.3
    return _verb(y * 0.7, 0.4, 0.15)


def _whoosh(n, f0, f1, seed):
    x = noise(n, seed)
    fc = _sweep(f0, f1, n)
    y = np.zeros(n)
    blk = 256
    for i in range(0, n, blk):
        seg = x[max(0, i - 2048):i + blk]
        y[i:i + blk] = reson(seg, fc[i], 2.5)[-len(x[i:i + blk]):]
    return y


def ui_open():
    n = n_(0.3)
    w = _whoosh(n, 500, 4000, 18) * np.sin(np.pi * np.linspace(0, 1, n)) ** 1.5 * 0.5
    b = I.sparkle(midi_hz(88))[:n] * 0.9
    out = w.copy()
    _place(out, b, 0.13)
    return _verb(out, 0.4, 0.15, 0.8)


def ui_close():
    n = n_(0.28)
    w = _whoosh(n, 3500, 450, 19) * np.sin(np.pi * np.linspace(0, 1, n)) ** 1.5 * 0.5
    b = I.sparkle(midi_hz(76))[:n] * 0.9
    out = w.copy()
    _place(out, b, 0.0)
    return _verb(out, 0.4, 0.15, 0.6)


def quest_done():
    n = n_(2.6)
    out = np.zeros(n)
    for i, m in enumerate((62, 66, 69, 74, 78)):
        _place(out, I.bell(midi_hz(m + 12), 0.9, 2.0, 1.3) * 0.6, 0.09 * i)
    for m in (50, 57, 62, 66, 69):
        x = I.pad_voice(midi_hz(m), 1.3, "saw", 0.9, 0.3, 1.0, 8, seed=m).mean(axis=0)
        _place(out, x * 0.45, 0.35)
    _place(out, I.glass(midi_hz(93), 1.0) * 0.4, 0.5)
    return _verb(out, 1.6, 0.3, 0.7)


def typewriter():
    n = n_(0.035)
    t = tt(n)
    y = np.sin(2 * np.pi * 1650 * t) * env_perc(n, 0.0003, 0.005)
    y += bp(noise(n, 20), 2500, 8000) * env_perc(n, 0.0002, 0.002) * 0.5
    y += np.sin(2 * np.pi * 420 * t) * env_perc(n, 0.0005, 0.006) * 0.4
    return y


# ------------------------------------------------------------- nave
def ship_launch():
    dur = 4.6
    n = n_(dur)
    t = tt(n)
    u = t / dur
    # ignición
    ign = np.zeros(n)
    _place(ign, I.kick(21, 40) * 1.5, 0.0)
    rumble = lp(S.brown(n, 22), 160, 2) * 1.8
    roar_x = noise(n, 23)
    roar = S.stft_filter(roar_x, lambda f, tq: np.exp(-(np.log2(np.maximum(f, 20) / (180 * 2 ** (3 * tq / dur))) / 1.1) ** 2))
    whine = np.sin(2 * np.pi * np.cumsum(_sweep(160, 1300, n)) / SR) * 0.12
    whine += np.sin(2 * np.pi * np.cumsum(_sweep(240, 1950, n)) / SR) * 0.06
    env = np.clip(t / 0.6, 0, 1) ** 1.5 * np.clip((dur - t) / 2.2, 0, 1) ** 1.2
    body = (rumble * (1 - 0.5 * u) + roar * 1.2 + whine) * env
    mono = ign + body
    # paneo: la nave sube y se aleja (ligero movimiento estéreo)
    p = -0.2 + 0.5 * u
    a = (p + 1) * np.pi / 4
    st = np.stack([mono * np.cos(a), mono * np.sin(a)])
    st = _verb(st, 2.5, 0.35, 0.4)
    return st


def jump():
    dur = 3.0
    n = n_(dur)
    t = tt(n)
    charge_end = 1.7
    nc = n_(charge_end)
    tc = tt(nc)
    fr = _sweep(180, 2400, nc)
    rate = np.cumsum(_sweep(4, 40, nc)) / SR
    pul = 0.5 + 0.5 * np.sin(2 * np.pi * rate)
    ch = (np.sin(2 * np.pi * np.cumsum(fr) / SR) + 0.5 * np.sin(2 * np.pi * np.cumsum(fr * 1.505) / SR)) * pul
    ch *= (tc / charge_end) ** 1.5 * 0.4
    swell = hp(noise(nc, 24), 2000) * (tc / charge_end) ** 3 * 0.25
    out = np.zeros(n)
    out[:nc] += ch + swell
    # salto
    m = n - nc
    tm = tt(m)
    boom = np.sin(2 * np.pi * np.cumsum(_sweep(120, 35, m)) / SR) * env_perc(m, 0.002, 0.35) * 1.2
    wh = _whoosh(m, 6000, 300, 25) * env_perc(m, 0.003, 0.4) * 0.8
    shim = np.sin(2 * np.pi * np.cumsum(_sweep(2400, 600, m)) / SR) * env_perc(m, 0.001, 0.2) * 0.25
    out[nc:] += boom + wh + shim
    st = np.stack([out, out])
    # ensanche estéreo en el salto
    st[0, nc:] += _whoosh(m, 5000, 200, 26) * env_perc(m, 0.003, 0.35) * 0.4
    st[1, nc:] += _whoosh(m, 5200, 250, 27) * env_perc(m, 0.003, 0.35) * 0.4
    return _verb(st, 2.8, 0.4, 0.6)


def rover_loop():
    """Motor eléctrico-orgánico en bucle exacto de 2 s."""
    L = n_(2.0)
    t = tt(L)
    f0 = S.qfreq(68, L)
    wob = 1 + 0.015 * np.sin(2 * np.pi * S.qfreq(4, L) * t)
    y = np.zeros(L)
    for h, a in ((1, 1.0), (2, 0.55), (3, 0.4), (4, 0.18), (6, 0.12), (9, 0.05)):
        fq = S.qfreq(f0 * h, L)
        ph = np.cumsum(np.full(L, fq) * wob) / SR
        y += a * np.sin(2 * np.pi * ph)
    whine = np.sin(2 * np.pi * S.qfreq(f0 * 11.5, L) * t) * 0.06
    y = np.tanh(0.8 * y) + whine
    X = n_(0.4)
    gr = S.fold_xfade(lp(S.brown(L + X, 28), 400, 2), L) * 0.25
    tread = (0.6 + 0.4 * np.sin(2 * np.pi * S.qfreq(8, L) * t)) * S.fold_xfade(bp(noise(L + X, 29), 900, 3000), L) * 0.05
    return y * 0.5 + gr + tread


# ------------------------------------------------------------- búsqueda de piezas (search.gd)
def search_ping():
    """Gota de sonar: un toque de cristal con una cola corta. Se repite más deprisa al acercarse."""
    n = n_(0.5)
    t = tt(n)
    y = np.sin(2 * np.pi * 988 * t + 1.6 * np.sin(2 * np.pi * 1976 * t) * env_perc(n, 0.001, 0.03)) * env_perc(n, 0.002, 0.09)
    y += np.sin(2 * np.pi * 1482 * t) * env_perc(n, 0.002, 0.05) * 0.35
    y += np.sin(2 * np.pi * 494 * t) * env_perc(n, 0.003, 0.06) * 0.3
    return _verb(y, 0.7, 0.25, 0.7, seed=41)


def search_static():
    """Ruido de radio en bucle exacto de 2 s: siseo, chasquidos y una portadora que tiembla."""
    L = n_(2.0)
    X = n_(0.4)
    t = tt(L)
    y = S.fold_xfade(bp(noise(L + X, 51), 700, 5200), L) * (0.7 + 0.3 * np.sin(2 * np.pi * S.qfreq(1.5, L) * t))
    y += S.fold_xfade(bp(noise(L + X, 52), 200, 900), L) * 0.5
    r = rng_(53)
    for _ in range(26):
        i = r.integers(0, L - 900)
        y[i:i + 900] += r.uniform(-1, 1, 900) * np.linspace(1, 0, 900) ** 3 * r.uniform(0.4, 1.3)
    y += np.sin(2 * np.pi * S.qfreq(1870, L) * t + 3.0 * np.sin(2 * np.pi * S.qfreq(5, L) * t)) * 0.07
    return y


def search_tone():
    """Señal limpia en bucle exacto de 2 s: una quinta cálida que late despacio."""
    L = n_(2.0)
    t = tt(L)
    y = np.zeros(L)
    for f, a in ((440, 1.0), (660, 0.55), (880, 0.35), (1320, 0.16), (220, 0.35)):
        y += np.sin(2 * np.pi * S.qfreq(f, L) * t) * a * (0.85 + 0.15 * np.sin(2 * np.pi * S.qfreq(2, L) * t + f))
    return np.tanh(y * 0.6)


# ------------------------------------------------------------- voces de robot
VOWELS = {"a": (800, 1200), "e": (450, 1900), "i": (300, 2300), "o": (480, 850), "u": (330, 700),
          "y": (380, 1700)}


def babble(sylls, seed=0, kind="pulse", crush=0, ring=0.0, vib=0.0, jitter=0.0, gap=0.025):
    """sylls: lista de (dur, f_ini, f_fin, vocal). Síntesis aditiva con formantes."""
    r = rng_(seed)
    parts = []
    for dur, f1, f2, v in sylls:
        m = n_(dur)
        tm = tt(m)
        fr = _sweep(f1, f2, m)
        if vib:
            fr = fr * (1 + vib * np.sin(2 * np.pi * 6.5 * tm))
        if jitter:
            fr = fr * (1 + jitter * lp(noise(m, int(r.integers(1e6))), 25, 1) * 3)
        ph = np.cumsum(fr) / SR
        F1, F2 = VOWELS[v]
        y = np.zeros(m)
        for k in range(1, 30):
            fk = fr * k
            w = (np.exp(-((fk - F1) / 160) ** 2) + 0.7 * np.exp(-((fk - F2) / 220) ** 2) + 0.15 / k)
            w = w * (fk < 9000)
            y += w * np.sin(2 * np.pi * k * ph) / (1 if kind == "pulse" else k ** 0.5)
        y *= env_ar(m, 0.01, min(0.04, dur / 3))
        parts.append(y)
        parts.append(np.zeros(n_(gap * r.uniform(0.6, 1.4))))
    y = np.concatenate(parts[:-1])
    tq = tt(len(y))
    if ring:
        y = y * (1 - ring + ring * np.sin(2 * np.pi * 95 * tq))
    if crush:
        q = 2 ** crush
        y = np.round(y / (np.abs(y).max() + 1e-9) * q) / q
        hold = 3
        y = np.repeat(y[::hold], hold)[:len(y)]
        y = lp(y, 7000)
    return y


def robot_voice(i):
    r = rng_(100 + i)
    if i == 1:  # soñadora: lenta, aguda, deslizante, etérea
        s = [(0.17, 520, 640, "o"), (0.14, 700, 600, "a"), (0.24, 620, 780, "u")]
        y = babble(s, 101, vib=0.012, ring=0.15, gap=0.04)
        return _verb(y, 1.1, 0.35, 0.8)
    if i == 2:  # gruñón: grave, descendente, áspero
        s = [(0.12, 150, 120, "o"), (0.1, 140, 130, "u"), (0.22, 135, 95, "a")]
        y = babble(s, 102, crush=4, ring=0.3, gap=0.03)
        return np.tanh(2.5 * y)
    if i == 3:  # hiperactiva: rápida, muchos chirridos ascendentes
        s = [(0.055, r.uniform(500, 700), r.uniform(800, 1100), "iyeai"[k % 5]) for k in range(9)]
        y = babble(s, 103, gap=0.012)
        return y
    if i == 4:  # pedante: medio, preciso, staccato, termina en "¿hmm?" ascendente
        s = [(0.08, 300, 300, "e"), (0.08, 330, 330, "i"), (0.08, 300, 300, "e"), (0.08, 270, 270, "o"),
             (0.25, 260, 340, "u")]
        y = babble(s, 104, crush=6, gap=0.035)
        return _verb(y, 0.3, 0.1)
    if i == 5:  # tranquilo: grave-medio, suave, pocas sílabas
        s = [(0.22, 210, 200, "o"), (0.3, 200, 175, "u")]
        y = babble(s, 105, kind="soft", gap=0.06)
        return _verb(y, 0.8, 0.25, 0.4)
    if i == 6:  # pícaro: saltarín, sube y baja, risita final
        s = [(0.1, 380, 560, "a"), (0.1, 560, 360, "e"), (0.12, 400, 620, "i")] + \
            [(0.04, 700, 650, "i"), (0.04, 640, 600, "i"), (0.04, 600, 560, "i"), (0.05, 560, 500, "i")]
        y = babble(s, 106, gap=0.018, ring=0.1)
        return y
    if i == 7:  # paranoico: tartamudo, temblor nervioso
        s = [(0.05, 420, 430, "e"), (0.05, 420, 430, "e"), (0.06, 430, 450, "e"), (0.12, 470, 520, "i"),
             (0.06, 380, 360, "o"), (0.14, 520, 600, "i")]
        y = babble(s, 107, jitter=0.03, vib=0.03, crush=5, gap=0.02)
        return y
    if i == 8:  # melancólica que canta: frase menor descendente con vibrato
        notes = [(0.2, 76, "a"), (0.15, 74, "o"), (0.15, 72, "o"), (0.3, 71, "u")]
        s = [(d, midi_hz(m) / 2, midi_hz(m) / 2 * 0.995, v) for d, m, v in notes]
        y = babble(s, 108, kind="soft", vib=0.018, ring=0.08, gap=0.01)
        return _verb(y, 1.4, 0.35, 0.6)
    raise ValueError(i)


SFX = {
    "step": step, "pop": pop, "harvest_wood": harvest_wood, "harvest_stone": harvest_stone,
    "harvest_soft": harvest_soft, "click": click, "deny": deny, "pulse": pulse, "scan": scan,
    "build": build, "done": done, "part_found": part_found, "unlock": unlock, "chispa": chispa,
    "zap": zap, "ui_open": ui_open, "ui_close": ui_close, "quest_done": quest_done,
    "typewriter": typewriter, "ship_launch": ship_launch, "jump": jump, "rover_loop": rover_loop,
    "search_ping": search_ping, "search_static": search_static, "search_tone": search_tone,
}
for _i in range(1, 9):
    SFX[f"robot_voice_{_i}"] = (lambda k: (lambda: robot_voice(k)))(_i)

LOOPS = {"rover_loop", "search_static", "search_tone"}
MAXLEN = {"ship_launch": (5.6, 0.8), "jump": (3.0, 0.5)}
MAXLEN.update({f"robot_voice_{k}": (1.0, 0.15) for k in range(1, 9)})


def build(name, outdir, target=-14.0):
    x = SFX[name]()
    if name in LOOPS:
        y = S.normalize(x, target, short=False, circular=True)
    else:
        x = S.trim_lead(x, -50)
        x = S.fade_edges(x, fin=0.0008, fout=0.0)
        x = S.trim_tail(x, -60)
        if name in MAXLEN:
            mx, fo = MAXLEN[name]
            if x.shape[-1] > n_(mx):
                x = x[..., :n_(mx)].copy()
                x[..., -n_(fo):] *= np.linspace(1, 0, n_(fo)) ** 2
        short = x.shape[-1] < n_(1.5)
        y = x
        for _ in range(8):  # empuja hacia el objetivo con limitador rápido
            y = S.normalize(y, target, short=short)
            y = S.limiter(y, -1.0, release=0.02).squeeze()
            if abs(S.loudness(y, short=short) - target) < 0.4:
                break
        y = S.fade_edges(y, fin=0.0, fout=0.006)
    S.write_ogg(f"{outdir}/{name}.ogg", y, quality=6)
    return y


if __name__ == "__main__":
    outdir = sys.argv[1]
    for nm in (sys.argv[2:] or list(SFX)):
        y = build(nm, outdir)
        print(f"{nm}: {y.shape[-1] / SR:.3f}s  LUFS {S.loudness(y, short=y.shape[-1] < n_(1.5)):.1f}  peak {20 * np.log10(np.abs(y).max()):.1f}", flush=True)
