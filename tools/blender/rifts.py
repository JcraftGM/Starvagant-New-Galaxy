"""Piezas de las grietas de la Convergencia: las cicatrices de fuera y los muebles de dentro.

Uso:
    python tools/blender/rifts.py <carpeta_salida> [pieza ...]

Todo es piedra uriana: sillares violetas, juntas oscuras y una vena de luz. El frente de cada
pieza mira a +Y (en Godot, -Z). Las medidas que importan al juego: el haz de los espejos va a
1,35 m del suelo, la luz de los pedestales flota a 1,75 y la puerta mide 3,3 x 4,1.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import build_models as base  # noqa: E402

import bmesh  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

from build_models import hexcol, mix  # noqa: E402
from building_kit import BKit  # noqa: E402
from ship_parts import polar, xf  # noqa: E402

TAU = math.tau
PI = math.pi

STONE = hexcol("8a80b4")
STONE_L = hexcol("aaa2cc")
STONE_D = hexcol("574f82")
JOINT = hexcol("2a2648")
BRASS = hexcol("c89a4c")
BLUE = hexcol("1c62d8")
PINK = hexcol("d02a92")
GOLD = hexcol("e68a18")
VIOLET = hexcol("7a3ae0")
RED = hexcol("e0301a")
PEARL = hexcol("e8e2f6")


def drum(b, r, z0, z1, segs=12, color=STONE, m=None, lip=0.06):
    """Tambor de columna con los cantos rebajados."""
    b.lathe([(0, z0), (r - lip, z0), (r, z0 + lip), (r, z1 - lip), (r - lip, z1), (0, z1)], segs, m, color,
            style=lambda j, i: (mix(color, STONE_L if (i * 7 + int(z0 * 9)) % 3 else STONE_D, 0.22), "Base"))


def vein(b, pts, w=0.07, color=VIOLET):
    """Vena de luz sobre la piedra."""
    for p, q in zip(pts, pts[1:]):
        b.rod(p, q, w, 5, color, "Glow")


def plinth(b, r=0.62, h=0.95, color=STONE, light=GOLD):
    b.lathe([(r * 1.25, -0.25), (r * 1.25, 0.12), (r * 1.05, 0.2), (r * 0.72, 0.34), (r * 0.62, h * 0.72), (r * 0.85, h * 0.9), (r * 0.95, h), (0, h)], 10,
            style=lambda j, i: ([STONE_D, STONE, STONE_D, STONE, STONE_L, STONE, STONE_L, STONE_D][j], "Base"))
    for k in range(5):
        a = TAU * (k + 0.5) / 5
        p, q = polar(r * 0.74, a, 0.36), polar(r * 0.66, a, h * 0.68)
        b.rod(p, q, 0.035, 5, light, "Glow")


# ------------------------------------------------------------------ fuera
def scar(kind):
    def fn(b):
        rng = b.rng
        n = [5, 4, 3][kind]
        lean = [0.34, 0.22, 0.48][kind]
        x, z = 0.0, -0.5
        for i in range(n):
            h = [1.0, 0.86, 0.8, 0.7, 0.62][i] * rng.uniform(0.92, 1.1)
            w = 1.35 - i * 0.18
            b.cbox((w, 0.86 - i * 0.08, h - 0.05), (rng.uniform(-0.04, 0.04), x, z + h / 2), (lean * i * 0.55, rng.uniform(-0.05, 0.05), rng.uniform(-0.09, 0.09)),
                   mix(STONE, STONE_D, rng.uniform(0, 0.5)), ch=0.11, jit=0.03)
            z += h * math.cos(lean * i * 0.5)
            x -= h * math.sin(lean * i * 0.5)
        # Punta rota y vena de luz por la cara que mira al desgarrón
        b.cbox((0.5, 0.42, 0.7), (0.1, x - 0.05, z + 0.12), (lean * n * 0.55, 0.3, 0.2), STONE_L, ch=0.12)
        vein(b, [(-0.18, 0.50, 0.1), (0.10, 0.52, 0.7), (-0.06, 0.40, 1.25)], 0.045)
        for k in range(4):
            a = rng.uniform(0, TAU)
            s = rng.uniform(0.18, 0.42)
            b.cbox((s, s * 0.8, s * 0.7), polar(rng.uniform(0.9, 1.5), a, 0.05), (rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), a), STONE_D, ch=0.06)
    return fn


# ------------------------------------------------------------------ puertas
def arch(b):
    for s in (-1, 1):
        z = -0.3
        for i in range(5):
            h = [0.7, 1.05, 0.95, 0.95, 0.9][i]
            w = 1.05 if i == 0 else 0.82
            b.cbox((w, w * 1.02, h - 0.05), (s * 2.12, 0, z + h / 2), (0, 0, 0.03 * (i % 2)), mix(STONE, STONE_L, 0.25 * (i % 2)), ch=0.08, jit=0.02)
            z += h
        b.cbox((1.16, 1.1, 0.22), (s * 2.12, 0, z + 0.06), color=BRASS, mat="Metal", ch=0.05)
        b.cbox((0.12, 0.06, 2.5), (s * 1.70, 0.0, 2.0), color=VIOLET, mat="Glow", ch=0.02)
        b.cbox((0.2, 0.06, 1.9), (s * 2.12, 0.42, 1.95), color=JOINT, ch=0.02)
        b.cbox((0.2, 0.06, 1.9), (s * 2.12, -0.42, 1.95), color=JOINT, ch=0.02)
        for k in range(3):
            for y in (-0.47, 0.47):
                b.cbox((0.09, 0.04, 0.3), (s * 2.12, y, 1.35 + k * 0.6), color=GOLD, mat="Glow", ch=0.015)
        # Ménsula hacia el dintel
        b.cbox((0.9, 0.8, 0.3), (s * 1.75, 0, 4.38), (0, s * 0.5, 0), STONE_D, ch=0.06)
    # Dintel en arco: dovelas
    n = 7
    for i in range(n):
        a = PI * (0.14 + 0.72 * (i + 0.5) / n)
        p = Vector((math.cos(a) * 2.75, 0, 3.35 + math.sin(a) * 1.55))
        b.cbox((0.80, 0.94, 0.66), p, (0, PI / 2 - a, 0), STONE_L if i == n // 2 else mix(STONE, STONE_D, 0.35 * (i % 2)), ch=0.07)
    b.lathe([(0, 0.2), (0.3, 0.18), (0.42, 0.06), (0.42, 0)], 12, xf((0, 0.46, 4.9), (-PI / 2, 0, 0)), GOLD, "Glow")
    b.lathe([(0, 0.2), (0.3, 0.18), (0.42, 0.06), (0.42, 0)], 12, xf((0, -0.46, 4.9), (PI / 2, 0, 0)), GOLD, "Glow")
    b.cbox((4.2, 1.2, 0.2), (0, 0, -0.03), color=STONE_D, ch=0.05)


def exit_base(b):
    b.lathe([(1.5, -0.3), (1.5, 0.14), (1.36, 0.22), (1.1, 0.22), (1.02, 0.36), (0.8, 0.40), (0, 0.40)], 18,
            style=lambda j, i: ([STONE_D, STONE_L, STONE, STONE_D, STONE_L, STONE_D][j] if i % 3 else mix(STONE, STONE_D, 0.5), "Base"))
    b.ring(0.84, 0.95, 0.38, 0.44, 24, color=BLUE, mat="Glow")
    for s in (-1, 1):
        pts = [(s * 1.22, 0, 0.2), (s * 1.62, 0, 1.1), (s * 1.66, 0, 2.1), (s * 1.36, 0, 3.0)]
        b.tube(pts, 0.17, 7, STONE, sub=4)
        b.lathe([(0, 0.5), (0.1, 0.18), (0.17, 0)], 7, xf((s * 1.36, 0, 2.95), (0, -s * 0.5, 0)), BRASS, "Metal")
        b.rod((s * 1.50, 0.12, 1.0), (s * 1.53, 0.12, 2.0), 0.05, 5, BLUE, "Glow")


def ring(b):
    """El anillo de la travesía, roto por arriba. Radio 4,2, de pie sobre su peana."""
    R = 4.2
    n = 26
    for i in range(n):
        a = TAU * i / n - PI / 2
        up = math.sin(a)
        if up > 0.62 and math.cos(a) > -0.35:      # el trozo que falta
            continue
        p = Vector((math.cos(a) * R, 0, R + 0.35 + math.sin(a) * R))
        jag = 0.12 * b.rng.random() if up > 0.4 else 0.0
        b.cbox((1.02, 1.15, 0.92), p + Vector((jag, 0, -jag)), (0, -a + PI / 2, 0), mix(STONE, STONE_D, 0.4 * (i % 2)), ch=0.08, jit=0.02)
        if i % 2 == 0:
            for y in (-0.6, 0.6):
                b.cbox((0.42, 0.06, 0.12), p + Vector((0, y, 0)), (0, -a + PI / 2, 0), GOLD, "Glow", ch=0.02)
        q = Vector((math.cos(a) * (R - 0.52), 0, R + 0.35 + math.sin(a) * (R - 0.52)))
        b.cbox((0.7, 0.4, 0.08), q, (0, -a + PI / 2, 0), VIOLET, "Glow", ch=0.02)
    for s in (-1, 1):
        b.cbox((2.4, 2.4, 0.7), (s * 4.2, 0, 0.1), color=STONE_D, ch=0.12)
        b.cbox((1.9, 1.9, 2.6), (s * 4.45, 0, 1.6), (0, s * 0.10, 0), STONE, ch=0.14)
        b.cbox((2.06, 2.06, 0.2), (s * 4.36, 0, 2.6), (0, s * 0.10, 0), BRASS, "Metal", ch=0.05)
    b.cbox((6.4, 1.9, 0.36), (0, 0, 0.02), color=STONE_D, ch=0.08)
    for k, (x, y, r) in enumerate([(2.6, 1.5, 0.9), (3.4, 2.3, 0.6), (1.5, -1.8, 0.5)]):      # lo que cayó
        b.cbox((r, r * 1.1, r * 0.9), (x, y, r * 0.35), (0.4 + k, 0.3, k), STONE, ch=0.08)


# ------------------------------------------------------------------ muebles
def column(b):
    rng = b.rng
    b.lathe([(1.2, -0.3), (1.2, 0.18), (1.06, 0.3), (0, 0.3)], 12, style=lambda j, i: ([STONE_D, STONE_L, STONE][min(j, 2)], "Base"))
    z = 0.3
    for i in range(3):
        h = [0.82, 0.78, 0.55][i]
        off = (rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), 0)
        drum(b, 0.98 - 0.03 * i, z, z + h - 0.04, 12, [STONE, STONE_L, STONE][i], Matrix.Translation(off) @ Euler((0, 0, i * 0.4)).to_matrix().to_4x4())
        z += h
    b.ring(0.93, 1.03, 0.34, 0.42, 20, color=VIOLET, mat="Glow")
    b.cbox((1.0, 0.8, 0.5), (0.22, 0.1, z + 0.12), (0.25, 0.32, 0.5), STONE_D, ch=0.12)
    b.cbox((0.6, 0.5, 0.4), (-0.42, -0.2, z + 0.1), (-0.3, 0.1, 0.2), STONE, ch=0.1)


def stand(b):
    plinth(b, 0.62, 1.12)
    for k in range(3):
        a = TAU * k / 3 + PI / 2
        b.tube([polar(0.42, a, 1.08), polar(0.60, a, 1.32), polar(0.44, a, 1.60)], 0.055, 5, BRASS, "Metal", sub=3)
    b.lathe([(0, 1.17), (0.28, 1.16), (0.34, 1.12)], 12, color=JOINT)


def dial(b):
    """Rueda con dos mitades, azul y rosa, y una aguja: al girar cambia qué puentes arden."""
    b.lathe([(0.66, -0.25), (0.66, 0.5), (0.86, 0.66), (0.86, 0.80), (0, 0.80)], 16,
            style=lambda j, i: ([STONE_D, STONE, STONE_L, STONE_D][min(j, 3)], "Base"))
    for s, c in ((0, BLUE), (1, PINK)):
        b.ring(0.52, 0.72, 0.80, 0.86, 14, color=c, mat="Glow", a0=s * PI + 0.12, a1=(s + 1) * PI - 0.12)
    b.lathe([(0, 1.02), (0.2, 1.0), (0.26, 0.8)], 10, color=BRASS, mat="Metal")
    b.cbox((0.12, 0.74, 0.12), (0, 0.24, 0.98), color=BRASS, mat="Metal", ch=0.03)
    b.lathe([(0, 0.34), (0.14, 0), (0, 0)], 4, xf((0, 0.58, 0.98), (-PI / 2, 0, 0)), PEARL, "Base")


def prism(b):
    """Espejo: la cara lisa y la flecha señalan hacia dónde sale el rayo."""
    b.lathe([(0.66, -0.25), (0.66, 0.16), (0.5, 0.26), (0.34, 0.5), (0.34, 0.74), (0.5, 0.84), (0, 0.84)], 12,
            style=lambda j, i: ([STONE_D, STONE_L, STONE, STONE, STONE_D, STONE_L][min(j, 5)], "Base"))
    b.cbox((0.16, 0.5, 0.06), (0, 0.42, 0.23), color=GOLD, mat="Glow", ch=0.02)
    b.poly(xf((0, 0.62, 0.20)), [(-0.24, 0), (0.24, 0), (0, 0.32)], 0.0, 0.07, GOLD, "Glow")
    # Prisma triangular de cristal, de pie, con la punta al frente
    pts = [(-0.46, -0.30), (0.46, -0.30), (0.0, 0.50)]
    b.poly(xf((0, 0, 0.86)), pts, 0.0, 0.98, hexcol("9fd8ff"), "Glow", hexcol("5a92d8"))
    for x, y in pts:
        b.rod((x, y, 0.84), (x, y, 1.90), 0.055, 6, BRASS, "Metal")
    for z in (0.86, 1.86):
        for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
            b.rod((x0, y0, z), (x1, y1, z), 0.05, 5, BRASS, "Metal")


def emitter(b):
    b.lathe([(0.86, -0.25), (0.86, 0.2), (0.66, 0.34), (0.56, 0.8), (0, 0.8)], 12,
            style=lambda j, i: ([STONE_D, STONE_L, STONE, STONE_D][min(j, 3)], "Base"))
    m = xf((0, 0, 1.35), (-PI / 2, 0, 0))
    b.lathe([(0, -0.55), (0.42, -0.5), (0.62, -0.15), (0.62, 0.25), (0.46, 0.46), (0.40, 0.30), (0.0, 0.26)], 14, m,
            style=lambda j, i: ([STONE, STONE_L if i % 2 else STONE, STONE, STONE_D, JOINT, JOINT][j], "Base"))
    b.lathe([(0, 0.40), (0.2, 0.36), (0.32, 0.27)], 12, m, PEARL, "Glow")
    b.ring(0.60, 0.70, -0.02, 0.10, 20, m, BRASS, "Metal")
    for s in (-1, 1):
        b.cbox((0.16, 0.5, 0.9), (s * 0.62, 0, 1.05), color=STONE_D, ch=0.05)


def pillar(b):
    """Pilar que canta: columna acanalada con un cristal encima."""
    b.lathe([(0.8, -0.25), (0.8, 0.16), (0.62, 0.28), (0, 0.28)], 12, style=lambda j, i: ([STONE_D, STONE_L, STONE][min(j, 2)], "Base"))
    b.lathe([(0.52, 0.28), (0.46, 1.5), (0.58, 1.66), (0.58, 1.80), (0, 1.80)], 14,
            style=lambda j, i: ((STONE_L if i % 2 else STONE_D) if j == 0 else [STONE, STONE_L, STONE_D, STONE][min(j, 3)], "Base"))
    for k in range(4):
        a = TAU * k / 4
        b.rod(polar(0.52, a, 0.4), polar(0.47, a, 1.45), 0.035, 5, PEARL, "Glow")
    b.lathe([(0, 1.86), (0.24, 2.06), (0.3, 2.3), (0.16, 2.75), (0, 2.98)], 6, color=PEARL, mat="Glow")
    for k in range(3):
        a = TAU * (k + 0.5) / 3
        b.tube([polar(0.46, a, 1.78), polar(0.5, a, 2.1), polar(0.34, a, 2.42)], 0.045, 5, BRASS, "Metal", sub=3)


def beacon(b):
    """Faro de los barridos: un tambor con una rendija al rojo alrededor."""
    b.lathe([(0.98, -0.25), (0.98, 0.2), (0.78, 0.36), (0.66, 0.66), (0.78, 0.76), (0, 0.76)], 14,
            style=lambda j, i: ([STONE_D, STONE_L, STONE, STONE, STONE_D][min(j, 4)], "Base"))
    b.ring(0.5, 0.66, 0.76, 1.06, 20, color=RED, mat="Glow")
    b.lathe([(0.82, 1.06), (0.82, 1.26), (0.6, 1.5), (0.3, 1.62), (0, 1.64)], 14,
            style=lambda j, i: ([STONE_L, STONE, STONE_D, BRASS][min(j, 3)], "Base"))
    for k in range(4):
        a = TAU * k / 4 + PI / 4
        b.rod(polar(0.72, a, 0.74), polar(0.72, a, 1.1), 0.06, 6, BRASS, "Metal")


def altar(b):
    b.lathe([(1.15, -0.25), (1.15, 0.16), (0.98, 0.28), (0.6, 0.44), (0.5, 0.9), (0.74, 1.14), (0.86, 1.3), (0.72, 1.3), (0.56, 1.18), (0, 1.14)], 16,
            style=lambda j, i: ([STONE_D, STONE_L, STONE, STONE, STONE, STONE_L, BRASS, STONE_D, JOINT][min(j, 8)], "Metal" if j == 6 else "Base"))
    b.lathe([(0, 1.26), (0.3, 1.24), (0.52, 1.18)], 14, color=PEARL, mat="Glow")
    for s in (-1, 1):
        b.tube([(s * 0.95, 0, 0.1), (s * 1.3, 0, 0.9), (s * 1.22, 0, 1.8), (s * 0.82, 0, 2.5)], 0.13, 7, STONE, sub=4)
        b.lathe([(0, 0.4), (0.08, 0.14), (0.13, 0)], 7, xf((s * 0.82, 0, 2.46), (0, -s * 0.65, 0)), BRASS, "Metal")
        b.rod((s * 1.22, 0.1, 0.9), (s * 1.16, 0.1, 1.75), 0.04, 5, PEARL, "Glow")


def guard(b):
    """Vigía: una máscara partida con un ojo encendido y placas que flotan detrás. Centro en 0."""
    def mask(u, v, h):
        # u -1..1 a lo ancho, v 0..1 de la barbilla a la frente
        w = 0.62 * (0.34 + 1.0 * math.sin(min(1.0, v * 0.62 + 0.18) * PI) ** 0.8)
        return Vector((u * w, 0.42 + h - 0.42 * (abs(u) ** 1.8) - 0.18 * (v - 0.55) ** 2, -0.80 + v * 1.75))
    for sd in (-1, 1):
        a, c = sorted((sd * 0.05, sd * 1.0))
        b.panel(mask, a, c, 0.0, 0.40, 0.0, 0.12, 4, 3, 0.012, PEARL, side=STONE_D, inner=JOINT)
        b.panel(mask, a, c, 0.66, 1.0, 0.0, 0.14, 4, 3, 0.012, STONE_L, side=STONE_D, inner=JOINT)
        b.panel(mask, *sorted((sd * 0.36, sd * 1.0)), 0.40, 0.66, 0.0, 0.12, 3, 2, 0.012, PEARL, side=STONE_D, inner=JOINT)
    b.panel(mask, -0.9, 0.9, 0.05, 0.95, -0.16, -0.05, 6, 6, 0, JOINT)
    # Nuca: un casco de piedra con una espiral de luz, que es lo que se ve desde la cámara
    b.lathe([(0, 0.62), (0.34, 0.56), (0.60, 0.34), (0.70, 0.02), (0.62, -0.10)], 14, xf((0, 0.02, 0.22), (PI / 2 - 0.35, 0, 0)),
            style=lambda j, i: ([STONE_L, STONE, STONE_L, STONE_D][j] if i % 2 else [STONE, STONE_D, STONE, STONE_D][j], "Base"))
    b.ring(0.28, 0.37, 0.575, 0.63, 18, xf((0, 0.02, 0.22), (PI / 2 - 0.35, 0, 0)), GOLD, "Glow")
    # Ojo
    m = xf((0, 0.40, 0.12), (-PI / 2, 0, 0))
    b.ring(0.21, 0.31, 0.0, 0.16, 18, m, BRASS, "Metal")
    b.lathe([(0, 0.16), (0.13, 0.13), (0.21, 0.04)], 14, m, GOLD, "Glow")
    # Placas de detrás y púas
    for i, (x, z, r) in enumerate([(-0.95, 0.35, 0.32), (0.95, 0.35, -0.32), (-0.78, -0.45, 0.7), (0.78, -0.45, -0.7)]):
        b.cbox((0.24, 0.16, 0.86 if i < 2 else 0.6), (x, -0.22, z), (0.15, r, 0), STONE if i < 2 else STONE_D, ch=0.06)
        b.cbox((0.07, 0.05, 0.4), (x, -0.12, z), (0.15, r, 0), VIOLET, "Glow", ch=0.015)
    b.cbox((0.2, 0.2, 0.7), (0, -0.05, 1.2), (0.25, 0, 0), BRASS, "Metal", ch=0.05)
    b.lathe([(0, -1.25), (0.12, -0.95), (0.2, -0.7), (0, -0.62)], 8, color=STONE_D)


def shard(b):
    fs = b.ico(1.0, 2, scale=(0.8, 0.62, 1.25), color=STONE_D, noise=0.16)
    for f in fs:
        c = mix(hexcol("3a3460"), STONE_D, b.rng.random())
        for lp in f.loops:
            lp[b.col] = c


def urian(kind):
    """Silueta de un uriano: alto, de cuello largo y con cresta. Solo se ve como recuerdo."""
    def fn(b):
        step = [0.26, -0.18, 0.12][kind]
        b.lathe([(0, 0.95), (0.30, 1.0), (0.36, 1.25), (0.27, 1.6), (0.34, 1.86), (0.16, 2.02), (0.10, 2.2), (0, 2.22)], 12, color=PEARL)
        b.lathe([(0.50, 0.12), (0.40, 0.6), (0.30, 1.05)], 12, color=PEARL)      # túnica
        for s in (-1, 1):
            b.tube([(s * 0.14, 0, 1.0), (s * 0.15, s * step * 0.7, 0.5), (s * 0.15, s * step, 0.04)], 0.10, 7, PEARL, sub=3)
            hand = (s * 0.52, 0.30 if kind == 1 and s > 0 else 0.10 * s, 1.02 if not (kind == 1 and s > 0) else 1.45)
            b.tube([(s * 0.30, 0, 1.82), (s * 0.46, 0.02, 1.40), hand], 0.075, 6, PEARL, sub=3)
        b.lathe([(0, 2.14), (0.16, 2.2), (0.21, 2.42), (0.15, 2.66), (0, 2.74)], 12, xf((0, 0.03, 0), (-0.06, 0, 0)), PEARL)
        b.tube([(0, -0.08, 2.68), (0, -0.30, 2.80), (0, -0.52, 2.66)], 0.06, 6, PEARL, sub=3)
        if kind == 1:      # el que lleva la farola
            b.rod((0.52, 0.32, 0.6), (0.52, 0.32, 2.2), 0.03, 5, PEARL, "Base")
            b.ico(0.16, 2, loc=(0.52, 0.32, 2.34), color=PEARL)
    return fn


PARTS = {
    "rift_scar_0": (scar(0), 11, 1.6), "rift_scar_1": (scar(1), 12, 1.6), "rift_scar_2": (scar(2), 13, 1.6),
    "rift_arch": (arch, 1, 1.4), "rift_exit": (exit_base, 2, 1.0), "rift_ring": (ring, 3, 1.6),
    "rift_column": (column, 4, 1.0), "rift_stand": (stand, 5, 0.6), "rift_dial": (dial, 6, 0.6),
    "rift_prism": (prism, 7, 0.6), "rift_emitter": (emitter, 8, 0.7), "rift_pillar": (pillar, 9, 0.7),
    "rift_beacon": (beacon, 10, 0.7), "rift_altar": (altar, 14, 0.8), "rift_guard": (guard, 15, 0.6),
    "rift_shard": (shard, 16, 0.0),
    "rift_urian_0": (urian(0), 17, 0.0), "rift_urian_1": (urian(1), 18, 0.0), "rift_urian_2": (urian(2), 19, 0.0),
}


def build_all(only=()):
    for name, (fn, seed, ao) in PARTS.items():
        if only and name not in only:
            continue
        base.reset_scene()
        b = BKit(seed)
        fn(b)
        if ao:
            b.bake_ao(dist=ao, rays=16, dark=0.42)
        obj = b.build(name)
        if name.startswith("rift_urian"):      # siluetas lisas: el brillo del recuerdo sigue la curva
            for p in obj.data.polygons:
                p.use_smooth = True
        base.export(name)
        print(name, "ok", flush=True)


if __name__ == "__main__":
    build_all([a for a in sys.argv[2:] if a in PARTS])
