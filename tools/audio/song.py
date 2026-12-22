"""«La canción de las ocho voces»: los 28 ecos tocados por RIKO y los ocho robots.

    python3 song.py                 todo
    python3 song.py voces riko lira solo esas voces
    python3 song.py base | final    el fondo del Faro, la canción final

Lee las frases de data/systems/song.json y escribe assets/audio/song/*.ogg. Cada voz es UN
archivo con 28 casillas de `slot` segundos: la casilla k es la frase k, con `preroll`
segundos de margen delante y su cola detrás. El juego salta a la casilla que toca, así que
el motor de audio (scripts/systems/song_player.gd) solo necesita saber k.
"""
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import instruments as I
import song_voices as V
import synth as S
from synth import SR, n_, midi_hz

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "song")
CFG = json.load(open(os.path.join(ROOT, "data", "systems", "song.json")))
PHR = CFG["phrases"]
SLOT = CFG["slot"]
T3 = 1 / 3


def notes_of(p):
    """Los tercios se guardan con tres decimales: aquí vuelven a ser tercios exactos."""
    f = lambda v: round(v * 6) / 6 if abs(v * 4 - round(v * 4)) > .01 else v
    return [[f(b), d, f(L)] for b, d, L in p["notes"]]


_IR = {}


def room(x, wet, rt=1.5, bright=.5):
    """La misma sala para todas las voces: están sentadas en el mismo corro."""
    if (rt, bright) not in _IR:
        _IR[(rt, bright)] = S.reverb_ir(rt, .018, bright, seed=77)
    n = x.shape[1]
    w = S.hp(S.convolve(x, _IR[(rt, bright)])[:, :n], 180)
    return x + wet * w


WET = {"riko": .13, "brisa": .12, "kobalt": .05, "pixel": .07, "orbita": .13, "musgo": .04,
       "chatarra": .07, "vigia": .13, "lira": .10, "echo": .16}


def close(x):
    """Fundido al final de la casilla para que nada se cuele en la siguiente."""
    f = n_(.45)
    x[:, -f:] *= .5 + .5 * np.cos(np.linspace(0, np.pi, f))
    x[:, :64] *= np.linspace(0, 1, 64)
    return x


def pack(voice):
    fn, target = V.VOICES[voice], V.LEVEL[voice]
    N = n_(SLOT)
    out = np.zeros((2, N * len(PHR)))
    lus = []
    parts = []
    for k, p in enumerate(PHR):
        x = fn(notes_of(p), SLOT, 1000 * k + 17)
        x = close(room(x, WET[voice]))
        parts.append(x)
        lus.append(S.loudness(x[:, :n_(6.8)]))
    med = float(np.median(lus))
    for k, x in enumerate(parts):
        # casi iguales entre sí, pero una frase recogida sigue siendo un poco más suave
        g = target - med - .8 * (lus[k] - med)
        y = S.limiter(x * 10 ** (g / 20), -3.0)
        out[:, k * N:(k + 1) * N] = y
    S.write_ogg(os.path.join(OUT, voice + ".ogg"), out, 2.5)
    return voice, med, min(lus) - med, max(lus) - med, float(np.abs(out).max())


# ------------------------------------------------------------------- fondo del Faro
# Seis vueltas de dos compases. Solo notas que no chocan con re-fa-sol-la-do.
BED = [([38, 45, 50, 53, 57, 60], [38, 45, 50, 53, 57, 60]),        # Dm7
       ([34, 46, 50, 53, 57], [41, 45, 48, 53, 57]),                # Sib maj7, Fa
       ([43, 46, 50, 53, 58], [36, 43, 48, 50, 55]),                # Solm7, Do sus2
       ([38, 45, 50, 53, 57], [34, 46, 50, 53, 58]),                # Rem, Sib
       ([41, 48, 53, 57, 60], [36, 43, 48, 55, 60]),                # Fa, Do5
       ([38, 45, 50, 53, 57, 62, 65], None)]                        # Rem, se apaga


def bed_seg(k):
    N = n_(SLOT)
    x = np.zeros((2, N))
    bar = 4 * 60 / CFG["bpm"]
    for b, ch in enumerate(BED[k]):
        if ch is None:
            continue
        dur = bar * (2 if BED[k][1] is None else 1)
        for j, m in enumerate(ch):
            f = float(midi_hz(m))
            y = I.pad_voice(f, dur - .1, "organ" if j == 0 else "soft", .8, .45 if b or k else .9, 1.5, 6, 31 * k + 7 * b + j)
            i = n_(CFG["preroll"] + b * bar)
            m2 = min(y.shape[1], N - i)
            x[:, i:i + m2] += y[:, :m2] * (.9 if j == 0 else .55)
        # el Faro da la hora: una campana lejana al empezar cada compás
        y = S.pan(I.bell(float(midi_hz(ch[-1] + 12)), 1.5, 3.01, 1.0, .5), .15 if b else -.15)
        i = n_(CFG["preroll"] + b * bar)
        m2 = min(y.shape[1], N - i)
        x[:, i:i + m2] += y[:, :m2] * .32
    x = S.lp(x, 3800, 1)
    return close(room(x, .22, 2.4, .35))


def bed():
    segs = [bed_seg(k) for k in range(len(BED))]
    lu = np.median([S.loudness(s[:, :n_(6.8)]) for s in segs])
    x = np.concatenate(segs, axis=1) * 10 ** ((-31 - lu) / 20)
    S.write_ogg(os.path.join(OUT, "bed.ogg"), x, 3)
    return "bed", float(lu), 0, 0, float(np.abs(x).max())


# ------------------------------------------------------------------- la canción final
MAJ = [0, 2, 4, 5, 7, 9, 11]
THEME = [(4, 2), (5, 1), (4, 1), (2, 3), (1, 1), (0, 2), (2, 2), (4, 4),
         (4, 2), (5, 1), (7, 1), (6, 3), (4, 1), (5, 4), (4, 4)]


def theme(dd=0):
    out, b = [], 0.0
    for d, L in THEME:
        out.append([b, d + dd, L])
        b += L
    return out


def final():
    """Re mayor, 76. Primero el tema de siempre; en el centro, los ecos de verdad: transportados
    a si menor pentatónico (las mismas teclas que re mayor) suenan por fin en la luz."""
    bpm, bar = 76, 4 * 60 / 76
    bars = 30
    N = n_(bars * bar + 6)
    dry = np.zeros((2, N))
    by = {p["id"]: notes_of(p) for p in PHR}
    level = {}

    def put(voice, at_bar, x, db=0.0, wet=None):
        """Suma una frase ya tocada, igualada al nivel de su voz."""
        x = room(x, (WET[voice] if wet is None else wet) * 1.35, 2.2, .5)
        lu = S.loudness(x)
        x = x * 10 ** ((V.LEVEL[voice] + db - lu) / 20)
        i = n_(at_bar * bar - V.PRE)
        j = 0
        if i < 0:
            j, i = -i, 0
        m = min(x.shape[1] - j, N - i)
        dry[:, i:i + m] += x[:, j:j + m]

    def major():
        V.tune(bpm, MAJ, 0)

    def echoes():
        V.tune(bpm, None, -3)

    sec = lambda b: b * bar + 2.6
    # --- acordes por compás (grados de re mayor, en MIDI)
    D, A, Bm, G, Em, Fs = [50, 57, 62, 66, 69], [45, 57, 61, 64, 69], [47, 54, 59, 62, 66], [43, 55, 59, 62, 66], \
        [40, 55, 59, 62, 64], [54, 57, 61, 64, 66]
    AC, DF = [49, 57, 61, 64, 69], [54, 57, 62, 66, 69]
    prog = [D, D] + [D, A, Bm, G, D, A, Bm, G] + [D, AC, Bm, G, DF, A, Em, A] + \
           [G, A, Bm, DF, G, A, D, D] + [G, A, D, D]
    pad = np.zeros((2, N))
    for b, ch in enumerate(prog):
        big = 18 <= b < 26
        for j, m in enumerate(ch):
            y = I.pad_voice(float(midi_hz(m)), bar - .1, "organ" if j == 0 else "soft", 1.1 if big else .8, .4 if b else 1.4,
                            1.6 if b < bars - 1 else 5.0, 6, 11 * b + j)
            i = n_(b * bar)
            k = min(y.shape[1], N - i)
            pad[:, i:i + k] += y[:, :k] * (.95 if j == 0 else .55) * (1.35 if big else 1.0)
    pad = room(S.lp(pad, 4200, 1), .3, 2.6, .4)
    dry += pad * 10 ** ((-28.5 - S.loudness(pad)) / 20)

    # --- LIRA: arpegio de principio a fin
    arp = V.Track(N / SR)
    for b, ch in enumerate(prog[:-1]):
        t = [ch[0] + 12, ch[2], ch[3], ch[4], ch[2] + 12, ch[4], ch[3], ch[2]]
        for j, m in enumerate(t):
            if b >= 26 and j % 2:
                continue
            y = V.ks(float(midi_hz(m)), 2.6, .3, .9982, .3, b * 8 + j)
            arp.put(y * (.6 if j == 0 else .36), b * bar + j * bar / 8, 1, -.45 + .07 * j)
    put("lira", 0, arp.x, -.5)
    major()
    # --- A: RIKO silba solo; BRISA se le une por debajo
    th = theme()
    put("riko", 2, V.riko(th, sec(8), 5), 1.5)
    seg2 = [[b - 16, d - 2, L] for b, d, L in th if b >= 16]
    put("brisa", 6, V.brisa(seg2, sec(4), 6), -1.5)
    bassA = [[4 * i, d, 3.5] for i, d in enumerate([0, -3, -2, -4, 0, -3, -2, -4])]
    put("musgo", 2, V.musgo(bassA, sec(8), 7), -2)
    put("vigia", 6, V.vigia([[0, 0, 4], [4, 1, 4], [8, 2, 4], [12, 1, 4]], sec(4), 8), -2.5)
    for k in range(2):
        put("kobalt", 6 + 2 * k, V.kobalt([[0, 0, 2], [3, 0, 1], [4, 0, 2], [6.5, 1, .5], [7, 0, 1]], sec(2), 9 + k), -3)
    # --- A': la tripulación entera
    put("brisa", 10, V.brisa(theme(), sec(8), 21), .5)
    put("vigia", 10, V.vigia(theme(-2), sec(8), 22), -.5)
    put("orbita", 10, V.orbita([[0, 9, 4], [4, 8, 4], [8, 7, 4], [12, 8, 4], [16, 9, 4], [20, 8, 4], [24, 8, 4], [28, 6, 4]], sec(8), 23), -1.5)
    bassB = []
    for i, d in enumerate([0, -1, -2, -4, 2, -3, 1, -3]):
        bassB += [[4 * i, d, 2], [4 * i + 2.5, d, .5], [4 * i + 3, d, 1]]
    put("musgo", 10, V.musgo(bassB, sec(8), 24), -1)
    comp = []
    for i, d in enumerate([2, 1, 0, 1, 2, 1, 1, 1]):
        comp += [[4 * i + 1, d + 2, .5], [4 * i + 1.5, d, .5], [4 * i + 3, d + 2, .5], [4 * i + 3.5, d + 4, .5]]
    put("chatarra", 10, V.chatarra(comp, sec(8), 25), -2)
    for k in range(4):
        ch = [[0, 0, 1], [1, 2, 1], [2, 4, 1], [3, 2, 1], [4, [1, -1, 1, 1][k], 1], [5, 1, 1], [6, 3, 1], [7, 1, 1]]
        put("pixel", 10 + 2 * k, V.pixel(ch, sec(2), 30 + k), -2)
        put("kobalt", 10 + 2 * k, V.kobalt([[0, 0, 1], [1.5, 2, .5], [2, 0, 1], [3, 3, .5], [3.5, 3, .5], [4, 0, 1],
                                            [5.5, 2, .5], [6, 0, 1], [7, 4, .5], [7.5, 4, .5]], sec(2), 40 + k), -1.5)
    put("riko", 14, V.riko([[2, 9, 1], [3, 8, 1], [4, 7, 3], [8, 5, 2], [10, 7, 2], [12, 8, 1], [13, 9, 1], [14, 11, 2]], sec(4), 26), -1)
    # --- B: los ecos, dos por voz, en la luz
    echoes()
    plan = {
        "riko": ["fronda_1", "nacar_1", "fronda_10", "umbra_6"],
        "brisa": ["fronda_6", "fronda_7", "nacar_2", "fronda_10"],
        "kobalt": ["ceniza_3", "ceniza_1", "umbra_2", "ceniza_1"],
        "pixel": ["umbra_2", "nacar_5", "fronda_4", "nacar_4"],
        "orbita": ["umbra_4", "nacar_3", "umbra_4", "nacar_3"],
        "musgo": ["ceniza_1", "umbra_1", "ceniza_2", "fronda_9"],
        "chatarra": ["fronda_8", "ceniza_5", "ceniza_3", "ceniza_5"],
        "vigia": ["umbra_1", "fronda_5", "umbra_6", "fronda_5"],
    }
    lift = {"riko": 1.5, "brisa": -.5, "kobalt": 0, "pixel": -2, "orbita": -2.5, "musgo": 0, "chatarra": -2.5, "vigia": -1.5}
    for v, ids in plan.items():
        for k, pid in enumerate(ids):
            if v in ("pixel", "chatarra") and k == 0:
                continue                         # entran a la segunda vuelta: aún se puede crecer
            put(v, 18 + 2 * k, V.VOICES[v](by[pid], sec(2), 60 + 7 * k), lift[v])
    # --- final: el tema otra vez pequeño, y las ocho notas del acorde, una por voz
    major()
    put("riko", 26, V.riko([[0, 5, 2], [2, 4, 1], [3, 2, 1], [4, 1, 3], [7, 0, 1]], sec(2), 90), .5)
    put("vigia", 26, V.vigia([[0, -2, 4], [4, -3, 4]], sec(2), 91), -4)
    put("musgo", 26, V.musgo([[0, -4, 3.5], [4, -3, 3.5]], sec(2), 92), -3)
    chord = [("kobalt", 0), ("musgo", 0), ("vigia", 0), ("chatarra", 2), ("orbita", 4), ("lira", 7), ("brisa", 8), ("riko", 7)]
    for j, (v, d) in enumerate(chord):
        L = 7.5 - .5 * j
        y = V.VOICES[v]([[0, d, L if v != "chatarra" else 1]], 8.5, 100 + j)
        if v == "kobalt":
            y[:, n_(V.PRE + .75):] = 0
        x = room(y, .2, 2.6, .5)
        g = V.LEVEL[v] - 3 - S.loudness(x, short=True)
        i = n_(28 * bar + j * bar / 8 - V.PRE)
        m = min(x.shape[1], N - i)
        dry[:, i:i + m] += x[:, :m] * 10 ** (g / 20)
    for j, m in enumerate((74, 78, 81, 86, 90)):
        y = S.pan(I.glass(float(midi_hz(m)), 1.8), -.4 + .2 * j)
        i = n_(29 * bar + j * bar / 8)
        k = min(y.shape[1], N - i)
        dry[:, i:i + k] += y[:, :k] * .05
    V.tune()
    f = n_(3.0)
    dry[:, -f:] *= np.linspace(1, 0, f) ** 1.5
    x = S.normalize(dry, -20, ceiling_db=-1.5)
    S.write_ogg(os.path.join(OUT, "ocho_voces.ogg"), x, 6)
    return "ocho_voces", S.loudness(x), 0, 0, float(np.abs(x).max())


def run(job):
    return bed() if job == "base" else (final() if job == "final" else pack(job))


if __name__ == "__main__":
    a = sys.argv[1:]
    jobs = list(V.VOICES) + ["base", "final"]
    if a and a[0] == "voces":
        jobs = a[1:] or list(V.VOICES)
    elif a:
        jobs = a
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(min(len(jobs), os.cpu_count() or 1)) as ex:
        for r in ex.map(run, jobs):
            print("%-11s LUFS %6.1f  (%+.1f %+.1f)  pico %.2f" % r, flush=True)
