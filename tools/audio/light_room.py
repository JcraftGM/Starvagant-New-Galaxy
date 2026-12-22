"""Música y ambiente de las salas de luz.

    python tools/audio/light_room.py assets/audio

Tranquila y sin percusión, para pensar: cristal y marimba en re lidio, el mismo re en el que se
resuelve «sala resuelta» (sfx_light.room_won). El ambiente es una caverna sin fondo: viento grave,
gotas lejanas y alguna columna que canta.
"""
import sys

import numpy as np

import amb
import instruments as I
import music
import synth as S
from synth import midi_hz, n_, tt

music.TRACKS["light_room"] = dict(
    seed=1717, bpm=66, root=music.D, scale="lydian", bars=36, ioff=0.12, bpc=3,
    prog=[[0, 2, 4, 6], [4, 6, 8], [5, 7, 9], [1, 3, 5, 7]],
    pad=dict(kind="glass", bright=0.8, gain=0.75, attack=2.6, release=3.2, vib=0.0015),
    bass=dict(kind="sine", gain=0.5), drone=dict(gain=0.16, cut=600),
    arp=dict(inst="marimba", rate=1.5, pattern="updown", thr=0.08, prob=0.62, gain=0.42, oct=1, decay=0.7, dly=0.45, verb=0.5),
    mel=dict(inst="syn", thr=0.55, gain=0.3, oct=1, dly=0.5),
    sparkle=dict(gain=0.2, density=0.3, oct=1),
    verb=dict(rt=6.5, mix=0.46, bright=0.6), delay=dict(beats=1.5, fb=0.5, tone=4200))


def light_room():
    b = amb.Bed(46, 2501)
    r = b.r
    b.texture("wind", 0.34, center=240, depth=0.6, bw=0.6, gust=0.5)
    b.texture("wind", 0.09, center=1500, depth=0.7, bw=0.7, gust=0.4)
    b.texture("rumble", 0.22)
    for _ in range(24):
        b.event(amb.drip(r), r.uniform(0, b.Lsec), r.uniform(0.25, 0.9), r.uniform(-0.9, 0.9))
    for _ in range(9):
        b.event(I.glass(midi_hz(r.choice([74, 78, 81, 86, 90, 93])), 2.2), r.uniform(0, b.Lsec), r.uniform(0.02, 0.06), r.uniform(-1, 1))
    for _ in range(5):      # una columna que canta muy abajo
        m = n_(6.0)
        t = tt(m)
        f = midi_hz(r.choice([38, 45, 50]))
        y = (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * f * 2.003 * t) + 0.15 * np.sin(2 * np.pi * f * 3.01 * t)) * np.sin(np.pi * t / 6.0) ** 2
        b.event(y * 0.10, r.uniform(0, b.Lsec), 1.0, r.uniform(-0.5, 0.5))
    return b.mix(5.0, 0.55, 0.5)


amb.AMB["light_room"] = light_room

if __name__ == "__main__":
    for mod, sub in ((music, "music"), (amb, "amb")):
        y = mod.build("light_room", "%s/%s" % (sys.argv[1], sub))
        print("%s: %.2f s · LUFS %.1f · pico %.1f dB" % (sub, y.shape[1] / S.SR, S.loudness(y), 20 * np.log10(np.abs(y).max())))
