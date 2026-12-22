"""Modela en Blender los sitios que abre la tripulación (scripts/systems/crew/spot.gd).

Uso:
    python tools/blender/build_crew.py [carpeta_salida] [--only=nombre,nombre]

Dos familias: lo que dejó la expedición Albor (cajas, cabos), con las piezas de los edificios
(building_kit.py), y lo del planeta (rocas, raíces, ruinas), con las de la naturaleza
(build_nature.py). En el juego, el frente de cada modelo es +X.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import build_nature as nat  # noqa: E402  (se queda con --only)
import build_models as bmod  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
from build_models import P, hexcol, mix  # noqa: E402
from build_nature import C, TAU, Nature, shade  # noqa: E402
from building_kit import (AMBER, BLACK, BKit, CYAN, DARK, GREY, ORANGE, STEEL, WHITE, WOOD, WOOD_D, WOOD_L, YELLOW,  # noqa: E402
                          polar, xf)

PI = math.pi
MOSS = (C["green3_lo"], C["green3_hi"])
VEIN = hexcol("ffb23a")
BUD = P["glow_green"]


def ring(r, a, z=0.0):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


# ----------------------------------------------------------------------------
# Lo que dejó el Albor
# ----------------------------------------------------------------------------
W, D, H = 0.95, 1.5, 0.62        # caja: fondo (X), ancho (Y) y alto del cuerpo


def lid(b, m):
    """Tapa, con el eje de la bisagra en el origen de m y la tapa hacia +X."""
    b.cb(m, (W + 0.08, D + 0.08, 0.2), (W / 2, 0, 0.1), color=WHITE, ch=0.07)
    b.cb(m, (W * 0.62, D * 0.8, 0.07), (W / 2, 0, 0.22), color=GREY, ch=0.03)
    b.cb(m, (W * 0.3, D * 0.44, 0.03), (W / 2, 0, 0.27), color=ORANGE, ch=0.01)
    for s in (-1, 1):
        b.cb(m, (W + 0.16, 0.17, 0.26), (W / 2, s * D * 0.34, 0.1), color=DARK, mat="Metal", ch=0.04)
        b.cb(m, (0.13, 0.13, 0.16), (W + 0.06, s * D * 0.34, -0.02), color=YELLOW, ch=0.02)
        for t in (0, 1):
            b.cb(m, (0.2, 0.2, 0.24), (0.06 + t * (W - 0.12), s * (D / 2 - 0.04), 0.1), color=ORANGE, ch=0.05)


def cache(is_open):
    def fn(b):
        base = xf((0, 0, -0.06), (0.05, -0.04, 0.0))
        b.cb(base, (W - 0.06, D - 0.06, H), (0, 0, H / 2), color=DARK, mat="Metal", ch=0.03)
        for s in (-1, 1):
            b.cb(base, (W * 0.66, 0.08, H * 0.6), (0, s * D / 2, H * 0.52), color=WHITE, ch=0.03)
            b.rd(base, (-0.2, s * (D / 2 + 0.13), H * 0.66), (0.2, s * (D / 2 + 0.13), H * 0.66), 0.035, 6)
            for t in (-1, 1):
                b.rd(base, (t * 0.2, s * (D / 2), H * 0.66), (t * 0.2, s * (D / 2 + 0.13), H * 0.66), 0.03, 5)
                b.cb(base, (0.2, 0.2, H + 0.02), (t * (W / 2 - 0.06), s * (D / 2 - 0.06), H / 2), color=ORANGE, ch=0.05)
            b.cb(base, (0.09, 0.17, H), (W / 2, s * D * 0.34, H / 2), color=DARK, mat="Metal", ch=0.02)
        for k in range(3):
            b.cb(base, (0.07, 0.3, H * 0.62), (W / 2, (k - 1) * 0.32, H * 0.5), color=WHITE if k != 1 else GREY, ch=0.02)
        b.cb(base, (0.06, 0.2, 0.12), (W / 2 + 0.05, 0, H * 0.56), color=AMBER if not is_open else CYAN, mat="Glow", ch=0.02)
        # antena de localización, doblada por los años
        b.rd(base, (-W / 2 + 0.1, -D / 2 + 0.05, H * 0.8), (-W / 2 + 0.02, -D / 2 - 0.03, H + 0.75), 0.022, 5)
        b.ico(0.055, 1, loc=base @ Vector((-W / 2 + 0.02, -D / 2 - 0.03, H + 0.78)), color=CYAN, mat="Glow")
        if is_open:
            b.cb(base, (W - 0.24, D - 0.26, 0.04), (0, 0, H + 0.005), color=BLACK, ch=0.01)
            for k in range(3):       # huecos vacíos con su luz
                b.cb(base, (W - 0.44, 0.3, 0.03), (0, (k - 1) * 0.38, H + 0.02), color=mix(CYAN, BLACK, 0.45), mat="Glow", ch=0.01)
            for s in (-1, 1):
                b.cb(base, (0.09, D - 0.02, 0.12), (s * (W / 2 - 0.07), 0, H + 0.02), color=STEEL, mat="Metal", ch=0.02)
                b.cb(base, (W - 0.02, 0.09, 0.12), (0, s * (D / 2 - 0.07), H + 0.02), color=STEEL, mat="Metal", ch=0.02)
            lid(b, base @ xf((-W / 2, 0, H + 0.02), (0, -1.85, 0)))
        else:
            b.cb(base, (W - 0.01, D - 0.01, 0.05), (0, 0, H + 0.02), color=CYAN, mat="Glow", ch=0.01)
            lid(b, base @ xf((-W / 2, 0, H + 0.045)))
    return fn


def dirt(b):
    """Tierra y hierba amontonadas contra la caja."""
    for i in range(7):
        a = i * TAU / 7 + 0.3
        b.boulder(b.rng.uniform(0.2, 0.34), ring(0.78, a, 0.0), (1.2, 1, 0.55), C["rock_w"], subd=2, cuts=6)
    for i in range(3):
        b.blob(ring(0.86, 1.2 + i * 1.9, 0.12), 0.24, *MOSS, cards=6, size=0.42, squash=0.6)


def buried(b):
    """Montón de tierra del que asoman una esquina de la caja y su antena."""
    b.boulder(1.15, (-0.1, 0, 0.12), (1.0, 1.15, 0.5), C["rock_w"], subd=3, cuts=5, noise=0.08)
    for i in range(9):
        a = i * TAU / 9
        s = b.rng.uniform(0.18, 0.36)
        b.boulder(s, ring(b.rng.uniform(0.95, 1.25), a, s * 0.25), (1.2, 1, 0.75), C[("rock", "rock_w", "rock_d")[i % 3]], subd=2, cuts=8)
    b.blob((-0.6, 0.55, 0.42), 0.26, *MOSS, cards=6, size=0.45, squash=0.5)


def corner(b):
    m = xf((0.42, -0.1, 0.36), (0.5, -0.62, 0.35))
    b.cb(m, (0.9, 0.9, 0.6), color=WHITE, ch=0.07)
    for s in (-1, 1):
        for t in (-1, 1):
            b.cb(m, (0.2, 0.2, 0.64), (s * 0.38, t * 0.38, 0), color=ORANGE, ch=0.05)
    b.cb(m, (0.94, 0.16, 0.64), color=DARK, mat="Metal", ch=0.03)
    b.cb(m, (0.92, 0.92, 0.05), (0, 0, 0.14), color=CYAN, mat="Glow", ch=0.01)
    b.rd(m, (-0.3, 0.3, 0.2), (-0.38, 0.36, 1.35), 0.025, 5)
    b.ico(0.075, 1, loc=m @ Vector((-0.38, 0.36, 1.4)), color=AMBER, mat="Glow")


def mooring(b):
    """Poste con cabo en la orilla. El cabo sale hacia +X, donde está el islote."""
    b.rod((0, 0, -0.5), (0.03, 0, 1.5), 0.15, 8, WOOD, "Base", 0.12)
    b.ring(0.11, 0.17, 1.36, 1.5, 8, xf((0.03, 0, 0)), ORANGE, "Base")
    for s in (-1, 1):
        b.rod((s * 0.05, s * 0.5, -0.3), (0.02, 0, 0.75), 0.07, 6, WOOD_D, "Base")
    b.rod((-0.3, 0, 1.12), (0.42, 0, 1.18), 0.055, 6, STEEL)
    for k in range(5):               # rollo de cabo
        b.torus(0.21 + 0.012 * (k % 2), 0.035, 14, 5, loc=(0.02, 0, 0.82 + k * 0.062), rot=(0.06 * (k % 3 - 1), 0.05, 0), color=WOOD_L if k % 2 else hexcol("d8b888"))
    pts = [(0.4, 0, 1.18), (0.85, 0.03, 0.72), (1.35, 0.08, 0.38), (1.8, 0.05, 0.22), (2.2, -0.05, 0.12)]
    for p, q in zip(pts, pts[1:]):
        b.rod(p, q, 0.03, 5, WOOD_L, "Base")
    for a in (-0.7, 0.0, 0.7):       # rezón
        b.rod((2.2, -0.05, 0.12), (2.42, -0.05 + a * 0.28, 0.2), 0.03, 5, DARK)
    b.pennant((-0.12, 0.02, 1.4), 0.95)
    b.ico(0.08, 1, loc=(0.03, 0, 1.58), color=AMBER, mat="Glow")


# ----------------------------------------------------------------------------
# Rocas
# ----------------------------------------------------------------------------
def crack(b, p0, p1, n, out, size=0.13):
    """Veta que asoma por una grieta: la reconoce KOBALT, y cualquiera que mire dos veces."""
    p0, p1 = Vector(p0), Vector(p1)
    for i in range(n):
        p = p0.lerp(p1, (i + 0.5) / n) + Vector((0, b.rng.uniform(-0.12, 0.12), b.rng.uniform(-0.08, 0.08)))
        b.shard(p - Vector(out) * 0.1, Vector(out) + Vector((b.rng.uniform(-0.5, 0.5), b.rng.uniform(-0.5, 0.5), b.rng.uniform(-0.2, 0.5))),
                b.rng.uniform(0.7, 1.2) * size * 2.4, size * b.rng.uniform(0.5, 0.9), VEIN, segs=5, top=hexcol("ffe2a0"))


def big_boulder(b):
    b.boulder(1.75, (0, 0, 1.0), (1.05, 1.15, 0.95), C["rock"], cuts=12)
    b.boulder(1.05, (-0.7, -1.15, 0.6), (1.1, 1, 0.9), C["rock_d"])
    b.boulder(0.85, (-0.5, 1.4, 0.42), (1, 1.1, 0.85), C["rock_w"])
    b.boulder(0.6, (1.35, 0.95, 0.25), (1, 1, 0.8), C["rock_d"])
    b.boulder(0.45, (1.55, -0.75, 0.18), (1.1, 1, 0.75), C["rock"])
    crack(b, (1.5, -0.85, 0.7), (1.25, 0.75, 1.85), 13, (1, 0, 0.25), 0.2)
    for p, r in (((-0.2, 0.2, 2.35), 0.55), ((0.35, -0.75, 1.95), 0.36), ((-1.0, -1.2, 1.4), 0.36)):
        b.blob(p, r, *MOSS, cards=9, size=0.62, squash=0.4)


def rubble(b):
    """Lo que queda de la roca, con el frente despejado."""
    for i in range(13):
        a = 0.75 + (TAU - 1.5) * i / 12
        r = b.rng.uniform(1.45, 2.35)
        s = b.rng.uniform(0.26, 0.62)
        b.boulder(s, ring(r, a, s * 0.32), (1.15, 1, 0.8), C[("rock", "rock_d", "rock_w")[i % 3]], subd=2, cuts=10)
    for i in range(6):
        b.boulder(0.12, ring(b.rng.uniform(1.2, 2.8), b.rng.uniform(0, TAU), 0.03), color=C["rock_w"], subd=1, cuts=4)
    crack(b, (-1.3, -0.9, 0.35), (-1.3, 0.9, 0.35), 5, (0.4, 0, 1), 0.1)


def perch(b):
    """Aguja de roca con un nido arriba, a 5,6 m."""
    for i, (r, z, half) in enumerate(((1.75, 0.7, 1.35), (1.45, 2.05, 1.4), (1.28, 3.25, 1.4), (1.2, 4.4, 1.1))):
        off = ring(0.16, 2.1 * i) if i < 3 else Vector((0, 0, 0))
        b.boulder(r, off + Vector((0, 0, z)), (1, 1.04, half / r), C[("rock_d", "rock", "rock_w", "rock")[i]], cuts=14)
    for i in range(6):
        a = i * TAU / 6 + 0.4
        s = b.rng.uniform(0.4, 0.75)
        b.boulder(s, ring(1.6, a, s * 0.35), (1.1, 1, 0.85), C["rock_d" if i % 2 else "rock"], subd=2)
    b.tube([(0, 0, 5.0), (0, 0, 5.52)], [1.12, 1.05], 11, C["rock_w"], mat="Rock", jag=0.05)
    for k in range(26):              # ramas trenzadas
        a = k * TAU / 26 + b.rng.uniform(-0.1, 0.1)
        t = ring(1.0, a) + Vector((0, 0, 5.52 + 0.1 * (k % 3)))
        s = Vector((-math.sin(a), math.cos(a), b.rng.uniform(-0.25, 0.35))) * b.rng.uniform(0.4, 0.62)
        b.tube([t - s, t + ring(0.1, a) + Vector((0, 0, 0.04)), t + s], [0.035, 0.05, 0.02], 5, C["bark" if k % 2 else "bark_d"])
    for p, r in (((0.75, 0.8, 3.1), 0.42), ((-0.9, 0.6, 4.5), 0.36), ((0.4, -1.2, 1.7), 0.45), ((0.95, -0.55, 4.55), 0.3)):
        b.blob(p, r, *MOSS, cards=8, size=0.6, squash=0.6)
    for i in range(4):               # lianas
        a = -0.6 + i * 0.5
        p = ring(1.12, a, 5.45)
        L = b.rng.uniform(1.0, 2.2)
        b.strip([p, p + ring(0.12, a, -L * 0.5), p + ring(0.16, a, -L)], [0.22, 0.34, 0.12], [MOSS[0], MOSS[1], MOSS[1]], "LeafFrond", ring(1, a + PI / 2), 0.3)


def tunnel(b):
    """Boca de un túnel uriano, en un montón de rocas. Se entra por +X."""
    b.boulder(1.9, (-1.15, 0, 1.5), (0.95, 1.25, 1.0), C["rock_d"], cuts=12)
    for s in (-1, 1):
        b.boulder(1.3, (-0.25, s * 1.75, 1.35), (1.1, 0.8, 1.45), C["rock"])
        b.boulder(0.75, (0.6, s * 2.1, 0.35), (1, 0.9, 0.8), C["rock_w"])
        z = 0.0
        for k in range(3):           # jambas
            dh = (0.95, 0.85, 0.75)[k]
            b.block((0.62, 0.55, dh * 0.98), (0.72 + b.rng.uniform(-0.03, 0.03), s * 1.22, z + dh / 2), rot=(0, 0, b.rng.uniform(-0.05, 0.05)), color=shade(C["uri"], b.rng.uniform(0.85, 1.1)), chips=1)
            z += dh
        nat.glyph(b, (1.05, s * 1.22, 1.35), 0.3, 0.75, PI / 2, P["glow_cyan"])
        b.blob((0.3, s * 1.6, 2.35), 0.42, *MOSS, cards=9, size=0.7, squash=0.5)
    b.block((0.8, 3.2, 0.62), (0.7, 0, 2.86), rot=(0.03, 0, 0), color=C["uri_d"], chips=3)
    b.block((0.12, 0.62, 0.36), (1.12, 0, 2.86), color=C["uri"], mat="Rock")
    b.shard((1.1, 0, 2.86), (1, 0, 0.1), 0.24, 0.12, hexcol("7ae8ff"), segs=5)
    b.boulder(1.05, (-0.4, 0, 3.1), (1.0, 1.5, 0.6), C["rock"])
    b.blob((-0.3, 0.5, 3.65), 0.6, *MOSS, cards=11, size=0.8, squash=0.4)
    b.box((0.7, 1.95, 2.55), (0.52, 0, 1.28), color=hexcol("07090c"))          # la oscuridad de dentro
    for i in range(3):               # luces que se pierden hacia el fondo
        b.box((0.03, 0.05, 0.3 - i * 0.07), (0.88, (-0.62 + i * 0.17), 1.35 + i * 0.03), color=mix(P["glow_cyan"], hexcol("07090c"), i * 0.3), mat="Glow")
        b.box((0.03, 0.05, 0.3 - i * 0.07), (0.88, (0.62 - i * 0.17), 1.35 + i * 0.03), color=mix(P["glow_cyan"], hexcol("07090c"), i * 0.3), mat="Glow")
    b.block((1.0, 2.3, 0.16), (0.95, 0, 0.02), color=C["uri_d"], chips=1)


# ----------------------------------------------------------------------------
# Raíces y jardines
# ----------------------------------------------------------------------------
BARK = hexcol("6e5a48")


def stump(b):
    """Raíz dormida en la orilla, con las puntas hacia +X."""
    b.tube([(-0.25, 0, -0.3), (-0.15, 0, 0.4), (0.0, 0.05, 0.95), (0.25, 0.0, 1.3)], [0.62, 0.46, 0.38, 0.2], 9, [shade(BARK, 0.7), BARK, BARK, shade(BARK, 1.2)], jag=0.08)
    nat.roots(b, 0.5, 6, 0.8, BARK, 0.4)
    for i in range(5):               # zarcillos enroscados que apuntan al agua
        y = (i - 2) * 0.32
        L = b.rng.uniform(0.9, 1.5)
        b.tube([(0.1, y * 0.4, 0.7), (0.6, y * 0.8, 0.75), (L, y, 0.35), (L + 0.25, y * 1.1, 0.1), (L + 0.12, y * 1.1, -0.1)], [0.16, 0.12, 0.09, 0.06, 0.03], 6, shade(BARK, 1.05))
        b.ico(0.075, 1, loc=(L + 0.27, y * 1.1, 0.14), color=BUD, mat="Glow")
    nat.dome(b, (-0.3, -0.42, 0.62), 0.22, 0.5, hexcol("6ac04a"), hexcol("d0ff8a"), "Base", 9, 3)
    b.blob((-0.2, 0.05, 1.05), 0.42, *MOSS, cards=10, size=0.66, squash=0.5)
    b.blob((-0.6, 0.5, 0.3), 0.3, *MOSS, cards=6, size=0.5, squash=0.6)


SEG = 3.6


def roots_seg(b):
    """Un tramo del puente: 3,6 m a lo largo de X, con el paso a la altura del origen."""
    n = 7
    rows = [(-0.98, 0.17, 0.10), (-0.68, 0.25, -0.05), (-0.34, 0.27, -0.03), (0.02, 0.28, -0.02), (0.37, 0.26, -0.04), (0.7, 0.25, -0.05), (1.0, 0.16, 0.12)]
    for k, (y, r, top) in enumerate(rows):
        ph = k * 1.9
        pts, rad, col = [], [], []
        for i in range(n):
            t = i / (n - 1)
            w = math.sin(PI * t)      # en las puntas, recto: casa con el tramo siguiente
            rr = r * (1 + 0.12 * math.sin(t * 9 + ph) * w)
            pts.append(((t - 0.5) * (SEG + 0.24), y + 0.16 * math.sin(t * TAU + ph) * w, top - rr + 0.02 * math.sin(t * 7 + ph)))
            rad.append(rr)
            col.append(shade(BARK, 0.85 + 0.25 * ((i + k) % 3) / 2))
        b.tube(pts, rad, 8, col, jag=0.04)
    for i in range(5):               # raíces finas que las atan
        x = -1.4 + i * 0.7
        s = 1 if i % 2 else -1
        b.tube([(x - 0.3, -1.1 * s, -0.05), (x - 0.1, -0.5 * s, 0.03), (x + 0.12, 0.3 * s, 0.03), (x + 0.3, 1.12 * s, -0.02)], [0.05, 0.07, 0.07, 0.04], 6, shade(BARK, 0.75))
    for i in range(6):
        s = 1 if i % 2 else -1
        x = -1.5 + i * 0.6
        if i % 3 == 0:
            b.blob((x, s * 1.02, 0.08), 0.24, *MOSS, cards=6, size=0.44, squash=0.6)
        else:
            b.tube([(x, s * 1.0, 0.05), (x + 0.05, s * 1.12, 0.3), (x + 0.15, s * 1.08, 0.46)], [0.045, 0.03, 0.02], 5, hexcol("5a8a4a"))
            b.ico(0.06, 1, loc=(x + 0.16, s * 1.08, 0.5), color=BUD, mat="Glow")


def garden_bed(b, col):
    b.tube([(0, 0, -0.35), (0, 0, 0.06), (0, 0, 0.2)], [1.45, 1.4, 1.05], 13, [shade(col, 0.7), col, shade(col, 0.9)], mat="Rock", jag=0.07)
    for i in range(9):
        a = i * TAU / 9
        s = b.rng.uniform(0.2, 0.32)
        b.boulder(s, ring(1.32, a, 0.12), (1.1, 1, 0.8), C["rock_w" if i % 2 else "rock"], subd=2)


def garden_sleep(b):
    dull = hexcol("7d7a66")
    garden_bed(b, hexcol("6a5a48"))
    # capullo cerrado, inclinado y seco
    b.tube([(0, 0, 0.1), (0.05, 0, 0.6), (0.12, 0.03, 0.95)], [0.2, 0.15, 0.13], 7, shade(dull, 0.8))
    b.tube([(0.12, 0.03, 0.9), (0.2, 0.05, 1.2), (0.3, 0.06, 1.55), (0.45, 0.06, 1.95), (0.62, 0.05, 2.12)], [0.16, 0.42, 0.46, 0.2, 0.04], 10, [dull, dull, shade(dull, 1.15), shade(hexcol("a87a90"), 0.9), hexcol("c890a8")], mat="Base")
    for k in range(5):
        a = k * TAU / 5
        q = [ring(0.40, a, 1.15) + Vector((0.18, 0.05, 0)), ring(0.47, a, 1.5) + Vector((0.28, 0.06, 0)), ring(0.2, a, 1.95) + Vector((0.44, 0.06, 0))]
        b.tube(q, [0.035, 0.05, 0.02], 5, shade(dull, 0.7), mat="Base")
    for k in range(8):               # hojas caídas
        a = k * TAU / 8 + 0.2
        b.strip([ring(0.12, a, 0.4), ring(0.6, a, 0.62), ring(1.05, a, 0.28), ring(1.25, a, 0.06)], [0.16, 0.34, 0.3, 0.12],
                [shade(dull, 0.7), dull, shade(dull, 1.1), shade(dull, 0.9)], "LeafFrond", (0, 0, 1))
    b.ico(0.06, 1, loc=(0.62, 0.05, 2.14), color=BUD, mat="Glow")


def garden_awake(b):
    garden_bed(b, hexcol("5a4a34"))
    g = hexcol("4a9a4a")
    b.tube([(0, 0, 0.1), (0.03, 0, 0.8), (0, 0.02, 1.35)], [0.24, 0.18, 0.2], 8, [shade(g, 0.7), g, shade(g, 1.2)], mat="Base")
    nat.petals(b, (0, 0.02, 1.4), 7, 1.25, 0.72, hexcol("e0509c"), hexcol("ffb0e0"), 0.42)
    nat.petals(b, (0, 0.02, 1.46), 6, 0.9, 0.5, hexcol("ff86c8"), hexcol("ffd6f0"), 0.95)
    b.ico(0.27, 2, loc=(0, 0.02, 1.68), color=hexcol("ffe08a"), mat="Glow")
    for k in range(9):
        a = k * TAU / 9
        b.tube([ring(0.12, a, 1.65), ring(0.38, a, 2.05)], [0.018, 0.012], 4, hexcol("ffd6f0"), mat="Base")
        b.ico(0.045, 1, loc=ring(0.39, a, 2.08), color=hexcol("ffd98a"), mat="Glow")
    for k in range(9):
        a = k * TAU / 9 + 0.2
        b.strip([ring(0.12, a, 0.35), ring(0.62, a, 0.95), ring(1.15, a, 1.0), ring(1.55, a, 0.6)], [0.2, 0.42, 0.4, 0.14],
                [hexcol("2e6a34"), hexcol("4e9a40"), hexcol("86c456"), hexcol("a8dc70")], "LeafFrond", (0, 0, 1))
    for k in range(5):               # frutos y setas
        a = k * TAU / 5 + 0.5
        p = ring(1.02, a, 0.2)
        b.tube([p, p + Vector((0, 0, 0.35))], [0.05, 0.035], 5, hexcol("d8f0d8"), mat="Base")
        nat.dome(b, p + Vector((0, 0, 0.33)), 0.2, 0.6, hexcol("6ac04a"), hexcol("d0ff8a"), "Glow" if k % 2 else "Crystal", 9, 3)


# ----------------------------------------------------------------------------
# Máquina uriana y nido de chispas
# ----------------------------------------------------------------------------
def machine(b):
    for r, z, c in ((1.95, 0.08, "uri_d"), (1.55, 0.34, "uri")):
        fs = b.tube([(0, 0, z - 0.3), (0, 0, z - 0.12), (0, 0, z + 0.1), (0, 0, z + 0.15)], [r, r + 0.05, r + 0.05, r - 0.05], 12, [shade(C[c], 0.7), shade(C[c], 0.9), C[c], shade(C[c], 1.12)], mat="Rock")
        for f in fs:
            f[b.smooth] = 0
    b.torus(1.2, 0.05, 28, 5, loc=(0, 0, 0.5), color=hexcol("6a5a8a"), mat="Metal")
    fs = b.tube([(0, 0, 0.45), (0, 0, 0.8), (0, 0, 1.35), (0, 0, 1.6)], [0.62, 0.42, 0.4, 0.58], 8, [C["uri_d"], C["uri"], C["uri"], C["uri_d"]], mat="Rock")
    for f in fs:
        f[b.smooth] = 0
    for k in range(3):               # tres costillas de piedra y metal que sujetan el corazón
        a = k * TAU / 3 + PI / 3
        pts = [ring(1.35, a, 0.4), ring(1.62, a, 1.3), ring(1.6, a, 2.3), ring(1.3, a, 3.2), ring(0.75, a, 3.85)]
        fs = b.tube(pts, [0.3, 0.27, 0.23, 0.18, 0.08], 6, [shade(C["uri_d"], 0.8), C["uri_d"], C["uri"], C["uri"], shade(C["uri"], 1.2)], mat="Rock")
        for f in fs:
            f[b.smooth] = 0
        for j in (1, 2, 3):
            p = Vector(pts[j])
            b.torus(0.31 - 0.035 * j, 0.045, 10, 5, loc=p, rot=(0, -0.12 * j, a), color=hexcol("c89a4a"), mat="Metal")
        b.block((0.5, 0.62, 0.5), ring(1.35, a, 0.45), rot=(0, 0, a), color=C["uri_d"], chips=2)
    b.block((0.55, 0.7, 0.9), (1.42, 0, 0.72), rot=(0, 0.28, 0), color=C["uri"], chips=2)      # el mando, al frente
    for i, c in enumerate(("6a5a8a", "8a7aaa", "6a5a8a")):
        b.box((0.03, 0.12, 0.12), (1.66, (i - 1) * 0.19, 0.98), rot=(0, 0.28, 0), color=hexcol(c), mat="Metal")
    b.shard((0, 0, 1.55), (0, 0, 1), 1.1, 0.26, hexcol("4a4668"), "Rock", 6)
    b.blob((-1.5, 0.7, 0.35), 0.34, *MOSS, cards=8, size=0.55, squash=0.5)
    b.blob(ring(1.5, PI, 1.4), 0.3, *MOSS, cards=7, size=0.5, squash=0.6)


def machine_glow(b):
    """Lo que se enciende y gira: el corazón y sus anillos."""
    b.shard((0, 0, 1.5), (0, 0, 1), 1.35, 0.32, hexcol("5ac8ff"), "Crystal", 6, top=hexcol("e0fbff"))
    b.ico(0.2, 2, loc=(0, 0, 3.3), color=P["glow_cyan"], mat="Glow")
    b.torus(0.78, 0.045, 30, 5, loc=(0, 0, 2.45), rot=(0.35, 0.1, 0), color=P["glow_cyan"], mat="Glow")
    b.torus(0.98, 0.03, 30, 5, loc=(0, 0, 2.45), rot=(-0.45, 0.4, 0), color=P["glow_pink"], mat="Glow")
    for k in range(6):
        a = k * TAU / 6
        b.shard(ring(0.95, a, 2.3 + 0.25 * (k % 2)), (0, 0, 1), 0.34, 0.075, hexcol("8ae6ff"), "Crystal", 4, tip=0.5)
    b.torus(1.2, 0.055, 28, 5, loc=(0, 0, 0.5), color=P["glow_cyan"], mat="Glow")


def hive(b):
    """Maraña de brazos oscuros con puntas de luz, encima de una caja."""
    dark = hexcol("3a3548")
    for i in range(8):
        a = i * TAU / 8 + b.rng.uniform(-0.15, 0.15)
        k = b.rng.uniform(0.85, 1.2)
        tip = ring(0.25, a + 1.1, 1.75 * k)
        b.tube([ring(1.25, a, -0.15), ring(1.38, a + 0.2, 0.6 * k), ring(1.0, a + 0.55, 1.35 * k), tip], [0.2, 0.15, 0.1, 0.045], 6, [shade(dark, 0.8), dark, shade(dark, 1.3), hexcol("6a6a9a")], jag=0.08)
        b.shard(tip, Vector((math.cos(a + 1.1), math.sin(a + 1.1), 1.6)), 0.42 * k, 0.085, hexcol("7ae8ff"), segs=5, top=hexcol("e8fdff"))
        if i % 2:
            b.ico(0.1, 1, loc=ring(1.4, a + 0.22, 0.62 * k), color=P["glow_cyan"], mat="Glow")
    for i in range(6):
        b.boulder(0.24, ring(1.4, i * TAU / 6 + 0.4, 0.06), color=C["rock_d"], subd=2)


# ----------------------------------------------------------------------------
# nombre -> [(constructor, función, semilla)…]
MODELS = {
    "crew_cache": [(BKit, cache(False), 1), (Nature, dirt, 2)],
    "crew_cache_open": [(BKit, cache(True), 1), (Nature, dirt, 2)],
    "crew_buried": [(Nature, buried, 4), (BKit, corner, 5)],
    "crew_mooring": [(BKit, mooring, 3)],
    "crew_boulder": [(Nature, big_boulder, 11)],
    "crew_rubble": [(Nature, rubble, 12)],
    "crew_perch": [(Nature, perch, 13)],
    "crew_tunnel": [(Nature, tunnel, 14)],
    "crew_stump": [(Nature, stump, 15)],
    "crew_roots_seg": [(Nature, roots_seg, 16)],
    "crew_garden_sleep": [(Nature, garden_sleep, 17)],
    "crew_garden_awake": [(Nature, garden_awake, 18)],
    "crew_machine": [(Nature, machine, 19)],
    "crew_machine_glow": [(Nature, machine_glow, 20)],
    "crew_hive": [(Nature, hive, 21)],
}


def main():
    for name, parts in MODELS.items():
        if nat.ONLY and name not in nat.ONLY[0]:
            continue
        bmod.reset_scene()
        for i, (cls, fn, seed) in enumerate(parts):
            b = cls(seed)
            fn(b)
            b.build("%s_%d" % (name, i))
        bmod.export(name)
        print("%-20s %6d triángulos" % (name, sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)))


if __name__ == "__main__":
    main()
