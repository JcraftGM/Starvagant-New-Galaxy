"""Los 24 edificios de la colonia, con el mismo nivel de detalle que las piezas de la nave.

Uso:
    python tools/blender/buildings.py <carpeta_salida> [edificio ...]

Cada función modela un edificio dentro del radio que marca data/buildings.json (no se cambia
para no romper colonias guardadas) y crece hacia arriba. El frente es -Y y el lado bueno +X:
son las dos caras que ve la cámara al colocarlo sin girar. SPIN tiene las partes que giran
cuando el edificio recibe energía (scripts/entities/building.gd); se exportan aparte como
bld_<nombre>_spin, con el origen en el eje.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import build_models as base  # noqa: E402

from mathutils import Matrix, Vector  # noqa: E402

from building_kit import *  # noqa: E402,F401,F403
from building_kit import BKit, face, hexcol, mix, polar, xf  # noqa: E402


# ----------------------------------------------------------------------------
# Campamento: baliza, taller, energía y luz
# ----------------------------------------------------------------------------
def beacon(b):
    b.rdeck(2.3, CYAN)
    # Módulo central: la cápsula en la que RIKO tocó tierra
    b.lathe([(1.62, 0.42), (1.62, 0.7), (1.5, 0.8), (1.42, 1.7), (1.5, 1.8), (1.5, 2.05), (1.15, 2.5), (0.7, 2.75), (0, 2.75)], 16,
            style=lambda j, i: ((DARK, "Metal") if j in (0, 4) else ((ORANGE, "Base") if j == 5 else ((WHITE if i % 4 else GREY), "Base"))))
    b.bolts(1.56, 0.7, 16, 0.05)
    for k in range(8):
        a = k * TAU / 8 + PI / 8
        m = xf(rot=(0, 0, a)) @ face("f", 1.45, 1.27)
        if k in (0, 6):
            b.door(xf(rot=(0, 0, a)) @ face("f", 1.45, 0.62), 0.6, 1.1)
        elif k % 2:
            b.window(m, 0.62, 0.42)
        else:
            b.vent(m, 0.66, 0.5)
    # Contrafuertes
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.tube([polar(2.15, a, 0.35), polar(2.05, a, 1.5), polar(1.3, a, 2.6), polar(0.5, a, 3.3)], 0.13, 7, WHITE, sub=4, bands=ORANGE)
        b.cbox((0.5, 0.42, 0.4), polar(2.1, a, 0.55), (0, 0, a), ORANGE, ch=0.08)
        b.rod(polar(2.0, a, 0.7), polar(0.32, a, 5.7), 0.022, 4, DARK)
    # Mástil
    b.truss((0, 0, 2.6), (0, 0, 6.4), 0.62, 7, WHITE, 0.045, w2=0.36)
    b.tube([(0, 0, 2.7), (0.04, 0.02, 4.5), (0, 0, 6.5)], 0.1, 6, BLACK, sub=6, bands=YELLOW)
    b.lathe([(0.42, 4.35), (0.85, 4.45), (0.85, 4.57), (0.4, 4.6)], 12, color=DARK, mat="Metal")
    b.rail([polar(0.8, k * TAU / 8, 4.57) for k in range(9)], 0.36, YELLOW, 1)
    for a in (PI * 1.5, 0.0, PI * 0.75):
        m = xf(rot=(0, 0, a)) @ xf((0.86, 0, 4.5), (0, PI / 2, 0)) @ xf(rot=(0, 0, PI / 2))
        b.twin_light(m.translation, m.to_euler())
    # Linterna de cabeza (el halo que gira va aparte)
    b.lathe([(0.3, 6.3), (0.62, 6.45), (0.62, 6.65), (0.4, 6.75)], 12, style=lambda j, i: ((ORANGE, "Base") if j == 1 else (DARK, "Metal")))
    b.ico(0.56, 2, loc=(0, 0, 7.3), color=AMBER, mat="Glow")
    for k in range(6):
        a = k * TAU / 6
        b.tube([polar(0.5, a, 6.65), polar(0.74, a, 7.3), polar(0.42, a, 7.98)], 0.04, 5, DARK, "Metal", 4)
    b.lathe([(0.0, 7.9), (0.62, 7.92), (0.5, 8.12), (0.12, 8.35), (0.06, 8.9), (0, 8.9)], 12, style=lambda j, i: ((ORANGE, "Base") if j < 3 else (DARK, "Metal")))
    b.ico(0.1, 1, loc=(0, 0, 8.98), color=RED, mat="Glow")
    b.dish(xf((0.45, -0.35, 5.3), (0.9, 0.7, 0)), 0.55)
    b.whip((-0.95, 0.75, 2.3), 2.2, (-0.12, 0.1))
    b.whip((-0.65, 1.05, 2.3), 1.6, (-0.05, 0.12), CYAN)
    b.pennant((1.05, 0.85, 2.2), 2.3)
    # Almacén y consola alrededor
    b.console((0.05, -1.9, 0.42))
    b.crate((1.78, -0.55, 0.42), 0.62, ORANGE, 0.15, CYAN)
    b.crate((1.72, 0.2, 0.42), 0.5, WHITE, -0.2)
    b.crate((1.76, -0.45, 1.04), 0.42, GREY, 0.5)
    b.barrel((-1.85, -0.5, 0.42))
    b.barrel((-1.8, 0.08, 0.42), color=YELLOW)
    b.tube([(-1.4, -0.9, 0.7), (-1.9, -1.2, 0.5), (-2.4, -1.4, 0.1), (-2.7, -1.3, -0.3)], 0.08, 6, BLACK, bands=ORANGE)


def beacon_spin(b):
    for z, r, c in ((0.0, 1.12, CYAN), (0.42, 0.92, CYAN)):
        b.ring(r - 0.07, r + 0.07, z - 0.06, z + 0.06, 32, style=lambda j, i, c=c: ((c, "Glow") if i % 8 else (DARK, "Metal")))
    for k in range(4):
        a = k * TAU / 4
        b.cbox((0.3, 0.34, 0.3), polar(1.14, a), (0, 0, a), ORANGE if k % 2 else WHITE, ch=0.06)
        b.cbox((0.06, 0.18, 0.14), polar(1.31, a), (0, 0, a), AMBER, "Glow", 0.01)
        b.rod(polar(0.6, a, -0.1), polar(1.05, a), 0.03, 5, STEEL)


def workshop(b):
    b.deck(4.3, 3.7, AMBER)
    # Muros del fondo y del lado, de madera con marcos de metal
    for i in range(9):
        b.cbox((0.44, 0.13, 2.75), (-1.86 + i * 0.465, 1.62, 1.8), color=[WOOD, WOOD_L, WOOD_D][i % 3], ch=0.03, jit=0.02)
    for i in range(5):
        b.cbox((0.13, 0.48, 2.5), (-2.0, 1.32 - i * 0.5, 1.68), color=[WOOD_L, WOOD, WOOD_D][i % 3], ch=0.03, jit=0.02)
    for z in (0.95, 2.6):
        b.cbox((4.2, 0.2, 0.14), (0, 1.58, z), color=DARK, mat="Metal")
        b.cbox((0.2, 2.6, 0.14), (-1.97, 0.35, z), color=DARK, mat="Metal")
    for x, y, h in ((-2.0, 1.62, 3.6), (2.0, 1.62, 3.6), (-2.0, -0.95, 3.0), (2.0, -0.95, 3.0)):
        b.cbox((0.24, 0.24, h), (x, y, 0.42 + h / 2), color=ORANGE, ch=0.05)
        b.bolts(0.0, 0, 1, 0.01, xf((x, y, 0.42)))
    # Tejado de chapa a una sola agua, con un parche y una plancha que falta
    def roof(u, v, h):
        return Vector((u, 2.05 - v, 4.12 - v * 0.24 + h))
    for i in range(6):
        for j in range(2):
            if (i, j) == (4, 1):
                continue
            u0 = -2.4 + i * 0.8
            c = WHITE if (i, j) in ((1, 1), (3, 0)) else ORANGE
            b.panel(roof, u0, u0 + 0.8, j * 1.55, (j + 1) * 1.55 + 0.06, 0.02 * j, 0.09 + 0.02 * j, 1, 1, 0.012, c, jit=0.03)
            for q in (0.2, 0.6):
                b.panel(roof, u0 + q - 0.05, u0 + q + 0.05, j * 1.55 + 0.03, (j + 1) * 1.55 + 0.03, 0.08, 0.16, 1, 1, 0, mix(c, BLACK, 0.18))
    for v in (0.35, 1.55, 2.85):
        b.panel(roof, -2.35, 2.35, v, v + 0.16, -0.18, 0.0, 1, 1, 0, WOOD_D)
    b.vent(xf((-1.5, 1.2, 4.05), (-PI / 2 + 0.24, 0, 0)) @ xf(rot=(PI / 2, 0, 0)), 0.7, 0.6)
    # Rótulo luminoso: engranaje
    m = xf((0.35, -1.15, 3.95), (PI / 2 - 0.25, 0, 0))
    b.ring(0.34, 0.56, -0.07, 0.07, 16, m, AMBER, "Glow")
    for k in range(8):
        q = m @ xf(polar(0.62, k * TAU / 8), (0, 0, k * TAU / 8))
        b.cbox((0.2, 0.17, 0.15), q.translation, q.to_euler(), AMBER, "Glow", 0.02)
    b.lathe([(0, 0.06), (0.2, 0.06), (0.2, -0.06)], 10, m, ORANGE)
    b.rod((0.35, -0.95, 3.3), (0.35, -1.12, 3.5), 0.05, 5, DARK)
    # Chimenea de la fragua
    b.stack((1.45, 1.25, 0.42), 0.4, 4.7, GREY, EMBER, 0.26)
    b.cbox((1.05, 0.95, 1.05), (1.4, 1.05, 0.95), color=ROCK, ch=0.12)
    b.vent(face("f", -0.58, 0.95, 1.4), 0.6, 0.5, 3, DARK, EMBER)
    # Banco de trabajo
    b.cbox((2.3, 0.85, 0.14), (-0.7, 0.75, 1.32), color=WOOD_L)
    for x in (-1.7, 0.3):
        b.cbox((0.16, 0.7, 0.85), (x, 0.75, 0.86), color=WOOD_D)
    b.cbox((0.8, 0.6, 0.5), (-0.95, 0.75, 0.95), color=ORANGE, ch=0.05)
    b.cbox((0.9, 0.08, 0.6), (-1.2, 1.32, 1.95), (0.15, 0, 0), DARK, "Metal")
    b.cbox((0.76, 0.05, 0.46), (-1.2, 1.27, 1.95), (0.15, 0, 0), CYAN, "Glow", 0.01)
    b.lathe([(0, 0.12), (0.2, 0.12), (0.2, 0)], 10, xf((-0.35, 0.7, 1.39)), COPPER, "Metal")
    b.cbox((0.3, 0.2, 0.24), (0.15, 0.6, 1.5), (0, 0, 0.4), STEEL, "Metal")
    b.cbox((0.5, 0.12, 0.08), (-1.55, 0.6, 1.43), (0, 0, 0.6), RED)
    # Herramientas colgadas
    for i, c in enumerate((ORANGE, STEEL, YELLOW, STEEL)):
        x = 0.05 + i * 0.27
        b.rod((x, 1.5, 1.75), (x, 1.5, 2.25), 0.035, 5, STEEL if i % 2 else WOOD_D, "Base")
        b.cbox((0.2, 0.07, 0.14), (x, 1.5, 2.3), color=c, ch=0.02)
    # Brazo de soldar, piezas y material
    b.lathe([(0.42, 0.42), (0.42, 0.62), (0.3, 0.7), (0, 0.7)], 12, xf((1.2, -0.75, 0)), DARK, "Metal")
    b.arm([(1.2, -0.75, 0.75), (1.35, -0.5, 1.75), (0.45, -0.75, 2.15), (0.1, -0.95, 1.45)], 0.14, ORANGE, tip=HOT)
    b.cbox((0.95, 0.8, 0.12), (-0.15, -1.05, 0.62), color=DARK, mat="Metal")
    b.lathe([(0, 0.32), (0.3, 0.3), (0.36, 0.0)], 12, xf((-0.15, -1.05, 0.68)), WHITE)
    b.ring(0.28, 0.4, 0.7, 0.8, 12, xf((-0.15, -1.05, 0)), ORANGE)
    b.crate((-1.6, -1.25, 0.42), 0.55, WOOD, 0.2)
    b.crate((-1.55, -0.65, 0.42), 0.42, ORANGE, -0.1)
    b.barrel((1.85, 0.35, 0.42), 0.22, 0.6, YELLOW)
    for i in range(3):
        b.rod((-1.9 + i * 0.05, -1.75, 0.55 + i * 0.12), (-0.7, -1.7, 0.55 + i * 0.12), 0.07, 6, [COPPER, STEEL, COPPER][i])
    b.lamp((0.0, 0.2, 3.35), 0.2, HOT, (PI, 0, 0))


def solar(b):
    """Girasol de placas: diez pétalos de células alrededor de un corazón encendido."""
    b.rdeck(1.55, CYAN, segs=12)
    b.lathe([(0.8, 0.42), (0.7, 0.75), (0.42, 0.95), (0.3, 1.2)], 12, style=lambda j, i: ((ORANGE, "Base") if j == 1 else (DARK, "Metal")))
    b.lathe([(0.22, 1.0), (0.17, 2.8)], 10, color=WHITE)
    for z in (1.35, 1.9, 2.45):
        b.ring(0.18, 0.27, z - 0.05, z + 0.05, 10, color=ORANGE)
    b.rod((0, 0.75, 0.8), (0, 0.35, 2.7), 0.06, 6, STEEL)
    b.rod((0, 0.68, 1.1), (0, 0.48, 2.1), 0.1, 6, DARK)
    b.crate((-0.95, -0.55, 0.42), 0.5, WHITE, 0.4, CYAN)
    b.cbox((0.5, 0.4, 0.8), (0.95, 0.35, 0.82), (0, 0, -0.35), ORANGE, ch=0.06)
    b.vent(xf((0.95, 0.35, 0.95), (0, 0, -0.35)) @ face("f", 0.2), 0.34, 0.4, 4)
    b.tube([(0.95, 0.1, 0.7), (0.6, -0.4, 0.55), (0.2, -0.35, 1.0), (0.1, -0.1, 1.6)], 0.045, 5, BLACK, bands=YELLOW)
    s = BKit(3)
    n = 10
    for k in range(n):
        a = k * TAU / n
        long = k % 2 == 0
        R0, R1 = 0.55, (2.08 if long else 1.86)

        def petal(u, v, h, a=a, R0=R0, R1=R1, lift=0.0 if long else -0.07):
            r = R0 + (R1 - R0) * v
            w = 0.5 * (0.42 + 0.95 * v - 0.62 * v ** 4) * 0.98
            z = lift + 0.32 * v * v + h
            return Vector((math.cos(a) * r - math.sin(a) * u * w, math.sin(a) * r + math.cos(a) * u * w, z))
        s.panel(petal, -1.0, 1.0, 0.0, 1.0, -0.09, 0.0, 2, 5, 0, ORANGE if long else WHITE)
        for i in range(2):
            for j in range(4):
                s.panel(petal, -0.86 + i * 0.88, -0.02 + i * 0.88, 0.05 + j * 0.225, 0.255 + j * 0.225, -0.02, 0.035, 1, 1, 0, CELL if (i + j + k) % 3 else CELL_L, "Metal")
        for j in range(3):
            s.panel(petal, -0.84, 0.84, 0.262 + j * 0.225, 0.277 + j * 0.225, 0.0, 0.03, 2, 1, 0, CYAN, "Glow")
        s.rod(polar(0.3, a, -0.25), polar(1.35, a, 0.0), 0.04, 5, STEEL)
    s.lathe([(0.35, -0.42), (0.6, -0.12), (0.62, 0.08), (0.5, 0.16)], 14, style=lambda j, i: ((ORANGE, "Base") if j == 2 else (DARK, "Metal")))
    s.lathe([(0.5, 0.14), (0.32, 0.28), (0, 0.34)], 14, color=AMBER, mat="Glow")
    b.add(s, xf((0, 0, 3.1), (0.5, 0.32, 0)))
    b.ico(0.26, 1, loc=(0, 0, 2.85), color=DARK, mat="Metal")


def lamp(b):
    b.lathe([(0.62, -1.1), (0.62, 0.16), (0.5, 0.28), (0.34, 0.5), (0.24, 0.62), (0, 0.62)], 8,
            style=lambda j, i: ((ROCK if i % 2 else mix(ROCK, GREY, 0.3), "Base") if j < 3 else (ORANGE, "Base")))
    b.lathe([(0.15, 0.55), (0.12, 1.2), (0.13, 1.8), (0.1, 2.75)], 7, style=lambda j, i: ((WOOD if (i + j) % 2 else WOOD_L), "Base"))
    for z in (0.95, 1.75, 2.6):
        b.ring(0.1, 0.18, z - 0.05, z + 0.05, 8, color=DARK, mat="Metal")
    b.tube([polar(0.19, t * 2.1, 0.6 + t * 0.42) for t in range(5)], 0.035, 5, LEAF, sub=5)
    for t in range(6):
        b.blade(0.16, 0.26, polar(0.2, t * 1.7, 0.8 + t * 0.3), (0.9, 0, t * 1.7), LEAF_L)
    # Farol grande con la savia luminosa
    b.lathe([(0.16, 2.72), (0.46, 2.82), (0.46, 2.94), (0.3, 3.0)], 8, style=lambda j, i: ((ORANGE, "Base") if j == 1 else (DARK, "Metal")))
    b.lathe([(0, 2.98), (0.24, 3.05), (0.34, 3.3), (0.22, 3.66), (0, 3.86)], 10, color=AMBER, mat="Glow")
    for k in range(6):
        a = k * TAU / 6
        b.tube([polar(0.4, a, 2.92), polar(0.5, a, 3.35), polar(0.38, a, 3.84)], 0.03, 5, DARK, "Metal", 3)
    b.lathe([(0.52, 3.78), (0.6, 3.84), (0.34, 4.05), (0.12, 4.2), (0.05, 4.5), (0, 4.5)], 8, style=lambda j, i: ((ORANGE if i % 2 else mix(ORANGE, BLACK, 0.15), "Base") if j < 3 else (DARK, "Metal")))
    # Dos farolillos colgando
    for sd in (-1, 1):
        b.tube([(0, 0, 2.3), (sd * 0.35, -0.1, 2.62), (sd * 0.72, -0.2, 2.5)], 0.035, 5, DARK, "Metal", 4)
        b.rod((sd * 0.72, -0.2, 2.5), (sd * 0.72, -0.2, 2.28), 0.015, 4, DARK)
        b.lathe([(0, 1.92), (0.12, 1.96), (0.15, 2.08), (0.1, 2.2), (0, 2.22)], 8, xf((sd * 0.72, -0.2, 0)), AMBER, "Glow")
        b.lathe([(0.17, 2.18), (0.06, 2.3), (0, 2.3)], 8, xf((sd * 0.72, -0.2, 0)), ORANGE)


def charger(b):
    b.rdeck(0.95, LIME, 0.3, 12, WHITE)
    b.ring(0.5, 0.62, 0.29, 0.36, 24, style=lambda j, i: ((LIME, "Glow") if i % 4 else (DARK, "Metal")))
    b.lathe([(0.34, 0.3), (0.3, 0.55), (0.12, 0.7), (0, 0.7)], 10, color=DARK, mat="Metal")
    b.lathe([(0, 0.66), (0.13, 0.72), (0.09, 1.5), (0.14, 2.2), (0, 2.3)], 8, color=LIME, mat="Glow")
    # Garras con bobinas
    for k in range(3):
        a = k * TAU / 3 + PI / 2
        b.tube([polar(0.8, a, 0.25), polar(1.0, a, 1.0), polar(0.92, a, 1.9), polar(0.42, a, 2.5)], 0.1, 7, WHITE, sub=5, bands=ORANGE)
        b.cbox((0.34, 0.36, 0.4), polar(0.84, a, 0.45), (0, 0, a), ORANGE, ch=0.06)
        for z, r in ((1.0, 0.97), (1.35, 0.98), (1.7, 0.95)):
            b.ring(0.1, 0.18, -0.05, 0.05, 8, xf(polar(r, a, z)), COPPER, "Metal")
        b.cbox((0.05, 0.16, 0.24), polar(1.03, a, 0.47), (0, 0, a), LIME, "Glow", 0.01)
        b.ico(0.11, 1, loc=polar(0.4, a, 2.5), color=DARK, mat="Metal")
    b.ring(0.32, 0.46, 2.45, 2.6, 16, style=lambda j, i: ((ORANGE if i % 4 < 2 else WHITE), "Base"))
    b.lathe([(0.14, 2.5), (0.2, 2.66), (0.05, 2.85), (0.03, 3.2), (0, 3.2)], 8, color=DARK, mat="Metal")
    b.ico(0.12, 1, loc=(0, 0, 3.26), color=LIME, mat="Glow")
    # Rayo: el símbolo de carga, mirando al frente
    m = face("f", 0.98, 0.95)
    b.cb(m, (0.56, 0.72, 0.1), color=DARK, mat="Metal", ch=0.06)
    b.poly(m, [(0.06, 0.3), (-0.17, -0.05), (-0.02, -0.05), (-0.08, -0.3), (0.17, 0.07), (0.02, 0.07)], 0.05, 0.1, YELLOW)
    b.rod((0, -0.98, 0.0), (0, -0.98, 0.65), 0.06, 6, STEEL)


def pylon(b):
    b.lathe([(0.5, -1.1), (0.5, 0.18), (0.4, 0.3), (0.2, 0.42), (0, 0.42)], 8, style=lambda j, i: ((ORANGE if i % 2 else WHITE, "Base") if j == 1 else (DARK, "Metal")))
    b.lathe([(0.15, 0.4), (0.12, 2.0)], 7, style=lambda j, i: ((WOOD if i % 2 else WOOD_L), "Base"))
    for z in (0.6, 1.3, 1.95):
        b.ring(0.1, 0.18, z - 0.05, z + 0.05, 8, color=DARK, mat="Metal")
    b.truss((0, 0, 1.9), (0, 0, 4.5), 0.26, 5, WHITE, 0.032, w2=0.16)
    # Crucetas con aisladores y bobinas
    for z, w in ((3.2, 0.85), (4.0, 0.62)):
        b.cbox((w * 2, 0.12, 0.12), (0, 0, z), color=ORANGE, ch=0.03)
        for sd in (-1, 1):
            b.rod((sd * w * 0.5, 0, z), (0, 0, z - 0.4), 0.03, 4, STEEL)
            x = sd * (w - 0.08)
            for i in range(3):
                b.lathe([(0.03, 0), (0.12, 0.02), (0.05, 0.09)], 8, xf((x, 0, z + 0.06 + i * 0.09)), hexcol("a8573a") if i % 2 else WHITE)
            b.ico(0.08, 1, loc=(x, 0, z + 0.4), color=CYAN, mat="Glow")
            b.tube([(x, 0, z + 0.36), (x * 0.95, -0.22, z - 0.1), (x * 0.55, -0.16, z - 0.55), (0.0, -0.1, z - 0.62)], 0.022, 4, BLACK, sub=4)
    for i in range(4):
        b.ring(0.1, 0.24 - i * 0.02, 4.5 + i * 0.1, 4.56 + i * 0.1, 10, color=COPPER, mat="Metal")
    b.ring(0.3, 0.4, 4.62, 4.72, 16, style=lambda j, i: ((CYAN, "Glow") if i % 4 else (DARK, "Metal")))
    b.lathe([(0.08, 4.5), (0.08, 4.95), (0.15, 5.05), (0, 5.25)], 8, style=lambda j, i: ((CYAN, "Glow") if j == 2 else (DARK, "Metal")))
    b.cbox((0.34, 0.2, 0.46), (0, -0.2, 1.35), color=WHITE, ch=0.04)
    b.cbox((0.2, 0.03, 0.12), (0, -0.31, 1.44), color=CYAN, mat="Glow", ch=0.01)


def battery(b):
    b.deck(2.7, 2.5, LIME)
    lv = (5, 4, 6)
    for k in range(3):
        x = -0.85 + k * 0.85
        y = 0.25 if k != 1 else 0.45
        m = xf((x, y, 0.42))
        b.lathe([(0.44, 0), (0.44, 0.3), (0.36, 0.38)], 14, m, style=lambda j, i: ((ORANGE, "Base") if j == 0 else (DARK, "Metal")))
        b.lathe([(0.27, 0.35), (0.27, 2.3)], 12, m, BLACK)
        for i in range(6):
            b.ring(0.26, 0.37, 0.42 + i * 0.31, 0.64 + i * 0.31, 14, m, LIME if i < lv[k] else hexcol("28423a"), "Glow" if i < lv[k] else "Metal")
        b.lathe([(0.36, 2.28), (0.44, 2.36), (0.44, 2.62), (0.3, 2.8), (0.14, 2.84), (0.14, 3.02), (0, 3.02)], 14, m,
                style=lambda j, i: ((WHITE, "Base") if j in (1, 2) else ((COPPER, "Metal") if j > 3 else (DARK, "Metal"))))
        for q in range(4):
            a = q * TAU / 4 + PI / 4
            b.rod(m @ polar(0.42, a, 0.25), m @ polar(0.42, a, 2.4), 0.04, 5, WHITE, "Base")
    # Barras de cobre y aisladores
    b.tube([(-0.85, 0.25, 3.4), (-0.4, 0.35, 3.55), (0, 0.45, 3.4)], 0.06, 6, COPPER, "Metal")
    b.tube([(0, 0.45, 3.4), (0.45, 0.35, 3.55), (0.85, 0.25, 3.4)], 0.06, 6, COPPER, "Metal")
    b.cbox((2.4, 0.16, 0.2), (0, 0.9, 2.1), color=ORANGE)
    for x in (-1.1, 1.1):
        b.cbox((0.16, 0.16, 2.2), (x, 0.95, 1.5), color=DARK, mat="Metal")
    # Radiador, cuadro de mandos y medidor grande
    for i in range(6):
        b.cbox((0.05, 0.5, 1.0), (-0.85 + i * 0.12, -0.72, 0.95), color=GREY, ch=0.012)
    b.cbox((0.8, 0.12, 0.12), (-0.55, -0.72, 1.5), color=ORANGE)
    b.console((0.65, -0.75, 0.42), 0, GREEN, 0.7)
    b.tube([(1.15, 0.2, 0.6), (1.35, -0.4, 0.5), (1.5, -0.9, 0.2), (1.7, -1.0, -0.3)], 0.07, 6, BLACK, bands=YELLOW)
    b.tube([(-0.3, -0.5, 1.4), (-0.1, -0.2, 1.8), (0, 0.1, 1.3)], 0.04, 5, RED)
    b.whip((-1.1, 0.95, 2.6), 0.9, light=LIME)


# ----------------------------------------------------------------------------
# Producción en Fronda
# ----------------------------------------------------------------------------
def refinery(b):
    b.deck(4.3, 3.9, AMBER)
    # Horno
    m = xf((-0.95, 0.35, 0.42))
    b.lathe([(1.12, 0), (1.12, 0.35), (1.0, 0.45), (1.0, 1.1), (1.0, 1.3), (0.95, 2.4), (0.7, 2.95), (0.45, 3.1)], 16, m,
            style=lambda j, i: ((DARK, "Metal") if j in (0, 6) else ((AMBER, "Glow") if j == 3 and i % 2 else ((ORANGE, "Base") if j in (1, 5) else (WHITE if i % 4 else GREY, "Base")))))
    for z in (0.42, 1.12, 1.3, 2.4):
        b.ring(0.98, 1.12, z - 0.05, z + 0.05, 16, m, DARK, "Metal")
    b.vent(xf((-0.95, 0.35, 0.95)) @ face("f", 1.1), 0.75, 0.55, 3, DARK, EMBER)
    b.stack((-0.95, 0.35, 3.45), 0.42, 2.7, GREY, EMBER, 0.32)
    b.rail([(-0.95 + math.cos(k * TAU / 10) * 1.05, 0.35 + math.sin(k * TAU / 10) * 1.05, 2.9) for k in range(11)], 0.4, YELLOW, 1)
    b.ladder((-1.75, -0.45, 0.45), (-1.6, -0.32, 2.95))
    # Columna de destilación
    q = xf((0.75, 1.15, 0.42))
    b.lathe([(0.55, 0), (0.55, 0.3), (0.42, 0.4), (0.42, 4.2), (0.3, 4.5), (0.12, 4.6), (0.1, 4.95), (0, 4.95)], 12, q,
            style=lambda j, i: ((DARK, "Metal") if j < 2 else (WHITE, "Base")))
    for i in range(5):
        b.ring(0.4, 0.54, 0.75 + i * 0.75, 0.9 + i * 0.75, 12, q, ORANGE if i % 2 == 0 else STEEL, "Base" if i % 2 == 0 else "Metal")
        b.cb(q @ xf((0, 0, 1.15 + i * 0.7)) @ face("f", 0.42), (0.2, 0.26, 0.06), color=AMBER, mat="Glow", ch=0.02)
    b.ico(0.12, 1, loc=(0.75, 1.15, 5.42), color=RED, mat="Glow")
    for z0, z1, r in ((3.0, 4.1, 0.1), (2.2, 2.5, 0.12), (1.3, 1.2, 0.1)):
        b.tube([(-0.2, 0.75, z0), (0.1, 1.0, z0 + 0.25), (0.4, 1.1, z1)], r, 7, COPPER, "Metal")
    b.tank((1.6, 1.15, 0.42), 0.38, 1.9, WHITE, ORANGE, AMBER)
    b.tube([(1.6, 1.15, 2.3), (1.6, 1.15, 2.7), (1.2, 1.15, 2.85)], 0.07, 6, STEEL, "Metal")
    # Cinta que sube el mineral a la tolva
    a, z = Vector((1.75, -1.35, 0.75)), Vector((-0.35, -0.55, 2.85))
    d = z - a
    n = 9
    rz = math.atan2(d.y, d.x)
    pitch = -math.atan2(d.z, math.hypot(d.x, d.y))
    c = a.lerp(z, 0.5)
    b.cbox((d.length, 0.62, 0.14), c, (0, pitch, rz), DARK, "Metal")
    side = Vector((-math.sin(rz), math.cos(rz), 0))
    for sd in (-1, 1):
        b.cbox((d.length + 0.1, 0.08, 0.26), c + side * 0.34 * sd, (0, pitch, rz), ORANGE, ch=0.02)
    for i in range(n):
        p = a.lerp(z, (i + 0.5) / n) + Vector((0, 0, 0.16))
        b.cbox((0.05, 0.5, 0.07), p - Vector((0.1, 0, 0.05)), (0, pitch, rz), GREY, ch=0.01)
        b.ico(b.rng.uniform(0.11, 0.18), 1, loc=p + side * b.rng.uniform(-0.12, 0.12), color=[hexcol("a5abb5"), COPPER, ROCK][i % 3], noise=0.2)
    for t in (0.35, 0.8):
        p = a.lerp(z, t)
        b.rod(p, (p.x, p.y, 0.42), 0.06, 5, YELLOW, "Base")
    b.lathe([(0.3, 2.35), (0.62, 2.95), (0.62, 3.08), (0.54, 3.08), (0.25, 2.5)], 4, xf((-0.5, -0.45, 0), (0, 0, PI / 4)), ORANGE)
    # Cabina de control y lingotes
    b.house(1.15, 0.95, 1.25, nx=2, ny=2, nz=1, cx=1.45, cy=0.0, posts=DARK)
    b.window(xf((1.45, 0, 1.15)) @ face("f", 0.56), 0.7, 0.4, AMBER)
    b.window(xf((1.45, 0, 1.15)) @ face("r", 0.68), 0.5, 0.4, AMBER, 0)
    b.cbox((1.35, 1.15, 0.14), (1.45, 0, 1.76), color=ORANGE, ch=0.05)
    b.whip((1.8, 0.35, 1.8), 0.9)
    for i in range(5):
        b.cbox((0.42, 0.18, 0.14), (-1.55 + (i % 3) * 0.05, -1.45 + (i % 3) * 0.22 + (0.1 if i > 2 else 0), 0.5 + 0.15 * (i // 3)), color=HOT if i == 4 else CHROME, mat="Glow" if i == 4 else "Metal", ch=0.04)
    b.barrel((-0.7, -1.5, 0.42), 0.22, 0.55, ORANGE)


def harvester(b):
    b.deck(3.1, 3.1, LIME, rim=LEAF)
    b.house(1.7, 1.6, 1.5, nx=2, ny=2, nz=2, col=lambda i, j: LEAF if j == 0 else WHITE, cy=0.45, cx=-0.35, posts=ORANGE)
    b.window(xf((-0.35, 0.45, 1.5)) @ face("f", 0.88), 1.0, 0.36, LIME, 2)
    b.vent(xf((-0.35, 0.45, 1.15)) @ face("r", 0.94), 0.8, 0.8)
    b.cbox((1.95, 1.85, 0.18), (-0.35, 0.45, 2.0), color=ORANGE, ch=0.07)
    b.lathe([(0.62, 2.08), (0.55, 2.3), (0.3, 2.42), (0.24, 3.2), (0.32, 3.3), (0.32, 3.5), (0, 3.5)], 12, xf((-0.35, 0.45, 0)),
            style=lambda j, i: ((LIME, "Glow") if j == 4 and i % 2 else ((DARK, "Metal") if j != 1 else (WHITE, "Base"))))
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.rod((-0.35 + math.cos(a) * 0.6, 0.45 + math.sin(a) * 0.6, 2.1), (-0.35 + math.cos(a) * 0.2, 0.45 + math.sin(a) * 0.2, 3.1), 0.05, 5, YELLOW, "Base")
    # Dos brazos que cosechan
    b.arm([(0.75, -0.3, 1.0), (1.35, -0.9, 2.1), (1.15, -1.55, 1.7), (0.8, -1.65, 1.05)], 0.14, ORANGE)
    b.arm([(-1.1, -0.3, 1.0), (-1.55, -0.85, 1.95), (-1.35, -1.5, 1.5), (-1.05, -1.6, 0.95)], 0.13, WHITE)
    # Pila de troncos y cesto con fibra
    for i, (x, z) in enumerate(((0, 0), (0.36, 0), (0.18, 0.31))):
        m = xf((0.95 + x * 0.9, 0.55, 0.62 + z), (PI / 2, 0, 0))
        b.lathe([(0, -0.75), (0.17, -0.75), (0.17, 0.75), (0, 0.75)], 8, m, style=lambda j, i: ((WOOD_L if j != 1 else (WOOD_D if i % 2 else WOOD)), "Base"))
    for y in (0.0, 1.1):
        for x in (0.7, 1.5):
            b.cbox((0.09, 0.09, 1.0), (x, y, 0.9), color=ORANGE, ch=0.02)
    b.lathe([(0.3, 0.42), (0.42, 0.95), (0.36, 0.95), (0.3, 0.8), (0, 0.8)], 10, xf((-0.2, -1.05, 0)), WOOD_L)
    b.plant((-0.2, -1.05, 0.78), 0.6, LEAF_L, 8)
    b.tube([(-1.1, 1.2, 0.9), (-1.45, 1.3, 0.8), (-1.5, 1.35, 0.4)], 0.07, 6, BLACK)
    b.whip((-1.0, 1.1, 2.1), 1.1, light=LIME)


def harvester_spin(b):
    b.lathe([(0.34, -0.12), (0.4, 0.0), (0.4, 0.14), (0.2, 0.32), (0, 0.38)], 12, style=lambda j, i: ((ORANGE, "Base") if j > 1 else (DARK, "Metal")))
    for k in range(4):
        a = k * TAU / 4

        def bl(u, v, h, a=a):
            w = 0.24 - 0.1 * u / 1.7
            return Vector((math.cos(a) * u - math.sin(a) * v * w, math.sin(a) * u + math.cos(a) * v * w, 0.04 + 0.16 * v * (1 - u / 2.6) + h))
        b.panel(bl, 0.35, 1.45, -1, 1, 0, 0.05, 3, 2, 0, WHITE)
        b.panel(bl, 1.45, 1.8, -1, 1, 0, 0.06, 1, 2, 0, ORANGE)
        for i in range(4):
            b.cbox((0.12, 0.12, 0.05), polar(0.65 + i * 0.3, a + 0.17 / (0.65 + i * 0.3), 0.17), (0, 0, a + PI / 4), STEEL, "Metal", 0.01)


def extractor(b):
    b.deck(3.1, 3.1, AMBER, rim=YELLOW)
    b.hazard((-1.2, -1.3, 0.47), (0.9, -1.3, 0.47), 0.18, 0.06, 9)
    b.hazard((1.3, -1.2, 0.47), (1.3, 1.2, 0.47), 0.18, 0.06, 9)
    # Torre de perforación
    top = Vector((-0.1, 0.1, 5.1))
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.rod((sx * 1.15 - 0.1, sy * 1.15 + 0.1, 0.4), (sx * 0.38 - 0.1, sy * 0.38 + 0.1, 5.1), 0.085, 6, YELLOW, "Base")
            b.cbox((0.36, 0.36, 0.3), (sx * 1.15 - 0.1, sy * 1.15 + 0.1, 0.52), color=DARK, mat="Metal")
    lv = [0.42 + 4.68 * t for t in (0.0, 0.24, 0.46, 0.66, 0.84, 1.0)]
    for i in range(5):
        r0, r1 = 1.15 - 0.77 * (lv[i] - 0.42) / 4.68, 1.15 - 0.77 * (lv[i + 1] - 0.42) / 4.68
        c0 = [Vector((x * r0 - 0.1, y * r0 + 0.1, lv[i])) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        c1 = [Vector((x * r1 - 0.1, y * r1 + 0.1, lv[i + 1])) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for k in range(4):
            if i or k in (2, 3):
                if k in (2, 3) or i % 2:
                    b.rod(c0[k], c1[(k + 1) % 4], 0.045, 4, WHITE, "Base")
                if k in (2, 3) or i % 2 == 0:
                    b.rod(c0[(k + 1) % 4], c1[k], 0.045, 4, WHITE, "Base")
            b.rod(c1[k], c1[(k + 1) % 4], 0.055, 4, YELLOW, "Base")
    # Cabezal, motor y polea
    b.cbox((1.15, 1.15, 0.2), top, color=DARK, mat="Metal")
    b.cbox((0.7, 0.55, 0.55), top + Vector((0, 0, 0.36)), color=ORANGE, ch=0.08)
    b.lathe([(0.26, -0.12), (0.26, 0.12), (0, 0.12)], 14, xf(top + Vector((0, -0.36, 0.42)), (PI / 2, 0, 0)), STEEL, "Metal")
    b.ico(0.13, 1, loc=top + Vector((0, 0, 0.8)), color=RED, mat="Glow")
    b.cbox((0.8, 0.8, 0.6), (-0.1, 0.1, 3.45), color=WHITE, ch=0.1)
    b.cbox((0.5, 0.05, 0.2), (-0.1, -0.32, 3.45), color=AMBER, mat="Glow", ch=0.01)
    for sd in (-1, 1):
        b.rod((-0.1 + sd * 0.26, 0.1, 3.7), (-0.1 + sd * 0.26, 0.1, 5.0), 0.05, 6, CHROME)
    b.tube([(0.3, 0.3, 3.5), (0.9, 0.5, 3.0), (1.05, 0.75, 1.7), (1.0, 0.95, 1.2)], 0.07, 6, BLACK, bands=ORANGE)
    # Boca del pozo con brillo y roca levantada
    b.lathe([(0.75, 0.42), (0.7, 0.62), (0.45, 0.62), (0.4, 0.46), (0, 0.46)], 12, xf((-0.1, 0.1, 0)), style=lambda j, i: ((AMBER, "Glow") if j == 3 else ((YELLOW if i % 2 else BLACK, "Base") if j == 0 else (DARK, "Metal"))))
    for k in range(7):
        a = k * TAU / 7
        b.ico(0.17, 1, loc=(-0.1 + math.cos(a) * 0.95, 0.1 + math.sin(a) * 0.95, 0.5), color=[ROCK, COPPER, hexcol("a5abb5")][k % 3], noise=0.22)
    # Bomba y vagoneta con mineral
    b.cbox((0.7, 0.62, 0.7), (1.02, 1.0, 0.78), color=ORANGE, ch=0.07)
    b.vent(xf((1.02, 1.0, 0.8)) @ face("f", 0.32), 0.5, 0.45, 4)
    b.cbox((0.85, 0.62, 0.4), (0.95, -0.75, 0.85), color=WHITE, ch=0.06)
    b.cbox((0.7, 0.48, 0.05), (0.95, -0.75, 1.05), color=BLACK)
    for i in range(6):
        b.ico(0.15, 1, loc=(0.72 + (i % 3) * 0.22, -0.86 + (i // 3) * 0.2, 1.08), color=[COPPER, hexcol("a5abb5"), hexcol("3fb59a")][i % 3], noise=0.2)
    for x in (0.7, 1.2):
        for y in (-1.05, -0.45):
            b.lathe([(0, -0.05), (0.15, -0.05), (0.15, 0.05), (0, 0.05)], 10, xf((x, y, 0.57), (PI / 2, 0, 0)), DARK, "Metal")


def auger(b, steel, edge, tip):
    """Barrena helicoidal (origen arriba, gira sobre Z)."""
    b.rod((0, 0, 0.1), (0, 0, -2.35), 0.1, 8, steel)
    turns, n = 4.0, 44

    def screw(u, v, h):
        t = v
        r = 0.09 + u * (0.4 - 0.12 * max(0.0, t - 0.7) / 0.3)
        a = t * turns * TAU
        return polar(r, a, -0.45 - t * 1.85 + h)
    b.panel(screw, 0, 1, 0, 1, -0.03, 0.03, 1, n, 0, steel, "Metal")
    b.panel(screw, 0.88, 1.06, 0, 1, -0.045, 0.045, 1, n, 0, edge)
    b.lathe([(0.16, -2.25), (0.24, -2.4), (0, -2.85)], 8, color=tip, mat="Metal")
    b.ring(0.08, 0.3, -0.35, -0.1, 12, style=lambda j, i: ((edge if i % 4 < 2 else BLACK), "Base"))


def extractor_spin(b):
    auger(b, STEEL, YELLOW, COPPER)


def greenhouse(b):
    b.rdeck(2.45, PINK, rim=LEAF)
    R, z0 = 2.2, 0.5

    def dome(a, t, h):
        return Vector((0, 0, z0)) + Vector((math.cos(a) * math.cos(t), math.sin(a) * math.cos(t), math.sin(t) * 1.3)) * (R + h)
    n = 12
    b.ring(R - 0.12, R + 0.1, 0.42, 0.85, 24, style=lambda j, i: ((WHITE if i % 4 else ORANGE), "Base"))
    front = (8, 9, 10)          # gajos abiertos hacia la cámara
    for k in range(n):
        a = k * TAU / n
        b.panel(dome, a - 0.03, a + 0.03, 0.12, 1.32, -0.08, 0.06, 1, 8, 0, WHITE)
        if k in front:
            continue
        for j, (t0, t1) in enumerate(((0.14, 0.45), (0.47, 0.78), (0.8, 1.1))):
            if j == 2 and k in (0, 7, 11, 5):
                continue
            if j == 1 and k in (11, 7):
                continue
            b.panel(dome, a + 0.04, a + TAU / n - 0.04, t0, t1, -0.02, 0.03, 2, 2, 0, TEAL if (k + j) % 3 else ICE, "Metal")
    for t in (0.46, 0.79, 1.12):
        b.panel(dome, 0, TAU, t - 0.018, t + 0.018, -0.06, 0.06, 36, 1, 0, ORANGE if t > 1 else WHITE)
    b.lathe([(0.75, 3.2), (0.6, 3.42), (0.3, 3.52), (0.12, 3.85), (0, 3.85)], 12, style=lambda j, i: ((ORANGE, "Base") if j < 2 else (DARK, "Metal")))
    b.ring(0.5, 0.62, 3.0, 3.1, 16, color=PINK, mat="Glow")
    # Paneles del techo levantados para ventilar, con la bisagra arriba
    for k in (0, 5, 7, 11):
        a = k * TAU / n

        def flap(u, v, h, a=a):
            return dome(a + 0.06 + u * (TAU / n - 0.12), 0.8 + v * 0.29, 0.06 + (1 - v) * 0.62 + h)
        b.panel(flap, 0, 1, 0, 1, 0, 0.05, 2, 2, 0, TEAL if k % 2 else ICE_D)
        b.panel(flap, 0, 1, -0.06, 0.06, -0.02, 0.09, 2, 1, 0, ORANGE)
        b.rod(dome(a + TAU / n * 0.5, 0.82, 0.0), flap(0.5, 0.05, 0), 0.03, 4, DARK)
    # Bancales
    for k, (x, y, rz) in enumerate(((-1.05, 0.3, 0.3), (0.95, 0.65, -0.5), (-0.35, 1.35, 0.1), (0.95, -0.7, 0.5), (-1.0, -0.8, -0.4))):
        m = xf((x, y, 0.42), (0, 0, rz))
        b.cb(m, (1.05, 0.62, 0.36), (0, 0, 0.18), color=WOOD, ch=0.04)
        b.cb(m, (0.92, 0.5, 0.06), (0, 0, 0.36), color=SOIL, ch=0.01)
        for i in range(3):
            p = m @ Vector((-0.33 + i * 0.33, 0, 0.38))
            if k % 2:
                b.plant(p, 0.72, LEAF_D, 6, PINK if i % 2 == 0 else None)
            else:
                b.plant(p, 0.85, LEAF, 7, AMBER if i == 1 else None)
    # Árbol central con frutos de luz
    b.tube([(0, 0.05, 0.4), (0.08, 0.0, 1.0), (-0.05, 0.05, 1.7)], 0.1, 7, WOOD_D)
    for x, y, z, r, c in ((0, 0, 2.05, 0.55, LEAF), (0.42, -0.1, 1.75, 0.36, LEAF_L), (-0.4, 0.15, 1.8, 0.4, LEAF_D), (0.05, -0.3, 2.45, 0.34, LEAF_L)):
        b.ico(r, 1, loc=(x, y, z), color=c, noise=0.14, jit=0.04)
    for k in range(7):
        a = k * 2.4
        b.ico(0.09, 1, loc=polar(0.55, a, 1.75 + (k % 3) * 0.3), color=PINK if k % 2 else AMBER, mat="Glow")
    # Agua y herramientas fuera
    b.tank((1.9, 1.15, 0.42), 0.34, 1.35, ICE_D, WHITE, CYAN)
    b.tube([(1.9, 1.15, 1.75), (1.8, 1.0, 2.1), (1.5, 0.8, 2.1)], 0.05, 5, STEEL, "Metal")
    b.crate((1.35, -1.75, 0.42), 0.42, WOOD_L, 0.4)
    b.plant((1.35, -1.75, 0.82), 0.5, LEAF_L, 6, AMBER)


def radar(b):
    b.rdeck(1.7, RED, segs=16)
    b.lathe([(1.15, 0.42), (1.15, 0.75), (1.0, 0.88), (0.9, 1.75), (1.0, 1.85), (1.0, 2.05), (0.6, 2.2), (0.5, 2.45), (0, 2.45)], 8,
            style=lambda j, i: ((DARK, "Metal") if j in (0, 3, 6) else ((ORANGE, "Base") if j == 4 else (WHITE if i % 2 else GREY, "Base"))))
    for k in range(4):
        a = k * TAU / 4 + PI / 8
        q = xf(rot=(0, 0, a)) @ face("f", 0.9, 1.32)
        if k % 2:
            b.vent(q, 0.5, 0.5)
        else:
            b.window(q, 0.46, 0.36, CYAN, 1)
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.rod(polar(1.45, a, 0.45), polar(0.85, a, 1.95), 0.08, 6, ORANGE, "Base")
        b.cbox((0.32, 0.3, 0.22), polar(1.45, a, 0.52), (0, 0, a), DARK, "Metal")
    # Pantalla de barrido al frente
    m = xf(rot=(0, 0, 0.0)) @ face("f", 1.42, 1.0)
    b.lathe([(0, 0.05), (0.42, 0.05), (0.5, 0.1), (0.5, -0.04)], 20, m, style=lambda j, i: ((hexcol("0c5a40"), "Glow") if j == 0 else (DARK, "Metal")))
    for r in (0.16, 0.3):
        b.ring(r - 0.012, r + 0.012, 0.05, 0.075, 20, m, GREEN, "Glow")
    b.cb(m, (0.4, 0.03, 0.03), (0.17, 0.1, 0.07), (0, 0, 0.55), LIME, "Glow", 0.005)
    b.ico(0.045, 1, loc=m @ Vector((-0.2, 0.14, 0.08)), color=AMBER, mat="Glow")
    b.rod((0, -1.38, 0.3), (0, -1.38, 0.6), 0.08, 6, STEEL)
    b.whip((-0.75, 0.6, 2.05), 1.7, (-0.08, 0.05))
    b.crate((1.2, 0.7, 0.42), 0.42, WHITE, 0.3, AMBER)
    b.tube([(-0.9, -0.5, 0.9), (-1.3, -0.75, 0.6), (-1.6, -1.0, 0.45), (-1.9, -1.2, -0.2)], 0.07, 6, BLACK, bands=ORANGE)


def radar_spin(b):
    # Reflector curvo ancho, con costillas por detrás y brazo del foco; origen en el eje
    b.lathe([(0.42, 0), (0.42, 0.2), (0.24, 0.3), (0.2, 0.85), (0, 0.85)], 12, style=lambda j, i: ((ORANGE, "Base") if j == 0 else (DARK, "Metal")))

    def ref(u, v, h):
        # u: -1..1 a lo ancho (X), v: -1..1 a lo alto; cóncavo hacia -Y
        return Vector((u * 1.95, 0.62 - 0.62 * u * u - 0.22 * v * v + h, 1.5 + v * (0.95 - 0.28 * u * u) + 0.18 * v))
    for i in range(6):
        for j in range(3):
            u0, v0 = -1 + i / 3, -1 + j * 2 / 3
            b.panel(ref, u0, u0 + 1 / 3, v0, v0 + 2 / 3, 0, 0.07, 2, 2, 0.012, ORANGE if i in (0, 5) else (GREY if (i + j) % 4 == 0 else WHITE), jit=0.015)
    for i in range(7):
        u = -1 + i / 3
        b.panel(ref, u - 0.018, u + 0.018, -1.02, 1.02, 0.07, 0.22, 1, 4, 0, DARK, "Metal")
    for v in (-0.6, 0.6):
        b.panel(ref, -1.0, 1.0, v - 0.05, v + 0.05, 0.1, 0.2, 10, 1, 0, ORANGE)
    for u in (-1.0, 1.0):
        b.ico(0.1, 1, loc=ref(u, 0, 0), color=RED, mat="Glow")
    b.rod((0, 0.7, 0.75), (0, 0.72, 1.6), 0.12, 6, DARK)
    b.tube([(0, 0.1, 0.55), (0, -0.7, 0.5), (0, -1.15, 1.0), (0, -1.05, 1.45)], 0.07, 6, ORANGE, sub=5)
    b.cbox((0.5, 0.3, 0.34), (0, -1.0, 1.52), (0.1, 0, 0), WHITE, ch=0.06)
    b.cbox((0.36, 0.05, 0.2), (0, -0.83, 1.52), (0.1, 0, 0), CYAN, "Glow", 0.01)
    b.cbox((0.6, 0.45, 0.4), (0, 0.55, 0.45), color=WHITE, ch=0.07)


def garage(b):
    b.deck(5.4, 5.2, CYAN)
    R = 2.35
    cy = 0.35

    def vault(y, a, h):
        return Vector((math.cos(a) * (R + h) * 1.02, cy + y, 0.55 + math.sin(a) * (R + h) * 1.28))
    ny, na = 4, 7
    L = 1.95
    for i in range(ny):
        for j in range(na):
            y0, a0 = -L + i * 2 * L / ny, 0.0 + j * PI / na
            if (i, j) in ((0, 4), (2, 2)):
                # Claraboya
                b.panel(vault, y0 + 0.1, y0 + 2 * L / ny - 0.1, a0 + 0.05, a0 + PI / na - 0.05, 0, 0.05, 1, 2, 0, CYAN, "Glow")
                for q in (0.33, 0.66):
                    b.panel(vault, y0 + 0.05, y0 + 2 * L / ny - 0.05, a0 + PI / na * q - 0.012, a0 + PI / na * q + 0.012, 0.02, 0.12, 1, 1, 0, DARK, "Metal")
                continue
            b.panel(vault, y0, y0 + 2 * L / ny, a0, a0 + PI / na, 0, 0.12, 3, 2, 0.008, ORANGE if i == 1 else (GREY if (i + j) % 4 == 3 else WHITE), jit=0.015)
    for i in range(ny + 1):
        y = -L + i * 2 * L / ny
        b.panel(vault, y - 0.08, y + 0.08, 0.0, PI, 0.08 if 0 < i < ny else -0.18, 0.24, 1, 16, 0, DARK if 0 < i < ny else ORANGE, "Metal" if 0 < i < ny else "Base")
    b.panel(vault, -L + 0.02, -L + 0.1, 0.05, PI - 0.05, -0.12, -0.06, 1, 16, 0, CYAN, "Glow")
    # Fondo cerrado
    for i in range(7):
        x = -2.0 + i * 0.67
        h = 0.55 + math.sqrt(max(0.05, 1 - (x / (R * 1.02)) ** 2)) * R * 1.28 - 0.1
        b.cbox((0.64, 0.16, h - 0.45), (x, cy + L - 0.12, 0.45 + (h - 0.45) / 2), color=WHITE if i % 2 else GREY, ch=0.03)
    # Interior: plataforma elevadora con anillo de levitación, herramientas y luces
    b.lathe([(1.35, 0.42), (1.35, 0.6), (1.2, 0.68), (0, 0.68)], 24, xf((0, -0.6, 0)), style=lambda j, i: ((YELLOW if i % 2 else BLACK, "Base") if j == 0 else (DARK, "Metal")))
    b.ring(0.75, 0.95, 0.67, 0.74, 24, xf((0, -0.6, 0)), CYAN, "Glow")
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.cbox((0.5, 0.2, 0.12), (math.cos(a) * 0.5, -0.6 + math.sin(a) * 0.5, 0.72), (0, 0, a), ORANGE, ch=0.03)
    b.cbox((1.0, 0.5, 1.3), (-1.55, 1.6, 1.05), color=ORANGE, ch=0.06)
    for i in range(3):
        b.cbox((0.86, 0.05, 0.3), (-1.55, 1.34, 0.72 + i * 0.36), color=WHITE, ch=0.02)
    b.console((1.35, 1.5, 0.42), -0.3)
    b.arm([(1.75, 0.2, 0.55), (1.75, -0.2, 1.6), (1.05, -0.5, 2.0), (0.75, -0.6, 1.4)], 0.13, ORANGE, tip=HOT)
    # Entrada: rampa, franjas y luces de pista
    b.cbox((2.6, 0.9, 0.12), (0, -2.85, 0.24), (0.32, 0, 0), DARK, "Metal")
    for sd in (-1, 1):
        b.hazard((sd * 1.45, -2.5, 0.48), (sd * 1.45, -1.5, 0.48), 0.2, 0.08, 6)
        b.cbox((0.4, 0.4, 1.0), (sd * 2.3, -2.2, 0.9), color=ORANGE, ch=0.08)
        b.lamp((sd * 2.3, -2.42, 1.15), 0.13, HOT, (PI / 2, 0, 0))
        b.cbox((0.3, 0.3, 0.12), (sd * 2.3, -2.2, 1.46), color=CYAN, mat="Glow", ch=0.03)
    # Extractores y antena sobre la bóveda
    for y in (-0.6, 0.9):
        m = xf((0.0, cy + y, 3.6))
        b.lathe([(0.42, -0.1), (0.42, 0.22), (0.34, 0.22), (0.3, 0.05), (0, 0.05)], 12, m, style=lambda j, i: ((WHITE, "Base") if j == 0 else (DARK, "Metal")))
        for k in range(5):
            b.cb(m, (0.3, 0.1, 0.03), polar(0.16, k * TAU / 5, 0.14), (0.4, 0, k * TAU / 5), STEEL, "Metal", 0.005)
    b.whip((1.0, 2.0, 3.1), 1.5)
    b.tank((2.35, 1.6, 0.42), 0.3, 1.6, WHITE, ORANGE, CYAN)
    b.barrel((-2.35, -1.35, 0.42), 0.22, 0.58, RED)
    b.barrel((-2.35, -0.85, 0.42), 0.22, 0.58, YELLOW)


def tower(b, x, y, h, color=YELLOW, w=0.7, accent=RED):
    b.cbox((w + 0.5, w + 0.5, 0.55), (x, y, 0.6), color=DARK, mat="Metal", ch=0.08)
    b.cbox((w + 0.25, w + 0.25, 0.2), (x, y, 0.95), color=ORANGE, ch=0.05)
    b.truss((x, y, 1.0), (x, y, h), w, max(5, int(h / 0.95)), color, 0.06)
    b.cbox((w + 0.3, w + 0.3, 0.24), (x, y, h), color=DARK, mat="Metal", ch=0.05)
    b.ico(0.13, 1, loc=(x, y, h + 0.3), color=accent, mat="Glow")


def drydock(b):
    b.deck(9.6, 7.8, AMBER, tiles=(8, 6), rim=YELLOW)
    H = 7.4
    for sx in (-1, 1):
        for sy in (-1, 1):
            tower(b, sx * 4.2, sy * 3.3, H)
        b.ladder((sx * 4.2 + 0.0, -3.85, 0.5), (sx * 4.2, -3.8, H), 0.4, ORANGE)
    # Carriles y puente grúa
    for sy in (-1, 1):
        b.truss((-4.3, sy * 3.3, H + 0.35), (4.3, sy * 3.3, H + 0.35), 0.5, 11, YELLOW, 0.05)
        b.cbox((9.0, 0.24, 0.14), (0, sy * 3.3, H + 0.72), color=DARK, mat="Metal")
    bx = -1.6
    for q in (-0.45, 0.45):
        b.truss((bx + q, -3.4, H + 1.05), (bx + q, 3.4, H + 1.05), 0.36, 9, ORANGE, 0.045)
    for sy in (-1, 1):
        b.cbox((1.7, 0.5, 0.42), (bx, sy * 3.3, H + 0.95), color=WHITE, ch=0.08)
        b.hazard((bx - 0.8, sy * 3.3 - 0.27 * sy, H + 0.95), (bx + 0.8, sy * 3.3 - 0.27 * sy, H + 0.95), 0.05, 0.2, 6)
    b.cbox((1.3, 0.95, 0.5), (bx, -0.7, H + 1.45), color=ORANGE, ch=0.1)
    b.cbox((0.7, 0.6, 0.5), (bx, -1.35, H + 0.75), color=WHITE, ch=0.08)
    b.window(xf((bx, -1.35, H + 0.75)) @ face("f", 0.31), 0.45, 0.26, CYAN, 0)
    for q in (-0.16, 0.16):
        b.rod((bx + q, -0.7, H + 1.3), (bx + q, -0.7, 5.2), 0.025, 4, BLACK)
    b.cbox((0.6, 0.36, 0.4), (bx, -0.7, 5.05), color=YELLOW, ch=0.07)
    b.tube([(bx, -0.7, 4.85), (bx + 0.05, -0.7, 4.55), (bx + 0.3, -0.7, 4.35), (bx + 0.25, -0.7, 4.7)], 0.07, 6, STEEL, "Metal", 4)
    # Cuna donde se posa la nave
    for x in (-2.4, 0.0, 2.4):
        def cradle(u, v, h, x=x):
            a = PI + 0.35 + u * (PI - 0.7)
            return Vector((x + v * 0.18, math.cos(a) * (1.75 + h), 2.35 + math.sin(a) * (1.55 + h)))
        b.panel(cradle, 0, 1, -1, 1, 0, 0.22, 12, 1, 0, ORANGE)
        b.panel(cradle, 0.03, 0.97, -0.7, 0.7, -0.09, 0.0, 12, 1, 0, RUBBER)
        for sy in (-1, 1):
            b.rod((x, sy * 1.55, 1.75), (x, sy * 2.0, 0.45), 0.13, 7, DARK)
            b.rod((x, sy * 0.7, 0.95), (x, sy * 0.9, 0.45), 0.13, 7, STEEL)
    b.cbox((6.6, 0.4, 0.16), (0, 0, 0.6), color=DARK, mat="Metal")
    # Pista pintada y luces
    b.hazard((-3.4, -2.35, 0.47), (3.4, -2.35, 0.47), 0.26, 0.05, 18)
    b.hazard((-3.4, 2.35, 0.47), (3.4, 2.35, 0.47), 0.26, 0.05, 18)
    for i in range(7):
        for sy in (-1, 1):
            b.cbox((0.26, 0.12, 0.07), (-3.0 + i, sy * 2.7, 0.48), color=CYAN, mat="Glow", ch=0.02)
    # Pasarelas laterales con brazos de reparación
    for sy in (-1, 1):
        b.cbox((5.4, 0.7, 0.14), (0.6, sy * 3.2, 3.1), color=STEEL, mat="Metal")
        b.rail([(-2.1, sy * 2.88, 3.17), (3.3, sy * 2.88, 3.17)], 0.55, YELLOW, 6)
        for x in (-1.9, 0.6, 3.1):
            b.cbox((0.16, 0.16, 2.7), (x, sy * 3.45, 1.75), color=DARK, mat="Metal")
    b.arm([(2.2, -3.0, 3.25), (2.2, -2.3, 4.6), (1.7, -1.6, 4.5), (1.4, -1.35, 3.8)], 0.19, ORANGE, tip=HOT)
    b.arm([(-0.8, 3.0, 3.25), (-0.8, 2.5, 4.7), (-0.4, 1.7, 4.4), (-0.3, 1.4, 3.7)], 0.19, WHITE, tip=CYAN)
    b.arm([(2.9, 3.0, 3.25), (2.9, 2.2, 4.3), (2.4, 1.6, 4.0)], 0.17, ORANGE)
    # Torre de control
    b.house(1.6, 1.3, 1.2, 3.17, 2, 2, 1, cx=3.4, cy=-3.2, posts=ORANGE)
    b.window(xf((3.4, -3.2, 3.85)) @ face("f", 0.73), 1.1, 0.5, CYAN, 2)
    b.window(xf((3.4, -3.2, 3.85)) @ face("r", 0.88), 0.8, 0.5, CYAN, 1)
    b.cbox((1.9, 1.6, 0.18), (3.4, -3.2, 4.46), color=ORANGE, ch=0.07)
    b.whip((3.9, -2.8, 4.5), 1.6)
    b.crate((-3.3, -3.2, 0.42), 0.8, ORANGE, 0.1, CYAN)
    b.crate((-2.4, -3.3, 0.42), 0.6, WHITE, -0.2)
    b.crate((-3.2, -3.2, 1.22), 0.55, GREY, 0.5)
    for i in range(3):
        b.barrel((-1.6 + i * 0.52, -3.35, 0.42), 0.23, 0.6, [YELLOW, RED, BLUE][i])


# ----------------------------------------------------------------------------
# Ceniza: roca volcánica, brasas y robots
# ----------------------------------------------------------------------------
def geothermal(b):
    b.rdeck(1.95, EMBER, rim=OBSID_L)
    # Cúpula de presión sobre la grieta, con rendijas al rojo
    b.lathe([(1.35, 0.42), (1.35, 0.7), (1.22, 0.8), (1.15, 1.25), (1.15, 1.45), (1.0, 1.95), (0.72, 2.3), (0.72, 2.5)], 18,
            style=lambda j, i: ((EMBER, "Glow") if j == 3 and i % 3 else ((ORANGE, "Base") if j in (1, 5) else ((OBSID if i % 3 else OBSID_L), "Base") if j in (2, 4) else (DARK, "Metal"))))
    b.bolts(1.28, 0.7, 18, 0.05)
    for k in range(6):
        a = k * TAU / 6 + 0.25
        b.tube([polar(1.32, a, 0.5), polar(1.38, a, 1.2), polar(1.1, a, 1.9), polar(0.74, a, 2.35)], 0.075, 6, STEEL, "Metal", 4)
    # Jaula de la turbina (la rueda va aparte)
    b.ring(0.95, 1.12, 2.46, 2.6, 18, style=lambda j, i: (((ORANGE if i % 6 < 3 else WHITE), "Base")))
    b.ring(0.95, 1.12, 3.4, 3.54, 18, style=lambda j, i: (((ORANGE if i % 6 < 3 else WHITE), "Base")))
    for k in range(6):
        a = k * TAU / 6 + PI / 6
        b.rod(polar(1.03, a, 2.55), polar(1.03, a, 3.45), 0.06, 6, DARK)
    b.lathe([(1.0, 3.5), (0.7, 3.72), (0.34, 3.82), (0.3, 4.3), (0.4, 4.42), (0.4, 4.56), (0.24, 4.56), (0.2, 4.3), (0, 4.3)], 12,
            style=lambda j, i: ((EMBER, "Glow") if j >= 6 else ((DARK, "Metal") if j in (1, 2, 4) else (OBSID_L, "Base"))))
    # Tres torres de vapor en forma de diábolo
    for a, h in ((PI * 0.42, 4.1), (PI * 0.80, 3.4), (PI * 1.18, 2.7)):
        c = polar(1.62, a, 0.42)
        m = Matrix.Translation(c)
        pr = [(0.5 - 0.16 * math.sin(PI * min(1, t * 1.25)) , h * t) for t in [i / 7 for i in range(8)]]
        b.lathe(pr, 12, m, style=lambda j, i: (((ORANGE if j == 5 else (OBSID if (i + j) % 4 else OBSID_L)), "Base")))
        r1 = pr[-1][0]
        b.lathe([(r1, h - 0.02), (r1 + 0.08, h), (r1 + 0.08, h + 0.12), (r1 - 0.08, h + 0.12), (r1 - 0.1, h - 0.2), (0, h - 0.2)], 12, m,
                style=lambda j, i: ((MELT, "Glow") if j == 4 else (DARK, "Metal")))
        b.tube([polar(1.1, a, 1.0), polar(1.35, a, 1.1), polar(1.5, a, 0.9)], 0.13, 7, COPPER, "Metal")
    # Tuberías al rojo que salen del suelo
    for a in (-0.35, -1.0, -2.2):
        b.tube([polar(2.25, a, -0.7), polar(2.2, a, 0.35), polar(1.95, a, 1.05), polar(1.45, a, 1.05), polar(1.1, a, 0.95)], 0.15, 7, COPPER, "Metal", 5)
        b.ring(0.14, 0.23, -0.06, 0.06, 10, xf(polar(2.2, a, 0.4)), ORANGE)
        b.ring(0.1, 0.24, -0.05, 0.05, 10, xf(polar(1.62, a, 1.09), (0, PI / 2, a)), EMBER, "Glow")
    # Manómetros y consola
    b.console((0.05, -1.62, 0.42), 0, EMBER, 0.75)
    for k in range(3):
        b.porthole(xf(rot=(0, 0, 0.55 + k * 0.36)) @ face("f", 1.18, 1.7) @ xf(rot=(-0.3, 0, 0)), 0.11, AMBER, WHITE)
    for k in range(6):
        a = 0.2 + k * 1.05
        b.ico(0.2, 1, loc=polar(2.0, a, 0.32), color=OBSID if k % 2 else ROCK, noise=0.22)


def geothermal_spin(b):
    b.lathe([(0, 0.0), (0.3, 0.0), (0.34, 0.12), (0.34, 0.62), (0.3, 0.74), (0, 0.74)], 14, style=lambda j, i: ((ORANGE, "Base") if j == 2 else (DARK, "Metal")))
    for k in range(12):
        a = k * TAU / 12
        for z, s in ((0.2, 1), (0.54, -1)):
            q = xf(polar(0.6, a + (0.13 if s < 0 else 0), z), (0.65 * s, 0, a))
            b.cb(q, (0.56, 0.24, 0.035), color=CHROME if s > 0 else COPPER, mat="Metal", ch=0.01)
    b.ring(0.84, 0.9, 0.32, 0.42, 24, style=lambda j, i: ((EMBER, "Glow") if i % 6 else (DARK, "Metal")))


def foundry(b):
    b.deck(4.4, 4.1, EMBER, rim=OBSID_L)
    # Nave de obsidiana al fondo
    b.house(4.0, 1.45, 2.1, nx=4, ny=2, nz=2, col=lambda i, j: OBSID_L if (i + j) % 3 == 0 else OBSID, cy=1.2, posts=ORANGE, core=BLACK)
    for x in (-1.3, 1.45):
        b.window(xf((x, 1.2, 1.7)) @ face("f", 0.82), 0.7, 0.5, EMBER, 2)
    b.vent(xf((0, 1.2, 1.55)) @ face("r", 2.1), 0.9, 0.8, 5, OBSID_L, EMBER)
    # Tejado en dientes de sierra con lucernarios encendidos
    for i in range(3):
        x = -1.35 + i * 1.35
        b.cb(xf((x, 1.2, 2.52)), (1.42, 1.62, 0.1), (0.05, 0, 0.32), (0, -0.52, 0), OBSID_L, ch=0.03)
        b.cbox((0.09, 1.4, 0.62), (x + 0.62, 1.2, 2.84), color=EMBER, mat="Glow", ch=0.01)
        for q in (-0.7, -0.25, 0.25, 0.7):
            b.cbox((0.14, 0.07, 0.7), (x + 0.63, 1.2 + q, 2.84), color=DARK, mat="Metal", ch=0.01)
        b.cbox((0.2, 1.66, 0.12), (x + 0.62, 1.2, 3.18), color=ORANGE, ch=0.03)
    b.stack((-1.45, 1.5, 2.4), 0.36, 3.6, OBSID_L, EMBER, 0.28)
    b.stack((-0.5, 1.6, 2.4), 0.28, 2.7, OBSID_L, EMBER, 0.22)
    # Boca del horno
    m = xf((0.1, 1.2, 0.42)) @ face("f", 0.76)
    b.cb(m, (1.35, 1.75, 0.3), (0, 0.85, 0.05), color=ROCK, ch=0.12)
    b.cb(m, (0.95, 1.2, 0.1), (0, 0.75, 0.2), color=EMBER, mat="Glow", ch=0.12)
    for i in range(4):
        b.cb(m, (0.07, 1.3, 0.12), (-0.36 + i * 0.24, 0.75, 0.26), color=DARK, mat="Metal", ch=0.015)
    # Crisol basculante en su pórtico
    for sd in (-1, 1):
        b.truss((-0.95 + sd * 0.95, -0.35, 0.42), (-0.95 + sd * 0.95, -0.35, 2.55), 0.3, 4, ORANGE, 0.045)
        b.cbox((0.5, 0.5, 0.22), (-0.95 + sd * 0.95, -0.35, 0.52), color=DARK, mat="Metal")
        b.lathe([(0, -0.14), (0.24, -0.14), (0.24, 0.14), (0, 0.14)], 12, xf((-0.95 + sd * 0.95, -0.35, 2.3), (0, PI / 2, 0)), YELLOW, "Base")
    s = BKit(5)
    s.lathe([(0, -0.62), (0.42, -0.6), (0.62, -0.3), (0.72, 0.5), (0.8, 0.52), (0.8, 0.68), (0.62, 0.68), (0.58, 0.45)], 16,
            style=lambda j, i: ((ORANGE, "Base") if j in (4, 5) else ((DARK, "Metal") if j > 5 else (OBSID_L if i % 4 else ROCK, "Base"))))
    s.lathe([(0, 0.5), (0.6, 0.5)], 16, color=MELT, mat="Glow")
    s.ring(0.62, 0.76, -0.02, 0.12, 16, color=DARK, mat="Metal")
    s.cbox((0.36, 0.3, 0.12), (0, -0.78, 0.6), color=DARK, mat="Metal")
    b.add(s, xf((-0.95, -0.35, 2.3), (0.72, 0, 0)))
    # Chorro, canal y moldes
    b.tube([(-0.95, -1.28, 2.28), (-0.95, -1.4, 1.95), (-0.95, -1.42, 1.3), (-0.95, -1.42, 0.7)], 0.1, 7, MELT, "Glow", 4)
    b.cbox((2.9, 0.5, 0.26), (0.35, -1.42, 0.56), color=OBSID, ch=0.06)
    b.cbox((2.7, 0.26, 0.07), (0.35, -1.42, 0.69), color=EMBER, mat="Glow", ch=0.02)
    for i in range(4):
        b.cbox((0.09, 0.54, 0.12), (-0.5 + i * 0.6, -1.42, 0.7), color=DARK, mat="Metal")
    for i in range(3):
        x = 0.55 + i * 0.55
        b.cbox((0.46, 0.78, 0.2), (x, -0.62, 0.52), color=DARK, mat="Metal")
        b.cbox((0.32, 0.62, 0.1), (x, -0.62, 0.63), color=[MELT, EMBER, CHROME][i], mat="Glow" if i < 2 else "Metal", ch=0.02)
    for i in range(6):
        b.cbox((0.44, 0.2, 0.15), (1.7, -0.05 + (i % 3) * 0.24 - 0.02 * (i // 3), 0.5 + 0.16 * (i // 3)), color=CHROME if i % 2 else FOIL, mat="Metal", ch=0.04)
    b.barrel((-1.95, -1.6, 0.42), 0.2, 0.55, YELLOW)
    b.barrel((-1.95, -1.1, 0.42), 0.2, 0.55, YELLOW)
    b.pennant((1.95, -1.85, 0.42), 1.9, OBSID_L, EMBER)


def robot_factory(b):
    b.deck(6.2, 5.9, CYAN, tiles=(6, 6))
    # Edificio con cara de robot: frente redondeado, dos ojos y una boca por la que salen
    W, H = 4.6, 3.7
    b.cbox((W, 3.0, H), (0, 1.05, 0.42 + H / 2), color=DARK, mat="Metal", ch=0.3)
    back = xf((0, 1.05, 0))
    b.wall(back @ face("r", W / 2, 0.42), 2.6, H - 0.35, 3, 3, lambda i, j: ORANGE if j == 2 else (GREY if (i + j) % 4 == 3 else WHITE), {(1, 1)}, 0.12, 0.12)
    b.wall(back @ face("l", W / 2, 0.42), 2.6, H - 0.35, 3, 3, lambda i, j: ORANGE if j == 2 else WHITE, (), 0.12, 0.12)
    b.wall(back @ face("b", 1.5, 0.42), W - 0.6, H - 0.35, 5, 3, lambda i, j: ORANGE if j == 2 else (GREY if (i + j) % 4 == 3 else WHITE), (), 0.12, 0.12)
    b.vent(back @ face("r", W / 2 + 0.03, 2.15), 0.75, 1.0, 6)
    front = back @ face("f", 1.5, 0.42)
    for sd in (-1, 1):
        b.cb(front, (1.2, H - 0.3, 0.16), (sd * 1.6, H / 2 - 0.02, 0.06), color=WHITE, ch=0.12)
        b.cb(front, (0.9, 0.5, 0.08), (sd * 1.62, 0.55, 0.16), color=ORANGE, ch=0.05)
        for i in range(3):
            b.cb(front, (0.55, 0.07, 0.06), (sd * 1.62, 0.95 + i * 0.16, 0.15), color=DARK, mat="Metal", ch=0.01)
    b.cb(front, (2.2, 1.35, 0.16), (0, H - 0.85, 0.06), color=WHITE, ch=0.1)
    # Visera y ojos (como los del robot)
    b.cb(front, (3.5, 1.15, 0.22), (0, 2.65, 0.2), color=BLACK, ch=0.2)
    b.cb(front, (3.7, 0.14, 0.3), (0, 3.28, 0.2), color=ORANGE, ch=0.05)
    for sd in (-1, 1):
        e = front @ xf((sd * 0.85, 2.65, 0.3))
        b.lathe([(0.4, 0), (0.48, 0.0), (0.48, 0.12), (0.4, 0.14)], 20, e, CHROME, "Metal", closed=True)
        b.lathe([(0, 0.12), (0.2, 0.11), (0.4, 0.03)], 20, e, CYAN, "Glow")
        b.lathe([(0, 0.15), (0.14, 0.14), (0.14, 0.05)], 12, e @ xf((0.05, 0.02, 0)), WHITE)
    # Boca: portón abierto con dientes de persiana y cinta
    b.cb(front, (1.75, 1.75, 0.14), (0, 0.88, 0.0), color=BLACK, ch=0.03)
    b.cb(front, (1.5, 0.08, 0.1), (0, 1.52, 0.12), color=AMBER, mat="Glow", ch=0.01)
    for sd in (-1, 1):
        b.cb(front, (0.18, 1.85, 0.34), (sd * 0.95, 0.92, 0.14), color=ORANGE, ch=0.05)
    b.cb(front, (2.1, 0.2, 0.34), (0, 1.85, 0.14), color=ORANGE, ch=0.05)
    b.cbox((1.2, 3.0, 0.32), (0, -1.55, 0.58), color=DARK, mat="Metal")
    for i in range(10):
        b.cbox((1.02, 0.2, 0.07), (0, -2.9 + i * 0.29, 0.77), color=RUBBER if i % 2 else hexcol("3a4049"), ch=0.02)
    for sd in (-1, 1):
        b.cbox((0.1, 3.0, 0.14), (sd * 0.6, -1.55, 0.8), color=YELLOW, ch=0.02)
    # Robot a medio montar sobre la cinta y piezas esperando
    r = BKit(9)
    r.cbox((0.5, 0.4, 0.5), (0, 0, 0.75), color=WHITE, ch=0.1)
    r.cbox((0.3, 0.04, 0.2), (0, -0.21, 0.78), color=AMBER, mat="Glow", ch=0.01)
    r.cbox((0.72, 0.56, 0.52), (0, 0, 1.32), color=ORANGE, ch=0.16)
    r.cbox((0.54, 0.06, 0.24), (0, -0.28, 1.32), color=BLACK, ch=0.05)
    for sd in (-1, 1):
        r.ico(0.075, 1, loc=(sd * 0.13, -0.32, 1.32), color=CYAN, mat="Glow")
        r.rod((sd * 0.14, 0, 0.5), (sd * 0.16, 0, 0.08), 0.08, 6, STEEL)
        r.cbox((0.2, 0.32, 0.12), (sd * 0.16, -0.04, 0.05), color=DARK, ch=0.03)
    r.arm([(0.3, 0, 0.92), (0.5, -0.02, 0.7), (0.52, -0.16, 0.46)], 0.075, WHITE)
    r.rod((0.18, 0, 1.55), (0.24, 0, 1.8), 0.02, 4, STEEL)
    r.ico(0.05, 1, loc=(0.24, 0, 1.82), color=CYAN, mat="Glow")
    b.add(r, xf((0, -1.55, 0.8)))
    b.cbox((0.5, 0.42, 0.4), (0, -2.55, 1.02), color=WHITE, ch=0.12)
    b.cbox((0.38, 0.05, 0.18), (0, -2.76, 1.02), color=BLACK, ch=0.03)
    # Brazos que montan
    for sd, c in ((-1, ORANGE), (1, WHITE)):
        b.lathe([(0.4, 0.42), (0.4, 0.75), (0.28, 0.85), (0, 0.85)], 12, xf((sd * 1.75, -1.7, 0)), DARK, "Metal")
        b.arm([(sd * 1.75, -1.7, 0.9), (sd * 2.05, -1.55, 2.1), (sd * 1.15, -1.6, 2.6), (sd * 0.55, -1.6, 2.15 if sd < 0 else 1.75)], 0.17, c, tip=HOT if sd < 0 else None)
    # Orejas-antena, tejado y chimeneas
    for sd in (-1, 1):
        m = back @ face("r" if sd > 0 else "l", W / 2, 2.6)
        if sd < 0:
            b.lathe([(0.55, 0), (0.55, 0.26), (0.36, 0.36), (0.36, 0.55), (0, 0.55)], 14, m, style=lambda j, i: ((ORANGE, "Base") if j < 2 else (DARK, "Metal")))
        b.whip((sd * 1.95, 0.4, H + 0.35), 1.9, (sd * 0.3, -0.05), CYAN)
    b.cbox((W + 0.2, 3.2, 0.26), (0, 1.05, H + 0.46), color=ORANGE, ch=0.1)
    b.cbox((W - 0.5, 2.6, 0.12), (0, 1.05, H + 0.62), color=GREY, ch=0.03)
    b.stack((1.55, 1.75, H + 0.6), 0.32, 1.9, WHITE, EMBER, 0.26)
    b.stack((0.85, 1.95, H + 0.6), 0.24, 1.4, WHITE, EMBER, 0.2)
    b.lathe([(0.85, 0), (0.75, 0.3), (0.4, 0.42), (0.28, 0.6), (0, 0.6)], 14, xf((-1.0, 1.1, H + 0.66)), style=lambda j, i: ((ORANGE, "Base") if j == 1 else (DARK, "Metal")))
    b.crate((-2.55, -0.55, 0.42), 0.7, WHITE, 0.1, CYAN)
    b.crate((-2.5, -0.5, 1.12), 0.5, ORANGE, 0.5)
    b.crate((2.55, -2.35, 0.42), 0.55, ORANGE, 0.2)
    b.console((2.35, -0.95, 0.42), 0.35)


def robot_factory_spin(b):
    """Núcleo robótico con dos aros inclinados."""
    b.ico(0.5, 2, loc=(0, 0, 0), color=CYAN, mat="Glow")
    for k in range(4):
        a = k * TAU / 4
        b.tube([polar(0.12, a, -0.6), polar(0.56, a, 0.0), polar(0.12, a, 0.6)], 0.05, 5, WHITE, sub=5)
    for q, (r, t) in enumerate(((0.95, 0.5), (1.15, -0.65))):
        b.ring(r - 0.07, r + 0.07, -0.07, 0.07, 28, xf(rot=(t, 0.2 * q, 0)), style=lambda j, i, q=q: (((ORANGE if q else WHITE) if i % 7 < 5 else DARK, "Base")))
        for k in range(2):
            b.ico(0.13, 1, loc=xf(rot=(t, 0.2 * q, 0)) @ polar(r, k * PI + q), color=AMBER if q else CYAN, mat="Glow")


def capsule(b, x, y, z, ln, r, color, lit=(0, 1, 2), front=True):
    """Cápsula dormitorio tumbada a lo largo de Y, con el morro hacia el frente."""
    m = xf((x, y, z), (PI / 2, 0, 0))
    b.lathe([(0, -ln / 2), (r * 0.7, -ln / 2 + 0.05), (r, -ln / 2 + 0.3), (r, -ln * 0.12), (r, ln * 0.1), (r, ln / 2 - 0.2), (r * 0.86, ln / 2), (r * 0.8, ln / 2)], 16, m,
            style=lambda j, i: ((WHITE, "Base") if j == 3 else ((ORANGE, "Base") if j >= 5 else (color if (i + j) % 5 else mix(color, WHITE, 0.2), "Base"))))
    q = m @ xf((0, 0, ln / 2 - 0.04))
    b.lathe([(0, 0.05), (r * 0.62, 0.05), (r * 0.82, -0.02)], 16, q, WARM, "Glow")
    b.ring(r * 0.62, r * 0.7, 0.0, 0.1, 16, q, WHITE, "Base")
    for a in (0.0, PI / 2):
        b.cb(q, (r * 1.4, 0.06, 0.08), (0, 0, 0.07), (0, 0, a), WHITE, ch=0.01)
    for sd in (-1, 1):
        for i in range(2):
            b.porthole(xf((x + sd * r * 0.97, y - ln * 0.2 + i * ln * 0.42, z + 0.08), (PI / 2, 0, sd * PI / 2)), 0.17, WARM, WHITE)


def dorm(b):
    b.deck(4.3, 4.0, WARM, rim=PURPLE)
    # Estantería de cápsulas: dos abajo, dos arriba y una en lo alto
    for i, (x, z, y, c) in enumerate(((-1.05, 1.25, 0.35, PURPLE), (0.75, 1.25, 0.35, PURPLE_D), (-1.05, 2.95, 0.55, PURPLE_D), (0.75, 2.95, 0.55, PURPLE), (-0.15, 4.55, 0.8, PURPLE))):
        capsule(b, x, y, z, 2.7, 0.78, c)
        for yy in (-0.75, 0.85):
            b.ring(0.76, 0.88, -0.07, 0.07, 16, xf((x, y + yy, z), (PI / 2, 0, 0)), DARK, "Metal")
    for x in (-2.0, -0.15, 1.68):
        for y in (-0.55, 1.65):
            b.cbox((0.2, 0.2, 3.6 if x != -0.15 else 4.0), (x, y, 2.2), color=ORANGE, ch=0.04)
    for z in (0.62, 2.1, 3.78):
        for y in (-0.55, 1.65):
            b.cbox((3.9, 0.16, 0.16), (-0.15, y, z), color=DARK, mat="Metal")
    # Balcón y escalera
    b.cbox((3.7, 0.75, 0.12), (-0.15, -1.15, 2.08), color=WOOD_L, ch=0.03)
    b.rail([(-1.98, -1.5, 2.14), (1.1, -1.5, 2.14)], 0.55, WHITE, 6)
    for x in (-1.9, 1.6):
        b.cbox((0.14, 0.14, 1.65), (x, -1.45, 1.25), color=ORANGE)
    for i in range(7):
        b.cbox((0.62, 0.3, 0.08), (1.98 - i * 0.02, -1.78 + i * 0.12, 0.55 + i * 0.235), color=WOOD, ch=0.02)
    for sd in (-1, 1):
        b.rod((1.98 + sd * 0.33, -1.9, 0.5), (1.86 + sd * 0.33, -0.98, 2.15), 0.05, 5, DARK)
    b.ladder((-0.15, -0.5, 2.15), (-0.15, -0.35, 4.0), 0.4, WHITE)
    # Letrero de luna
    q = xf((1.15, -0.35, 4.65), (PI / 2 - 0.2, 0, 0.25))
    pts = [(0.62 * math.cos(a), 0.62 * math.sin(a)) for a in [0.75 + i * (TAU - 1.5) / 14 for i in range(15)]]
    pts += [(0.27 + 0.46 * math.cos(a), 0.46 * math.sin(a)) for a in [-1.15 - i * (TAU - 2.3) / 10 for i in range(11)]]
    b.poly(q, pts, -0.07, 0.07, AMBER)
    b.rod((1.15, -0.3, 3.75), (1.12, -0.33, 4.1), 0.05, 5, DARK)
    for x, y, r in ((0.45, 0.35, 0.1), (0.6, -0.1, 0.07)):
        b.ico(r, 1, loc=q @ Vector((x, y, 0)), color=WARM, mat="Glow")
    # Rincón de descanso: farolillos, hamaca y macetas
    pp = [Vector((-1.95, -1.5, 2.65)), Vector((-1.2, -1.75, 2.35)), Vector((-0.45, -1.8, 2.3)), Vector((0.35, -1.78, 2.35)), Vector((1.1, -1.5, 2.65))]
    b.tube(pp, 0.02, 4, BLACK, sub=4)
    for i, p in enumerate(pp[1:4] + [pp[0].lerp(pp[1], 0.5), pp[3].lerp(pp[4], 0.5)]):
        b.ico(0.1, 1, loc=p + Vector((0, 0, -0.13)), color=[AMBER, PINK, CYAN][i % 3], mat="Glow")

    def hammock(u, v, h):
        return Vector((-1.7 + u * 2.0, -1.5 + v * 0.3, 1.35 - 0.55 * math.sin(PI * u) + 0.12 * v * v + h))
    b.panel(hammock, 0.05, 0.95, -1, 1, 0, 0.05, 8, 2, 0, TEAL)
    b.rod((-1.85, -1.5, 1.4), hammock(0.05, 0, 0), 0.02, 4, WHITE, "Base")
    b.rod((0.35, -1.5, 1.4), hammock(0.95, 0, 0), 0.02, 4, WHITE, "Base")
    b.rod((0.4, -1.5, 0.42), (0.4, -1.5, 1.5), 0.06, 6, WOOD, "Base")
    b.lathe([(0.2, 0.42), (0.28, 0.78), (0, 0.76)], 9, xf((1.1, -1.65, 0)), ORANGE)
    b.plant((1.1, -1.65, 0.74), 0.7, LEAF_L, 7, PINK)
    b.whip((-1.95, 1.6, 4.0), 1.2)
    b.dish(xf((-1.35, 1.2, 4.1), (0.8, -0.3, 0)), 0.42)


# ----------------------------------------------------------------------------
# Nácar: hielo, nácar y plasma frío
# ----------------------------------------------------------------------------
def cryo_drill(b):
    b.deck(3.2, 3.2, CYAN, rim=ICE_D)
    # Tres patas blancas en arco que sujetan el cabezal
    for k in range(3):
        a = k * TAU / 3 + PI / 6 + PI / 3
        b.tube([polar(1.55, a, 0.4), polar(1.62, a, 1.8), polar(1.25, a, 3.4), polar(0.5, a, 4.3)], 0.19, 7, WHITE, sub=5, bands=ICE_D)
        b.cbox((0.6, 0.55, 0.4), polar(1.55, a, 0.6), (0, 0, a), BLUE, ch=0.09)
        b.rod(polar(1.45, a, 1.2), polar(0.55, a, 3.1), 0.07, 6, CHROME)
        b.cbox((0.05, 0.16, 0.5), polar(1.83, a, 1.9), (0, -0.05, a), CYAN, "Glow", 0.01)
    b.lathe([(0.3, 3.2), (0.75, 3.35), (0.82, 3.6), (0.82, 4.2), (0.6, 4.5), (0.34, 4.65), (0.3, 5.0), (0.12, 5.1), (0, 5.1)], 14,
            style=lambda j, i: ((CYAN, "Glow") if j == 2 and i % 3 else ((BLUE, "Base") if j == 4 else ((DARK, "Metal") if j in (0, 1, 6) else (WHITE, "Base")))))
    b.ico(0.13, 1, loc=(0, 0, 5.2), color=CYAN, mat="Glow")
    # Hielo reventado alrededor del pozo
    b.lathe([(0.8, 0.42), (0.75, 0.6), (0.5, 0.6), (0.45, 0.46), (0, 0.46)], 14, style=lambda j, i: ((CYAN, "Glow") if j == 3 else ((WHITE if i % 2 else BLUE), "Base")))
    for k in range(9):
        a = k * TAU / 9 + 0.2
        b.crystal(polar(0.98, a, 0.4), 0.55 + 0.35 * (k * 7 % 3), 0.14, [ICE, ICE_D, CYAN][k % 3], (0.45 * math.cos(a + PI / 2), 0.45 * math.sin(a + PI / 2), 0), "Glow" if k % 3 == 2 else "Metal")
    # Depósitos criogénicos escarchados y mangueras
    for x, y, h in ((1.15, 1.1, 1.8), (-1.2, -0.15, 1.45)):
        b.tank((x, y, 0.42), 0.36, h, ICE, BLUE, CYAN)
        for i in range(5):
            a = i * 1.3
            b.crystal((x + 0.34 * math.cos(a), y + 0.34 * math.sin(a), 0.42 + h - 0.35), 0.28, 0.06, ICE, (PI, 0, 0), "Metal", 5)
    b.tube([(1.15, 1.1, 2.3), (1.2, 0.9, 2.9), (0.9, 0.6, 3.4), (0.6, 0.4, 3.6)], 0.08, 6, BLUE, bands=WHITE)
    b.tube([(-1.2, -0.15, 1.95), (-1.2, -0.1, 2.7), (-0.8, 0, 3.4)], 0.08, 6, BLUE, bands=WHITE)
    # Bandeja con perlas y bloques de hielo
    b.cbox((1.0, 0.7, 0.34), (0.75, -1.15, 0.62), color=WHITE, ch=0.06)
    for i in range(3):
        b.cbox((0.26, 0.26, 0.26), (0.46 + i * 0.29, -1.2, 0.88), (0, 0, 0.3 * i), ICE, "Metal", 0.04)
    b.ico(0.13, 2, loc=(0.9, -1.0, 1.08), color=PEARL, mat="Metal")
    b.console((-0.75, -1.2, 0.42), -0.2, CYAN, 0.7)


def cryo_drill_spin(b):
    """Corona dentada (origen arriba)."""
    b.rod((0, 0, 0.1), (0, 0, -1.6), 0.2, 10, CHROME)
    for i in range(6):
        a = i * TAU / 6
        b.rod(polar(0.2, a, -0.2), polar(0.46, a, -1.3), 0.045, 5, BLUE, "Base")
    b.ring(0.36, 0.52, -1.75, -1.25, 18, style=lambda j, i: ((WHITE if i % 6 < 3 else BLUE), "Base"))
    b.ring(0.52, 0.56, -1.58, -1.46, 18, color=CYAN, mat="Glow")
    for i in range(12):
        a = i * TAU / 12
        b.crystal(polar(0.45, a, -1.7), 0.75, 0.09, CHROME if i % 2 else ICE, (PI, 0, a), "Metal", 4)
    b.lathe([(0, -1.9), (0.22, -1.6), (0.36, -1.5)], 10, color=STEEL, mat="Metal")
    for i in range(3):
        b.ring(0.18, 0.28, -0.35 - i * 0.28, -0.25 - i * 0.28, 12, color=ORANGE if i % 2 else WHITE)


def shipyard(b):
    b.deck(9.6, 8.0, CYAN, tiles=(8, 6), rim=ICE_D)
    # Cuatro costillas gigantes de nácar que nacen al fondo y se curvan sobre la nave
    R, END = 3.55, 0.66
    for i in range(4):
        x = -3.9 + i * 2.6

        def arch(u, v, h, x=x):
            a = PI * u
            w = 0.52 - 0.42 * u
            return Vector((x + v * w + 0.35 * math.sin(a), math.cos(a) * (R + h), 0.5 + math.sin(a) * (R * 1.85 + h)))
        b.panel(arch, 0.0, END, -1, 1, 0, 0.36, 16, 1, 0, PEARL)
        for k in range(6):
            b.panel(arch, k * 0.108 + 0.02, k * 0.108 + 0.1, -0.55, 0.55, 0.36, 0.44, 3, 1, 0, BLUE if k == 0 else (WHITE if k % 2 else ICE_D))
        b.panel(arch, 0.05, END - 0.02, -0.25, 0.25, -0.07, 0.0, 14, 1, 0, CYAN, "Glow")
        tip = arch(END, 0, 0.18)
        b.ico(0.34, 1, loc=tip, color=BLUE, jit=0.0)
        b.rod(tip, tip + Vector((0, -0.25, -0.75)), 0.16, 8, WHITE, "Base", r2=0.24)
        b.ico(0.2, 1, loc=tip + Vector((0, -0.27, -0.82)), color=CYAN, mat="Glow")
        b.cbox((1.4, 0.75, 0.8), (x, R + 0.1, 0.72), color=BLUE, ch=0.14)
        b.cbox((0.7, 0.08, 0.16), (x, R + 0.49, 0.9), color=CYAN, mat="Glow", ch=0.02)
        b.cbox((0.9, 0.5, 0.5), (x, -R - 0.1, 0.62), color=BLUE, ch=0.1)
        b.cbox((0.5, 0.3, 0.1), (x, -R - 0.1, 0.9), color=CYAN, mat="Glow", ch=0.02)
    for a in (0.14, 0.32, 0.5):
        an = PI * a
        p = Vector((-4.2, math.cos(an) * (R + 0.18), 0.5 + math.sin(an) * (R * 1.85 + 0.18)))
        b.truss(p + Vector((0.35 * math.sin(an), 0, 0)), p + Vector((8.6 + 0.35 * math.sin(an), 0, 0)), 0.34, 12, WHITE, 0.045)
    # Casco a medio construir: quilla, cuadernas y algunas placas puestas
    def hull(u, v, h):
        # u 0..1 de popa a proa (x), v ángulo
        x = -2.9 + u * 6.0
        r = 1.18 * (math.sin(PI * min(1.0, 0.18 + u * 0.82)) ** 0.7) * (1.0 if u < 0.6 else 1.0 - (u - 0.6) * 0.55) + 0.08
        return Vector((x, math.cos(v) * (r + h) * 1.25, 2.55 + math.sin(v) * (r + h)))
    for i in range(8):
        u = 0.03 + i * 0.13
        b.panel(hull, u, u + 0.018, 0, TAU, -0.1, 0.0, 1, 18, 0, ORANGE if i % 3 == 0 else STEEL, "Base" if i % 3 == 0 else "Metal")
    for v in (0.0, PI / 3, 2 * PI / 3, PI, 4 * PI / 3, 5 * PI / 3):
        b.panel(hull, 0.03, 0.96, v - 0.04, v + 0.04, -0.08, -0.01, 14, 1, 0, STEEL, "Metal")
    for i in range(7):
        for j in range(8):
            v0 = j * TAU / 8
            low = j in (4, 5, 6, 7)
            if not low and (i + j * 2) % 5 not in (0, 1) and not (i > 4):
                continue
            if low and (i * 3 + j) % 7 == 0:
                continue
            c = ORANGE if j in (7, 4) else (PEARL if (i + j) % 3 else ICE)
            b.panel(hull, 0.04 + i * 0.13, 0.165 + i * 0.13, v0 + 0.03, v0 + TAU / 8 - 0.03, 0.0, 0.07, 1, 2, 0, c)
    b.lathe([(0.62, 0), (0.85, -0.45), (0.95, -0.95), (0.82, -0.95), (0.6, -0.4), (0, -0.35)], 16, xf((-2.8, 0, 2.55), (0, PI / 2, 0)), style=lambda j, i: ((CYAN, "Glow") if j == 4 else ((WHITE, "Base") if j == 1 else (DARK, "Metal"))))
    b.panel(hull, 0.62, 0.78, 0.9, PI - 0.9, 0.05, 0.16, 2, 6, 0, GLASS, "Metal")
    for x in (-1.8, 0.3, 2.0):
        for sy in (-1, 1):
            b.rod((x, sy * 1.15, 0.45), (x, sy * 0.8, 1.75), 0.12, 7, BLUE, "Base")
            b.cbox((0.6, 0.5, 0.14), (x, sy * 1.15, 0.5), color=DARK, mat="Metal")
    # Cuatro brazos de montaje y un plano holográfico
    b.arm([(-2.6, -2.9, 0.5), (-2.6, -2.6, 2.5), (-1.7, -1.9, 3.5), (-1.3, -1.45, 3.1)], 0.2, WHITE, tip=HOT)
    b.arm([(1.3, -3.0, 0.5), (1.5, -2.6, 2.2), (1.2, -1.9, 3.2), (0.9, -1.5, 2.9)], 0.2, ORANGE, tip=CYAN)
    b.arm([(2.7, 2.9, 0.5), (2.7, 2.6, 2.9), (2.0, 1.8, 3.9), (1.5, 1.2, 3.5)], 0.2, WHITE, tip=HOT)
    b.arm([(-1.2, 2.9, 0.5), (-1.2, 2.7, 3.0), (-0.8, 1.7, 4.2), (-0.5, 1.1, 3.9)], 0.2, ORANGE)
    m = xf((3.6, -2.6, 0.42), (0, 0, 0.25))
    b.lathe([(0.75, 0), (0.75, 0.3), (0.6, 0.42), (0, 0.42)], 16, m, style=lambda j, i: ((CYAN, "Glow") if j == 2 else (WHITE, "Base")))
    h = [(-0.75, 0.0), (-0.45, 0.22), (0.25, 0.26), (0.8, 0.0), (0.25, -0.12), (-0.55, -0.16)]
    b.poly(m @ xf((0, 0, 1.35), (PI / 2, 0, 0)), h, -0.03, 0.03, CYAN)
    for sd in (-1, 1):
        b.rod(m @ Vector((sd * 0.45, 0, 0.42)), m @ Vector((sd * 0.3, 0, 1.12)), 0.018, 4, CYAN, "Glow")
    # Placas, motores y cristales esperando
    for i in range(4):
        b.cbox((1.1, 0.7, 0.09), (-3.6, -2.75, 0.5 + i * 0.12), (0, 0, 0.06 * i), [PEARL, ICE, PEARL, ORANGE][i], ch=0.03)
    b.tank((4.1, 2.2, 0.42), 0.4, 1.9, ICE, BLUE, CYAN)
    b.tank((4.1, 1.2, 0.42), 0.32, 1.4, WHITE, BLUE, CYAN)
    b.hazard((-3.2, -2.1, 0.47), (3.0, -2.1, 0.47), 0.24, 0.05, 16, ICE, BLUE)
    b.hazard((-3.2, 2.1, 0.47), (3.0, 2.1, 0.47), 0.24, 0.05, 16, ICE, BLUE)


def plasma_condenser(b):
    b.rdeck(1.6, CYAN, rim=BLUE)
    b.lathe([(1.0, 0.42), (1.0, 0.75), (0.85, 0.9), (0.7, 1.05), (0.42, 1.25), (0, 1.25)], 16, style=lambda j, i: ((WHITE, "Base") if j == 0 else ((BLUE, "Base") if j == 2 else (DARK, "Metal"))))
    b.lathe([(0.42, 3.5), (0.72, 3.68), (0.85, 3.85), (0.85, 4.1), (0.5, 4.3), (0.2, 4.4), (0.16, 4.8), (0, 4.8)], 16, style=lambda j, i: ((BLUE, "Base") if j == 1 else ((WHITE, "Base") if j in (3, 4) else (DARK, "Metal"))))
    b.lathe([(0, 3.5), (0.42, 3.5)], 16, color=CYAN, mat="Glow")
    # Esfera de plasma con llamaradas
    b.ico(0.62, 2, loc=(0, 0, 2.38), color=hexcol("0a6fe0"), mat="Glow")
    b.lathe([(0.12, 1.2), (0.08, 1.8)], 8, color=CYAN, mat="Glow")
    b.lathe([(0.08, 2.95), (0.12, 3.5)], 8, color=CYAN, mat="Glow")
    # Cuatro columnas curvas con bobinas
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.tube([polar(0.95, a, 0.6), polar(1.38, a, 1.5), polar(1.42, a, 2.4), polar(1.3, a, 3.3), polar(0.8, a, 3.95)], 0.12, 7, WHITE, sub=5, bands=BLUE)
        for z, r in ((1.75, 1.41), (2.38, 1.42), (3.0, 1.36)):
            b.ring(0.12, 0.23, -0.07, 0.07, 10, xf(polar(r, a, z)), COPPER, "Metal")
        b.rod(polar(1.28, a, 2.38), polar(0.98, a, 2.38), 0.07, 6, DARK, r2=0.03)
        b.ico(0.07, 1, loc=polar(0.95, a, 2.38), color=CYAN, mat="Glow")
    # Bombonas de plasma frío, tubos y panel
    for k in range(3):
        x = -0.55 + k * 0.4
        b.lathe([(0, 0.42), (0.16, 0.42), (0.16, 0.55), (0.13, 0.55), (0.13, 0.95), (0.16, 0.95), (0.16, 1.08), (0, 1.12)], 9, xf((x, -1.25, 0)),
                style=lambda j, i: ((CYAN, "Glow") if j == 3 else (WHITE if j < 5 else BLUE, "Base")))
    b.console((0.85, -1.05, 0.42), 0.6, CYAN, 0.6)
    b.tube([(-0.75, 0.75, 0.7), (-1.2, 1.1, 0.7), (-1.5, 1.2, 0.35), (-1.8, 1.2, -0.2)], 0.09, 6, BLUE, bands=WHITE)
    for k in range(5):
        b.crystal(polar(1.35, 0.9 + k * 0.35, 0.38), 0.32 + 0.12 * (k % 3), 0.08, ICE, (0.25, 0.1 * k, 0), "Metal", 5)


def plasma_condenser_spin(b):
    for r, t, c in ((0.86, 0.35, WHITE), (1.0, -0.5, BLUE)):
        m = xf(rot=(t, 0, 0))
        b.ring(r - 0.05, r + 0.05, -0.05, 0.05, 28, m, style=lambda j, i, c=c: ((c, "Base") if i % 7 else (DARK, "Metal")))
        for k in range(4):
            b.ico(0.085, 1, loc=m @ polar(r, k * TAU / 4), color=CYAN, mat="Glow")


# ----------------------------------------------------------------------------
# Umbra y el final
# ----------------------------------------------------------------------------
def exotic_lab(b):
    b.rdeck(2.5, VIOLET, segs=12, rim=PURPLE_D)
    # Seis muros bajos: los de atrás altos, los de delante abiertos para ver el núcleo
    for k in range(6):
        a = k * TAU / 6
        m = xf(rot=(0, 0, a)) @ face("f", 2.0, 0.42)
        tall = k in (2, 3, 4)
        h = 2.5 if tall else 0.75
        b.cb(m, (2.1, h, 0.22), (0, h / 2, 0), color=OBSID, ch=0.05)
        b.wall(m @ xf((0, 0, 0.1)), 2.0, h - 0.08, 2, 2 if tall else 1, lambda i, j, k=k: PURPLE_D if (i + j + k) % 2 else OBSID_L, (), 0.07)
        if tall:
            b.window(m @ xf((0, 1.65, 0.14)), 1.0, 0.5, VIOLET, 2)
            b.cb(m, (2.2, 0.16, 0.42), (0, h + 0.04, 0), color=WHITE, ch=0.04)
        else:
            b.cb(m, (2.2, 0.1, 0.36), (0, h + 0.02, 0), color=WHITE, ch=0.03)
    for k in range(6):
        a = k * TAU / 6 + PI / 6 - PI / 2
        h = 3.6 if k > 1 else 1.5
        b.lathe([(0.24, 0.42), (0.2, 0.6), (0.17, h), (0.26, h + 0.1), (0, h + 0.35)], 6, xf(polar(2.3, a)), style=lambda j, i: ((VIOLET, "Glow") if j == 3 else ((WHITE if j == 1 else PURPLE_D), "Base")))
    # Garras que contienen el cristal
    b.lathe([(1.05, 0.42), (1.05, 0.65), (0.8, 0.8), (0.55, 1.0), (0, 1.0)], 12, style=lambda j, i: ((PINK, "Glow") if j == 1 and i % 2 else ((WHITE, "Base") if j == 0 else (DARK, "Metal"))))
    for k in range(3):
        a = k * TAU / 3 + PI / 2
        b.tube([polar(0.85, a, 0.7), polar(1.45, a, 1.5), polar(1.5, a, 2.7), polar(0.95, a, 3.7), polar(0.3, a, 4.05)], 0.13, 7, OBSID_L, sub=5, bands=WHITE)
        b.cbox((0.32, 0.3, 0.36), polar(1.47, a, 2.0), (0, 0, a), WHITE, ch=0.06)
        b.cbox((0.05, 0.14, 0.18), polar(1.65, a, 2.0), (0, 0, a), PINK, "Glow", 0.01)
        b.rod(polar(1.35, a, 2.4), polar(0.75, a, 2.4), 0.05, 5, STEEL, r2=0.02)
    b.crystal((0, 0, 1.15), 2.6, 0.5, VIOLET)
    for k in range(5):
        a = k * TAU / 5
        b.crystal(polar(0.3, a, 1.05), 0.85 + 0.2 * (k % 2), 0.17, PINK if k % 2 else VIOLET, (0.5 * math.cos(a + PI / 2), 0.5 * math.sin(a + PI / 2), 0))
    b.lathe([(0.35, 3.95), (0.42, 4.1), (0.2, 4.35), (0.05, 4.9), (0, 4.9)], 8, color=DARK, mat="Metal")
    b.ico(0.13, 1, loc=(0, 0, 4.98), color=PINK, mat="Glow")
    # Tubos con muestras, mesa y consola
    for k, (x, y) in enumerate(((-1.45, 0.7), (-0.75, 1.35), (0.75, 1.35))):
        c = [LIME, PINK, CYAN][k]
        q = xf((x, y, 0.42))
        b.lathe([(0.3, 0), (0.3, 0.22), (0.23, 0.26), (0.23, 1.25), (0.3, 1.3), (0.3, 1.5), (0, 1.56)], 10, q, style=lambda j, i, c=c: ((c, "Glow") if j == 2 and i % 5 else ((DARK, "Metal") if j == 2 else (WHITE, "Base"))))
    b.console((-1.05, -1.15, 0.42), -0.55, VIOLET, 0.75)
    b.cbox((0.9, 0.5, 0.12), (1.15, -1.0, 1.0), (0, 0, 0.6), WHITE)
    b.rod((1.15, -1.0, 0.42), (1.15, -1.0, 0.98), 0.12, 6, DARK)
    b.lathe([(0.12, 0), (0.14, 0.12), (0.05, 0.26), (0.05, 0.36)], 8, xf((1.0, -1.1, 1.06)), PINK, "Glow")
    b.lathe([(0.08, 0), (0.08, 0.3), (0, 0.3)], 8, xf((1.3, -0.9, 1.06)), LIME, "Glow")
    b.tube([(1.1, 1.1, 0.7), (1.8, 1.5, 0.8), (2.3, 1.7, 0.4), (2.6, 1.8, -0.3)], 0.1, 6, BLACK, bands=PURPLE)


def exotic_lab_spin(b):
    for r, t, u, c in ((0.95, 0.45, 0.0, WHITE), (1.12, -0.4, 0.35, PURPLE)):
        m = xf(rot=(t, u, 0))
        b.ring(r - 0.05, r + 0.05, -0.06, 0.06, 30, m, style=lambda j, i, c=c: ((c, "Base") if i % 6 else (PINK, "Glow")))
        for k in range(3):
            q = m @ xf(polar(r, k * TAU / 3 + u), (0, 0, k * TAU / 3 + u))
            b.cbox((0.2, 0.2, 0.2), q.translation, q.to_euler(), DARK, "Metal", 0.04)


def node_station(b):
    """El Nodo: un anillo de veinte metros sobre su propia estación."""
    C = Vector((0, 0, 10.4))
    ring_m = xf(C, (PI / 2, 0, 0))          # el eje del anillo mira al frente (-Y)
    R = 8.0
    n = 24

    def tor(a, t, h, R=R, rr=0.95):
        # a: vuelta grande, t: vuelta pequeña
        r = R + math.cos(t) * (rr + h)
        return ring_m @ Vector((math.cos(a) * r, math.sin(a) * r, math.sin(t) * (rr + h) * 1.15))
    # Alma oscura con blindaje por placas
    for i in range(n):
        a0, a1 = i * TAU / n, (i + 1) * TAU / n
        b.panel(lambda u, v, h: tor(u, v, h), a0, a1, 0, TAU, -0.2, 0.0, 1, 10, 0, DARK, "Metal")
        for j in range(8):
            t0 = j * TAU / 8 + PI / 8
            if j == 3:
                continue        # cara interior: canal de luz
            if (i * 5 + j * 3) % 13 == 0:
                continue
            c = ORANGE if i % 6 == 0 else (GREY if (i + j) % 3 == 0 else WHITE)
            b.panel(lambda u, v, h: tor(u, v, h), a0 + 0.012, a1 - 0.012, t0 + 0.04, t0 + TAU / 8 - 0.04, 0.0, 0.13, 1, 2, 0, c)
        b.panel(lambda u, v, h: tor(u, v, h), a0 + 0.015, a1 - 0.015, PI - 0.3, PI + 0.3, 0.02, 0.14, 2, 2, 0, PINK if i % 2 else VIOLET, "Glow")
        for sd in (-1, 1):
            b.panel(lambda u, v, h: tor(u, v, h), a0 + 0.04, a1 - 0.04, sd * PI / 2 - 0.07, sd * PI / 2 + 0.07, 0.13, 0.2, 1, 1, 0, CYAN, "Glow")
    # Ocho emisores que apuntan al centro
    for k in range(8):
        a = k * TAU / 8 + PI / 8
        q = ring_m @ xf(rot=(0, 0, a))
        b.cb(q, (2.3, 1.7, 2.7), (R + 0.1, 0, 0), color=OBSID_L, ch=0.3)
        b.cb(q, (1.5, 1.9, 2.2), (R + 0.55, 0, 0), color=ORANGE, ch=0.2)
        b.cb(q, (0.5, 1.2, 1.7), (R + 1.35, 0, 0), color=WHITE, ch=0.12)
        for sd in (-1, 1):
            b.cb(q, (1.0, 0.7, 0.12), (R + 0.2, 0, sd * 1.36), color=CYAN, mat="Glow", ch=0.03)
            b.cb(q, (0.7, 0.16, 0.5), (R - 1.25, sd * 0.45, 0), (0, 0, -sd * 0.35), WHITE, ch=0.05)
        b.lathe([(0.5, 0), (0.34, 0.6), (0.14, 1.0), (0, 1.0)], 10, q @ xf((R - 0.95, 0, 0), (0, -PI / 2, 0)), style=lambda j, i: ((PINK, "Glow") if j else (DARK, "Metal")))
    # Base: dos torres que abrazan el anillo y una sala de mando
    b.deck(12.6, 6.0, PINK, h=0.6, tiles=(11, 5), rim=PURPLE, foot=6.0)
    for sd in (-1, 1):
        def leg(u, v, h, sd=sd):
            # u 0..1 subiendo, v alrededor
            w = 1.55 - 0.65 * u
            x = sd * (3.0 + 2.55 * u ** 1.6)
            return Vector((x + math.cos(v) * (w + h), math.sin(v) * (w * 1.25 + h), 0.6 + u * 4.9))
        b.panel(leg, 0, 1, 0, TAU, -0.2, 0.0, 6, 8, 0, DARK, "Metal")
        for i in range(5):
            for j in range(8):
                c = ORANGE if i == 4 else (PURPLE if i == 0 else (GREY if (i + j) % 4 == 0 else WHITE))
                b.panel(leg, i / 5 + 0.012, (i + 1) / 5 - 0.012, j * TAU / 8 + 0.03, (j + 1) * TAU / 8 - 0.03, 0, 0.12, 1, 1, 0, c)
        for y in (-1, 1):
            b.tube([(sd * 5.6, y * 2.3, 0.6), (sd * 6.6, y * 2.1, 2.6), (sd * 7.0, y * 1.5, 5.2)], 0.24, 8, ORANGE, sub=5, bands=WHITE)
            b.cbox((0.9, 0.9, 0.7), (sd * 5.6, y * 2.3, 0.85), color=DARK, mat="Metal", ch=0.12)
    # Sala de mando bajo el anillo
    b.lathe([(2.0, 0.6), (2.0, 1.1), (1.8, 1.25), (1.8, 2.1), (1.95, 2.2), (1.95, 2.4), (1.1, 2.85), (0, 2.9)], 12, xf((0, -0.6, 0)),
            style=lambda j, i: ((CYAN, "Glow") if j == 2 and i % 3 else ((ORANGE, "Base") if j in (4, 5) else ((DARK, "Metal") if j in (1, 2, 3) else (WHITE, "Base")))))
    b.door(xf((0, -0.6, 0.62)) @ face("f", 1.95), 1.1, 1.5, ORANGE)
    b.dish(xf((-0.5, -0.5, 2.9), (0.7, -0.3, 0)), 0.7)
    b.whip((0.9, -0.4, 2.75), 1.8)
    # Conductos de plasma, reactores y barandillas
    for sd in (-1, 1):
        b.tank((sd * 5.3, -2.1, 0.6), 0.5, 2.0, WHITE, PURPLE, PINK)
        b.tank((sd * 4.1, -2.3, 0.6), 0.4, 1.5, WHITE, ORANGE, PINK)
        b.tube([(sd * 1.7, -1.3, 1.0), (sd * 2.6, -2.0, 1.1), (sd * 3.7, -2.3, 1.2)], 0.14, 7, BLACK, bands=PINK)
        b.tube([(sd * 1.6, 0.6, 1.2), (sd * 2.4, 1.6, 1.0), (sd * 3.0, 1.4, 2.2)], 0.16, 7, COPPER, "Metal")
        b.rail([(sd * 6.1, -2.8, 0.62), (sd * 1.6, -2.85, 0.62)], 0.6, YELLOW, 5)
        b.console((sd * 2.35, -1.5, 0.6), sd * 0.3, PINK, 0.9)
    b.hazard((-1.3, -2.85, 0.65), (1.3, -2.85, 0.65), 0.22, 0.06, 8)


def node_station_spin(b):
    """Aro interior que gira dentro del Nodo (eje Y de Blender)."""
    m = xf(rot=(PI / 2, 0, 0))
    b.ring(5.55, 5.85, -0.22, 0.22, 48, m, style=lambda j, i: (((WHITE if i % 12 < 8 else ORANGE), "Base")))
    b.ring(5.42, 5.56, -0.12, 0.12, 48, m, style=lambda j, i: ((PINK, "Glow") if i % 4 else (DARK, "Metal")))
    for k in range(12):
        a = k * TAU / 12
        q = m @ xf(rot=(0, 0, a))
        b.cb(q, (0.7, 0.55, 0.7), (5.75, 0, 0), color=OBSID_L if k % 2 else ORANGE, ch=0.1)
        b.lathe([(0.16, 0), (0.1, 0.5), (0, 0.8)], 6, q @ xf((5.42, 0, 0), (0, -PI / 2, 0)), CYAN if k % 2 else PINK, "Glow")


def transmitter(b):
    b.rdeck(3.6, PINK, segs=20, rim=PURPLE)
    # Sala de radio
    b.lathe([(2.35, 0.42), (2.35, 0.8), (2.15, 0.95), (2.05, 1.95), (2.2, 2.05), (2.2, 2.3), (1.4, 2.75), (0.9, 2.95), (0.9, 3.15), (0, 3.15)], 12,
            style=lambda j, i: ((DARK, "Metal") if j in (0, 1, 3) else ((ORANGE, "Base") if j in (4, 5) else ((GREY if i % 4 == 0 else WHITE), "Base"))))
    for k in range(12):
        a = k * TAU / 12 + PI / 12
        m = xf(rot=(0, 0, a)) @ face("f", 2.06, 1.45)
        if k == 0:
            b.door(xf(rot=(0, 0, a)) @ face("f", 2.1, 0.62), 0.75, 1.2)
        elif k % 3 == 2:
            b.vent(m, 0.7, 0.6)
        else:
            b.window(m, 0.72, 0.5, CYAN if k % 2 else PINK)
    # Torre de celosía con anillos emisores que se encogen
    b.truss((0, 0, 3.1), (0, 0, 13.4), 1.5, 13, WHITE, 0.07, w2=0.42)
    b.tube([(0, 0, 3.1), (0.05, 0, 8.0), (0, 0, 13.5)], 0.16, 7, BLACK, sub=12, bands=PINK)
    for z, r in ((5.2, 1.65), (8.0, 1.35), (10.6, 1.05)):
        b.ring(r - 0.1, r + 0.1, z - 0.1, z + 0.1, 28, style=lambda j, i: ((PINK, "Glow") if i % 7 else (DARK, "Metal")))
        b.ring(r + 0.1, r + 0.2, z - 0.05, z + 0.05, 28, color=WHITE)
        for k in range(4):
            a = k * TAU / 4
            b.rod(polar(0.3, a, z - 0.25), polar(r - 0.08, a, z), 0.05, 5, ORANGE, "Base")
            b.cbox((0.34, 0.34, 0.34), polar(r + 0.08, a, z), (0, 0, a), ORANGE, ch=0.07)
    # Punta
    b.lathe([(0.45, 13.3), (0.6, 13.45), (0.6, 13.7), (0.3, 13.9)], 12, style=lambda j, i: ((ORANGE, "Base") if j == 1 else (DARK, "Metal")))
    b.lathe([(0.18, 13.8), (0.3, 14.1), (0.3, 14.7), (0.08, 15.6), (0, 15.6)], 8, color=PINK, mat="Glow")
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        b.tube([polar(0.5, a, 13.6), polar(0.62, a, 14.4), polar(0.3, a, 15.1)], 0.05, 5, WHITE, sub=4)
    # Gran plato a media altura, inclinado al cielo del frente
    d = BKit(12)
    Rr = 2.45

    def bowl(a, r, h):
        return Vector((math.cos(a) * r, math.sin(a) * r, 0.17 * r * r + h))
    for i in range(12):
        for j, (r0, r1) in enumerate(((0.35, 1.1), (1.12, 1.85), (1.87, Rr))):
            c = ORANGE if j == 2 and i % 3 == 0 else (GREY if (i + j) % 4 == 0 else WHITE)
            d.panel(bowl, i * TAU / 12 + 0.012 / r1, (i + 1) * TAU / 12 - 0.012 / r1, r0, r1, -0.05, 0.03, 2, 2, 0, c)
        d.panel(bowl, i * TAU / 12 - 0.02, i * TAU / 12 + 0.02, 0.3, Rr, -0.2, -0.05, 1, 4, 0, DARK, "Metal")
    d.panel(bowl, 0, TAU, Rr - 0.04, Rr + 0.08, -0.12, 0.1, 36, 1, 0, ORANGE)
    d.lathe([(0.55, -0.35), (0.5, 0.05), (0.3, 0.2), (0, 0.2)], 12, color=DARK, mat="Metal")
    for k in range(3):
        a = k * TAU / 3 + PI / 2
        d.rod(bowl(a, 1.9, 0.02), (0, 0, 2.25), 0.05, 5, ORANGE, "Base")
    d.lathe([(0.12, 1.75), (0.3, 1.95), (0.3, 2.25), (0.14, 2.42), (0, 2.42)], 10, style=lambda j, i: ((PINK, "Glow") if j == 0 else (WHITE, "Base")))
    b.add(d, xf((0.55, -0.95, 6.55), (0.85, 0.42, 0)))
    b.tube([(0.1, -0.1, 6.0), (0.25, -0.45, 6.2), (0.45, -0.8, 6.45)], 0.2, 7, DARK, "Metal")
    b.dish(xf((-0.75, 0.35, 9.3), (-0.5, -0.9, 0)), 0.85, tip=PINK)
    b.dish(xf((0.6, 0.35, 11.6), (-0.4, 0.9, 0)), 0.6, tip=PINK)
    # Tirantes, energía y consolas
    for k in range(6):
        a = k * TAU / 6 + PI / 6
        b.rod(polar(3.35, a, 0.5), polar(0.4, a, 10.0), 0.03, 4, DARK)
        b.cbox((0.55, 0.42, 0.45), polar(3.3, a, 0.6), (0, 0, a), PURPLE if k % 2 else ORANGE, ch=0.09)
        b.cbox((0.06, 0.2, 0.14), polar(3.6, a, 0.66), (0, 0, a), PINK, "Glow", 0.01)
    for k in range(4):
        a = PI * 0.33 + k * 0.42
        b.tank(polar(2.9, a, 0.42), 0.28, 1.35, WHITE, PURPLE, None, 10)
    b.console((-0.75, -2.85, 0.42), -0.2, PINK, 0.85)
    b.console((0.75, -2.85, 0.42), 0.2, CYAN, 0.85)
    b.ladder((-0.55, -0.45, 3.1), (-0.25, -0.2, 11.0), 0.36, YELLOW)


BUILDINGS = {
    "beacon": beacon, "workshop": workshop, "solar": solar, "lamp": lamp, "charger": charger, "pylon": pylon,
    "battery": battery, "refinery": refinery, "harvester": harvester, "extractor": extractor,
    "greenhouse": greenhouse, "radar": radar, "garage": garage, "drydock": drydock,
    "geothermal": geothermal, "foundry": foundry, "robot_factory": robot_factory, "dorm": dorm,
    "cryo_drill": cryo_drill, "shipyard": shipyard, "plasma_condenser": plasma_condenser,
    "exotic_lab": exotic_lab, "node_station": node_station, "transmitter": transmitter,
}
SPIN = {"beacon": beacon_spin, "harvester": harvester_spin, "extractor": extractor_spin, "radar": radar_spin,
        "geothermal": geothermal_spin, "robot_factory": robot_factory_spin, "cryo_drill": cryo_drill_spin,
        "plasma_condenser": plasma_condenser_spin, "exotic_lab": exotic_lab_spin, "node_station": node_station_spin}

FILE = {"node_station": "bld_node"}      # nombre de archivo distinto (también lo usa el final)


def build_all(only=()):
    jobs = [(FILE.get(k, "bld_" + k), k, f) for k, f in BUILDINGS.items()] + [(FILE.get(k, "bld_" + k) + "_spin", k, f) for k, f in SPIN.items()]
    for i, (name, key, fn) in enumerate(jobs):
        if only and key not in only:
            continue
        base.reset_scene()
        b = BKit(700 + i)
        fn(b)
        b.bake_ao(probes=(0.12, 0.22, 0.35, 0.5))
        tris = sum(len(f.verts) - 2 for f in b.bm.faces)
        top = max(v.co.z for v in b.bm.verts)
        rad = max(math.hypot(v.co.x, v.co.y) for v in b.bm.verts)
        b.build(name)
        base.export(name)
        print("%s: %d triángulos, alto %.1f m, radio %.1f m" % (name, tris, top, rad))


if __name__ == "__main__":
    build_all([a for a in sys.argv[2:] if a in BUILDINGS])
