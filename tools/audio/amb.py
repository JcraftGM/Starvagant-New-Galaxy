"""Ambientes en bucle de Starvagant New Galaxy."""
import sys
import numpy as np

import synth as S
import instruments as I
import textures as T
from synth import SR, n_, tt, midi_hz, noise, lp, hp, bp, reson, env_perc, env_ar, rng_


def _osc_sweep(f0, f1, n, shape=1.0):
    u = np.linspace(0, 1, n) ** shape
    fr = f0 * (f1 / f0) ** u
    return np.sin(2 * np.pi * np.cumsum(fr) / SR), fr


class Bed:
    def __init__(self, sec, seed):
        self.L = n_(sec)
        self.Lsec = self.L / SR
        self.N = self.L + n_(8)
        self.ev = np.zeros((2, self.N))
        self.cont = np.zeros((2, self.L))
        self.r = rng_(seed)
        self.seed = seed
        self.k = 0

    def event(self, x, t, g=1.0, p=0.0):
        if x.ndim == 1:
            x = S.pan(x, p)
        i = n_(t) % self.L
        m = min(x.shape[1], self.N - i)
        self.ev[:, i:i + m] += x[:, :m] * g

    def texture(self, kind, g, **kw):
        X = n_(3)
        self.k += 1
        y = T.TEXTURES[kind](self.L + X, self.Lsec, seed=self.seed + 31 * self.k, **kw)
        self.cont += S.fold_xfade(y, self.L) * g

    def mix(self, rt=2.0, wet=0.3, bright=0.5):
        ev = S.fold_add(self.ev, self.L)
        ir = S.reverb_ir(rt, 0.02, bright, self.seed, length=min(rt * 1.3, 8))
        out = self.cont + ev + S.convolve(ev, ir, circular=True) * wet
        return S.hp(out, 25, 2, circular=True)


# ------------------------------------------------------------- criaturas
def bird_call(r):
    """Ave alienígena: serie de 2-5 gorjeos FM."""
    k = int(r.integers(2, 6))
    base = r.uniform(1800, 4200)
    up = r.random() < 0.5
    parts = []
    for i in range(k):
        d = r.uniform(0.05, 0.14)
        m = n_(d)
        f0 = base * r.uniform(0.85, 1.15)
        f1 = f0 * (r.uniform(1.3, 1.8) if up else r.uniform(0.55, 0.8))
        y, fr = _osc_sweep(f0, f1, m, r.uniform(0.5, 2))
        y = np.sin(2 * np.pi * np.cumsum(fr) / SR + 0.8 * np.sin(2 * np.pi * np.cumsum(fr * 0.5) / SR))
        y *= np.sin(np.pi * np.linspace(0, 1, m)) ** 1.5
        parts += [y, np.zeros(n_(r.uniform(0.03, 0.09)))]
    return np.concatenate(parts) * 0.25


def hoot(r, low=180):
    d = r.uniform(0.35, 0.6)
    m = n_(d)
    t = tt(m)
    f0 = r.uniform(low, low * 1.6)
    fr = f0 * (1 + 0.25 * np.sin(np.pi * t / d)) * (1 + 0.01 * np.sin(2 * np.pi * 7 * t))
    y = np.sin(2 * np.pi * np.cumsum(fr) / SR) + 0.3 * np.sin(4 * np.pi * np.cumsum(fr) / SR)
    y *= np.sin(np.pi * t / d) ** 2
    seq = [y, np.zeros(n_(0.15)), y * 0.8] if r.random() < 0.6 else [y]
    return np.concatenate(seq) * 0.3


def frog(r):
    d = r.uniform(0.25, 0.5)
    m = n_(d)
    t = tt(m)
    f = r.uniform(170, 320)
    am = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * r.uniform(22, 38) * t))
    y = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2.02 * t)) * lp(am, 300, 1)
    y *= np.sin(np.pi * t / d) ** 0.7
    return y * 0.2


def creak(r):
    """Crujido de hielo: granos resonantes graves."""
    d = r.uniform(0.3, 0.9)
    m = n_(d)
    g = np.zeros(m)
    rate = r.uniform(60, 180)
    pos = np.cumsum(r.exponential(1 / rate, int(d * rate * 2)))
    for p in pos[pos < d - 0.005]:
        g[n_(p)] = r.uniform(0.3, 1)
    f = r.uniform(250, 700)
    y = reson(g, f, 12) + 0.5 * reson(g, f * 2.7, 15)
    y *= np.sin(np.pi * np.linspace(0, 1, m))
    return y * 0.25


def steam(r):
    d = r.uniform(1.5, 3.0)
    m = n_(d)
    y = bp(noise(m, int(r.integers(1e6))), 1500, 9000) * np.sin(np.pi * np.linspace(0, 1, m)) ** 1.2
    return y * 0.07


def drip(r):
    m = n_(0.12)
    y, _ = _osc_sweep(r.uniform(900, 1600), r.uniform(2200, 3200), m, 0.5)
    return y * env_perc(m, 0.001, 0.025) * 0.15


# ------------------------------------------------------------- ambientes
def forest_day():
    b = Bed(48, 2001)
    r = b.r
    b.texture("wind", 0.22, center=2200, depth=0.6, bw=0.9, gust=0.5)
    b.texture("wind", 0.25, center=300, depth=0.5, bw=0.6, gust=0.6)
    for _ in range(26):
        b.event(bird_call(r), r.uniform(0, b.Lsec), r.uniform(0.3, 1.0), r.uniform(-0.9, 0.9))
    for _ in range(4):
        b.event(hoot(r, 140), r.uniform(0, b.Lsec), r.uniform(0.25, 0.5), r.uniform(-0.8, 0.8))
    b.cont += S.fold_xfade(T.crickets(b.L + n_(3), b.Lsec, seed=2002, voices=2), b.L) * 0.35
    return b.mix(1.8, 0.35, 0.6)


def forest_night():
    b = Bed(52, 2101)
    r = b.r
    b.texture("wind", 0.18, center=500, depth=0.5, bw=0.6, gust=0.5)
    b.cont += S.fold_xfade(T.crickets(b.L + n_(3), b.Lsec, seed=2102, voices=7), b.L) * 0.6
    for _ in range(40):
        b.event(frog(r), r.uniform(0, b.Lsec), r.uniform(0.4, 1.0), r.uniform(-0.9, 0.9))
    for _ in range(6):
        b.event(hoot(r, 220), r.uniform(0, b.Lsec), r.uniform(0.3, 0.6), r.uniform(-0.9, 0.9))
    for _ in range(18):  # destellos bioluminiscentes
        b.event(I.glass(midi_hz(r.choice([85, 88, 90, 92, 95, 97])), 1.2), r.uniform(0, b.Lsec), r.uniform(0.04, 0.1), r.uniform(-1, 1))
    return b.mix(3.0, 0.45, 0.5)


def lava():
    b = Bed(40, 2201)
    r = b.r
    b.texture("rumble", 1.0)
    b.cont += S.fold_xfade(T.bubbling(b.L + n_(3), b.Lsec, seed=2202, rate=4), b.L) * 0.9
    b.cont += S.fold_xfade(T.embers(b.L + n_(3), b.Lsec, seed=2203, rate=5), b.L) * 0.7
    for _ in range(5):
        b.event(steam(r), r.uniform(0, b.Lsec), r.uniform(0.6, 1.0), r.uniform(-0.8, 0.8))
    return b.mix(1.5, 0.25, 0.3)


def ice_wind():
    b = Bed(50, 2301)
    r = b.r
    b.texture("whistle", 0.5, center=1300)
    b.texture("wind", 0.5, center=600, depth=0.8, bw=0.7, gust=0.6)
    for _ in range(9):
        b.event(creak(r), r.uniform(0, b.Lsec), r.uniform(0.4, 1.0), r.uniform(-0.8, 0.8))
    for _ in range(10):
        b.event(I.glass(midi_hz(r.choice([88, 91, 93, 95, 98, 100])), 1.5), r.uniform(0, b.Lsec), r.uniform(0.03, 0.08), r.uniform(-1, 1))
    return b.mix(3.5, 0.35, 0.8)


def storm():
    b = Bed(60, 2401)
    r = b.r
    b.texture("rain", 1.0, density=2500, heavy=1.0)
    b.texture("wind", 0.35, center=400, depth=0.9, bw=0.7, gust=0.7)
    for i in range(3):
        t0 = (i + r.uniform(0.15, 0.85)) * b.Lsec / 3
        b.event(I.thunder(r.uniform(5, 8), seed=int(r.integers(1e6)), dist=r.uniform(0.2, 0.8)), t0, 0.9, r.uniform(-0.6, 0.6))
    for _ in range(30):
        b.event(drip(r), r.uniform(0, b.Lsec), r.uniform(0.3, 1), r.uniform(-0.9, 0.9))
    return b.mix(2.2, 0.3, 0.4)


AMB = dict(forest_day=forest_day, forest_night=forest_night, lava=lava, ice_wind=ice_wind, storm=storm)


def build(name, outdir, target=-22.0):
    y = S.normalize(AMB[name](), target, circular=True)
    S.write_ogg(f"{outdir}/{name}.ogg", y, quality=5)
    return y


if __name__ == "__main__":
    outdir = sys.argv[1]
    for nm in (sys.argv[2:] or list(AMB)):
        y = build(nm, outdir)
        print(f"{nm}: {y.shape[1] / SR:.2f}s  LUFS {S.loudness(y):.1f}  peak {20 * np.log10(np.abs(y).max()):.1f}", flush=True)
