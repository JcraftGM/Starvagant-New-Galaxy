"""Sonido de las grietas: música y ambiente de dentro, y cuatro efectos.

Uso:
    python tools/audio/rifts.py <carpeta assets/audio>

La música es la de UMBRA en otra luz: el mismo re dórico que FRONDA, campanas lentas y un pulso
grave que late como el de una cueva. `rift_note` es una sola nota (re): el juego la sube de tono
para los cuatro pilares que cantan.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import amb as A  # noqa: E402
import instruments as I  # noqa: E402
import music as M  # noqa: E402
import sfx as F  # noqa: E402
import synth as S  # noqa: E402
from synth import env_perc, midi_hz, n_, noise, tt  # noqa: E402

TRACK = dict(seed=2222, bpm=58, root=M.D, scale="dorian", bars=32, ioff=0.15,
             prog=[[0, 2, 4, 8], [5, 7, 9], [3, 5, 7], [4, 6, 8]],
             pad=dict(kind="glass", bright=0.7, gain=0.85, attack=3.0, release=3.0, vib=0.002),
             drone=dict(gain=0.42, cut=500), bass=dict(kind="sub", gain=0.5),
             arp=dict(inst="bell", rate=1, pattern="updown", thr=0.15, prob=0.7, gain=0.34, oct=1, decay=2.8, ratio=2.0, index=1.4),
             mel=dict(inst="alien", thr=0.45, gain=0.34, oct=0),
             perc=dict(style="heart", gain=0.34, thr=0.35), sparkle=dict(gain=0.22, density=0.35),
             verb=dict(rt=7, mix=0.5, bright=0.45), delay=dict(beats=1.5, fb=0.5, tone=3000))


def rift_amb():
    b = A.Bed(48, 2202)
    r = b.r
    b.texture("rumble", 0.8, fc=90)
    b.texture("wind", 0.5, center=280, depth=0.8, bw=0.5, gust=0.35)
    for _ in range(9):
        b.event(I.glass(midi_hz(int(r.choice([62, 69, 74, 77, 81, 86]))), 3.2, seed=int(r.integers(99))), r.uniform(0, b.Lsec), r.uniform(0.10, 0.25), r.uniform(-0.9, 0.9))
    return b.mix(4.5, 0.5, 0.5)


def rift_note():
    x = I.bell(midi_hz(62), 1.6, 2.0, 1.1) + 0.6 * np.resize(I.glass(midi_hz(74), 1.4), I.bell(midi_hz(62), 1.6, 2.0, 1.1).shape)
    return F._verb(x, 1.6, 0.28, 0.7)


def rift_open():
    """El cielo se rasga: un barrido que sube, un crujido y un acorde que se queda."""
    n = n_(2.8)
    out = np.zeros(n)
    m = n_(0.9)
    up = F._whoosh(m, 160, 3800, 5) * np.linspace(0, 1, m) ** 2
    F._place(out, up * 0.9, 0.0)
    for i in range(14):
        k = n_(0.05)
        F._place(out, S.bp(noise(k, 40 + i), 900, 7000) * env_perc(k, 0.0005, 0.012) * (0.3 + 0.05 * i), 0.62 + i * 0.022)
    b = n_(1.2)
    F._place(out, np.sin(2 * np.pi * np.cumsum(np.geomspace(120, 38, b)) / S.SR) * env_perc(b, 0.002, 0.45), 0.9)
    for i, mm in enumerate((50, 57, 62, 65, 72)):
        F._place(out, I.pad_voice(midi_hz(mm), 0.9, "glass", 1.0, 0.1, 0.9, 8, seed=mm).mean(axis=0) * 0.35, 0.9 + 0.03 * i)
    return F._verb(out, 2.2, 0.35, 0.6)


def rift_seal():
    """El sello cede: piedra, y una cascada de cristales."""
    n = n_(1.9)
    out = np.zeros(n)
    k = n_(0.35)
    F._place(out, S.lp(noise(k, 3), 700) * env_perc(k, 0.001, 0.10) * 0.9, 0.0)
    b = n_(0.7)
    F._place(out, np.sin(2 * np.pi * np.cumsum(np.geomspace(150, 55, b)) / S.SR) * env_perc(b, 0.001, 0.25), 0.0)
    for i, mm in enumerate((62, 69, 74, 77, 81, 86, 89, 93)):
        F._place(out, I.glass(midi_hz(mm), 0.9, seed=mm) * (0.55 - 0.03 * i), 0.10 + i * 0.055)
    return F._verb(out, 1.7, 0.3, 0.8)


def rift_fall():
    """Se acaba la batería: todo baja y se apaga."""
    n = n_(2.0)
    t = tt(n)
    f = np.geomspace(520, 45, n)
    x = np.sin(2 * np.pi * np.cumsum(f) / S.SR) * np.exp(-t * 1.6) + 0.4 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / S.SR) * np.exp(-t * 2.4)
    x += F._whoosh(n, 2600, 140, 9) * 0.7 * np.exp(-t * 1.2)
    b = n_(0.8)
    F._place(x, np.sin(2 * np.pi * np.cumsum(np.geomspace(90, 34, b)) / S.SR) * env_perc(b, 0.002, 0.3) * 1.2, 1.1)
    return F._verb(x, 1.8, 0.3, 0.4)


if __name__ == "__main__":
    out = sys.argv[1]
    M.TRACKS["rift"] = TRACK
    A.AMB["rift"] = rift_amb
    F.SFX.update(rift_note=rift_note, rift_open=rift_open, rift_seal=rift_seal, rift_fall=rift_fall)
    for nm in ("rift_note", "rift_open", "rift_seal", "rift_fall"):
        F.build(nm, os.path.join(out, "sfx"))
    A.build("rift", os.path.join(out, "amb"))
    M.build("rift", os.path.join(out, "music"))
    print("ok")
