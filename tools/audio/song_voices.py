"""Las nueve voces y el eco de «La canción de las ocho voces».

Cada función toca UNA frase entera (lista de [pulso, grado, duración]) y devuelve
un estéreo seco que empieza PRE segundos antes del primer pulso. Todo se escribe en
re menor pentatónico, así que cualquier frase suena bien con cualquier otra.
"""
import numpy as np
from scipy import signal

import synth as S
import instruments as I
from synth import SR, n_, tt, midi_hz, noise, rng_, bp, lp, hp

BPM = 72
BEAT = 60.0 / BPM
PRE = 0.1                       # margen antes del primer pulso
PENT = [0, 3, 5, 7, 10]         # re fa sol la do


def tune(bpm=72, scale=None, shift=0):
    """Cambia tempo, escala y tono. La canción final usa las mismas voces en re mayor."""
    global BPM, BEAT, PENT, SHIFT
    BPM, BEAT, SHIFT = bpm, 60.0 / bpm, shift
    PENT = scale or [0, 3, 5, 7, 10]


SHIFT = 0


def midi(d, base=62):
    """Grado de la escala (0 = re4) a nota MIDI."""
    o, i = divmod(int(d), len(PENT))
    return base + SHIFT + 12 * o + PENT[i]


class Track:
    """Lienzo estéreo donde se van poniendo notas."""

    def __init__(self, sec):
        self.x = np.zeros((2, n_(sec)))

    def put(self, y, t, g=1.0, p=0.0):
        if y.ndim == 1:
            y = S.pan(y, p)
        i = n_(PRE + t)
        if i < 0:
            y, i = y[:, -i:], 0
        m = min(y.shape[1], self.x.shape[1] - i)
        if m > 0:
            self.x[:, i:i + m] += y[:, :m] * g


def rit(notes):
    """Notas con el tiempo en segundos: (t, grado, dur, acento)."""
    out = []
    for b, d, L in notes:
        acc = 1.0 if abs(b % 4) < .01 else (.9 if abs(b % 1) < .01 else .8)
        out.append((b * BEAT, d, L * BEAT, acc))
    return out


# ------------------------------------------------------------- vientos (línea continua)
def _line(notes, base, sec, glide, vib_hz, vib_amt, vib_in, rel, atk, gap=.0, scoop=0.0, legato=.12):
    """Frecuencia y amplitud continuas de una melodía cantada: portamento entre notas
    pegadas, vibrato que entra tarde y respiración cuando hay silencio."""
    n = n_(sec)
    f = np.zeros(n)
    a = np.zeros(n)
    on = np.zeros(n)            # segundos desde el ataque de la nota
    prev = None
    for k, (t, d, L, acc) in enumerate(notes):
        i0 = n_(PRE + t)
        nxt = notes[k + 1][0] if k + 1 < len(notes) else None
        joined = nxt is not None and nxt - (t + L) < .02
        i1 = min(n, n_(PRE + t + L - (gap if joined else .0)))
        hz = float(midi_hz(midi(d, base)))
        seg = np.full(n - i0, hz)
        if prev is not None and glide > 0:
            g = min(n_(glide), n - i0)
            seg[:g] = prev * (hz / prev) ** (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, g)))
        elif scoop:
            g = min(n_(.09), n - i0)
            seg[:g] = hz * 2 ** (-scoop / 12 * np.linspace(1, 0, g) ** 2)
        f[i0:] = seg
        on[i0:] = np.arange(n - i0) / SR
        # amplitud
        e = np.ones(max(1, i1 - i0)) * acc
        na = min(len(e), n_(atk if (prev is None) else min(atk, .05)))
        start = 0.0 if prev is None else .35
        e[:na] *= start + (1 - start) * (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, na)))
        # respiración de la nota: crece y cae un poco
        u = np.linspace(0, 1, len(e))
        e *= .86 + .2 * np.sin(np.pi * np.clip(u * 1.1, 0, 1)) - .1 * u
        a[i0:i1] = np.maximum(a[i0:i1], e)
        nr = min(n_(legato if joined else rel), n - i1)
        a[i1:i1 + nr] = np.maximum(a[i1:i1 + nr], e[-1] * np.linspace(1, 0, nr) ** (1.0 if joined else 1.7))
        prev = hz if (joined or glide > .15) else None
    f[f == 0] = float(midi_hz(midi(notes[0][1], base)))
    first = np.argmax(on > 0)
    f[:first] = f[first] if first else f[0]
    t = tt(n)
    v = vib_amt * np.clip((on - vib_in) / .35, 0, 1) * np.sin(2 * np.pi * vib_hz * t)
    f = f * 2 ** (v / 12)
    win = n_(.006)
    a = np.convolve(a, np.hanning(win) / np.hanning(win).sum(), "same")
    return f, a


def _band_noise(f, a, seed, q=9.0):
    """Ruido que sigue a la nota (aire del silbido o de la flauta)."""
    n = len(f)
    w = noise(n, seed)
    lo = lp(w, 260, 2)
    lo2 = lp(noise(n, seed + 1), 260, 2)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = lo * np.cos(ph) + lo2 * np.sin(ph)
    return y / (np.std(y) + 1e-9) * a


def riko(notes, sec, seed):
    """Silbido: casi un seno, con aire, portamento y vibrato."""
    f, a = _line(rit(notes), 74, sec, .07, 5.4, .28, .22, .16, .05, gap=.03, scoop=1.2)
    ph = np.cumsum(f) / SR
    y = np.sin(2 * np.pi * ph) + .05 * np.sin(4 * np.pi * ph + .4) + .02 * np.sin(6 * np.pi * ph)
    y = y * a + .055 * _band_noise(f, a, seed) + .02 * bp(noise(len(f), seed + 3), 2500, 7000) * a
    return S.pan(y, -.05)


def brisa(notes, sec, seed):
    """Flauta de caña: armónicos suaves, soplo en el ataque y vibrato de diafragma."""
    ns = rit(notes)
    f, a = _line(ns, 62, sec, .045, 4.8, .16, .28, .22, .06, gap=.035)
    ph = np.cumsum(f) / SR
    t = tt(len(f))
    trem = 1 + .10 * np.sin(2 * np.pi * 4.8 * t + .6) * np.clip(a, 0, 1)
    y = (np.sin(2 * np.pi * ph) + .42 * np.sin(4 * np.pi * ph + .3) + .17 * np.sin(6 * np.pi * ph + 1.0)
         + .05 * np.sin(8 * np.pi * ph))
    y = np.tanh(y * (.6 + .5 * a)) * a * trem
    air = _band_noise(f * 2, a, seed) * .05 + bp(noise(len(f), seed + 5), 1500, 6000) * a * .035
    y = y + air
    tr = Track(sec)
    tr.x += S.pan(y, -.28)
    for tm, d, L, acc in ns:                       # chiff
        c = bp(noise(n_(.07), seed + int(tm * 100)), 900, 4500) * S.env_perc(n_(.07), .006, .022)
        tr.put(c * .16 * acc, tm - .01, 1.0, -.28)
    return tr.x


def orbita(notes, sec, seed):
    """Teremín: una sola voz que resbala de nota en nota."""
    f, a = _line(rit(notes), 62, sec, .19, 5.9, .42, .12, .3, .11, gap=0.0, scoop=2.0, legato=.2)
    # el teremín no corta: rellena los huecos cortos
    k = n_(.12)
    a = np.convolve(a, np.hanning(k) / np.hanning(k).sum(), "same")
    ph = np.cumsum(f) / SR
    y = np.sin(2 * np.pi * ph) + .38 * np.sin(4 * np.pi * ph) + .2 * np.sin(6 * np.pi * ph) + .09 * np.sin(8 * np.pi * ph)
    y = np.tanh(1.2 * y) * a
    y = lp(y, 3200, 2)
    x = S.pan(y, .35)
    d = np.zeros_like(x)
    s = n_(.013)
    d[0, s:] = x[1, :-s]
    d[1, s:] = x[0, :-s]
    return x + .35 * d


def vigia(notes, sec, seed):
    """Trompa: solo las notas largas de la frase, una octava abajo, con metal que se abre."""
    ns = rit(simplify(notes, 1.0, legato=True))
    f, a = _line(ns, 50, sec, .05, 4.4, .10, .5, .35, .13, gap=.05)
    n = len(f)
    ph = (np.cumsum(f) / SR)
    y = np.zeros(n)
    env = np.convolve(a, np.ones(n_(.05)) / n_(.05), "same")
    for h in range(1, 15):
        hz = f * h
        # el brillo depende de la fuerza, como un metal de verdad
        g = np.exp(-(h - 1) * (.95 - .62 * np.clip(env, 0, 1.0))) * np.exp(-((hz - 480) / 1500) ** 2 * .5)
        y += g * np.sin(2 * np.pi * h * ph + h * .3)
    y *= a
    y += .012 * bp(noise(n, seed), 300, 1500) * a
    return S.pan(y, .22)


# ------------------------------------------------------------- cuerdas pulsadas
def ks(hz, dur, bright=.5, damp=.996, pick=.13, seed=0, body=()):
    """Cuerda pulsada (Karplus-Strong con filtro de lazo y afinación fraccionaria)."""
    n = n_(dur)
    # retardo total = N + retardo del promedio + fracción
    a1 = .5 * (1 - bright)          # y = (1-a1) x[n] + a1 x[n-1]
    dl = SR / hz - a1
    N = int(dl)
    fr = dl - N
    L = N + 2
    ex = rng_(seed).uniform(-1, 1, L)
    ex = lp(ex, 1500 + 7000 * bright, 1)
    pk = max(1, int(L * pick))
    ex = ex - np.roll(ex, pk) * .85
    b = np.zeros(L + 1)
    x = np.zeros(n)
    x[:L] = ex
    # H(z) = 1 / (1 - g z^-N ((1-fr) + fr z^-1) ((1-a1) + a1 z^-1))
    lazo = np.convolve([1 - fr, fr], [1 - a1, a1]) * damp
    den = np.zeros(N + 3)
    den[0] = 1.0
    den[N:N + 3] -= lazo
    y = signal.lfilter([1.0], den, x)
    for fc, q, g in body:
        y = y + g * S.reson(y, fc, q)
    m = min(n_(.02), n)
    y[-m:] *= np.linspace(1, 0, m)
    return y / (np.max(np.abs(y)) + 1e-9)


def chatarra(notes, sec, seed):
    """Banjo de lata: ataque seco, cuerpo metálico y un golpe de pulgar en los tiempos."""
    tr = Track(sec)
    body = ((420, 6, .5), (980, 9, .7), (2300, 12, .35))
    ns = rit(notes)
    for k, (t, d, L, acc) in enumerate(ns):
        hz = float(midi_hz(midi(d, 62)))
        y = ks(hz, min(1.6, L + .7), .62, .9905, .09, seed + k, body)
        tr.put(y * .8 * acc, t, 1, .38)
        if L >= BEAT * .95:                         # rasgueo hacia arriba en las largas
            y2 = ks(float(midi_hz(midi(d + 2, 62))), 1.0, .6, .989, .08, seed + 40 + k, body)
            tr.put(y2 * .42 * acc, t + .035, 1, .38)
            if L >= BEAT * 1.9:
                for j, dd in enumerate((d - 2, d, d + 2)):
                    y3 = ks(float(midi_hz(midi(dd, 62))), .8, .6, .988, .08, seed + 80 + k + j, body)
                    tr.put(y3 * .34, t + BEAT * (1 + j * .5), 1, .38)
        cl = hp(noise(n_(.02), seed + k + 9), 1800) * S.env_perc(n_(.02), .001, .004)
        tr.put(cl * .10 * acc, t, 1, .38)
    return tr.x


def lira(notes, sec, seed):
    """Arpa: la melodía y, debajo, el acorde roto que la acompaña."""
    tr = Track(sec)
    ns = rit(notes)
    ocup = [round(b * 2) / 2 for b, _, _ in notes]
    for k, (t, d, L, acc) in enumerate(ns):
        hz = float(midi_hz(midi(d, 62)))
        y = ks(hz, 3.2, .34, .9984, .28, seed + k, ((240, 3, .3),))
        tr.put(y * .95 * acc, t, 1, -.4 + .05 * (d % 5))
        tr.put(np.sin(2 * np.pi * hz * tt(n_(1.4))) * S.env_perc(n_(1.4), .003, .5) * .22 * acc, t, 1, -.35)
    # acompañamiento: una nota grave por compás y corcheas donde la melodía calla
    for bar in range(2):
        cerca = [d for b, d, L in notes if bar * 4 <= b < bar * 4 + 4] or [0]
        ref = cerca[0]
        arp = [ref - 5, ref - 3, ref - 2, ref, ref - 2, ref - 3, ref - 2, ref - 3]
        for j, d in enumerate(arp):
            b = bar * 4 + j * .5
            if b in ocup and j:
                continue
            y = ks(float(midi_hz(midi(d, 62))), 2.4, .26, .998, .3, seed + 100 + bar * 8 + j, ())
            tr.put(y * (.52 if j == 0 else .27), b * BEAT, 1, -.5 + .06 * j)
    return tr.x


def musgo(notes, sec, seed):
    """Bajo de tronco: madera hueca pulsada, dos octavas abajo, solo lo importante."""
    tr = Track(sec)
    for k, (t, d, L, acc) in enumerate(rit(simplify(notes, .9))):
        m = midi(d, 38)
        while m > 50:
            m -= 12
        hz = float(midi_hz(m))
        n = n_(min(2.6, L + .9))
        x = tt(n)
        dec = .32 + .28 * min(L, 2.0)
        bend = 1 + .03 * np.exp(-x / .025)
        ph = np.cumsum(hz * bend) / SR
        y = (np.sin(2 * np.pi * ph) + .55 * np.sin(4 * np.pi * ph) * np.exp(-x / (dec * .6))
             + .32 * np.sin(6 * np.pi * ph) * np.exp(-x / (dec * .35))
             + .16 * np.sin(8 * np.pi * ph) * np.exp(-x / (dec * .2)))
        y = np.tanh(1.4 * y) * np.exp(-x / dec)
        y[:n_(.004)] *= np.linspace(0, 1, n_(.004))
        knock = S.reson(noise(n_(.09), seed + k), 330, 5) * S.env_perc(n_(.09), .001, .018)
        y[:len(knock)] += knock * 1.2
        rel = n_(.12)
        y[-rel:] *= np.linspace(1, 0, rel)
        tr.put(y * .8 * acc, t, 1, .0)
    return tr.x


# ------------------------------------------------------------- chip y percusión
def pixel(notes, sec, seed):
    """Teclado de bolsillo: onda de pulso que parte cada nota en arpegio."""
    tr = Track(sec)
    trip = any(abs(b * 3 - round(b * 3)) < .02 and abs(b * 2 - round(b * 2)) > .1 for b, _, _ in notes)
    paso = BEAT / 3 if trip else BEAT / 4
    pat = [0, 2, 5] if trip else [0, 2, 5, 2]
    j = 0
    for t, d, L, acc in rit(notes):
        k = max(1, int(round(L / paso)))
        k = min(k, 9 if trip else 12)
        for i in range(k):
            dd = d + (pat[i % len(pat)] if L > paso * 1.5 else 0)
            hz = float(midi_hz(midi(dd, 74)))
            if hz > 2500:
                hz /= 2
            n = n_(paso * .92)
            x = tt(n)
            ph = (hz * x) % 1.0
            duty = .25 if (i + j) % 2 == 0 else .5
            # pulso de banda limitada por suma de armónicos
            y = np.zeros(n)
            for h in range(1, int(min(24, 11000 / hz)) + 1):
                y += np.sin(np.pi * h * duty) / h * np.cos(2 * np.pi * h * ph - np.pi * h * duty)
            fall = np.exp(-x / (.11 if L > paso * 1.5 else .16))
            y *= fall * np.minimum(1, x / .002)
            y[-n_(.004):] *= np.linspace(1, 0, n_(.004))
            g = acc * (.62 if i == 0 else .34 * (1 - .5 * i / max(1, k)))
            tr.put(y * g, t + i * paso, 1, .5 if (i + j) % 2 else .15)
        j += 1
    tr.x = lp(tr.x, 6500, 1)
    return tr.x


def kobalt(notes, sec, seed):
    """Bombo: pulso en 1 y 3, y el ritmo de la frase en aro y parche."""
    tr = Track(sec)
    kicks = {0.0, 4.0}
    for b, d, L in notes:
        if L >= .9 and abs(b % 1) < .02:
            kicks.add(float(round(b, 2)))
    for b in sorted(kicks):
        fuerte = b in (0.0, 4.0)
        n = n_(.9)
        x = tt(n)
        fr = 55 * (1 + 1.1 * np.exp(-x / .032))
        y = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-x / (.32 if fuerte else .2))
        y += .35 * np.sin(2 * np.pi * np.cumsum(fr * 1.59) / SR) * np.exp(-x / .09)
        y += lp(noise(n, seed + int(b * 10)), 900) * np.exp(-x / .012) * .5
        tr.put(np.tanh(1.3 * y) * (1.0 if fuerte else .62), b * BEAT, 1, 0)
    for k, (b, d, L) in enumerate(notes):
        if b in kicks and b in (0.0, 4.0):
            continue
        r = I.rim(seed + k) * 1.1
        tr.put(r * (.9 if abs(b % 1) < .02 else .6), b * BEAT, 1, -.25)
        if L < .9:
            tom = I.tom(98 + 9 * (d % 5), .16, seed + 30 + k)
            tr.put(tom * .42, b * BEAT, 1, .2)
    # escobilla en contratiempo para que el pulso respire
    for b in np.arange(.5, 8, 1.0):
        tr.put(I.shaker(seed + int(b * 7), .03) * .38, b * BEAT, 1, .3)
    return tr.x


def echo(notes, sec, seed):
    """La piedra que recuerda: campana de cristal muy limpia, como suena un eco al encontrarlo."""
    tr = Track(sec)
    for k, (t, d, L, acc) in enumerate(rit(notes)):
        hz = float(midi_hz(midi(d, 74)))
        tr.put(I.glass(hz, .55 + .35 * L, seed + k) * .8 * acc, t, 1, .3 * np.sin(k * 1.7))
        y = I.lead(hz / 2, L, "flute", seed + k) * .30
        tr.put(y * acc, t, 1, -.1)
    return tr.x


def simplify(notes, minimo, legato=False):
    """Quita los adornos: junta las notas cortas con la larga más cercana."""
    fijas = [[b, d, L] for b, d, L in notes if L >= minimo or b in (0, 4)]
    if not fijas:
        fijas = [list(notes[0])]
    out = []
    total = 8 * max(1, int(np.ceil(max(b + L for b, _, L in notes) / 8 - .01)))
    for i, (b, d, L) in enumerate(fijas):
        fin = fijas[i + 1][0] if i + 1 < len(fijas) else total
        real = L
        if legato:
            # sostiene hasta la siguiente salvo que haya silencio escrito al final
            ult = max(bb + LL for bb, _, LL in notes)
            real = min(fin, ult) - b
        else:
            real = min(fin - b, max(L, .5))
        if out and out[-1][1] == d and legato and abs(out[-1][0] + out[-1][2] - b) < .02 and out[-1][2] + real <= 4:
            out[-1][2] += real
            continue
        out.append([b, d, real])
    return out


VOICES = {"riko": riko, "brisa": brisa, "kobalt": kobalt, "pixel": pixel, "orbita": orbita,
          "musgo": musgo, "chatarra": chatarra, "vigia": vigia, "lira": lira, "echo": echo}
# LUFS de cada voz sola: cuatro a la vez rondan los -20 del resto de la música
LEVEL = {"riko": -25, "brisa": -25, "kobalt": -25.5, "pixel": -29, "orbita": -27, "musgo": -25,
         "chatarra": -26.5, "vigia": -27, "lira": -25, "echo": -24}
