"""Modelos pequeños de cada objeto del inventario (para los iconos de la interfaz).

Uso:
    python tools/blender/build_items.py <carpeta_salida>

Reutiliza el Builder y la paleta de build_models.py. Cada modelo se llama item_<id>.glb,
está centrado en el origen y cabe en una caja de ~1 m. tools/icons/render_icons.gd los
fotografía y guarda los PNG en assets/icons/.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import build_models as bm  # noqa: E402  (importa bpy y prepara OUT)

from build_models import P, hexcol, mix, single  # noqa: E402


def wood(b):
    for i, (x, y) in enumerate([(-0.22, 0), (0.22, 0), (0, 0.32)]):
        b.cyl(0.2, 0.2, 1.0, 7, loc=(x, 0, 0.2 + y * 0.9), rot=(0, math.pi / 2, 0.15 * i), color=P["bark"])
        b.cyl(0.17, 0.17, 1.02, 7, loc=(x, 0, 0.2 + y * 0.9), rot=(0, math.pi / 2, 0.15 * i), color=hexcol("c8a070"))


def fiber(b):
    for i in range(9):
        a = i / 9 * math.tau
        b.blade(0.12, 1.0, loc=(math.cos(a) * 0.08, math.sin(a) * 0.08, 0), rot=(0.25 * math.cos(a), 0.25 * math.sin(a), a), color=mix(P["fiber"], P["leaf_l"], (i % 3) / 3), bend=0.15)
    b.torus(0.12, 0.04, 10, 5, loc=(0, 0, 0.4), color=hexcol("c8a070"))


def stone(b):
    b.ico(0.42, 1, loc=(-0.15, 0, 0.35), color=P["rock"], noise=0.2)
    b.ico(0.3, 1, loc=(0.3, 0.1, 0.25), color=P["rock_d"], noise=0.2)


def ore(col):
    def fn(b):
        b.ico(0.45, 1, loc=(0, 0, 0.4), scale=(1.1, 1, 0.9), color=P["rock_d"], noise=0.18)
        for i in range(6):
            a = i / 6 * math.tau + 0.3
            b.ico(0.16, 0, loc=(math.cos(a) * 0.38, math.sin(a) * 0.34, 0.4 + 0.2 * math.sin(a * 2)), color=col, mat="Metal")
    return fn


def scrap(b):
    b.box((0.7, 0.5, 0.08), loc=(0, 0, 0.1), rot=(0.1, 0.2, 0.4), color=P["metal_d"])
    b.box((0.5, 0.12, 0.12), loc=(0.1, 0.1, 0.3), rot=(0.3, 0, -0.6), color=P["paint"])
    b.cyl(0.12, 0.12, 0.5, 6, loc=(-0.2, -0.1, 0.35), rot=(1.2, 0.3, 0), color=P["metal"], mat="Metal")
    b.box((0.25, 0.25, 0.25), loc=(0.25, -0.2, 0.25), rot=(0.5, 0.5, 0), color=P["hull_d"])


def crystal(col, glow=True):
    def fn(b):
        for i, (h, a, r) in enumerate([(1.0, 0, 0), (0.7, 0.5, 0.35), (0.6, -0.6, 0.3)]):
            b.cyl(0.16, 0.0, h, 5, loc=(math.sin(a) * r, math.cos(a) * r * 0.5, h / 2), rot=(a * 0.5, -a * 0.3, 0), color=col, mat="Glow" if glow and i == 0 else "Metal")
    return fn


def pollen(b):
    b.ico(0.32, 2, loc=(0, 0, 0.45), color=hexcol("ffd36a"), mat="Glow")
    for i in range(10):
        a = i / 10 * math.tau
        b.ico(0.07, 0, loc=(math.cos(a) * 0.38, math.sin(a) * 0.38, 0.45 + 0.15 * math.sin(a * 3)), color=hexcol("ff9ad8"), mat="Glow")


def sap(b):
    b.sphere(0.32, 10, 6, loc=(0, 0, 0.35), color=hexcol("e8a040"), mat="Glow")
    b.cyl(0.25, 0.0, 0.5, 10, loc=(0, 0, 0.8), color=hexcol("e8a040"), mat="Glow")


def coin(b):
    for i in range(3):
        b.cyl(0.34, 0.34, 0.08, 14, loc=(0.05 * i, 0.03 * i, 0.06 + i * 0.09), color=hexcol("dfe6f0"), mat="Metal")
    b.cyl(0.2, 0.2, 0.02, 6, loc=(0.1, 0.06, 0.3), color=hexcol("5cf3ff"), mat="Glow")


def robot_core(b):
    b.box((0.5, 0.5, 0.5), loc=(0, 0, 0.4), rot=(0, 0, 0.785), color=P["metal_d"], mat="Metal")
    b.ico(0.22, 1, loc=(0, 0, 0.4), scale=(1.2, 1.2, 1.2), color=P["eye"], mat="Glow")
    b.torus(0.38, 0.04, 14, 4, loc=(0, 0, 0.4), color=P["paint2"])


def echo(b):
    b.cyl(0.3, 0.12, 0.9, 6, loc=(0, 0, 0.45), color=P["uri_d"])
    for i in range(3):
        b.box((0.42, 0.04, 0.03), loc=(0, -0.2, 0.25 + i * 0.22), rot=(0, 0, 0), color=P["glow_pink"], mat="Glow")


def plate(b):
    for i in range(3):
        b.box((0.8, 0.55, 0.08), loc=(0.03 * i, -0.02 * i, 0.06 + i * 0.1), rot=(0, 0, 0.08 * i), color=P["iron"], mat="Metal")


def wire(b):
    b.cyl(0.14, 0.14, 0.7, 10, loc=(0, 0, 0.4), rot=(math.pi / 2, 0, 0), color=P["wood_plank"])
    for i in range(6):
        b.torus(0.25, 0.05, 14, 4, loc=(0, -0.25 + i * 0.1, 0.4), rot=(math.pi / 2, 0, 0), color=hexcol("e08a3a"), mat="Metal")


def jar(col):
    def fn(b):
        b.cyl(0.3, 0.3, 0.6, 10, loc=(0, 0, 0.35), color=col, mat="Glow")
        b.cyl(0.32, 0.32, 0.1, 10, loc=(0, 0, 0.7), color=P["metal_d"], mat="Metal")
        b.cyl(0.32, 0.32, 0.06, 10, loc=(0, 0, 0.04), color=P["metal_d"], mat="Metal")
    return fn


def solar_cell(b):
    b.box((0.8, 0.6, 0.05), loc=(0, 0, 0.35), rot=(0.5, 0, 0), color=hexcol("1a3a8a"), mat="Metal")
    for i in range(3):
        b.box((0.02, 0.6, 0.06), loc=(-0.27 + i * 0.27, 0, 0.36), rot=(0.5, 0, 0), color=P["metal"])
    b.box((0.08, 0.08, 0.35), loc=(0, 0.05, 0.15), color=P["metal_d"])


def circuit(b):
    b.box((0.8, 0.6, 0.05), loc=(0, 0, 0.05), color=hexcol("1f7d4e"))
    for (x, y) in [(-0.2, 0.1), (0.15, -0.1), (0.25, 0.15)]:
        b.box((0.16, 0.16, 0.08), loc=(x, y, 0.12), color=P["dark"])
    for i in range(4):
        b.box((0.6, 0.02, 0.02), loc=(0, -0.24 + i * 0.16, 0.09), color=hexcol("ffd36a"), mat="Metal")
    b.ico(0.05, 0, loc=(-0.3, -0.2, 0.12), color=P["glow_green"], mat="Glow")


def fuel_cell(col):
    def fn(b):
        b.cyl(0.22, 0.22, 0.8, 8, loc=(0, 0, 0.45), color=P["metal"], mat="Metal")
        b.cyl(0.18, 0.18, 0.6, 8, loc=(0, 0, 0.45), color=col, mat="Glow", scale=(1.25, 1.25, 1))
        b.cyl(0.1, 0.1, 0.12, 8, loc=(0, 0, 0.9), color=P["metal_d"], mat="Metal")
    return fn


def ingot(col):
    def fn(b):
        for i, (x, y, z) in enumerate([(-0.2, 0, 0.1), (0.2, 0, 0.1), (0, 0, 0.3)]):
            b.cyl(0.32, 0.22, 0.18, 4, loc=(x, y, z), rot=(0, 0, math.pi / 4), color=col, mat="Metal", scale=(1.4, 0.7, 1))
    return fn


def obsidian(b):
    b.ico(0.4, 0, loc=(0, 0, 0.4), scale=(0.8, 0.6, 1.3), color=hexcol("1e1a24"), mat="Metal")
    b.ico(0.25, 0, loc=(0.3, 0.1, 0.25), scale=(0.8, 0.6, 1.2), color=hexcol("2a2234"), mat="Metal")


def magma_glass(b):
    b.ico(0.38, 1, loc=(0, 0, 0.4), scale=(1, 1, 1.2), color=hexcol("ff6a1a"), mat="Glow")
    b.ico(0.2, 0, loc=(0.32, 0.1, 0.25), color=hexcol("ffb040"), mat="Glow")


def ice(b):
    b.box((0.55, 0.55, 0.55), loc=(0, 0, 0.3), rot=(0.2, 0.3, 0.4), color=hexcol("bfe8ff"), mat="Metal")
    b.box((0.3, 0.3, 0.3), loc=(0.35, 0.2, 0.2), rot=(0.5, 0.1, 0.2), color=hexcol("9ad8f0"), mat="Metal")


def pearl(b):
    b.sphere(0.36, 14, 8, loc=(0, 0, 0.4), color=hexcol("f4ecff"), mat="Metal")
    b.cyl(0.45, 0.35, 0.12, 12, loc=(0, 0, 0.06), color=hexcol("8a9ab8"))


def hull_frame(b):
    for x in (-0.35, 0.35):
        b.box((0.08, 0.08, 0.9), loc=(x, 0, 0.45), color=P["hull_d"], mat="Metal")
        b.box((0.08, 0.08, 0.9), loc=(0, x, 0.45), color=P["hull_d"], mat="Metal")
    for z in (0.08, 0.85):
        b.box((0.8, 0.08, 0.08), loc=(0, -0.35, z), color=P["hull"], mat="Metal")
        b.box((0.8, 0.08, 0.08), loc=(0, 0.35, z), color=P["hull"], mat="Metal")
    b.box((0.08, 0.08, 1.1), loc=(0, -0.35, 0.45), rot=(0, 0.9, 0), color=P["paint"])


def exotic(b):
    b.ico(0.3, 2, loc=(0, 0, 0.45), color=hexcol("c07aff"), mat="Glow")
    b.torus(0.42, 0.03, 16, 4, loc=(0, 0, 0.45), rot=(0.6, 0, 0), color=hexcol("ff7ae0"), mat="Glow")
    b.torus(0.46, 0.03, 16, 4, loc=(0, 0, 0.45), rot=(-0.6, 0.4, 0), color=hexcol("5cf3ff"), mat="Glow")


def node_core(b):
    b.ico(0.28, 2, loc=(0, 0, 0.5), color=hexcol("ffffff"), mat="Glow")
    b.torus(0.45, 0.06, 18, 5, loc=(0, 0, 0.5), rot=(math.pi / 2, 0, 0), color=P["metal"], mat="Metal")
    b.torus(0.45, 0.06, 18, 5, loc=(0, 0, 0.5), rot=(math.pi / 2, 0, math.pi / 2), color=P["metal"], mat="Metal")


ITEMS = {
    "wood": wood, "fiber": fiber, "stone": stone,
    "iron_ore": ore(P["iron"]), "copper_ore": ore(P["copper"]), "scrap": scrap,
    "crystal": crystal(P["crystal"]), "pollen": pollen, "sap": sap, "titanium_coin": coin,
    "robot_core": robot_core, "echo": echo, "iron_plate": plate, "copper_wire": wire,
    "bioresin": jar(hexcol("9cff6a")), "solar_cell": solar_cell, "circuit": circuit,
    "fuel_cell": fuel_cell(hexcol("5cf3ff")), "sulfur": crystal(hexcol("f0e040"), False),
    "obsidian": obsidian, "titanium": ingot(hexcol("e0e8f8")), "magma_glass": magma_glass,
    "alloy": ingot(hexcol("9ab0d0")), "ice": ice, "pearl": pearl,
    "cold_plasma": fuel_cell(hexcol("9ad8ff")), "hull_frame": hull_frame, "exotic_matter": exotic,
    "node_shard": crystal(hexcol("ffffff")), "node_core": node_core,
}

if __name__ == "__main__":
    for i, (k, fn) in enumerate(ITEMS.items()):
        single("item_" + k, fn, seed=900 + i)
