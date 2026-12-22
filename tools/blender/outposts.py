"""Modelos de la economía y de las rutas entre mundos.

Uso:
    python tools/blender/outposts.py <carpeta_salida> [modelo ...]

- bld_warehouse: el Almacén, con el mismo kit y las mismas reglas que buildings.py.
- mode_<edificio>_<mejora>: lo que se añade a un edificio al ponerle una mejora A o B. Va encima
  de su modelo, con el mismo origen (scripts/entities/building.gd, _show_mode).
- post_broken y post_open: la sonda del puesto de trueque, averiada y reparada.
- ship_semilla, ship_grulla y ship_faro: las naves de la flota, que ahora se posan junto a la
  baliza al salir de ruta. Morro hacia +X y apoyadas en z=0, como la Errante.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import build_models as base  # noqa: E402

from mathutils import Matrix, Vector  # noqa: E402

from building_kit import *  # noqa: E402,F401,F403
from building_kit import BKit, face, hexcol, mix, polar, xf  # noqa: E402

GOLD = hexcol("e8b52a")           # emisivo: el color de los titanios


# ----------------------------------------------------------------------------
# Almacén
# ----------------------------------------------------------------------------
def warehouse(b):
    """Nave con bóveda, estantería abierta al frente y un puente grúa que mueve las cajas."""
    b.deck(3.3, 3.3, CYAN)
    b.hazard((-1.45, -1.48, 0.47), (1.45, -1.48, 0.47), 0.16, 0.06, 12)
    b.house(2.95, 1.35, 2.75, ny=1, nz=3, cy=0.78, col=lambda i, j: ORANGE if j == 2 and i == 1 else (GREY if (i + j) % 3 == 0 else WHITE))

    def vault(a, y, h):
        return Vector((math.cos(a) * (1.62 + h), y, 3.12 + math.sin(a) * (0.95 + h)))
    for i in range(6):
        a0, a1 = i * PI / 6, (i + 1) * PI / 6
        for j in range(3):
            b.panel(vault, a0 + 0.012, a1 - 0.012, -1.2 + j * 0.92, -0.3 + j * 0.92, 0, 0.1, 2, 1, 0, WHITE if (i + j) % 4 else GREY, jit=0.015)
    for y in (-1.22, -0.28, 0.64, 1.55):
        b.panel(vault, 0, PI, y - 0.07, y + 0.07, -0.08, 0.17, 14, 1, 0, ORANGE)
    b.panel(vault, PI * 0.42, PI * 0.58, -1.0, 1.35, 0.1, 0.16, 2, 1, 0, DARK, "Metal")
    for y in (-0.75, 0.18, 1.1):
        b.cbox((0.3, 0.42, 0.06), (0, y, 4.26), color=CYAN, mat="Glow", ch=0.02)
    # Tímpano con el símbolo de la caja
    m = face("f", 0.12, 3.12)
    b.poly(m, [(math.cos(k * PI / 12) * 1.5, math.sin(k * PI / 12) * 0.86) for k in range(13)], 0, 0.06, DARK, "Metal")
    b.poly(m, [(-0.34, 0.12), (0.34, 0.12), (0.34, 0.62), (-0.34, 0.62)], 0.06, 0.12, AMBER)
    b.cb(m, (0.07, 0.5, 0.06), (0, 0.37, 0.14), color=DARK, mat="Metal", ch=0.01)
    b.cb(m, (0.68, 0.07, 0.06), (0, 0.46, 0.14), color=DARK, mat="Metal", ch=0.01)
    # Estantería
    for x in (-1.4, -0.47, 0.47, 1.4):
        for y in (-0.95, 0.02):
            b.cbox((0.1, 0.1, 2.7), (x, y, 1.77), color=ORANGE, ch=0.02)
    for z in (0.62, 1.52, 2.42):
        b.cbox((2.9, 1.02, 0.08), (0, -0.46, z), color=DARK, mat="Metal", ch=0.02)
        b.rod((-1.4, -0.98, z + 0.02), (1.4, -0.98, z + 0.02), 0.045, 5, YELLOW, "Base")
    load = [BLUE, ORANGE, LEAF, PURPLE, None, TEAL, YELLOW, WHITE, RED]
    for k, c in enumerate(load):
        x, z = -0.93 + (k % 3) * 0.93, 0.68 + (k // 3) * 0.9
        if c is None:
            for q in range(3):
                b.barrel((x - 0.24 + q * 0.24, -0.5 + (q % 2) * 0.22, z - 0.02), 0.13, 0.5, [COPPER, BLUE, LEAF_L][q])
            continue
        b.crate((x, -0.5, z - 0.02), 0.66 if k != 7 else 0.52, mix(c, DARK, 0.12), 0.06 * ((k * 7) % 5 - 2), [CYAN, AMBER, PINK][k % 3] if k % 2 == 0 else None)
    # Puente grúa: dos carriles que salen de la bóveda, un carro y una caja colgada
    for sd in (-1, 1):
        b.cbox((0.12, 3.1, 0.14), (sd * 0.72, -0.25, 4.5), color=YELLOW, ch=0.02)
        for y in (-1.15, 0.6):
            b.rod((sd * 0.72, y, 4.45), (sd * 0.85, y, 3.95), 0.05, 5, DARK)
    b.hazard((-0.72, -1.8, 4.5), (0.72, -1.8, 4.5), 0.13, 0.15, 6)
    b.cbox((1.62, 0.5, 0.2), (0, -1.3, 4.66), color=ORANGE, ch=0.05)
    b.cbox((0.5, 0.42, 0.34), (0.2, -1.3, 4.9), color=WHITE, ch=0.06)
    b.ico(0.08, 1, loc=(0.2, -1.3, 5.12), color=RED, mat="Glow")
    for sd in (-1, 1):
        b.rod((sd * 0.16, -1.3, 4.6), (sd * 0.16, -1.3, 3.96), 0.02, 4, BLACK)
    b.cbox((0.5, 0.36, 0.09), (0, -1.3, 3.93), color=DARK, mat="Metal", ch=0.02)
    b.crate((0, -1.3, 3.3), 0.58, BLUE, 0.25, CYAN)
    # Silo con nivel, escalera y luces
    b.tank((1.42, 0.95, 0.42), 0.4, 3.5, WHITE, ORANGE, None, 14)
    side = xf((1.42, 0.95, 0.42)) @ xf(rot=(0, 0, PI / 2))
    b.cb(side, (0.14, 0.06, 2.2), (0, -0.41, 1.75), color=BLACK, ch=0.01)
    b.cb(side, (0.1, 0.06, 1.5), (0, -0.44, 1.4), color=CYAN, mat="Glow", ch=0.01)
    b.tube([(1.42, 0.95, 3.9), (1.2, 0.9, 4.2), (0.8, 0.8, 4.0)], 0.08, 6, STEEL, "Metal")
    b.ladder((-1.62, 0.2, 0.42), (-1.62, 0.2, 3.3), 0.36, YELLOW)
    b.whip((-1.1, 1.2, 3.8), 1.2, (-0.1, 0.0))
    b.crate((-1.3, -1.25, 0.42), 0.44, WOOD_L, 0.3)
    b.barrel((1.35, -1.2, 0.42), 0.2, 0.55, ORANGE)


# ----------------------------------------------------------------------------
# Lo que añaden las mejoras A o B
# ----------------------------------------------------------------------------
def _mirror(b, tint, glow, pointed):
    """Corona de espejos delante de la flor solar. El azul los lleva redondos; el rosa, en punta."""
    s = BKit(5)
    for k in range(5):
        a = (k + 0.5) * TAU / 5 + 0.1
        m = xf(rot=(0, 0, a)) @ xf((1.78, 0, 0.62), (0, -0.72, 0))
        s.rod(polar(0.6, a, -0.05), polar(1.62, a, 0.5), 0.045, 5, STEEL)
        if pointed:
            pts = [(-0.4, -0.24), (0.0, -0.4), (0.62, 0.0), (0.0, 0.4), (-0.4, 0.24)]
        else:
            pts = [(math.cos(q * TAU / 12) * 0.42, math.sin(q * TAU / 12) * 0.42) for q in range(12)]
        s.poly(m, [(x * 1.16, y * 1.16) for x, y in pts], -0.05, 0.02, WHITE, "Base", ORANGE)
        s.poly(m, pts, 0.02, 0.06, tint, "Metal")
        s.poly(m, [(x * 0.52, y * 0.52) for x, y in pts], 0.06, 0.08, glow)
    s.ring(0.62, 0.74, 0.02, 0.14, 20, color=glow, mat="Glow")
    b.add(s, xf((0, 0, 3.1), (0.5, 0.32, 0)))
    b.ring(0.3, 0.4, 1.55, 1.72, 12, color=glow, mat="Glow")


def solar_blue(b):
    _mirror(b, hexcol("3f86e0"), hexcol("0a58d8"), False)


def solar_pink(b):
    _mirror(b, hexcol("e07ab8"), PINK, True)


def extractor_deep(b):
    """Segunda broca, gruesa y recta, con su camisa y un depósito de lodo."""
    c = Vector((-0.1, 0.1, 0))
    m = xf(c)
    b.lathe([(0.5, 0.62), (0.62, 0.7), (0.62, 1.35), (0.5, 1.45)], 14, m, style=lambda j, i: ((BLACK if i % 2 else YELLOW, "Base") if j == 1 else (DARK, "Metal")))
    b.lathe([(0.36, 1.4), (0.36, 2.5), (0.46, 2.6), (0.46, 2.85), (0.2, 3.0)], 12, m, style=lambda j, i: ((ORANGE, "Base") if j == 2 else (STEEL, "Metal")))
    for z in (1.66, 1.96, 2.26):
        b.ring(0.34, 0.52, z - 0.07, z + 0.07, 12, m, EMBER, "Glow")
    for k in range(3):
        a = k * TAU / 3 + 0.5
        b.rod(c + polar(0.56, a, 1.25), c + polar(1.35, a, 0.5), 0.07, 5, STEEL)
        b.cbox((0.34, 0.3, 0.2), c + polar(1.35, a, 0.52), (0, 0, a), ORANGE, ch=0.04)
    b.tank((-1.12, -0.95, 0.42), 0.32, 1.5, DARK, EMBER, None, 12)
    b.ring(0.31, 0.36, 1.2, 1.34, 12, xf((-1.12, -0.95, 0)), EMBER, "Glow")
    b.tube([(-1.12, -0.95, 1.9), (-0.95, -0.6, 2.3), (-0.55, -0.2, 2.2), (-0.35, -0.05, 1.95)], 0.07, 6, BLACK, bands=ORANGE)


def extractor_double(b):
    """Dos motores en vez de uno y focos para trabajar sin parar."""
    top = Vector((-0.1, 0.1, 5.1))
    for sd in (-1, 1):
        m = xf(top + Vector((sd * 0.62, 0, 0.32)), (0, PI / 2 * sd, 0))
        b.lathe([(0, 0), (0.27, 0), (0.27, 0.42), (0.2, 0.5), (0, 0.5)], 12, m, style=lambda j, i: ((WHITE if i % 3 else ORANGE, "Base") if j == 1 else (DARK, "Metal")))
        b.ring(0.26, 0.31, 0.16, 0.24, 12, m, AMBER, "Glow")
    for sx, sy in ((-1, -1), (1, -1), (1, 1)):
        p = Vector((sx * 0.86 - 0.1, sy * 0.86 + 0.1, 2.15))
        b.rod(p, p + Vector((sx * 0.45, sy * 0.45, 0.3)), 0.05, 5, DARK)
        q = xf(p + Vector((sx * 0.5, sy * 0.5, 0.32)), (0, 0, math.atan2(sy, sx) + PI / 2)) @ xf(rot=(-0.5, 0, 0))
        b.cb(q, (0.5, 0.22, 0.34), color=YELLOW, ch=0.05)
        b.cb(q, (0.4, 0.05, 0.24), (0, -0.12, 0), color=HOT, mat="Glow", ch=0.02)
    b.cbox((0.72, 0.36, 0.95), (-1.05, 1.05, 0.9), color=ORANGE, ch=0.07)
    b.cbox((0.5, 0.05, 0.3), (-1.05, 0.86, 1.08), color=AMBER, mat="Glow", ch=0.01)
    b.tube([(-1.05, 1.05, 1.4), (-0.95, 0.95, 3.0), (-0.5, 0.45, 4.7), (-0.4, 0.2, 5.2)], 0.055, 5, BLACK, bands=YELLOW)


def greenhouse_pink(b):
    """Dos arcos de tubos rosas por encima de la cúpula."""
    for rz in (0.35, 0.35 + PI / 2):
        def at(t, r=2.38, h=3.6, rz=rz):
            return Vector((math.cos(t * PI) * r * math.cos(rz), math.cos(t * PI) * r * math.sin(rz), 0.6 + math.sin(t * PI) * h))
        b.tube([at(k / 8) for k in range(9)], 0.06, 6, WHITE, sub=3, bands=ORANGE)
        for k in range(6):
            t0, t1 = 0.1 + k * 0.135, 0.1 + k * 0.135 + 0.115
            pts = [at(t0 + (t1 - t0) * q / 3, 2.5, 3.74) for q in range(4)]
            b.tube(pts, 0.085, 7, PINK, "Glow", sub=2)
            for p, q in ((pts[0], pts[1]), (pts[-1], pts[-2])):
                b.rod(p + (p - q) * 0.12, p + (q - p) * 0.12, 0.12, 7, DARK)
    b.lathe([(0.2, 4.05), (0.34, 4.15), (0.34, 4.3), (0.12, 4.42), (0, 4.42)], 10, style=lambda j, i: ((PINK, "Glow") if j == 1 else (ORANGE, "Base")))


def greenhouse_sap(b):
    """Tarros de savia: uno en cada grifo del borde y un depósito que brilla."""
    glow = hexcol("0cb89a")
    for k in range(7):
        a = PI * 1.18 + k * PI * 0.275
        p = polar(2.42, a, 0.78)
        b.rod(polar(2.2, a, 1.32), polar(2.46, a, 1.26), 0.045, 5, COPPER)
        b.lathe([(0, 0), (0.13, 0), (0.16, 0.1), (0.16, 0.26), (0.09, 0.36), (0.09, 0.42), (0, 0.42)], 9, Matrix.Translation(p),
                style=lambda j, i: ((glow, "Glow") if j in (1, 2) else (WHITE, "Base")))
    b.tube([polar(2.32, PI * 1.12 + t * PI * 0.29, 1.34) for t in range(7)], 0.05, 5, COPPER, "Metal", sub=4)
    m = xf((-1.95, 1.1, 0.42))
    b.lathe([(0.42, 0), (0.42, 0.2), (0.36, 0.26), (0.36, 1.3), (0.42, 1.36), (0.42, 1.55), (0.2, 1.75), (0, 1.75)], 14, m,
            style=lambda j, i: ((glow, "Glow") if j == 3 and i % 7 else ((ORANGE, "Base") if j in (0, 4, 5) else (DARK, "Metal"))))
    b.tube([(-1.95, 1.1, 2.15), (-1.7, 0.7, 2.6), (-0.7, 0.3, 2.9), (-0.1, 0.05, 2.5)], 0.055, 5, BLACK, bands=glow)


# ----------------------------------------------------------------------------
# Puesto de trueque
# ----------------------------------------------------------------------------
def _probe(b, on):
    """El cuerpo de la sonda: una cápsula con un ojo grande, como una boya con cara."""
    eye = GOLD if on else hexcol("4a3410")
    lit = CYAN if on else BLACK
    b.lathe([(0, -0.95), (0.42, -0.9), (0.8, -0.55), (0.98, 0.0), (0.98, 0.28), (0.8, 0.8), (0.42, 1.12), (0, 1.2)], 18,
            style=lambda j, i: ((ORANGE, "Base") if j == 3 else ((DARK, "Metal") if j in (0, 6) else (WHITE if i % 3 else GREY, "Base"))))
    for z in (0.0, 0.28):
        b.ring(0.95, 1.06, z - 0.04, z + 0.04, 18, color=DARK, mat="Metal")
    m = face("f", 0.78, 0.38)
    b.lathe([(0.56, -0.1), (0.62, 0.14), (0.5, 0.26), (0.42, 0.14)], 16, m, ORANGE, closed=True)
    b.lathe([(0, 0.2), (0.24, 0.18), (0.44, 0.08)], 16, m, style=lambda j, i: ((eye, "Glow" if on else "Base") if j == 0 else (BLACK, "Base")))
    for sd in (-1, 1):
        q = xf(rot=(0, 0, sd * 0.95)) @ face("f", 0.94, 0.14)
        b.cb(q, (0.3, 0.12, 0.08), color=lit, mat="Glow" if on else "Base", ch=0.02)
        b.vent(xf(rot=(0, 0, sd * PI / 2)) @ face("f", 0.8, 0.62), 0.42, 0.26, 3)
    b.bolts(0.86, -0.42, 12, 0.05)


def _leg(b, a, foot, z=1.75, bend=0.9):
    top = polar(0.72, a, z - 0.45)
    knee = polar(bend + 0.5, a, z * 0.62)
    b.rod(top, knee, 0.09, 6, WHITE, "Base")
    b.ico(0.14, 1, loc=knee, color=DARK, mat="Metal")
    b.rod(knee, foot, 0.075, 6, ORANGE, "Base")
    b.rod(polar(0.5, a, z - 0.85), knee.lerp(Vector(foot), 0.4), 0.04, 5, STEEL)
    b.lathe([(0, 0), (0.3, 0), (0.26, 0.1), (0.1, 0.18), (0, 0.18)], 10, Matrix.Translation(Vector(foot) - Vector((0, 0, 0.06))), DARK, "Metal")


def _ground_ring(b, r=1.55):
    """Losas de la plataforma que bajan bastante, para que no flote en un desnivel."""
    b.lathe([(r, -1.4), (r, 0.02), (r - 0.12, 0.12), (0, 0.12)], 14, style=lambda j, i: ((ROCK if i % 3 else mix(ROCK, GREY, 0.35), "Base")))


def post_broken(b):
    b.rng.seed(41)
    p = BKit(42)
    _probe(p, False)
    # Un roto en la carcasa, con cables fuera
    m = xf(rot=(0, 0, 0.75)) @ face("f", 0.9, -0.05)
    p.cb(m, (0.62, 0.5, 0.1), (0, 0, 0.0), (0, 0, 0.3), BLACK, ch=0.02)
    for k in range(4):
        p.tube([m @ Vector((-0.18 + k * 0.12, 0.05, 0)), m @ Vector((-0.25 + k * 0.17, -0.15, 0.35)), m @ Vector((-0.3 + k * 0.2, -0.5 - 0.08 * k, 0.3))], 0.028, 4, [RED, YELLOW, BLUE, BLACK][k], sub=4)
    p.rod((0.1, 0, 1.15), (0.32, 0.1, 1.75), 0.04, 5, STEEL)
    p.rod((0.32, 0.1, 1.75), (0.85, 0.2, 1.62), 0.035, 5, STEEL)
    p.dish(xf((0.9, 0.2, 1.55), (0.3, 2.3, 0)), 0.34, GREY, ORANGE, BLACK)
    b.add(p, xf((0.1, 0.15, 0.92), (0.24, -0.52, 0.25)))
    # Una pata en pie, otra doblada y otra arrancada
    b.rod((0.75, 0.35, 0.95), (1.45, 0.75, 1.15), 0.09, 6, WHITE, "Base")
    b.ico(0.14, 1, loc=(1.45, 0.75, 1.15), color=DARK, mat="Metal")
    b.rod((1.45, 0.75, 1.15), (1.72, 0.95, 0.02), 0.075, 6, ORANGE, "Base")
    b.lathe([(0, 0), (0.3, 0), (0.26, 0.1), (0, 0.18)], 10, xf((1.72, 0.95, -0.04)), DARK, "Metal")
    b.rod((-0.5, -0.55, 0.45), (-1.25, -1.0, 0.12), 0.09, 6, WHITE, "Base")
    b.rod((-1.7, 0.4, 0.1), (-1.0, 1.35, 0.14), 0.075, 6, ORANGE, "Base")
    b.lathe([(0, 0), (0.3, 0), (0.26, 0.1), (0, 0.18)], 10, xf((-1.72, 0.36, 0.1), (1.2, 0.5, 0.3)), DARK, "Metal")
    # Panel solar caído y tierra levantada
    q = xf((0.95, -1.15, 0.22), (0.16, 0.3, 0.5))
    b.cb(q, (1.15, 0.72, 0.07), color=WHITE, ch=0.02)
    for i in range(4):
        for j in range(2):
            if (i, j) != (3, 1):
                b.cb(q, (0.24, 0.3, 0.03), (-0.41 + i * 0.27, -0.16 + j * 0.33, 0.045), color=CELL if (i + j) % 2 else CELL_L, mat="Metal", ch=0.01)
    for k in range(13):
        a = k * TAU / 13
        r = b.rng.uniform(1.0, 1.75)
        b.ico(b.rng.uniform(0.16, 0.34), 1, loc=polar(r, a, 0.02), color=mix(ROCK, SOIL, b.rng.random()), noise=0.25)
    b.lathe([(1.5, -0.7), (1.35, 0.06), (0.7, 0.2), (0, 0.22)], 14, color=mix(ROCK, SOIL, 0.6), wob=0.1)
    b.crate((-1.15, -0.35, 0.06), 0.42, WOOD_L, 0.6)
    b.crate((-0.75, -1.35, 0.0), 0.36, GREY, 1.1)


def post_open(b):
    b.rng.seed(43)
    _ground_ring(b, 1.75)
    b.ring(1.6, 1.76, 0.06, 0.18, 24, style=lambda j, i: ((ORANGE if i % 4 < 2 else WHITE), "Base"))
    p = BKit(44)
    _probe(p, True)
    b.add(p, xf((0, 0.35, 1.95)))
    for a in (PI * 0.12, PI * 0.5, PI * 0.88):
        _leg(b, a, polar(1.5, a, 0.12) + Vector((0, 0.1, 0)))
    # Toldo de rayas sobre el mostrador
    for x in (-1.25, 1.25):
        b.rod((x, -1.25, 0.1), (x, -1.25, 1.95), 0.055, 6, WHITE, "Base")
        b.rod((x, -1.25, 1.95), (x * 0.62, -0.25, 2.75), 0.045, 5, DARK)
        b.ico(0.09, 1, loc=(x, -1.25, 2.0), color=GOLD, mat="Glow")

    def awning(u, v, h):
        x = -1.35 + 2.7 * u
        return Vector((x * (1 - 0.3 * v), -1.45 + 1.15 * v, 1.86 + 0.86 * v + 0.05 * math.sin(u * PI * 9) + h))
    for i in range(9):
        b.panel(awning, i / 9, (i + 1) / 9, 0, 1, 0, 0.05, 2, 3, 0, ORANGE if i % 2 == 0 else WHITE)
        b.panel(lambda u, v, h: Vector((-1.35 + 2.7 * u, -1.47 + h, 1.87 - 0.2 * v * (1 - (2 * ((u * 9) % 1.0001) - 1) ** 2 * 0.6))), i / 9 + 0.001, (i + 1) / 9 - 0.001, 0, 1, 0, 0.03, 4, 1, 0, WHITE if i % 2 == 0 else ORANGE)
    # Mostrador con mercancía
    b.cbox((2.3, 0.5, 0.75), (0, -1.05, 0.5), color=WHITE, ch=0.06)
    b.cbox((2.5, 0.66, 0.09), (0, -1.08, 0.92), color=WOOD_L, ch=0.03)
    for i in range(4):
        b.cbox((0.46, 0.04, 0.46), (-0.84 + i * 0.56, -1.31, 0.5), color=[BLUE, ORANGE, LEAF, PURPLE][i], ch=0.03)
    b.crate((-0.95, -1.05, 0.96), 0.34, ORANGE, 0.2)
    b.barrel((-0.55, -1.12, 0.96), 0.13, 0.32, BLUE)
    b.crystal((-0.2, -1.05, 0.96), 0.46, 0.1, CYAN, (0.1, 0.12, 0))
    b.crystal((-0.05, -1.0, 0.96), 0.34, 0.08, CYAN, (-0.1, 0.2, 0.4))
    b.ico(0.13, 1, loc=(0.24, -1.1, 1.08), color=COPPER, mat="Metal", noise=0.15)
    b.ico(0.11, 1, loc=(0.42, -1.0, 1.06), color=hexcol("a5abb5"), mat="Metal", noise=0.15)
    b.plant((0.72, -1.05, 0.96), 0.42, LEAF_L, 7, PINK)
    b.lathe([(0, 0), (0.15, 0), (0.17, 0.1), (0.17, 0.26), (0.1, 0.34), (0, 0.34)], 9, xf((1.02, -1.08, 0.96)), style=lambda j, i: ((hexcol("0cb89a"), "Glow") if j in (1, 2) else (WHITE, "Base")))
    # Rótulo: un titanio que brilla en lo alto de un mástil, y dos paneles
    b.rod((0, 0.4, 3.05), (0, 0.4, 4.35), 0.06, 6, WHITE, "Base")
    m = xf((0, 0.4, 4.7), (PI / 2, 0, 0))
    b.lathe([(0.36, -0.07), (0.48, -0.07), (0.48, 0.07), (0.36, 0.07)], 20, m, ORANGE, closed=True)
    b.lathe([(0, 0.05), (0.36, 0.05), (0.36, -0.05), (0, -0.05)], 20, m, GOLD, "Glow")
    b.poly(m, [(-0.17, 0.12), (-0.17, 0.2), (0.17, 0.2), (0.17, 0.12), (0.05, 0.12), (0.05, -0.2), (-0.05, -0.2), (-0.05, 0.12)], 0.05, 0.1, DARK, "Metal")
    for sd in (-1, 1):
        b.rod((0, 0.4, 3.4), (sd * 0.95, 0.5, 3.55), 0.045, 5, STEEL)
        q = xf((sd * 1.45, 0.5, 3.6), (0.55, 0, 0))
        b.cb(q, (1.1, 0.66, 0.06), color=WHITE, ch=0.02)
        for i in range(4):
            for j in range(2):
                b.cb(q, (0.23, 0.28, 0.03), (-0.39 + i * 0.26, -0.155 + j * 0.31, 0.045), color=CELL if (i + j) % 2 else CELL_L, mat="Metal", ch=0.01)
    # Guirnalda de luces y mercancía alrededor
    for sd in (-1, 1):
        a, c = Vector((sd * 1.25, -1.25, 2.0)), Vector((sd * 1.9, 0.5, 3.5))
        pts = [a.lerp(c, t / 5) - Vector((0, 0, math.sin(t * PI / 5) * 0.3)) for t in range(6)]
        b.tube(pts, 0.018, 4, BLACK, sub=2)
        for t in range(1, 5):
            b.ico(0.055, 1, loc=pts[t] - Vector((0, 0, 0.06)), color=[AMBER, PINK, CYAN, GREEN][t - 1], mat="Glow")
    b.crate((1.35, -0.45, 0.1), 0.5, BLUE, 0.35, CYAN)
    b.crate((1.4, -0.42, 0.6), 0.36, WOOD_L, 0.9)
    b.barrel((-1.4, -0.35, 0.1), 0.22, 0.6, LEAF)
    b.barrel((-1.1, 0.12, 0.1), 0.2, 0.5, ORANGE)


# ----------------------------------------------------------------------------
# Las tres naves pequeñas de la flota
# ----------------------------------------------------------------------------
def _hull(b, secs, segs, style, m=None):
    """Casco a lo largo de X. secs: [(x, ancho, alto, z)] con secciones ovaladas."""
    m = m or Matrix.Identity(4)
    rows = []
    for x, w, h, z in secs:
        rows.append([b.bm.verts.new(m @ Vector((x, math.cos(k * TAU / segs) * w, z + math.sin(k * TAU / segs) * h))) for k in range(segs)])
    for j in range(len(rows) - 1):
        for k in range(segs):
            f = b.bm.faces.new((rows[j][k], rows[j][(k + 1) % segs], rows[j + 1][(k + 1) % segs], rows[j + 1][k]))
            c, mt = style(j, k)
            b.paint([f], c, mt)
    for row, j in ((rows[0], 0), (rows[-1], len(rows) - 2)):
        b.paint([b.bm.faces.new(row)], *style(j, 0))


def _on_hull(secs):
    """Función de superficie (x, ángulo, altura) sobre el casco, para pegar placas."""
    def f(x, a, h):
        for (x0, w0, h0, z0), (x1, w1, h1, z1) in zip(secs, secs[1:]):
            if x <= x1 or (x1, w1, h1, z1) == secs[-1]:
                t = (x - x0) / (x1 - x0)
                w, hh, z = w0 + (w1 - w0) * t, h0 + (h1 - h0) * t, z0 + (z1 - z0) * t
                return Vector((x, math.cos(a) * (w + h), z + math.sin(a) * (hh + h)))
    return f


def _engine(b, loc, r, ln, glow=CYAN):
    m = xf(loc, (0, -PI / 2, 0))
    b.lathe([(r * 0.7, -ln * 0.5), (r, -ln * 0.35), (r, ln * 0.15), (r * 0.72, ln * 0.4), (r * 0.95, ln * 0.6), (r * 0.8, ln * 0.6), (r * 0.6, ln * 0.35), (0, ln * 0.35)], 14, m,
            style=lambda j, i: ((glow, "Glow") if j >= 6 else ((ORANGE, "Base") if j == 1 and i % 7 < 2 else ((DARK, "Metal") if j >= 3 else (WHITE, "Base")))))
    b.ring(r - 0.02, r + 0.05, -0.05, 0.07, 14, m, DARK, "Metal")


def _gear(b, x, y, z, ln=0.9, lean=0.2):
    s = 1 if y > 0 else -1
    foot = Vector((x, y + s * lean, 0.07))
    b.rod((x, y, z), foot, 0.08, 6, STEEL)
    b.rod((x - 0.3, y, z), foot + Vector((0, 0, 0.25)), 0.045, 5, DARK)
    b.cbox((ln, 0.34, 0.14), foot, color=DARK, mat="Metal", ch=0.05)
    b.cbox((ln * 0.6, 0.24, 0.1), foot + Vector((0, 0, 0.1)), color=ORANGE, ch=0.03)


def ship_semilla(b):
    """Invernadero volador: una vaina de cristal llena de bancales entre dos góndolas."""
    secs = [(-3.5, 0.5, 0.42, 1.9), (-3.0, 0.95, 0.75, 1.85), (-1.9, 1.35, 1.0, 1.8), (1.7, 1.35, 1.0, 1.8), (2.7, 1.0, 0.75, 1.75), (3.5, 0.42, 0.34, 1.65)]
    seg = 20
    # Panza cerrada y techo de cristal
    _hull(b, secs, seg, lambda j, k: ((GREY if (j + k) % 3 else WHITE), "Base") if 10 <= k or j in (0, 4) or k in (0, 9) else (LEAF_D, "Base"))
    on = _on_hull(secs)
    for i in range(6):
        x0 = -1.85 + i * 0.585
        for j in range(4):
            a0 = 0.32 + j * 0.625
            b.panel(on, x0 + 0.04, x0 + 0.545, a0 + 0.03, a0 + 0.595, 0.3, 0.34, 1, 2, 0, TEAL if (i + j) % 3 else ICE, "Metal")
        b.panel(on, x0 - 0.03, x0 + 0.03, 0.2, PI - 0.2, 0.05, 0.4, 1, 10, 0, WHITE)
    b.panel(on, 1.63, 1.72, 0.1, PI - 0.1, 0.0, 0.42, 1, 10, 0, ORANGE)
    b.panel(on, -1.95, -1.86, 0.1, PI - 0.1, 0.0, 0.42, 1, 10, 0, ORANGE)
    for a in (0.3, PI - 0.3):
        b.panel(on, -2.6, 2.4, a - 0.09, a + 0.09, 0.0, 0.32, 8, 1, 0, ORANGE)
        b.panel(on, -1.8, 1.6, a - 0.03, a + 0.03, 0.32, 0.36, 6, 1, 0, GREEN, "Glow")
    for i in range(7):
        b.plant((-1.55 + i * 0.5, 0.45 * (-1) ** i, 2.62), 0.62, LEAF if i % 2 else LEAF_L, 7, PINK if i % 3 == 0 else None)
    # Cabina
    for j in range(3):
        b.panel(on, 1.85, 2.85, 0.5 + j * 0.73, 1.18 + j * 0.73, 0.02, 0.09, 3, 2, 0, CYAN if j == 1 else GLASS, "Glow" if j == 1 else "Metal")
    b.cbox((0.5, 0.7, 0.3), (3.25, 0, 1.7), color=ORANGE, ch=0.1)
    # Góndolas con motor y depósitos de agua
    for s in (-1, 1):
        b.cbox((1.5, 1.1, 0.24), (-0.9, s * 1.75, 1.6), (s * -0.15, 0, 0), WHITE, ch=0.07)
        b.cbox((0.5, 1.12, 0.26), (-0.9, s * 1.75, 1.61), (s * -0.15, 0, 0), ORANGE, ch=0.07)
        _engine(b, (-1.2, s * 2.35, 1.5), 0.46, 2.3, GREEN)
        b.lathe([(0, -0.7), (0.24, -0.62), (0.24, 0.62), (0, 0.7)], 10, xf((0.75, s * 1.55, 1.2), (0, PI / 2, 0)), style=lambda j, i: ((ICE_D if i % 5 else WHITE), "Metal"))
        _gear(b, -1.5, s * 1.0, 1.1)
        _gear(b, 1.6, s * 0.8, 1.1)
        b.cbox((0.9, 0.08, 0.7), (-3.0, s * 0.75, 2.5), (s * -0.3, 0.3, 0), ORANGE, ch=0.03)
    _engine(b, (-3.55, 0, 1.9), 0.42, 0.9, GREEN)
    b.whip((-2.4, 0, 2.7), 0.9, (-0.2, 0.0), GREEN)


def ship_grulla(b):
    """Exploradora: cuello largo, cabeza con sensores y alas plegadas en papel de grulla."""
    secs = [(-2.9, 0.3, 0.3, 1.75), (-2.1, 0.62, 0.6, 1.7), (-0.6, 0.85, 0.8, 1.6), (0.7, 0.62, 0.62, 1.7), (1.6, 0.3, 0.34, 2.05), (2.7, 0.24, 0.28, 2.5), (3.2, 0.4, 0.36, 2.6), (3.75, 0.3, 0.24, 2.55), (4.5, 0.05, 0.05, 2.4)]
    _hull(b, secs, 14, lambda j, k: ((ORANGE if j in (2, 6) and k % 7 in (0, 1) else (BLACK if j == 7 else (WHITE if (j + k) % 4 else GREY))), "Base"))
    on = _on_hull(secs)
    b.panel(on, 3.02, 3.62, 0.5, PI - 0.5, 0.0, 0.07, 2, 5, 0, CYAN, "Glow")
    b.panel(on, -1.9, 0.5, PI / 2 - 0.22, PI / 2 + 0.22, 0.0, 0.1, 4, 2, 0, ORANGE)
    for i in range(4):
        b.panel(on, 1.45 + i * 0.32, 1.56 + i * 0.32, 0, TAU, 0.0, 0.06, 1, 12, 0, DARK, "Metal")

    def wing(s, x0, x1, y0, y1, z0, z1, sweep):
        def f(u, v, h):
            y = y0 + (y1 - y0) * v
            chord = (x1 - x0) * (1 - 0.72 * v)
            return Vector((x0 - sweep * v + u * chord, s * y, z0 + (z1 - z0) * v + h))
        return f
    for s in (-1, 1):
        # Cada ala son tres pliegues con ángulos distintos
        for q, (y0, y1, z0, z1, x0, x1, sw, c) in enumerate(((0.5, 2.1, 1.75, 2.75, -1.5, 0.8, 0.2, WHITE), (2.1, 3.6, 2.75, 2.45, -1.7, -1.06, 0.7, WHITE), (3.6, 4.5, 2.45, 2.0, -2.4, -2.2, 0.5, ORANGE))):
            f = wing(s, x0, x1, y0, y1, z0, z1, sw)
            b.panel(f, 0, 1, 0, 1, 0, 0.09, 3, 3, 0, c)
            if q < 2:
                b.panel(f, 0.12, 0.2, 0.06, 0.94, 0.09, 0.12, 1, 3, 0, PINK, "Glow")
                b.panel(f, 0.3, 0.92, 0.1, 0.9, 0.09, 0.115, 2, 3, 0, GREY if q else mix(WHITE, STEEL, 0.25))
        b.ico(0.12, 1, loc=(-2.75, s * 4.5, 2.05), color=PINK, mat="Glow")
        _engine(b, (-1.7, s * 0.95, 1.55), 0.34, 1.7, PINK)
        b.panel(lambda u, v, h, s=s: Vector((-3.6 + u * 1.2 - v * 0.5, s * (0.2 + v * 0.9 + h), 1.85 + v * 0.95)), 0, 1, 0, 1, 0, 0.06, 2, 2, 0, WHITE)
        b.rod((-0.7, s * 0.55, 1.1), (-0.5, s * 1.0, 0.1), 0.06, 5, STEEL)
        for t in (-0.35, 0.0, 0.35):
            b.rod((-0.5, s * 1.0, 0.1), (-0.05, s * (1.0 + t), 0.05), 0.045, 5, ORANGE, "Base")
        b.rod((-0.5, s * 1.0, 0.1), (-0.85, s * 1.0, 0.05), 0.045, 5, ORANGE, "Base")
    b.rod((1.0, 0, 1.25), (1.35, 0, 0.1), 0.06, 5, STEEL)
    b.cbox((0.5, 0.24, 0.1), (1.35, 0, 0.06), color=DARK, mat="Metal", ch=0.03)
    # Sensores
    b.dish(xf((-0.7, 0, 2.42), (0, 0.35, 0)), 0.5, tip=PINK)
    for sd in (-1, 1):
        b.rod((3.3, sd * 0.25, 2.85), (2.7, sd * 0.45, 3.5), 0.025, 4, DARK)
        b.ico(0.06, 1, loc=(2.7, sd * 0.45, 3.5), color=PINK, mat="Glow")


def ship_faro(b):
    """Una torre que vuela: linterna giratoria arriba, cuerpo con franjas y cuatro patas con motor."""
    b.lathe([(0.55, 0.75), (1.0, 0.85), (1.3, 1.2), (1.36, 1.9), (1.12, 2.5), (0.98, 3.6), (1.2, 3.75), (1.2, 3.9), (0.8, 3.95)], 18,
            style=lambda j, i: ((ORANGE, "Base") if j in (3, 5) else ((DARK, "Metal") if j in (0, 6, 7) else (WHITE if i % 3 else GREY, "Base"))))
    b.lathe([(0.55, 0.75), (0.5, 0.6), (0.75, 0.42), (0.62, 0.42), (0.4, 0.65), (0, 0.65)], 14, style=lambda j, i: ((AMBER, "Glow") if j >= 4 else (DARK, "Metal")))
    for k in range(6):
        a = k * TAU / 6 + PI / 6
        b.window(xf(rot=(0, 0, a)) @ face("f", 1.3, 1.6), 0.5, 0.36, CYAN, 0)
        b.porthole(xf(rot=(0, 0, a + PI / 6)) @ face("f", 1.02, 3.05), 0.17, AMBER)
    b.rail([polar(1.14, k * TAU / 12, 3.9) for k in range(13)], 0.4, YELLOW, 1)
    # Linterna
    b.lathe([(0.5, 3.95), (0.5, 4.95), (0, 4.95)], 12, color=AMBER, mat="Glow")
    for k in range(8):
        a = k * TAU / 8
        b.rod(polar(0.72, a, 3.92), polar(0.72, a, 5.0), 0.045, 5, DARK)
    b.lathe([(0.95, 4.95), (0.95, 5.08), (0.55, 5.45), (0.16, 5.62), (0.1, 5.95), (0, 5.95)], 16, style=lambda j, i: ((WHITE if i % 4 < 2 else ORANGE, "Base") if j in (1, 2) else (DARK, "Metal")))
    b.ico(0.12, 1, loc=(0, 0, 6.05), color=RED, mat="Glow")
    for s in (-1, 1):
        m = xf((s * 0.62, 0, 4.45), (0, s * PI / 2, 0))
        b.lathe([(0.3, 0), (0.46, 0.38), (0.4, 0.38), (0.26, 0.04)], 12, m, WHITE, closed=True)
        b.lathe([(0, 0.1), (0.36, 0.3)], 12, m, HOT, "Glow")
    # Patas con motor
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        m = xf(rot=(0, 0, a))

        def fin(u, v, h, m=m):
            return m @ Vector((0.95 + v * (1.0 + 0.25 * u), h, 0.85 + u * 1.75 - v * 0.55 - 0.45 * v * u))
        b.panel(fin, 0, 1, 0, 1, -0.09, 0.09, 3, 3, 0, ORANGE)
        b.panel(fin, 0.2, 0.8, 0.12, 0.8, -0.12, 0.12, 2, 2, 0, WHITE)
        c = polar(2.0, a, 0)
        b.lathe([(0.2, 1.75), (0.34, 1.55), (0.34, 0.95), (0.26, 0.75), (0.33, 0.55), (0.27, 0.55), (0.2, 0.75), (0, 0.75)], 12, Matrix.Translation(c),
                style=lambda j, i: ((AMBER, "Glow") if j >= 6 else ((DARK, "Metal") if j >= 3 else (WHITE if j == 1 else ORANGE, "Base"))))
        for q in (-0.5, 0.5):
            b.rod(c + polar(0.25, a + q, 1.0), c + polar(0.45, a + q, 0.08), 0.045, 5, STEEL)
        b.lathe([(0, 0), (0.5, 0), (0.44, 0.1), (0, 0.12)], 12, Matrix.Translation(c), DARK, "Metal")


MODELS = {
    "bld_warehouse": warehouse,
    "mode_solar_blue": solar_blue, "mode_solar_pink": solar_pink,
    "mode_extractor_deep": extractor_deep, "mode_extractor_double": extractor_double,
    "mode_greenhouse_pink": greenhouse_pink, "mode_greenhouse_sap": greenhouse_sap,
    "post_broken": post_broken, "post_open": post_open,
    "ship_semilla": ship_semilla, "ship_grulla": ship_grulla, "ship_faro": ship_faro,
}


def build_all(only=()):
    for i, (name, fn) in enumerate(MODELS.items()):
        if only and name not in only:
            continue
        base.reset_scene()
        b = BKit(900 + i)
        fn(b)
        b.bake_ao(probes=(0.12, 0.22, 0.35, 0.5))
        tris = sum(len(f.verts) - 2 for f in b.bm.faces)
        top = max(v.co.z for v in b.bm.verts)
        rad = max(math.hypot(v.co.x, v.co.y) for v in b.bm.verts)
        b.build(name)
        base.export(name)
        print("%s: %d triángulos, alto %.1f m, radio %.1f m" % (name, tris, top, rad))


if __name__ == "__main__":
    build_all([a for a in sys.argv[2:] if a in MODELS])
