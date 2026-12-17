"""Núcleo de síntesis para el audio de Starvagant New Galaxy.

Todo el audio se genera por código (numpy + scipy). Sin samples externos.
"""
import os
import subprocess
import tempfile

import numpy as np
from scipy import signal, ndimage
from scipy.io import wavfile

SR = 44100


# ---------------------------------------------------------------- básicos
def n_(sec):
    return int(round(sec * SR))


def tt(n):
    return np.arange(n) / SR


def midi_hz(m):
    return 440.0 * 2.0 ** ((np.asarray(m, dtype=float) - 69.0) / 12.0)


def phase_of(f, n):
    """Fase en ciclos [0,1) para una frecuencia escalar o un array."""
    if np.isscalar(f):
        return (np.arange(n) * (f / SR)) % 1.0
    return np.cumsum(np.asarray(f, dtype=np.float64) / SR) % 1.0


def sine(f, n, ph0=0.0):
    return np.sin(2 * np.pi * (phase_of(f, n) + ph0))


def rng_(seed):
    return np.random.default_rng(seed)


# ---------------------------------------------------------- wavetables
WT_N = 4096


def harm_amps(f0, kind="saw", bright=1.0, nmax=40):
    k = np.arange(1, nmax + 1, dtype=float)
    if kind == "saw":
        a = 1.0 / k
    elif kind == "square":
        a = np.where(k % 2 == 1, 1.0 / k, 0.0)
    elif kind == "tri":
        a = np.where(k % 2 == 1, 1.0 / k ** 2, 0.0) * np.where(((k - 1) / 2) % 2 == 0, 1, -1)
    elif kind == "soft":
        a = 1.0 / k ** 2
    elif kind == "glass":  # impares fuertes + brillo
        a = np.where(k % 2 == 1, 1.0 / k ** 0.9, 0.25 / k)
    elif kind == "organ":
        a = np.zeros_like(k)
        for h, v in ((1, 1), (2, .5), (3, .3), (4, .25), (6, .12), (8, .1)):
            if h <= nmax:
                a[h - 1] = v
    else:
        raise ValueError(kind)
    cut = 1800.0 * bright
    a = a * np.exp(-(k * f0) / cut)
    a[k * f0 > 17000] = 0.0
    return a


def wavetable(amps):
    x = np.arange(WT_N) / WT_N
    tab = np.zeros(WT_N)
    for i, a in enumerate(amps):
        if a != 0:
            tab += a * np.sin(2 * np.pi * (i + 1) * x)
    m = np.max(np.abs(tab)) or 1.0
    tab /= m
    return np.append(tab, tab[0])


def wt_osc(tab, ph):
    idx = ph * WT_N
    i = idx.astype(np.int64)
    fr = idx - i
    return tab[i] * (1 - fr) + tab[i + 1] * fr


# ---------------------------------------------------------- envolventes
def _rc(n):  # rampa coseno 0->1
    if n <= 0:
        return np.zeros(0)
    return 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, n))


def env_ar(n, a, r):
    e = np.ones(n)
    na, nr = min(n_(a), n), min(n_(r), n)
    if na:
        e[:na] = _rc(na)
    if nr:
        e[n - nr:] *= _rc(nr)[::-1]
    return e


def env_perc(n, a, decay, curve=1.0):
    t = tt(n)
    e = np.exp(-(t / decay) ** curve)
    na = max(1, min(n_(a), n))
    e[:na] *= np.linspace(0, 1, na)
    return e


def env_adsr(n, a, d, s, r):
    e = np.full(n, s, dtype=float)
    na, nd, nr = n_(a), n_(d), n_(r)
    na = min(na, n)
    e[:na] = np.linspace(0, 1, na) if na else e[:na]
    if na < n:
        k = min(nd, n - na)
        e[na:na + k] = s + (1 - s) * np.exp(-np.arange(k) / max(1, nd / 4))
    nr = min(nr, n)
    if nr:
        e[n - nr:] *= np.linspace(1, 0, nr) ** 2
    return e


def fade_edges(x, fin=0.0015, fout=0.01):
    x = x.copy()
    a, b = n_(fin), n_(fout)
    if a:
        x[..., :a] *= np.linspace(0, 1, a)
    if b:
        x[..., -b:] *= np.linspace(1, 0, b) ** 2
    return x


# ---------------------------------------------------------- filtros
def sos(kind, fc, order=2, q=None):
    nyq = SR / 2 * 0.98
    if kind == "bp":
        lo, hi = fc
        return signal.butter(order, [max(lo, 10), min(hi, nyq)], "bandpass", fs=SR, output="sos")
    return signal.butter(order, min(fc, nyq), {"lp": "low", "hp": "high"}[kind], fs=SR, output="sos")


def filt(x, s, circular=False):
    if circular:
        pad = min(x.shape[-1], SR * 2)
        y = signal.sosfilt(s, np.concatenate([x[..., -pad:], x], axis=-1), axis=-1)
        return y[..., pad:]
    return signal.sosfilt(s, x, axis=-1)


def lp(x, fc, order=2, circular=False):
    return filt(x, sos("lp", fc, order), circular)


def hp(x, fc, order=2, circular=False):
    return filt(x, sos("hp", fc, order), circular)


def bp(x, lo, hi, order=2, circular=False):
    return filt(x, sos("bp", (lo, hi), order), circular)


def reson(x, fc, q):
    b, a = signal.iirpeak(min(fc, SR / 2 * 0.95), q, fs=SR)
    return signal.lfilter(b, a, x)


def stft_filter(x, gain_fn, nper=2048):
    """Filtro variable en el tiempo: gain_fn(f[:,None], t[None,:]) -> ganancia."""
    f, t, Z = signal.stft(x, fs=SR, nperseg=nper)
    G = gain_fn(f[:, None], t[None, :])
    _, y = signal.istft(Z * G, fs=SR, nperseg=nper)
    n = x.shape[-1]
    if y.shape[-1] < n:
        y = np.pad(y, (0, n - y.shape[-1]))
    return y[:n]


def noise(n, seed=0):
    return rng_(seed).standard_normal(n)


def pink(n, seed=0):
    w = rng_(seed).standard_normal(n)
    X = np.fft.rfft(w)
    f = np.arange(len(X))
    f[0] = 1
    X /= np.sqrt(f)
    y = np.fft.irfft(X, n)
    return y / (np.std(y) + 1e-12)


def brown(n, seed=0):
    w = rng_(seed).standard_normal(n)
    X = np.fft.rfft(w)
    f = np.arange(len(X)).astype(float)
    f[0] = 1
    X /= f
    y = np.fft.irfft(X, n)
    return y / (np.std(y) + 1e-12)


# ---------------------------------------------------------- espacio
def pan(x, p):
    p = np.clip(p, -1, 1)
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)])


def reverb_ir(rt60=3.0, predelay=0.02, bright=0.5, seed=1, length=None):
    L = length or min(rt60 * 1.3, 12.0)
    n = n_(L)
    t = tt(n)
    r = rng_(seed)
    nz = r.standard_normal((2, n))
    lo = lp(nz, 1800, 2)
    hi = nz - lo
    ir = lo * np.exp(-6.9 * t / rt60) + hi * np.exp(-6.9 * t / (rt60 * (0.25 + 0.45 * bright))) * (0.3 + 0.7 * bright)
    nfi = n_(0.012)
    ir[:, :nfi] *= np.linspace(0, 1, nfi)
    # reflexiones tempranas
    for _ in range(10):
        d = n_(r.uniform(0.004, 0.06))
        ir[r.integers(2), d] += r.uniform(-1, 1) * 3
    ir = np.concatenate([np.zeros((2, n_(predelay))), ir], axis=1)
    ir /= np.sqrt(np.sum(ir ** 2) / 2)
    return ir


def convolve(x, ir, circular=False):
    """x: (2,n) o (n,). Devuelve estéreo."""
    if x.ndim == 1:
        x = np.stack([x, x])
    if circular:
        n = x.shape[1]
        assert ir.shape[1] < n
        H = np.fft.rfft(ir, n, axis=1)
        X = np.fft.rfft(x, n, axis=1)
        return np.fft.irfft(X * H, n, axis=1)
    return np.stack([signal.fftconvolve(x[c], ir[c]) for c in range(2)])


def delay(x, time, fb=0.4, taps=6, pingpong=True, tone=4000, circular=False):
    """Eco de feedback. x estéreo (2,n). Devuelve solo la señal húmeda."""
    if x.ndim == 1:
        x = np.stack([x, x])
    n = x.shape[1]
    d = n_(time)
    out_len = n if circular else n + d * taps
    y = np.zeros((2, out_len))
    src = x.mean(axis=0)
    g = 1.0
    cur = src
    for k in range(1, taps + 1):
        g *= fb
        cur = lp(cur, tone, 1)
        ch = (k % 2) if pingpong else None
        if circular:
            sh = np.roll(cur, d * k)
            if ch is None:
                y += g * sh
            else:
                y[ch] += g * sh
        else:
            if ch is None:
                y[:, d * k:d * k + n] += g * cur
            else:
                y[ch, d * k:d * k + n] += g * cur
    return y


# ---------------------------------------------------------- bucles
def fold_add(buf, L):
    """Bucle por suma de cola: lo que sobra después de L se suma al inicio."""
    out = buf[..., :L].copy()
    extra = buf[..., L:]
    k = 0
    while extra.shape[-1] > 0:
        m = min(L, extra.shape[-1])
        out[..., :m] += extra[..., :m]
        extra = extra[..., m:]
        k += 1
    return out


def fold_xfade(buf, L):
    """Bucle por fundido cruzado de potencia constante (material no correlado)."""
    X = buf.shape[-1] - L
    assert X > 0
    out = buf[..., :L].copy()
    u = np.linspace(0, 1, X)
    fi, fo = np.sin(u * np.pi / 2), np.cos(u * np.pi / 2)
    out[..., :X] = buf[..., :X] * fi + buf[..., L:L + X] * fo
    return out


def qfreq(f, L_samples):
    """Cuantiza una frecuencia para que complete ciclos enteros en el bucle."""
    base = SR / L_samples
    return max(base, round(f / base) * base)


# ---------------------------------------------------------- dinámica / loudness
def _kweight_sos():
    out = []
    # estante alto
    G, Q, fc = 4.0, 1 / np.sqrt(2), 1500.0
    A = 10 ** (G / 40)
    w0 = 2 * np.pi * fc / SR
    al = np.sin(w0) / (2 * Q)
    c = np.cos(w0)
    b0 = A * ((A + 1) + (A - 1) * c + 2 * np.sqrt(A) * al)
    b1 = -2 * A * ((A - 1) + (A + 1) * c)
    b2 = A * ((A + 1) + (A - 1) * c - 2 * np.sqrt(A) * al)
    a0 = (A + 1) - (A - 1) * c + 2 * np.sqrt(A) * al
    a1 = 2 * ((A - 1) - (A + 1) * c)
    a2 = (A + 1) - (A - 1) * c - 2 * np.sqrt(A) * al
    out.append([b0 / a0, b1 / a0, b2 / a0, 1, a1 / a0, a2 / a0])
    # paso alto
    Q, fc = 0.5, 38.0
    w0 = 2 * np.pi * fc / SR
    al = np.sin(w0) / (2 * Q)
    c = np.cos(w0)
    a0 = 1 + al
    out.append([1 / a0, -2 / a0, 1 / a0, 1, -2 * c / a0, (1 - al) / a0])
    return np.array(out)


KW = _kweight_sos()


def loudness(x, short=False):
    """LUFS integrado (BS.1770-4). short=True: media sin compuerta sobre la parte activa."""
    if x.ndim == 1:
        x = x[None, :]
    y = signal.sosfilt(KW, x, axis=-1)
    if short:
        env = ndimage.uniform_filter1d(np.abs(x).max(axis=0), n_(0.01))
        thr = env.max() * 10 ** (-30 / 20)
        act = env > thr
        ms = np.sum(np.mean(y[:, act] ** 2, axis=1))
        return -0.691 + 10 * np.log10(ms + 1e-20)
    blk, hop = n_(0.4), n_(0.1)
    n = y.shape[1]
    if n < blk:
        return loudness(x, short=True)
    starts = np.arange(0, n - blk + 1, hop)
    cs = np.cumsum(np.concatenate([np.zeros((y.shape[0], 1)), y ** 2], axis=1), axis=1)
    z = (cs[:, starts + blk] - cs[:, starts]) / blk
    zs = z.sum(axis=0)
    l = -0.691 + 10 * np.log10(zs + 1e-20)
    g = l > -70
    if not g.any():
        return -70.0
    rel = -0.691 + 10 * np.log10(zs[g].mean()) - 10
    g2 = g & (l > rel)
    return -0.691 + 10 * np.log10(zs[g2].mean())


def limiter(x, ceiling_db=-1.0, release=0.08, circular=False):
    if x.ndim == 1:
        x = x[None, :]
    c = 10 ** (ceiling_db / 20)
    a = np.abs(x).max(axis=0)
    mode = "wrap" if circular else "nearest"
    w = n_(0.004)
    pk = ndimage.maximum_filter1d(a, w * 2 + 1, mode=mode)
    g = np.minimum(1.0, c / np.maximum(pk, 1e-9))
    g = ndimage.minimum_filter1d(g, n_(release) // 2 * 2 + 1, mode=mode)
    g = ndimage.uniform_filter1d(g, n_(release) // 2 * 2 + 1, mode=mode)
    g = np.minimum(g, c / np.maximum(pk, 1e-9))
    y = x * g
    return np.clip(y, -c, c)


def normalize(x, target_lufs, short=False, ceiling_db=-1.0, circular=False):
    lu = loudness(x, short=short)
    y = x * 10 ** ((target_lufs - lu) / 20)
    y = limiter(y, ceiling_db, circular=circular)
    return y.squeeze()


def trim_lead(x, thr_db=-60):
    a = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=0)
    thr = a.max() * 10 ** (thr_db / 20)
    i = int(np.argmax(a > thr))
    return x[..., i:]


def trim_tail(x, thr_db=-62, pad=0.02):
    a = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=0)
    thr = a.max() * 10 ** (thr_db / 20)
    idx = np.where(a > thr)[0]
    end = min(a.shape[-1], idx[-1] + n_(pad)) if len(idx) else a.shape[-1]
    y = x[..., :end].copy()
    k = min(n_(0.015), y.shape[-1] // 4)
    y[..., -k:] *= np.linspace(1, 0, k)
    return y


def write_ogg(path, x, quality=6):
    x = np.asarray(x, dtype=np.float32)
    if x.ndim == 2:
        x = x.T
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    wavfile.write(tmp, SR, x)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis",
                    "-q:a", str(quality), "-ar", str(SR), path], check=True)
    os.unlink(tmp)
