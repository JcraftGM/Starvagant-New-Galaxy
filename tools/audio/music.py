"""Compositor generativo de bucles musicales para Starvagant New Galaxy.

Cada pista es un bucle exacto: los eventos se pliegan (cola sumada al inicio),
las capas continuas usan frecuencias cuantizadas o fundido cruzado, y la
reverb/eco se aplican por convolución circular. Resultado: sin cortes.
"""
import sys
import numpy as np

import synth as S
import instruments as I
import textures as T
from synth import SR, n_, midi_hz, rng_

SCALES = {
    "major": [0, 2, 4, 5, 7, 9, 11], "lydian": [0, 2, 4, 6, 7, 9, 11],
    "lydaug": [0, 2, 4, 6, 8, 9, 11], "mixolydian": [0, 2, 4, 5, 7, 9, 10],
    "dorian": [0, 2, 3, 5, 7, 9, 10], "aeolian": [0, 2, 3, 5, 7, 8, 10],
    "phrygian": [0, 1, 3, 5, 7, 8, 10], "phrygdom": [0, 1, 4, 5, 7, 8, 10],
    "harmminor": [0, 2, 3, 5, 7, 8, 11],
}

# Tema principal (grado de escala, pulsos). 8 compases. Se usa en menú, intro y final.
THEME = [(4, 2), (5, 1), (4, 1), (2, 3), (1, 1), (0, 2), (2, 2), (4, 4),
         (4, 2), (5, 1), (7, 1), (6, 3), (4, 1), (5, 4), (4, 4)]

RHYTHMS = [[2, 1, 1, 4, -2, 2, 4], [1.5, 1.5, 1, 2, 2, 4, -4], [3, 1, 2, 2, 4, -2, 2],
           [2, 2, 1, 1, 2, 6, -2], [1, 1, 2, 4, 1, 1, 2, 4], [4, 2, 2, 6, -2]]


def deg(root, scale, d):
    o, i = divmod(int(d), len(scale))
    return root + 12 * o + scale[i]


class Mixer:
    def __init__(self, L, tail_sec=14):
        self.L = L
        self.N = L + n_(tail_sec)
        self.dry = np.zeros((2, self.N))
        self.verb = np.zeros((2, self.N))
        self.dly = np.zeros((2, self.N))

    def add(self, x, t, gain=1.0, p=0.0, verb=0.3, dly=0.0):
        if x.ndim == 1:
            x = S.pan(x, p)
        i = n_(t) % self.L
        m = min(x.shape[1], self.N - i)
        seg = x[:, :m] * gain
        self.dry[:, i:i + m] += seg
        if verb:
            self.verb[:, i:i + m] += seg * verb
        if dly:
            self.dly[:, i:i + m] += seg * dly


def gen_melody(r, prog, bpc, scale_len, start_bar, beats_per_bar=4):
    """Frase de 4 compases: lista de (beat_abs, grado, pulsos)."""
    rh = RHYTHMS[r.integers(len(RHYTHMS))]
    notes = []
    b = 0.0
    d = int(r.choice([2, 4, 4, 7]))
    for dur in rh:
        if dur < 0:
            b += -dur
            continue
        bar = start_bar + int(b // beats_per_bar)
        chord = prog[(bar // bpc) % len(prog)]
        d = int(np.clip(d + r.choice([-2, -1, -1, 1, 1, 2, 3, -3]), 0, 10))
        if dur >= 2:  # notas largas: tono del acorde más cercano
            tones = [c + 7 * k for c in chord for k in (-1, 0, 1, 2)]
            d = min(tones, key=lambda x: (abs(x - d), x))
            d = int(np.clip(d, 0, 11))
        notes.append((start_bar * beats_per_bar + b, d, dur))
        b += dur
    return notes


def render(spec):
    r = rng_(spec["seed"])
    bpm = spec["bpm"]
    beat = 60.0 / bpm
    bar = 4 * beat
    bars = spec["bars"]
    L = n_(bars * bar)
    Lsec = L / SR
    root = spec["root"]
    scale = SCALES[spec["scale"]]
    prog = spec["prog"]
    bpc = spec.get("bpc", 2)
    off = spec.get("ioff", 0.0)
    mx = Mixer(L)
    cache = {}

    def inten(b):
        return 0.5 - 0.5 * np.cos(2 * np.pi * (b / bars + off))

    def chord_at(b):
        return prog[(b // bpc) % len(prog)]

    # ---------------- pad
    pad = spec.get("pad")
    if pad:
        for s in range(0, bars, bpc):
            ch = chord_at(s)
            mids = []
            for dgr in ch:
                m = deg(root + 12 + 12 * pad.get("oct", 0), scale, dgr)
                while m < 55 + 12 * pad.get("oct", 0):
                    m += 12
                while m > 76 + 12 * pad.get("oct", 0):
                    m -= 12
                mids.append(m)
            dur = bpc * bar + 0.25
            for m in sorted(set(mids)):
                key = ("pad", m, round(dur, 3))
                if key not in cache:
                    cache[key] = I.pad_voice(midi_hz(m), dur, pad.get("kind", "saw"), pad.get("bright", 1.0),
                                             pad.get("attack", 1.5), pad.get("release", 2.5), pad.get("detune", 7),
                                             seed=m, vib=pad.get("vib", 0.0))
                g = 0.55 * pad.get("gain", 1.0) * (0.7 + 0.3 * inten(s)) / np.sqrt(len(mids))
                mx.add(cache[key], s * bar - 0.1, g, verb=pad.get("verb", 0.55), dly=0.0)

    # ---------------- bajo
    bs = spec.get("bass")
    if bs:
        for s in range(0, bars, bpc):
            if inten(s) < bs.get("thr", 0):
                continue
            m = deg(root - 12, scale, chord_at(s)[0])
            while m < 33:
                m += 12
            while m > 48:
                m -= 12
            if bs.get("kind", "sine") == "pulse":
                pat = bs.get("pattern", [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5])
                for bb in range(bpc):
                    for k, p in enumerate(pat):
                        if r.random() > bs.get("prob", 0.9):
                            continue
                        key = ("bp", m)
                        if key not in cache:
                            cache[key] = I.bass(midi_hz(m), beat * 0.45, "pulse")
                        acc = 1.0 if k % 2 == 0 else 0.7
                        mx.add(cache[key], (s + bb) * bar + p * beat, bs.get("gain", 1) * acc, 0, verb=0.15)
            else:
                dur = bpc * bar
                key = ("bs", m, bs.get("kind"), round(dur, 3))
                if key not in cache:
                    cache[key] = I.bass(midi_hz(m), dur, bs.get("kind", "sine"))
                mx.add(cache[key], s * bar, bs.get("gain", 1.0), 0, verb=0.15)

    # ---------------- dron continuo (periódico)
    dr = spec.get("drone")
    if dr:
        t = S.tt(L)
        f = midi_hz(root - 12 + dr.get("shift", 0))
        y = np.zeros((2, L))
        parts = [(1, 1.0), (1.5, 0.5 if dr.get("fifth", True) else 0), (2, 0.35), (3, 0.12), (4, 0.08)]
        for c in range(2):
            for h, a in parts:
                if a == 0:
                    continue
                for det in (-1, 1):
                    fq = S.qfreq(f * h * 2 ** (det * (3 + 2 * c) / 1200), L)
                    y[c] += a * np.sin(2 * np.pi * fq * t + r.uniform(0, 6.28))
            sw = 0.7 + 0.3 * np.sin(2 * np.pi * (2 + c) * t / Lsec + r.uniform(0, 6))
            y[c] *= sw
        y = np.tanh(y * 0.4) * dr.get("gain", 0.5) * 0.5
        y = S.lp(y, dr.get("cut", 900), 2, circular=True)
        mx.dry[:, :L] += y
        mx.verb[:, :L] += y * 0.3

    # ---------------- arpegio
    ar = spec.get("arp")
    if ar:
        rate = ar.get("rate", 2)
        steps = int(4 * rate)
        pat = ar.get("pattern", "up")
        inst = ar.get("inst", "bell")
        idx = 0
        for b in range(bars):
            if inten(b) < ar.get("thr", 0):
                idx += steps
                continue
            ch = chord_at(b)
            pool = sorted(set(list(ch) + [ch[0] + 7]))
            for k in range(steps):
                idx += 1
                if r.random() > ar.get("prob", 0.85):
                    continue
                if pat == "up":
                    d = pool[idx % len(pool)]
                elif pat == "updown":
                    cyc = pool + pool[-2:0:-1]
                    d = cyc[idx % len(cyc)]
                elif pat == "down":
                    d = pool[::-1][idx % len(pool)]
                else:
                    d = pool[r.integers(len(pool))]
                m = deg(root + 12 * (1 + ar.get("oct", 1)), scale, d)
                key = ("arp", inst, m)
                if key not in cache:
                    f = midi_hz(m)
                    if inst == "bell":
                        cache[key] = I.bell(f, ar.get("decay", 1.6), ar.get("ratio", 3.5), ar.get("index", 2.0), ar.get("bright", 1.0))
                    elif inst == "glass":
                        cache[key] = I.glass(f, ar.get("decay", 2.0))
                    elif inst == "pluck":
                        cache[key] = I.pluck(f, ar.get("decay", 0.8), ar.get("bright", 1.0))
                    else:
                        cache[key] = I.marimba(f, ar.get("decay", 0.5))
                vel = r.uniform(0.55, 1.0) * (0.75 + 0.25 * inten(b))
                tb = b * bar + k * beat / rate + r.normal(0, 0.006)
                mx.add(cache[key], tb, ar.get("gain", 0.5) * vel, r.uniform(-0.6, 0.6),
                       verb=ar.get("verb", 0.4), dly=ar.get("dly", 0.25))

    # ---------------- melodía
    ml = spec.get("mel")
    if ml:
        inst = ml.get("inst", "flute")
        mroot = root + 12 * (1 + ml.get("oct", 1))
        phrases = []
        if ml.get("theme"):
            plen = 8
            for s in range(0, bars - plen + 1, plen):
                if inten(s + plen / 2) >= ml.get("thr", 0):
                    b0 = s * 4
                    acc = 0
                    for d, du in THEME:
                        phrases.append((b0 + acc, d, du))
                        acc += du
        else:
            A = gen_melody(r, prog, bpc, len(scale), 0)
            B = gen_melody(r, prog, bpc, len(scale), 4)
            for blk, s in enumerate(range(0, bars - 3, 4)):
                if inten(s + 2) < ml.get("thr", 0) or blk % 3 == 2:
                    continue
                src = A if blk % 2 == 0 else B
                shift = s * 4 - (0 if src is A else 16)
                phrases += [(b0 + shift, d, du) for b0, d, du in src]
        prev = None
        for b0, d, du in phrases:
            m = deg(mroot, scale, d)
            dur = du * beat * 0.97
            key = ("mel", inst, m, round(dur, 3), prev)
            if key not in cache:
                cache[key] = I.lead(midi_hz(m), dur, inst, glide_from=midi_hz(prev) if (prev and ml.get("glide")) else None)
            mx.add(cache[key], b0 * beat, ml.get("gain", 0.6), 0.1, verb=ml.get("verb", 0.5), dly=ml.get("dly", 0.3))
            prev = m

    # ---------------- destellos (bioluminiscencia, cristales, brasas)
    sp = spec.get("sparkle")
    if sp:
        k = int(sp.get("density", 0.4) * Lsec)
        for _ in range(k):
            tt_ = r.uniform(0, Lsec)
            b = int(tt_ / bar)
            if r.random() > 0.35 + 0.65 * inten(b):
                continue
            m = deg(root + 12 * (2 + sp.get("oct", 1)), scale, r.integers(0, 8))
            key = ("sp", m)
            if key not in cache:
                cache[key] = I.sparkle(midi_hz(m))
            mx.add(cache[key], tt_, 2.0 * sp.get("gain", 0.3) * r.uniform(0.3, 1), r.uniform(-0.9, 0.9), verb=0.8, dly=0.6)

    # ---------------- percusión
    pc = spec.get("perc")
    if pc:
        style = pc["style"]
        g = pc.get("gain", 0.5)
        lowf = midi_hz(deg(root - 24, scale, 0))
        while lowf < 45:
            lowf *= 2
        for b in range(bars):
            if inten(b) < pc.get("thr", 0):
                continue
            t0 = b * bar
            ev = []
            if style == "tribal":
                ev += [(0, "tl", 1.0), (1.5, "tl", 0.7), (2.75, "tm", 0.6), (3, "tm", 0.8)]
                if b % 4 == 3:
                    ev += [(3.5, "th", 0.6), (3.75, "th", 0.7)]
                ev += [(x * 0.5, "sh", 0.5 + 0.4 * (x % 2)) for x in range(8)]
            elif style == "pulse":
                ev += [(0, "k", 0.9), (2, "k", 0.7)]
                ev += [(x * 0.5, "sh", 0.4 + 0.5 * (x % 2)) for x in range(8)]
                if b % 2 == 1:
                    ev += [(3.5, "rim", 0.5)]
            elif style == "storm":
                ev += [(0, "k", 1.0), (1.5, "tl", 0.6), (2.5, "k", 0.7)]
                ev += [(x * 0.25, "sh", 0.3 + 0.4 * (x % 2)) for x in range(16) if r.random() < 0.7]
                if b % 4 == 3:
                    ev += [(3 + x * 0.125, "tm", 0.3 + 0.08 * x) for x in range(8)]
            elif style == "heart":
                ev += [(0, "k", 0.8), (0.55, "k", 0.55)]
            for pos, kind, v in ev:
                key = ("perc", kind)
                if key not in cache:
                    cache[key] = {"k": lambda: I.kick(1, f=lowf * 0.9 if lowf < 70 else lowf / 2),
                                  "tl": lambda: I.tom(lowf * 1.6, 0.45, 2), "tm": lambda: I.tom(lowf * 2.4, 0.3, 3),
                                  "th": lambda: I.tom(lowf * 3.2, 0.22, 4), "sh": lambda: I.shaker(5),
                                  "rim": lambda: I.rim(6)}[kind]()
                pn = {"sh": 0.35, "rim": -0.3, "tm": -0.25, "th": 0.25}.get(kind, 0)
                mx.add(cache[key], t0 + pos * beat + r.normal(0, 0.004), g * v * r.uniform(0.85, 1.0), pn,
                       verb=0.2 if kind in ("k", "tl") else 0.3)

    # ---------------- truenos
    th = spec.get("thunder")
    if th:
        for i in range(th.get("count", 2)):
            tt_ = (i + r.uniform(0.2, 0.8)) * Lsec / th.get("count", 2)
            x = I.thunder(r.uniform(5, 8), seed=int(r.integers(1e6)), dist=r.uniform(0.4, 0.9))
            mx.add(x, tt_, th.get("gain", 0.5), r.uniform(-0.6, 0.6), verb=0.3)

    # ---------------- plegado de eventos
    dry = S.fold_add(mx.dry, L)
    vsend = S.fold_add(mx.verb, L)
    dsend = S.fold_add(mx.dly, L)

    # ---------------- textura continua
    tx = spec.get("texture")
    if tx:
        for kind, gain in tx:
            X = n_(3)
            y = T.TEXTURES[kind](L + X, Lsec, seed=spec["seed"] + sum(map(ord, kind)))
            y = S.fold_xfade(y, L) * gain
            dry += y
            vsend += y * 0.25

    # ---------------- efectos circulares
    dl = spec.get("delay", {})
    if dsend.any():
        wet = S.delay(dsend, dl.get("beats", 0.75) * beat, dl.get("fb", 0.45), taps=8, tone=dl.get("tone", 3500), circular=True)
        dry += wet * dl.get("mix", 0.5)
        vsend += wet * 0.4
    vb = spec.get("verb", {})
    ir = S.reverb_ir(vb.get("rt", 4.0), vb.get("pre", 0.03), vb.get("bright", 0.5), seed=spec["seed"],
                     length=min(vb.get("rt", 4.0) * 1.3, Lsec * 0.8, 10))
    wet = S.convolve(vsend, ir, circular=True)
    mix = dry + wet * vb.get("mix", 0.35)
    mix = S.hp(mix, 28, 2, circular=True)
    return mix


# ============================================================ pistas
D, E, F, Eb, Cs, A2, B, Gs, C = 50, 52, 53, 51, 49, 45, 47, 44, 48

TRACKS = {
    # Menú: misterioso y esperanzado; presenta el tema principal.
    "menu": dict(seed=101, bpm=72, root=D, scale="aeolian", bars=40, ioff=0.15,
                 prog=[[0, 2, 4, 6], [5, 7, 9], [2, 4, 6, 8], [6, 8, 10]],
                 pad=dict(kind="saw", bright=0.7, gain=0.9, attack=2.0, vib=0.002),
                 bass=dict(kind="sine", gain=0.7), drone=dict(gain=0.25),
                 arp=dict(inst="glass", rate=2, pattern="up", thr=0.1, gain=0.35, oct=1, decay=1.8),
                 mel=dict(inst="flute", theme=True, thr=0.3, gain=0.55, oct=1, glide=True),
                 sparkle=dict(gain=0.18, density=0.25), verb=dict(rt=5, mix=0.4, bright=0.6),
                 delay=dict(beats=0.75, fb=0.45)),
    # Intro: cinematográfica, caída y despertar; tema con timbre alienígena.
    "intro": dict(seed=202, bpm=64, root=D, scale="aeolian", bars=32, ioff=0.0, bpc=2,
                  prog=[[0, 2, 4], [0, 2, 4, 6], [5, 7, 9], [3, 5, 7]],
                  pad=dict(kind="soft", bright=0.8, gain=1.0, attack=3.0, release=3.0),
                  bass=dict(kind="sub", gain=0.8), drone=dict(gain=0.45, cut=700),
                  arp=dict(inst="glass", rate=1, pattern="random", thr=0.25, prob=0.7, gain=0.35, oct=2, decay=2.5),
                  mel=dict(inst="alien", theme=True, thr=0.45, gain=0.5, oct=0),
                  perc=dict(style="heart", gain=0.55, thr=0.35),
                  sparkle=dict(gain=0.15, density=0.2),
                  texture=[("wind", 0.25)], verb=dict(rt=6, mix=0.45, bright=0.4),
                  delay=dict(beats=1.5, fb=0.4)),
    # Fronda, día azul: frío y cristalino.
    "fronda_blue": dict(seed=303, bpm=84, root=E, scale="lydian", bars=40, ioff=0.2,
                        prog=[[0, 2, 4, 6], [1, 3, 5], [0, 2, 4, 7], [4, 6, 8]],
                        pad=dict(kind="glass", bright=1.3, gain=0.8, attack=1.8, vib=0.0015),
                        bass=dict(kind="sine", gain=0.55),
                        arp=dict(inst="glass", rate=2, pattern="updown", thr=0.0, prob=0.85, gain=0.4, oct=1, decay=1.6),
                        mel=dict(inst="syn", thr=0.45, gain=0.42, oct=1),
                        sparkle=dict(gain=0.22, density=0.5, oct=1),
                        perc=dict(style="pulse", gain=0.3, thr=0.55),
                        verb=dict(rt=6, mix=0.42, bright=0.85), delay=dict(beats=0.75, fb=0.5, tone=6000)),
    # Fronda, día rosa: cálido.
    "fronda_pink": dict(seed=404, bpm=80, root=F, scale="major", bars=40, ioff=0.2,
                        prog=[[0, 2, 4, 6], [3, 5, 7], [5, 7, 9], [4, 6, 8, 10]],
                        pad=dict(kind="saw", bright=0.55, gain=0.95, attack=1.5, vib=0.003, detune=9),
                        bass=dict(kind="sine", gain=0.75),
                        arp=dict(inst="pluck", rate=2, pattern="updown", thr=0.05, gain=0.45, oct=1, decay=0.8),
                        mel=dict(inst="flute", thr=0.35, gain=0.5, oct=1, glide=True),
                        perc=dict(style="pulse", gain=0.38, thr=0.45),
                        sparkle=dict(gain=0.12, density=0.2),
                        verb=dict(rt=3.8, mix=0.33, bright=0.4), delay=dict(beats=0.5, fb=0.35, tone=2500)),
    # Fronda, mezcla: mágico (lidio aumentado, tresillos).
    "fronda_mixed": dict(seed=505, bpm=76, root=Eb, scale="lydaug", bars=36, ioff=0.25,
                         prog=[[0, 2, 4, 6], [1, 3, 5], [5, 7, 9], [4, 6, 8]],
                         pad=dict(kind="organ", bright=1.0, gain=0.85, attack=2.2, vib=0.004),
                         bass=dict(kind="sine", gain=0.6),
                         arp=dict(inst="bell", rate=3, pattern="up", thr=0.0, prob=0.8, gain=0.35, oct=1, decay=1.4, ratio=2.0, index=1.5),
                         mel=dict(inst="alien", thr=0.4, gain=0.42, oct=1),
                         sparkle=dict(gain=0.25, density=0.7, oct=1),
                         verb=dict(rt=5.5, mix=0.45, bright=0.7), delay=dict(beats=1.0, fb=0.55, tone=5000)),
    # Fronda, noche: misteriosa, bioluminiscente.
    "fronda_night": dict(seed=606, bpm=60, root=Cs, scale="dorian", bars=32, ioff=0.1,
                         prog=[[0, 2, 4, 6], [0, 2, 4, 6], [3, 5, 7], [6, 8, 10]],
                         pad=dict(kind="soft", bright=0.45, gain=0.9, attack=3.0, release=3.0, vib=0.002),
                         drone=dict(gain=0.35, cut=600),
                         bass=dict(kind="pulse", gain=0.35, pattern=[0, 1.75], prob=0.7),
                         arp=dict(inst="glass", rate=1, pattern="random", thr=0.15, prob=0.55, gain=0.4, oct=2, decay=2.2),
                         mel=dict(inst="alien", thr=0.55, gain=0.38, oct=0),
                         sparkle=dict(gain=0.32, density=1.3, oct=1),
                         texture=[("wind", 0.12)],
                         verb=dict(rt=7, mix=0.5, bright=0.5), delay=dict(beats=1.5, fb=0.55, tone=4000)),
    # Ceniza, día: volcánico, tribal.
    "ceniza_day": dict(seed=707, bpm=72, root=A2, scale="phrygian", bars=40, ioff=0.2,
                       prog=[[0, 2, 4], [1, 3, 5], [0, 2, 4], [6, 8, 10]],
                       pad=dict(kind="saw", bright=0.45, gain=0.85, attack=1.5, oct=-1),
                       drone=dict(gain=0.45, cut=700),
                       bass=dict(kind="sine", gain=0.7),
                       arp=dict(inst="marimba", rate=2, pattern="random", thr=0.3, prob=0.7, gain=0.4, oct=0, decay=0.45),
                       mel=dict(inst="alien", thr=0.5, gain=0.45, oct=0),
                       perc=dict(style="tribal", gain=0.62, thr=0.18),
                       texture=[("rumble", 0.35)],
                       verb=dict(rt=3.2, mix=0.32, bright=0.3), delay=dict(beats=0.75, fb=0.3, tone=2000)),
    # Ceniza, noche: brasas, latido.
    "ceniza_night": dict(seed=808, bpm=56, root=A2, scale="phrygdom", bars=28, ioff=0.1,
                         prog=[[0, 2, 4], [0, 2, 4], [1, 3, 5], [0, 2, 4, 6]],
                         pad=dict(kind="soft", bright=0.4, gain=0.95, attack=3.0, release=3.0),
                         drone=dict(gain=0.55, cut=500),
                         bass=dict(kind="sub", gain=0.6),
                         arp=dict(inst="bell", rate=1, pattern="random", thr=0.2, prob=0.55, gain=0.35, oct=0, decay=2.0, ratio=1.41, index=1.8),
                         mel=dict(inst="flute", thr=0.6, gain=0.35, oct=0),
                         perc=dict(style="heart", gain=0.45, thr=0.45),
                         sparkle=dict(gain=0.12, density=0.3, oct=0),
                         texture=[("embers", 0.6), ("rumble", 0.2)],
                         verb=dict(rt=5, mix=0.42, bright=0.3), delay=dict(beats=1.0, fb=0.45, tone=2500)),
    # Nácar, día: helado, catedral de hielo.
    "nacar_day": dict(seed=909, bpm=66, root=B, scale="aeolian", bars=32, ioff=0.2,
                      prog=[[0, 2, 4, 8], [5, 7, 9], [3, 5, 7, 9], [4, 6, 8]],
                      pad=dict(kind="glass", bright=1.4, gain=0.85, attack=2.5, vib=0.002),
                      bass=dict(kind="sub", gain=0.55),
                      arp=dict(inst="glass", rate=2, pattern="down", thr=0.05, prob=0.8, gain=0.38, oct=2, decay=2.2),
                      mel=dict(inst="flute", thr=0.4, gain=0.45, oct=1),
                      sparkle=dict(gain=0.2, density=0.5, oct=1),
                      texture=[("whistle", 0.12)],
                      verb=dict(rt=7.5, mix=0.48, bright=0.95), delay=dict(beats=0.75, fb=0.5, tone=7000)),
    # Nácar, noche: congelado, casi inmóvil.
    "nacar_night": dict(seed=1010, bpm=52, root=Gs, scale="aeolian", bars=26, ioff=0.1,
                        prog=[[0, 2, 4], [5, 7, 9], [0, 2, 4, 8], [3, 5, 7]],
                        pad=dict(kind="glass", bright=0.8, gain=0.9, attack=3.5, release=3.5),
                        drone=dict(gain=0.3, cut=800, fifth=False),
                        arp=dict(inst="glass", rate=0.5, pattern="random", thr=0.0, prob=0.75, gain=0.45, oct=2, decay=3.0),
                        mel=dict(inst="syn", thr=0.6, gain=0.3, oct=1),
                        sparkle=dict(gain=0.18, density=0.35, oct=1),
                        texture=[("whistle", 0.15), ("wind", 0.08)],
                        verb=dict(rt=9, mix=0.55, bright=0.8), delay=dict(beats=2.0, fb=0.5, tone=5000)),
    # Umbra, día: tormentoso, tenso.
    "umbra_day": dict(seed=1111, bpm=96, root=C, scale="harmminor", bars=56, ioff=0.2,
                      prog=[[0, 2, 4], [5, 7, 9], [3, 5, 7], [4, 6, 8]],
                      pad=dict(kind="saw", bright=0.75, gain=0.8, attack=1.0),
                      bass=dict(kind="pulse", gain=0.55, prob=0.95),
                      arp=dict(inst="bell", rate=2, pattern="updown", thr=0.35, prob=0.8, gain=0.3, oct=1, decay=1.0, ratio=3.5),
                      mel=dict(inst="syn", thr=0.55, gain=0.4, oct=0),
                      perc=dict(style="storm", gain=0.55, thr=0.25),
                      texture=[("rain", 0.22), ("wind", 0.1)],
                      thunder=dict(count=3, gain=0.55),
                      verb=dict(rt=3.5, mix=0.3, bright=0.4), delay=dict(beats=0.75, fb=0.35, tone=3000)),
    # Umbra, noche: ruinas inquietantes.
    "umbra_night": dict(seed=1212, bpm=60, root=C, scale="phrygian", bars=32, ioff=0.1,
                        prog=[[0, 2, 4], [1, 3, 5], [0, 2, 4], [4, 6, 8]],
                        pad=dict(kind="soft", bright=0.5, gain=0.9, attack=3.0, release=3.0, vib=0.003),
                        drone=dict(gain=0.5, cut=600),
                        bass=dict(kind="sub", gain=0.5),
                        arp=dict(inst="bell", rate=1, pattern="random", thr=0.2, prob=0.5, gain=0.35, oct=1, decay=2.4, ratio=1.41, index=2.5),
                        mel=dict(inst="alien", thr=0.5, gain=0.38, oct=0),
                        perc=dict(style="heart", gain=0.35, thr=0.6),
                        texture=[("rain", 0.12)],
                        thunder=dict(count=2, gain=0.45),
                        verb=dict(rt=6, mix=0.48, bright=0.35), delay=dict(beats=1.5, fb=0.5, tone=2500)),
    # Final: resolución luminosa del tema en mayor.
    "finale": dict(seed=1313, bpm=76, root=D, scale="major", bars=40, ioff=0.3,
                   prog=[[0, 2, 4, 6], [4, 6, 8], [5, 7, 9], [3, 5, 7, 9]],
                   pad=dict(kind="saw", bright=0.9, gain=0.9, attack=1.5, vib=0.002),
                   bass=dict(kind="sine", gain=0.75), drone=dict(gain=0.2),
                   arp=dict(inst="glass", rate=2, pattern="updown", thr=0.0, gain=0.38, oct=1, decay=1.6),
                   mel=dict(inst="flute", theme=True, thr=0.2, gain=0.55, oct=1, glide=True),
                   perc=dict(style="pulse", gain=0.4, thr=0.35),
                   sparkle=dict(gain=0.2, density=0.4),
                   verb=dict(rt=5, mix=0.4, bright=0.65), delay=dict(beats=0.75, fb=0.45, tone=4500)),
}


def build(name, outdir):
    spec = TRACKS[name]
    x = render(spec)
    y = S.normalize(x, -20.0, circular=True)
    S.write_ogg(f"{outdir}/{name}.ogg", y, quality=5)
    return y


if __name__ == "__main__":
    outdir = sys.argv[1]
    names = sys.argv[2:] or list(TRACKS)
    for nm in names:
        y = build(nm, outdir)
        print(f"{nm}: {y.shape[1] / SR:.2f}s  LUFS {S.loudness(y):.2f}  peak {20 * np.log10(np.abs(y).max()):.2f} dBFS", flush=True)
