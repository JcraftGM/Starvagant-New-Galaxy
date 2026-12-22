"""Modela las salas de luz (scripts/systems/light): la puerta que se ve en el mundo y las piezas con
las que se montan por dentro. Una casilla de la sala mide 2 m.

Uso:
    python tools/blender/build_light.py [carpeta_salida] [--only=nombre,nombre]

El color de cada luz, los puentes, los haces y las barreras los pone el juego.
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
from build_nature import C, TAU, Nature, glyph, shade  # noqa: E402

PI = math.pi
URI, URI_D = C["uri"], C["uri_d"]
URI_L = hexcol("a79bd0")
GOLD = hexcol("d9a856")
GOLD_D = hexcol("9a6a34")
PALE = hexcol("cfe4f2")
SEAM = hexcol("8fd8e8")
ST, ST_D, ST_L = hexcol("9b95ab"), hexcol("77718c"), hexcol("c3bdcd")      # la puerta: más gris, que fuera la tiñe el cielo
DARK = hexcol("2b3350")           # cristal de una lámpara apagada: la luz la pone el juego
DEEP = 9.0                       # lo que baja una losa hasta perderse en la niebla


def ring(r, a, z=0.0):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


def flat(b, faces):
    for f in faces:
        f[b.smooth] = 0
    return faces


def oct_(b, rows, cols, segs=8, turn=PI / 8, mat="Rock", at=(0, 0)):
    """Pieza torneada de cantos vivos: rows = [(radio, altura)…]."""
    rings, faces = [], []
    for r, z in rows:
        rings.append([b.bm.verts.new((at[0] + math.cos(turn + TAU * k / segs) * r, at[1] + math.sin(turn + TAU * k / segs) * r, z)) for k in range(segs)])
    for i in range(len(rows) - 1):
        for k in range(segs):
            f = b._new_face((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]), mat, cols[i])
            f.loops[2][b.col] = f.loops[3][b.col] = cols[i + 1]
            faces.append(f)
    faces.append(b._new_face(rings[-1], mat, cols[-1]))
    return flat(b, faces)


def column(b, w, top, color):
    """Lo que hay bajo una losa: un pilar que se oscurece hacia el fondo, con dos cornisas."""
    rows = [(w * 0.88, -DEEP, 0.10), (w * 0.90, -5.0, 0.30), (w * 0.97, -4.8, 0.36), (w * 0.97, -4.45, 0.42), (w * 0.88, -4.25, 0.36), (w * 0.88, -1.5, 0.62), (w * 0.98, -1.2, 0.72), (w * 0.98, top, 0.8)]
    sq = math.sqrt(2) / 2
    oct_(b, [(r * sq * 2 * 0.5, z) for r, z, _ in rows], [shade(color, k) for _, _, k in rows], 4, PI / 4)


def tile(kind):
    """Losa de 2 × 2 m sobre su pilar."""
    def fn(b):
        rng = b.rng
        column(b, 2.0, -0.26, URI_D)
        if kind == 0:
            b.block((1.97, 1.97, 0.3), (0, 0, -0.15), color=shade(URI, rng.uniform(0.95, 1.05)), bevel=0.07, dark=0.8)
            b.block((1.42, 1.42, 0.06), (0, 0, -0.005), color=URI_L, bevel=0.03, dark=0.9)
        elif kind == 1:
            for sx in (-1, 1):
                for sy in (-1, 1):
                    b.block((0.96, 0.96, 0.3), (sx * 0.49, sy * 0.49, -0.15 + rng.uniform(-0.02, 0.012)), rot=(rng.uniform(-0.012, 0.012), rng.uniform(-0.012, 0.012), 0), color=shade(URI if (sx * sy > 0) else URI_L, rng.uniform(0.86, 1.02)), bevel=0.05, chips=1, dark=0.8)
        else:
            b.block((1.97, 1.97, 0.3), (0, 0, -0.15), color=shade(URI, 0.92), bevel=0.07, dark=0.8)
            oct_(b, [(0.82, -0.02), (0.82, 0.02), (0.76, 0.035)], [URI_L, URI_L, shade(URI_L, 1.08)])
            b.torus(0.52, 0.022, 24, 4, loc=(0, 0, 0.036), color=GOLD_D, mat="Metal")
            for k in range(4):
                a = k * TAU / 4
                b.block((0.2, 0.05, 0.02), ring(0.66, a, 0.04), rot=(0, 0, a), color=GOLD_D, mat="Metal", bevel=0.008)
    return fn


def wall(b):
    """Muro de una casilla: sillares, cornisa y un ojo uriano."""
    rng = b.rng
    column(b, 2.0, 0.0, URI_D)
    z = 0.0
    for i, h in enumerate((0.62, 0.7, 0.66)):
        if i % 2:
            for s in (-1, 1):
                b.block((0.97, 1.86, h * 0.98), (s * 0.485, 0, z + h / 2), color=shade(URI_D, rng.uniform(1.0, 1.2)))
        else:
            b.block((1.94, 1.94, h * 0.98), (0, 0, z + h / 2), color=shade(URI_D, rng.uniform(1.05, 1.25)))
        z += h
    b.block((2.08, 2.08, 0.26), (0, 0, z + 0.13), color=URI, bevel=0.06)
    b.block((1.7, 1.7, 0.2), (0, 0, z + 0.34), color=URI_L, bevel=0.06)
    for k in range(4):      # el ojo, en las cuatro caras
        a = k * TAU / 4
        c = ring(0.97, a, 1.02)
        b.torus(0.3, 0.05, 16, 5, loc=c, rot=(0, PI / 2, a), color=GOLD_D, mat="Metal")
        b.box((0.03, 0.07, 0.44), loc=ring(0.985, a, 1.02), rot=(0, 0, a), color=SEAM, mat="Glow")


def pier(b):
    """Pilar suelto en mitad del vacío, para una lámpara o un espejo."""
    rows = [(0.46, -DEEP, 0.12), (0.5, -4.6, 0.34), (0.62, -4.4, 0.42), (0.62, -4.1, 0.5), (0.5, -3.9, 0.45), (0.5, -1.0, 0.8), (0.86, -0.5, 1.0), (0.92, -0.3, 1.1), (0.92, -0.05, 1.2), (0.8, 0.0, 1.3)]
    oct_(b, [(r, z) for r, z, _ in rows], [shade(URI_D, k) for _, _, k in rows])
    b.torus(0.7, 0.03, 24, 4, loc=(0, 0, 0.0), color=GOLD_D, mat="Metal")


def lamp(b):
    """Lámpara uriana: columna, cuenco y cuatro garras que sujetan una esfera de cristal."""
    oct_(b, [(0.72, 0.0), (0.74, 0.1), (0.6, 0.2), (0.34, 0.26), (0.24, 0.46), (0.22, 0.78), (0.3, 0.92), (0.5, 1.04), (0.54, 1.14), (0.46, 1.16)],
         [URI_D, URI, URI_L, URI_D, URI, URI, URI_D, URI, URI_L, URI_D])
    b.torus(0.62, 0.025, 24, 4, loc=(0, 0, 0.17), color=GOLD, mat="Metal")
    b.torus(0.53, 0.03, 24, 5, loc=(0, 0, 1.15), color=GOLD, mat="Metal")
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.tube([ring(0.46, a, 1.12), ring(0.56, a, 1.34), ring(0.5, a, 1.62), ring(0.3, a, 1.84)], [0.055, 0.05, 0.038, 0.012], 6, [GOLD_D, GOLD, GOLD, GOLD], mat="Metal")
    b.sphere(0.36, 16, 10, loc=(0, 0, 1.5), color=DARK, mat="Metal")


def lens(b):
    """Lente de una lámpara que dispara: se pone a la altura de la esfera y mira a +X."""
    b.torus(0.33, 0.05, 24, 6, loc=(0.62, 0, 0), rot=(0, PI / 2, 0), color=GOLD, mat="Metal")
    b.torus(0.42, 0.035, 24, 5, loc=(0.86, 0, 0), rot=(0, PI / 2, 0), color=GOLD, mat="Metal")
    b.cyl(0.31, 0.31, 0.05, 20, loc=(0.62, 0, 0), rot=(0, PI / 2, 0), color=DARK, mat="Metal")
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        y, z = math.cos(a), math.sin(a)
        b.tube([(0.24, y * 0.5, z * 0.5), (0.5, y * 0.42, z * 0.42), (0.86, y * 0.42, z * 0.42)], [0.03, 0.035, 0.03], 5, [GOLD_D, GOLD, GOLD], mat="Metal")
        b.shard((0.88, y * 0.42, z * 0.42), (1, y * 0.25, z * 0.25), 0.2, 0.045, SEAM, "Crystal", 4)


def cage(b):
    """Jaula de una chispa: barrotes curvos que se juntan arriba."""
    oct_(b, [(0.74, 0.0), (0.76, 0.12), (0.62, 0.24), (0.6, 0.34)], [URI_D, URI, URI_L, URI_D])
    for z, r in ((0.36, 0.56), (1.3, 0.62)):
        b.torus(r, 0.035, 24, 5, loc=(0, 0, z), color=GOLD_D, mat="Metal")
    for k in range(9):
        a = k * TAU / 9
        b.tube([ring(0.56, a, 0.34), ring(0.66, a, 0.85), ring(0.62, a, 1.35), ring(0.38, a, 1.86), ring(0.06, a, 2.06)], [0.03, 0.03, 0.03, 0.026, 0.02], 5, [GOLD_D, GOLD, GOLD, GOLD, GOLD], mat="Metal")
    b.torus(0.12, 0.03, 12, 5, loc=(0, 0, 2.18), rot=(PI / 2, 0, 0), color=GOLD, mat="Metal")


def mirror_foot(b):
    oct_(b, [(0.7, 0.0), (0.72, 0.12), (0.56, 0.22), (0.3, 0.28), (0.2, 0.5), (0.2, 0.62), (0.3, 0.68)], [URI_D, URI, URI_L, URI_D, URI, URI, URI_L])
    b.torus(0.52, 0.03, 24, 5, loc=(0, 0, 0.24), color=GOLD, mat="Metal")
    for k in range(4):      # las cuatro muescas en las que encaja
        a = k * TAU / 4 + PI / 4
        b.box((0.14, 0.06, 0.05), loc=ring(0.62, a, 0.17), rot=(0, 0, a), color=SEAM, mat="Glow")


def mirror(b):
    """El espejo: disco de cristal pulido en un aro. Mira hacia -Y y hacia +Y."""
    for s in (-1, 1):
        b.tube([(s * 0.2, 0, 0.0), (s * 0.62, 0, 0.12), (s * 0.78, 0, 0.55), (s * 0.7, 0, 0.8)], [0.07, 0.065, 0.055, 0.05], 6, [GOLD_D, GOLD, GOLD, GOLD_D], mat="Metal")
    b.torus(0.66, 0.065, 32, 6, loc=(0, 0, 0.8), rot=(PI / 2, 0, 0), color=GOLD, mat="Metal")
    b.cyl(0.62, 0.62, 0.06, 32, loc=(0, 0, 0.8), rot=(PI / 2, 0, 0), color=PALE, mat="Ice")
    for s in (-1, 1):
        b.torus(0.4, 0.012, 24, 4, loc=(0, s * 0.036, 0.8), rot=(PI / 2, 0, 0), color=SEAM, mat="Glow")
        b.shard((0, 0, 0.8 + 0.7), (0, 0, 1), 0.26, 0.07, SEAM, "Crystal", 4)


def prism(b):
    """Prisma: un cristal de tres caras que parte la luz mezclada en azul y rosa."""
    oct_(b, [(0.74, 0.0), (0.76, 0.12), (0.6, 0.22), (0.42, 0.3), (0.42, 0.42)], [URI_D, URI, URI_L, URI_D, URI_L])
    b.torus(0.56, 0.03, 24, 5, loc=(0, 0, 0.24), color=GOLD, mat="Metal")
    oct_(b, [(0.5, 0.4), (0.56, 0.75), (0.56, 1.35), (0.4, 1.7), (0.02, 2.05)], [shade(PALE, 0.6), PALE, PALE, shade(PALE, 1.1), PALE], 3, PI / 2, "Ice")
    for k in range(3):
        a = k * TAU / 3 + PI / 2
        b.tube([ring(0.42, a, 0.3), ring(0.6, a, 0.6), ring(0.6, a, 0.95)], [0.05, 0.045, 0.02], 5, [GOLD_D, GOLD, GOLD], mat="Metal")


def clock(b):
    """Esfera de un reloj uriano, tumbada sobre su pilar: tres marcas y un cuenco en el centro."""
    oct_(b, [(1.0, -0.05), (1.12, 0.05), (1.12, 0.2), (1.0, 0.28), (0.86, 0.24)], [URI_D, URI, URI_L, URI_L, URI_D], 12, PI / 12)
    b.torus(1.02, 0.035, 36, 5, loc=(0, 0, 0.29), color=GOLD, mat="Metal")
    b.torus(0.44, 0.03, 24, 5, loc=(0, 0, 0.3), color=GOLD, mat="Metal")
    for k in range(12):
        a = k * TAU / 12
        b.box((0.12, 0.03, 0.03), loc=ring(0.9, a, 0.27), rot=(0, 0, a), color=GOLD_D, mat="Metal")


def hand(b):
    """La aguja: apunta a +X."""
    b.tube([(0.0, 0, 0.02), (0.5, 0, 0.05), (0.8, 0, 0.05)], [0.13, 0.1, 0.07], 6, [GOLD_D, GOLD, GOLD], mat="Metal")
    b.box((0.62, 0.07, 0.05), loc=(0.42, 0, 0.14), color=SEAM, mat="Glow")
    b.shard((0.66, 0, 0.09), (1, 0, 0.02), 0.72, 0.2, hexcol("fff0c0"), "Glow", 4, tip=0.75)


def root(kind):
    """Dos metros de raíces trenzadas a lo largo de X, por las que se puede andar."""
    def fn(b):
        rng = b.rng
        bark, lit = hexcol("6b4a3c"), hexcol("8a6a4c")
        for i in range(7):
            y = -0.66 + i * 0.22
            ph = rng.uniform(0, TAU)
            n = 7
            pts = [(-1.06 + 2.12 * k / (n - 1), y + math.sin(ph + k * 1.1) * 0.13, -0.16 + math.sin(ph * 1.7 + k * 1.4) * 0.07 - 0.05 * abs(i - 3)) for k in range(n)]
            r = rng.uniform(0.1, 0.17)
            b.tube(pts, [r * rng.uniform(0.85, 1.15) for _ in range(n)], 7, [shade(bark if i % 2 else lit, rng.uniform(0.85, 1.15)) for _ in range(n)], mat="Bark", jag=0.05)
        for i in range(3):      # raíces que cuelgan
            x = rng.uniform(-0.9, 0.9)
            s = rng.choice((-1, 1))
            b.tube([(x, s * 0.6, -0.2), (x + 0.1, s * 0.85, -0.5), (x + rng.uniform(-0.2, 0.3), s * 0.8, -rng.uniform(1.0, 1.7))], [0.07, 0.05, 0.012], 5, [bark, bark, lit], mat="Bark")
        for i in range(5):      # brotes
            x, y = rng.uniform(-0.95, 0.95), rng.choice((-1, 1)) * rng.uniform(0.5, 0.8)
            b.blob((x, y, -0.05), 0.2, C["green3_lo"], C["green3_hi"], cards=5, size=0.42, squash=0.6)
        for i in range(4 + kind):      # flores rosas
            x, y = rng.uniform(-0.95, 0.95), rng.choice((-1, 1)) * rng.uniform(0.45, 0.85)
            nat.petals(b, (x, y, 0.08), 5, 0.17, 0.12, C["pink_lo"], hexcol("ffb0e0"))
            b.ico(0.035, 1, loc=(x, y, 0.13), color=hexcol("ffd8f0"), mat="Glow")
    return fn


def post(b):
    """Poste de una barrera de luz: la cortina sale por la ranura que mira a +X."""
    oct_(b, [(0.3, 0.0), (0.32, 0.12), (0.22, 0.22), (0.2, 1.9), (0.27, 2.0), (0.27, 2.12), (0.02, 2.42)], [URI_D, URI, URI_D, URI, URI_L, URI_L, URI_L], 4, PI / 4)
    b.torus(0.2, 0.025, 12, 4, loc=(0, 0, 2.06), color=GOLD, mat="Metal")
    b.box((0.05, 0.05, 1.6), loc=(0.15, 0, 1.06), color=SEAM, mat="Glow")


def gate(side):
    """Hoja de la puerta de dos colores (la azul, a la izquierda; la rosa, a la derecha)."""
    def fn(b):
        s = -1 if side == 0 else 1
        col = hexcol("5aa2ff") if side == 0 else hexcol("ff7ad0")
        b.block((0.99, 0.34, 2.3), (s * 0.5, 0, 1.15), color=URI, bevel=0.05)
        b.block((0.99, 0.42, 0.24), (s * 0.5, 0, 2.18), color=URI_L, bevel=0.04)
        b.block((0.99, 0.42, 0.26), (s * 0.5, 0, 0.13), color=URI_D, bevel=0.04)
        for f in (-1, 1):      # media esfera de luz en cada cara
            pts = [(s * math.sin(PI * k / 10) * 0.5, f * 0.19, 1.2 - math.cos(PI * k / 10) * 0.5) for k in range(11)]
            b.tube(pts, [0.05] * 11, 5, GOLD, mat="Metal")
            pts = [(s * (0.05 + math.sin(PI * k / 8) * 0.3), f * 0.19, 1.2 - math.cos(PI * k / 8) * 0.32) for k in range(9)]
            b.tube(pts, [0.045] * 9, 5, col, mat="Glow")
            b.box((0.05, 0.04, 1.75), loc=(s * 0.86, f * 0.18, 1.15), color=GOLD_D, mat="Metal")
    return fn


def pedestal(b):
    """Peana del premio: tres peldaños y una cuna de garras."""
    oct_(b, [(0.98, 0.0), (0.98, 0.14), (0.8, 0.16), (0.8, 0.32), (0.6, 0.34), (0.56, 0.8), (0.66, 0.92), (0.66, 1.02), (0.5, 1.04)],
         [URI_D, URI, URI_D, URI, URI_D, URI, URI_L, URI_L, URI_D])
    b.torus(0.62, 0.035, 28, 5, loc=(0, 0, 1.03), color=GOLD, mat="Metal")
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.tube([ring(0.56, a, 0.98), ring(0.68, a, 1.26), ring(0.52, a, 1.52)], [0.06, 0.05, 0.012], 6, [GOLD_D, GOLD, GOLD], mat="Metal")
        glyph(b, ring(0.6, k * TAU / 4 - PI / 2, 0.58), 0.22, 0.3, k * TAU / 4, SEAM)


def prize(b):
    """Lo que se gana: un cristal de luz con sus dos anillos."""
    for i, (d, L, r) in enumerate((((0, 0, 1), 0.62, 0.2), ((0.35, 0.1, 1), 0.44, 0.12), ((-0.3, 0.2, 1), 0.4, 0.11), ((0.05, -0.36, 1), 0.36, 0.1))):
        b.shard((0, 0, -0.2), d, L, r, hexcol("b08cff"), "Crystal", 6, top=hexcol("ffe0fa"))
    b.torus(0.46, 0.02, 28, 4, loc=(0, 0, 0.05), rot=(0.35, 0.1, 0), color=GOLD, mat="Metal")


def arch(b):
    """Arco de salida de una sala."""
    rng = b.rng
    for s in (-1, 1):
        b.block((0.62, 0.72, 0.4), (s * 1.0, 0, 0.2), color=URI_D, chips=1)
        for i in range(3):
            b.block((0.46, 0.54, 0.68), (s * 1.0, 0, 0.72 + i * 0.67), color=shade(URI, rng.uniform(0.9, 1.1)), chips=1)
        glyph(b, (s * 1.0, -0.29, 1.35), 0.2, 0.62, 0, SEAM)
    n = 7
    for i in range(n):
        a = PI * (i + 0.5) / n
        b.block((0.52, 0.56, 0.44), (-math.cos(a) * 1.0, 0, 2.42 + math.sin(a) * 0.72), rot=(0, PI / 2 - a, 0), color=shade(URI_L if i == 3 else URI, rng.uniform(0.92, 1.08)))


def door(b):
    """La puerta de una sala en el mundo: gradas, dos pilonos, dintel con cuatro cuencos y los dos
    soles entrelazados. La losa que la cierra va aparte. Mira hacia -Y."""
    rng = b.rng
    for r, z, c in ((4.3, 0.12, ST_D), (3.7, 0.34, ST)):
        oct_(b, [(r + 0.1, z - 1.2), (r + 0.06, z - 0.05), (r, z)], [shade(c, 0.55), shade(c, 0.9), c], 14, PI / 14)
    for i in range(14):      # losas del rellano
        a = i * TAU / 14
        b.block((1.1, 1.36, 0.12), ring(2.75, a, 0.36), rot=(rng.uniform(-0.015, 0.015), rng.uniform(-0.015, 0.015), a), color=shade(ST_L if i % 2 else ST, rng.uniform(0.85, 1.0)), chips=1)
    oct_(b, [(2.05, 0.3), (2.05, 0.4), (1.98, 0.42)], [ST_D, ST_L, ST_L], 14, PI / 14)
    b.torus(1.55, 0.035, 40, 4, loc=(0, 0, 0.43), color=GOLD_D, mat="Metal")
    for s in (-1, 1):
        b.block((1.75, 1.75, 0.5), (s * 2.35, 0.2, 0.62), color=ST_D, chips=2)
        z = 0.85
        for i, (w, h) in enumerate(((1.42, 1.05), (1.34, 1.0), (1.26, 1.0), (1.2, 0.95))):
            b.block((w, w, h * 0.985), (s * 2.35 + rng.uniform(-0.02, 0.02), 0.2, z + h / 2), color=shade(ST, rng.uniform(0.88, 1.1)), chips=1)
            z += h
        b.block((1.6, 1.6, 0.3), (s * 2.35, 0.2, z + 0.12), color=ST_L, chips=1)
        glyph(b, (s * 2.35, -0.5, 2.75), 0.4, 1.1, 0, hexcol("5f97d8") if s < 0 else hexcol("d878b8"))      # un sol en cada pilono
        b.box((0.06, 0.05, 1.0), loc=(s * 2.35, -0.5, 1.35), color=GOLD_D, mat="Metal")
        b.block((0.8, 0.8, 0.9), (s * 3.45, -1.1, 0.75), color=shade(ST_D, 1.1), chips=2)      # pebeteros
        oct_(b, [(0.2, 1.15), (0.44, 1.35), (0.46, 1.48), (0.36, 1.5)], [GOLD_D, GOLD, GOLD, GOLD_D], 10, 0, "Metal", (s * 3.45, -1.1))
    z = 5.25
    b.block((6.5, 1.5, 0.95), (0, 0.2, z + 0.3), color=ST, chips=2)
    b.block((6.9, 1.75, 0.28), (0, 0.2, z + 0.9), color=ST_L, chips=2)
    for i in range(4):      # los cuencos de las luces que pide
        x = -1.65 + i * 1.1
        b.torus(0.3, 0.06, 18, 6, loc=(x, -0.6, z + 0.3), rot=(PI / 2, 0, 0), color=GOLD, mat="Metal")
        b.cyl(0.27, 0.2, 0.1, 14, loc=(x, -0.56, z + 0.3), rot=(PI / 2, 0, 0), color=hexcol("2a2448"))
    for s, c in ((-1, hexcol("6fb0ff")), (1, hexcol("ff86d6"))):      # los dos soles
        b.torus(0.85, 0.11, 32, 6, loc=(s * 0.5, 0.2, z + 1.75), rot=(PI / 2, 0, 0), color=GOLD, mat="Metal")
        b.torus(0.62, 0.05, 28, 5, loc=(s * 0.5, 0.2, z + 1.75), rot=(PI / 2, 0, 0), color=c, mat="Glow")
        for k in range(7):
            a = PI * (0.5 + s * 0.5) + (k - 3) * 0.42 if s < 0 else (k - 3) * 0.42
            b.shard((s * 0.5 + math.cos(a) * 0.92, 0.2, z + 1.75 + math.sin(a) * 0.92), (math.cos(a), 0, math.sin(a)), 0.34, 0.08, c, "Crystal", 4)
    b.block((2.2, 0.7, 0.3), (0, 0.2, z + 1.0), color=ST_D)
    for i in range(7):      # piedras caídas
        a = rng.uniform(0.3, 2.8)
        b.block((rng.uniform(0.35, 0.75), rng.uniform(0.3, 0.6), rng.uniform(0.25, 0.45)), ring(rng.uniform(3.3, 4.6), a, 0.2), rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), a), color=ST_D, chips=2)


def slab(b):
    """La losa que cierra la puerta: los dos soles grabados."""
    b.block((3.36, 0.42, 4.5), (0, 0.2, 2.62), color=shade(ST_D, 1.15), bevel=0.05)
    b.block((3.0, 0.5, 0.3), (0, 0.2, 0.62), color=ST)
    for s, c in ((-1, hexcol("6fb0ff")), (1, hexcol("ff86d6"))):
        b.torus(0.78, 0.07, 32, 5, loc=(s * 0.42, -0.02, 2.9), rot=(PI / 2, 0, 0), color=GOLD_D, mat="Metal")
        b.torus(0.56, 0.03, 28, 4, loc=(s * 0.42, -0.02, 2.9), rot=(PI / 2, 0, 0), color=shade(c, 0.75), mat="Glow")
    for i in range(3):
        b.block((2.6 - i * 0.5, 0.06, 0.09), (0, -0.03, 1.5 - i * 0.24), color=GOLD_D, mat="Metal", bevel=0.01)
        b.block((2.6 - i * 0.5, 0.06, 0.09), (0, -0.03, 4.25 + i * 0.16), color=GOLD_D, mat="Metal", bevel=0.01)


# nombre -> (función, semilla)
MODELS = {
    "lr_tile_0": (tile(0), 51), "lr_tile_1": (tile(1), 52), "lr_tile_2": (tile(2), 53), "lr_wall": (wall, 54), "lr_pier": (pier, 55),
    "lr_lamp": (lamp, 56), "lr_lens": (lens, 73), "lr_cage": (cage, 57), "lr_mirror_foot": (mirror_foot, 58), "lr_mirror": (mirror, 59), "lr_prism": (prism, 60),
    "lr_clock": (clock, 61), "lr_hand": (hand, 62), "lr_root_0": (root(0), 63), "lr_root_1": (root(1), 64), "lr_post": (post, 65),
    "lr_gate_0": (gate(0), 66), "lr_gate_1": (gate(1), 67), "lr_pedestal": (pedestal, 68), "lr_prize": (prize, 69), "lr_arch": (arch, 70),
    "light_door": (door, 71), "light_door_slab": (slab, 72),
}


def main():
    for name, (fn, seed) in MODELS.items():
        if nat.ONLY and name not in nat.ONLY[0]:
            continue
        bmod.reset_scene()
        b = Nature(seed)
        fn(b)
        b.build(name)
        bmod.export(name)
        print("%-18s %6d triángulos" % (name, sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)))


if __name__ == "__main__":
    main()
