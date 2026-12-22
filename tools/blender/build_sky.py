"""Modela lo que añade «El cielo manda» (scripts/systems/sky): la fumarola-reloj de CENIZA y el
pararrayos de UMBRA.

Uso:
    python tools/blender/build_sky.py [carpeta_salida] [--only=nombre,nombre]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import build_nature as nat  # noqa: E402  (se queda con --only)
import build_models as bmod  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
from build_models import hexcol, mix  # noqa: E402
from build_nature import C, TAU, Nature, shade  # noqa: E402
from building_kit import (BKit, BLACK, COPPER, CYAN, DARK, GREY, ORANGE, PURPLE, STEEL, VIOLET, WHITE, YELLOW,  # noqa: E402
                          polar, xf)

PI = math.pi
BASALT = hexcol("4a3f44")
BASALT_L = hexcol("6b5a58")
MELT = hexcol("ff8a2a")


def ring(r, a, z=0.0):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


def clock_vent(b):
    """Chimenea de basalto con grietas al rojo y, alrededor, el círculo de ocho piedras con el que
    los urianos sabían la hora. Las luces de las piedras las pone el juego (una por turno)."""
    rng = b.rng
    rows = [(2.35, -0.7), (2.1, 0.12), (1.85, 0.5), (1.7, 0.95), (1.32, 1.25), (1.2, 1.85), (0.98, 2.1), (0.9, 2.62), (1.02, 2.86), (0.72, 2.92), (0.56, 2.2)]
    cols = [shade(BASALT, 0.7), BASALT, BASALT_L, BASALT, shade(BASALT, 0.8), BASALT_L, BASALT, hexcol("6e5648"), hexcol("a8623a"), hexcol("d8783a"), hexcol("8a3a1a")]
    fs = b.tube([(rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), z) for _, z in rows], [r for r, _ in rows], 15, cols, mat="Rock", jag=0.09, cap=False)
    for f in fs:
        f[b.smooth] = 0
    b.cyl(0.62, 0.62, 0.06, 14, loc=(0, 0, 2.45), color=MELT, mat="Glow")
    # Grietas al rojo que bajan por la chimenea
    for i in range(6):
        a = i * TAU / 6 + rng.uniform(-0.25, 0.25)
        p = [ring(1.0, a, 2.55), ring(1.26, a + 0.1, 1.72), ring(1.62, a - 0.06, 1.06), ring(1.98, a + 0.12, 0.42)]
        n = rng.randint(2, 4)
        b.tube(p[:n], [0.055, 0.075, 0.06, 0.03][:n], 4, MELT, mat="Glow")
    for i in range(12):
        a = i * TAU / 12 + rng.uniform(-0.2, 0.2)
        s = rng.uniform(0.28, 0.62)
        b.boulder(s, ring(rng.uniform(1.9, 2.4), a, s * 0.2), (1.2, 1, 0.75), BASALT if i % 2 else BASALT_L, subd=2, cuts=7)
    for i in range(7):
        a = i * TAU / 7 + 0.4
        b.shard(ring(rng.uniform(1.5, 1.8), a, 0.65), ring(0.6, a, 1.0), rng.uniform(0.35, 0.7), 0.11, hexcol("e8b83e"), "Crystal", 4, top=hexcol("fff08a"))
    # El círculo de piedras: cada una con su cuenco
    for k in range(8):
        a = k * TAU / 8
        big = k == 0
        b.block((0.78, 0.86, 0.3), ring(3.25, a, 0.02), rot=(0, 0, a), color=C["uri_d"], chips=1)
        b.block((0.5, 0.6, 1.5), ring(3.25, a, 0.32), rot=(rng.uniform(-0.04, 0.04), rng.uniform(-0.05, 0.05), a), color=C["uri"] if not big else shade(C["uri"], 1.15), chips=1)
        b.block((0.62, 0.7, 0.16), ring(3.25, a, 1.04), rot=(0, 0, a), color=C["uri_d"])
        b.torus(0.17, 0.05, 10, 5, loc=ring(3.25, a, 1.13), color=hexcol("c89a4a"), mat="Metal")
        # marca grabada hacia el centro
        b.box((0.04, 0.1, 0.5), loc=ring(2.99, a, 0.55), rot=(0, 0, a), color=hexcol("e08a4a"), mat="Glow")
        # losas entre piedra y piedra
        for j in (-1, 0, 1):
            q = a + TAU / 16 + j * 0.15
            b.block((0.62, 0.46, 0.5), ring(3.25 + rng.uniform(-0.06, 0.06), q, -0.17), rot=(rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), q), color=shade(C["uri_d"], rng.uniform(0.75, 1.0)))


def rod(b):
    """Pararrayos: mástil de celosía sujeto por tirantes, bobinas de cobre y, arriba, las puntas
    que llaman al rayo. Abajo, tres condensadores que lo guardan."""
    b.lathe([(0.72, -0.9), (0.72, 0.2), (0.6, 0.34), (0.3, 0.46), (0, 0.46)], 10, style=lambda j, i: ((ORANGE if i % 2 else WHITE, "Base") if j == 1 else (DARK, "Metal")))
    b.lathe([(0.2, 0.42), (0.16, 1.5), (0.1, 1.6)], 8, color=DARK, mat="Metal")
    b.truss((0, 0, 1.45), (0, 0, 5.6), 0.34, 7, WHITE, 0.034, w2=0.2)
    b.rod((0, 0, 1.4), (0, 0, 6.6), 0.035, 6, COPPER, "Metal")
    for k in range(3):      # condensadores
        a = k * TAU / 3 + PI / 6
        m = xf(polar(0.46, a, 0.34))
        b.lathe([(0.17, 0), (0.17, 0.12), (0.14, 0.16), (0.14, 0.72), (0.17, 0.76), (0.17, 0.86), (0.05, 0.92), (0.05, 1.02), (0, 1.02)], 10, m,
                style=lambda j, i: ((VIOLET, "Glow") if j == 3 and i % 2 else ((COPPER, "Metal") if j > 5 else (DARK, "Metal"))))
        b.tube([polar(0.46, a, 1.34), polar(0.36, a, 1.62), polar(0.12, a, 1.5)], 0.025, 5, BLACK, sub=4)
    for z, w in ((2.7, 0.27), (3.7, 0.23)):      # bobinas
        for i in range(5):
            b.ring(w - 0.07, w + 0.03, z + i * 0.09, z + 0.05 + i * 0.09, 12, color=COPPER, mat="Metal")
        b.ring(w - 0.06, w + 0.07, z - 0.08, z - 0.02, 12, color=ORANGE)
        b.ring(w - 0.06, w + 0.07, z + 0.47, z + 0.53, 12, color=ORANGE)
    for k in range(3):      # tirantes
        a = k * TAU / 3 + PI / 2
        b.rod(polar(0.66, a, 0.3), polar(0.1, a, 4.7), 0.014, 4, DARK)
    # Cabeza: plato, aisladores y puntas
    b.lathe([(0.1, 5.5), (0.42, 5.66), (0.42, 5.76), (0.16, 5.86)], 12, style=lambda j, i: ((ORANGE, "Base") if j == 1 else (DARK, "Metal")))
    for i in range(3):
        b.lathe([(0.05, 0), (0.2 - i * 0.03, 0.03), (0.06, 0.13)], 10, xf((0, 0, 5.86 + i * 0.13)), hexcol("a8573a") if i % 2 else WHITE)
    b.ico(0.17, 2, loc=(0, 0, 6.42), color=VIOLET, mat="Glow")
    b.ring(0.3, 0.36, 6.38, 6.44, 16, color=COPPER, mat="Metal")
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.rod(polar(0.33, a, 6.41), polar(0.47, a, 7.0), 0.028, 5, STEEL, r2=0.006)
        b.rod(polar(0.1, a, 6.4), polar(0.33, a, 6.41), 0.018, 4, COPPER)
    b.rod((0, 0, 6.5), (0, 0, 7.45), 0.04, 6, STEEL, r2=0.006)
    b.cbox((0.3, 0.16, 0.36), (0, -0.2, 1.05), color=PURPLE, ch=0.04)
    b.cbox((0.18, 0.03, 0.12), (0, -0.29, 1.12), color=CYAN, mat="Glow", ch=0.01)
    b.cbox((0.3, 0.02, 0.05), (0, -0.285, 0.93), color=YELLOW, ch=0.005)


# nombre -> [(constructor, función, semilla)…]
MODELS = {
    "clock_vent": [(Nature, clock_vent, 31)],
    "bld_rod": [(BKit, rod, 32)],
}


def main():
    for name, parts in MODELS.items():
        if nat.ONLY and name not in nat.ONLY[0]:
            continue
        bmod.reset_scene()
        for i, (cls, fn, seed) in enumerate(parts):
            b = cls(seed)
            fn(b)
            if cls is BKit:
                b.bake_ao(probes=(0.12, 0.22, 0.35, 0.5))
            b.build("%s_%d" % (name, i))
        bmod.export(name)
        print("%-20s %6d triángulos" % (name, sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)))


if __name__ == "__main__":
    main()
