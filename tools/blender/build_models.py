"""Genera todos los modelos 3D del juego con Blender (bpy) y los exporta como .glb.

Uso:
    blender --background --python tools/blender/build_models.py -- <carpeta_salida>
    # o, con el módulo bpy de pip:
    python tools/blender/build_models.py <carpeta_salida>

Estilo: low-poly estilizado, sombreado plano y color por vértice. Cada modelo usa
como mucho dos materiales: "Base" (color por vértice, iluminado) y "Glow" (color por
vértice, emisivo). Godot sustituye esos materiales por sus propios shaders al cargar.
Todo es determinista (semilla fija) para que las exportaciones sean reproducibles.
"""
import math
import os
import random
import sys

import bpy  # bpy antes que bmesh (necesario con el módulo de pip)
import bmesh
from mathutils import Matrix, Vector, Euler

OUT = None
argv = sys.argv
if "--" in argv:
    rest = argv[argv.index("--") + 1:]
    OUT = rest[0] if rest else None
elif len(argv) > 1 and not argv[1].startswith("-"):
    OUT = argv[1]
OUT = OUT or os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models")
OUT = os.path.abspath(OUT)
os.makedirs(OUT, exist_ok=True)


# ----------------------------------------------------------------------------
# Utilidades
# ----------------------------------------------------------------------------

def hexcol(h, a=1.0):
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return (r, g, b, a)


def mix(c1, c2, t):
    return tuple(c1[i] * (1 - t) + c2[i] * t for i in range(4))


def jitter(c, rng, amt=0.06):
    return tuple(max(0.0, min(1.0, c[i] + rng.uniform(-amt, amt))) for i in range(3)) + (c[3],)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    if name == "Glow":
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 3.0
    if name == "Metal":
        bsdf.inputs["Metallic"].default_value = 0.6
        bsdf.inputs["Roughness"].default_value = 0.45
    return mat


class Builder:
    """Acumula piezas en un bmesh con color por cara y material por cara."""

    MATS = ["Base", "Glow", "Metal"]

    def __init__(self, seed=0):
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.color.new("Col")
        self.rng = random.Random(seed)

    def _finish(self, geom_verts, color, mat="Base", jitter_amt=0.0):
        faces = set()
        for v in geom_verts:
            for f in v.link_faces:
                faces.add(f)
        mi = self.MATS.index(mat)
        for f in faces:
            c = jitter(color, self.rng, jitter_amt) if jitter_amt else color
            f.material_index = mi
            for loop in f.loops:
                loop[self.col] = c
        return list(faces)

    def _xf(self, verts, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
        S = Matrix.Diagonal(Vector((scale[0], scale[1], scale[2], 1.0)))
        R = Euler(rot).to_matrix().to_4x4()
        T = Matrix.Translation(Vector(loc))
        bmesh.ops.transform(self.bm, matrix=T @ R @ S, verts=verts)

    def box(self, size, loc=(0, 0, 0), rot=(0, 0, 0), color=(1, 1, 1, 1), mat="Base", jit=0.0):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = r["verts"]
        self._xf(verts, loc, rot, size)
        return self._finish(verts, color, mat, jit)

    def cyl(self, r1, r2, depth, segs=8, loc=(0, 0, 0), rot=(0, 0, 0), color=(1, 1, 1, 1), mat="Base", jit=0.0, scale=(1, 1, 1)):
        r = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs,
                                  radius1=r1, radius2=r2, depth=depth)
        verts = r["verts"]
        self._xf(verts, loc, rot, scale)
        return self._finish(verts, color, mat, jit)

    def ico(self, radius, subd=1, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), color=(1, 1, 1, 1), mat="Base", noise=0.0, jit=0.0):
        r = bmesh.ops.create_icosphere(self.bm, subdivisions=subd, radius=radius)
        verts = r["verts"]
        if noise:
            for v in verts:
                v.co *= 1.0 + self.rng.uniform(-noise, noise)
        self._xf(verts, loc, rot, scale)
        return self._finish(verts, color, mat, jit)

    def sphere(self, radius, segs=10, rings=6, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), color=(1, 1, 1, 1), mat="Base"):
        r = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=radius)
        verts = r["verts"]
        self._xf(verts, loc, rot, scale)
        return self._finish(verts, color, mat)

    def torus(self, R, r, segs=12, csegs=6, loc=(0, 0, 0), rot=(0, 0, 0), color=(1, 1, 1, 1), mat="Base"):
        verts_all = []
        rings = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            ring = []
            for j in range(csegs):
                b = 2 * math.pi * j / csegs
                x = (R + r * math.cos(b)) * math.cos(a)
                y = (R + r * math.cos(b)) * math.sin(a)
                z = r * math.sin(b)
                v = self.bm.verts.new((x, y, z))
                ring.append(v)
                verts_all.append(v)
            rings.append(ring)
        for i in range(segs):
            for j in range(csegs):
                a = rings[i][j]
                b = rings[(i + 1) % segs][j]
                c = rings[(i + 1) % segs][(j + 1) % csegs]
                d = rings[i][(j + 1) % csegs]
                self.bm.faces.new((a, b, c, d))
        self._xf(verts_all, loc, rot)
        return self._finish(verts_all, color, mat)

    def blade(self, w, h, loc=(0, 0, 0), rot=(0, 0, 0), color=(1, 1, 1, 1), mat="Base", bend=0.0):
        """Hoja plana de doble cara (triángulo alargado con 2 segmentos)."""
        pts = [(-w / 2, 0, 0), (w / 2, 0, 0), (w * 0.35, bend * 0.5, h * 0.5), (-w * 0.35, bend * 0.5, h * 0.5), (0, bend, h)]
        vs = [self.bm.verts.new(p) for p in pts]
        self.bm.faces.new((vs[0], vs[1], vs[2], vs[3]))
        self.bm.faces.new((vs[3], vs[2], vs[4]))
        # cara trasera
        vb = [self.bm.verts.new(p) for p in pts]
        self.bm.faces.new((vb[3], vb[2], vb[1], vb[0]))
        self.bm.faces.new((vb[4], vb[2], vb[3]))
        allv = vs + vb
        self._xf(allv, loc, rot)
        return self._finish(allv, color, mat)

    def build(self, name):
        me = bpy.data.meshes.new(name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(me)
        self.bm.free()
        # El exportador glTF usa el atributo de color activo
        ca = me.color_attributes.get("Col")
        if ca is not None:
            me.color_attributes.active_color = ca
            me.color_attributes.render_color_index = me.color_attributes.find("Col")
        for m in self.MATS:
            me.materials.append(get_material(m))
        # Quita materiales no usados
        used = {p.material_index for p in me.polygons}
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        for p in me.polygons:
            p.use_smooth = False
        # compacta materiales
        remap = {}
        new_mats = []
        for i, m in enumerate(me.materials):
            if i in used:
                remap[i] = len(new_mats)
                new_mats.append(m)
        idx = [remap.get(p.material_index, 0) for p in me.polygons]
        me.materials.clear()
        for m in new_mats:
            me.materials.append(m)
        for p, i in zip(me.polygons, idx):
            p.material_index = i
        return obj


def export(name, objects=None):
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    objs = objects if objects is not None else list(bpy.context.scene.objects)
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_apply=True, export_yup=True, export_animations=False,
                              export_materials="EXPORT")
    print("exportado", path)


def single(name, fn, seed=0):
    reset_scene()
    b = Builder(seed)
    fn(b)
    b.build(name)
    export(name)


# ----------------------------------------------------------------------------
# Paleta
# ----------------------------------------------------------------------------
P = {
    "bark": hexcol("5b4636"), "bark_dark": hexcol("3d2f26"), "bark_glow": hexcol("2f3a3a"),
    "leaf": hexcol("2f8f4e"), "leaf_l": hexcol("4fbf5a"), "leaf_d": hexcol("1d5e3a"), "leaf_teal": hexcol("1f7d72"),
    "leaf_blue": hexcol("2a6fb0"), "leaf_pink": hexcol("c25a9c"),
    "rock": hexcol("7a8075"), "rock_d": hexcol("565c55"), "moss": hexcol("4d7a3a"),
    "iron": hexcol("9aa0a8"), "copper": hexcol("3fb59a"), "crystal": hexcol("4aa8ff"), "pink": hexcol("ff6fc8"),
    "glow_cyan": hexcol("4ff7e0"), "glow_green": hexcol("9cff6a"), "glow_pink": hexcol("ff7ae0"),
    "metal": hexcol("b8bcc4"), "metal_d": hexcol("5d636e"), "paint": hexcol("e2733a"), "paint2": hexcol("e8c547"),
    "hull": hexcol("d7dbe0"), "hull_d": hexcol("7b8794"), "dark": hexcol("23262b"), "rubber": hexcol("2a2a2e"),
    "eye": hexcol("5cf3ff"), "red": hexcol("e04848"), "wood_plank": hexcol("8a6b4a"), "fiber": hexcol("9cbf5a"),
    "white": hexcol("f2f2f2"), "uri": hexcol("6c5fa8"), "uri_d": hexcol("413a6e"),
}


# ----------------------------------------------------------------------------
# Vegetación
# ----------------------------------------------------------------------------

def tree_fronda(seed, tall=1.0, palette=("leaf", "leaf_l", "leaf_d")):
    def fn(b):
        rng = b.rng
        h = rng.uniform(5.0, 7.0) * tall
        b.cyl(0.45, 0.22, h, 7, loc=(0, 0, h / 2), color=P["bark"], jit=0.03)
        # raíces
        for i in range(4):
            a = i * math.pi / 2 + rng.uniform(-0.3, 0.3)
            b.cyl(0.18, 0.05, 1.2, 5, loc=(math.cos(a) * 0.45, math.sin(a) * 0.45, 0.25), rot=(math.sin(a) * 1.0, -math.cos(a) * 1.0, 0) if False else (0.9 * math.sin(a), -0.9 * math.cos(a), 0), color=P["bark_dark"])
        # copa en capas
        layers = rng.randint(3, 4)
        for i in range(layers):
            t = i / max(1, layers - 1)
            z = h * (0.55 + 0.45 * t)
            r = (2.6 - 1.3 * t) * tall
            col = P[palette[i % len(palette)]]
            b.ico(r, 1, loc=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), z), scale=(1, 1, 0.62), color=col, noise=0.18, jit=0.04)
        # ramas con hojas laterales
        for i in range(3):
            a = rng.uniform(0, math.tau)
            z = h * rng.uniform(0.45, 0.65)
            b.cyl(0.1, 0.05, 1.6, 5, loc=(math.cos(a) * 0.7, math.sin(a) * 0.7, z), rot=(0.9 * math.sin(a), -0.9 * math.cos(a), 0), color=P["bark"])
            b.ico(0.9, 1, loc=(math.cos(a) * 1.5, math.sin(a) * 1.5, z + 0.6), scale=(1, 1, 0.7), color=P[palette[1]], noise=0.2, jit=0.04)
    return fn


def tree_pine(seed):
    def fn(b):
        rng = b.rng
        h = rng.uniform(7, 10)
        b.cyl(0.35, 0.12, h, 6, loc=(0, 0, h / 2), color=P["bark_dark"])
        tiers = 5
        for i in range(tiers):
            t = i / (tiers - 1)
            z = 2.0 + t * (h - 2.5)
            r = 2.4 * (1 - t) + 0.5
            b.cyl(r, 0.05, 2.6 - t, 7, loc=(0, 0, z), rot=(0, 0, rng.uniform(0, 1)), color=mix(P["leaf_teal"], P["leaf_d"], t), jit=0.04)
    return fn


def tree_giant(seed):
    """Árbol gigante del bosque profundo: tronco enorme y dosel que tapa la luz."""
    def fn(b):
        rng = b.rng
        h = rng.uniform(16, 20)
        b.cyl(1.6, 0.9, h, 9, loc=(0, 0, h / 2), color=P["bark_dark"], jit=0.03)
        for i in range(6):
            a = i * math.tau / 6 + rng.uniform(-0.2, 0.2)
            b.cyl(0.6, 0.1, 3.6, 5, loc=(math.cos(a) * 1.6, math.sin(a) * 1.6, 0.6), rot=(1.1 * math.sin(a), -1.1 * math.cos(a), 0), color=P["bark"])
        # ramas principales
        for i in range(5):
            a = i * math.tau / 5 + rng.uniform(-0.3, 0.3)
            z = h * rng.uniform(0.7, 0.85)
            b.cyl(0.4, 0.15, 6.0, 6, loc=(math.cos(a) * 2.5, math.sin(a) * 2.5, z), rot=(1.15 * math.sin(a), -1.15 * math.cos(a), 0), color=P["bark"])
        # dosel amplio
        for i in range(9):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 5.5)
            r = rng.uniform(3.0, 4.6)
            b.ico(r, 1, loc=(math.cos(a) * d, math.sin(a) * d, h + rng.uniform(-1.5, 1.5)), scale=(1, 1, 0.5),
                  color=P[rng.choice(["leaf_d", "leaf", "leaf_teal"])], noise=0.2, jit=0.04)
        # lianas brillantes
        for i in range(6):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(2, 5)
            L = rng.uniform(3, 7)
            b.cyl(0.06, 0.06, L, 4, loc=(math.cos(a) * d, math.sin(a) * d, h - 1 - L / 2), color=P["leaf_d"])
            b.ico(0.18, 1, loc=(math.cos(a) * d, math.sin(a) * d, h - 1 - L), color=P["glow_cyan"], mat="Glow")
    return fn


def tree_glow(seed):
    """Árbol bioluminiscente: sauce con frutos que brillan."""
    def fn(b):
        rng = b.rng
        h = rng.uniform(4.5, 6)
        b.cyl(0.35, 0.18, h, 6, loc=(0, 0, h / 2), rot=(rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), 0), color=P["bark_glow"])
        b.ico(2.2, 1, loc=(0, 0, h), scale=(1, 1, 0.55), color=P["leaf_teal"], noise=0.2, jit=0.05)
        for i in range(14):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(1.0, 2.2)
            L = rng.uniform(1.2, 2.6)
            b.cyl(0.05, 0.03, L, 3, loc=(math.cos(a) * d, math.sin(a) * d, h - L / 2), color=P["leaf_d"])
            b.ico(0.16, 0, loc=(math.cos(a) * d, math.sin(a) * d, h - L), color=P["glow_cyan"] if i % 3 else P["glow_pink"], mat="Glow")
    return fn


def tree_dead(seed):
    def fn(b):
        rng = b.rng
        b.cyl(0.6, 0.6, 5.0, 7, loc=(0, 0, 0.45), rot=(0, math.pi / 2, rng.uniform(0, 3)), color=P["bark"], jit=0.04)
        b.ico(0.5, 1, loc=(2.2, 0, 0.7), scale=(1, 1, 0.5), color=P["moss"], noise=0.3)
        b.ico(0.4, 1, loc=(-1.2, 0.3, 0.9), scale=(1, 1, 0.5), color=P["moss"], noise=0.3)
        for i in range(3):
            b.ico(0.12, 0, loc=(rng.uniform(-2, 2), rng.uniform(-0.5, 0.5), 1.0), color=P["glow_green"], mat="Glow")
    return fn


def bush_fiber(seed):
    def fn(b):
        rng = b.rng
        for i in range(5):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.5)
            b.ico(rng.uniform(0.5, 0.8), 1, loc=(math.cos(a) * d, math.sin(a) * d, 0.5), scale=(1, 1, 0.8), color=P[rng.choice(["leaf", "leaf_l", "fiber"])], noise=0.2, jit=0.05)
        for i in range(6):
            a = rng.uniform(0, math.tau)
            b.ico(0.1, 0, loc=(math.cos(a) * 0.7, math.sin(a) * 0.7, rng.uniform(0.5, 1.0)), color=P["paint2"])
    return fn


def fern(seed):
    def fn(b):
        rng = b.rng
        n = 7
        for i in range(n):
            a = i * math.tau / n + rng.uniform(-0.2, 0.2)
            b.blade(0.45, 1.4, loc=(0, 0, 0), rot=(0.9, 0, a), color=jitter(P["leaf_l"], rng, 0.08), bend=-0.3)
    return fn


def grass_clump(seed):
    def fn(b):
        rng = b.rng
        for i in range(7):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.25)
            b.blade(0.09, rng.uniform(0.4, 0.75), loc=(math.cos(a) * d, math.sin(a) * d, 0), rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, math.tau)), color=jitter(mix(P["leaf"], P["leaf_l"], rng.random()), rng, 0.05))
    return fn


def flower_pink(seed):
    def fn(b):
        rng = b.rng
        for i in range(4):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0.1, 0.4)
            hgt = rng.uniform(0.5, 0.9)
            x, y = math.cos(a) * d, math.sin(a) * d
            b.cyl(0.03, 0.03, hgt, 4, loc=(x, y, hgt / 2), color=P["leaf"])
            for k in range(5):
                pa = k * math.tau / 5
                b.blade(0.12, 0.22, loc=(x, y, hgt), rot=(1.2, 0, pa), color=P["pink"])
            b.ico(0.06, 0, loc=(x, y, hgt + 0.03), color=P["glow_pink"], mat="Glow")
        for i in range(3):
            b.blade(0.2, 0.5, rot=(0.8, 0, rng.uniform(0, math.tau)), color=P["leaf_l"])
    return fn


def mushroom_glow(seed):
    def fn(b):
        rng = b.rng
        for i in range(rng.randint(3, 5)):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.6)
            hgt = rng.uniform(0.3, 1.0)
            x, y = math.cos(a) * d, math.sin(a) * d
            b.cyl(0.06, 0.05, hgt, 5, loc=(x, y, hgt / 2), color=P["white"])
            b.sphere(hgt * 0.35 + 0.1, 8, 4, loc=(x, y, hgt), scale=(1, 1, 0.5), color=rng.choice([P["glow_cyan"], P["glow_green"]]), mat="Glow")
    return fn


def reed(seed):
    def fn(b):
        rng = b.rng
        for i in range(9):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.4)
            hgt = rng.uniform(1.0, 1.8)
            x, y = math.cos(a) * d, math.sin(a) * d
            b.cyl(0.025, 0.02, hgt, 3, loc=(x, y, hgt / 2), rot=(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 0), color=P["leaf_teal"])
            if i % 2 == 0:
                b.cyl(0.05, 0.05, 0.25, 4, loc=(x, y, hgt), color=P["glow_cyan"], mat="Glow")
    return fn


# ----------------------------------------------------------------------------
# Rocas y recursos
# ----------------------------------------------------------------------------

def rock(seed, size=1.0, moss=True):
    def fn(b):
        rng = b.rng
        for i in range(rng.randint(1, 3)):
            r = rng.uniform(0.6, 1.1) * size
            b.ico(r, 1, loc=(rng.uniform(-0.5, 0.5) * size, rng.uniform(-0.5, 0.5) * size, r * 0.45), scale=(1, rng.uniform(0.7, 1.0), rng.uniform(0.55, 0.85)), rot=(0, 0, rng.uniform(0, 3)), color=mix(P["rock"], P["rock_d"], rng.random()), noise=0.22, jit=0.04)
        if moss:
            b.ico(0.5 * size, 1, loc=(0, 0, 0.75 * size), scale=(1.1, 1.1, 0.25), color=P["moss"], noise=0.2)
    return fn


def ore(seed, col):
    def fn(b):
        rng = b.rng
        b.ico(1.0, 1, loc=(0, 0, 0.5), scale=(1.2, 1, 0.8), color=P["rock_d"], noise=0.2, jit=0.03)
        for i in range(7):
            a = rng.uniform(0, math.tau)
            z = rng.uniform(0.3, 1.0)
            b.ico(rng.uniform(0.18, 0.32), 0, loc=(math.cos(a) * 0.9, math.sin(a) * 0.8, z), color=col, mat="Metal", jit=0.05)
    return fn


def crystal_cluster(seed, col_key="crystal"):
    def fn(b):
        rng = b.rng
        b.ico(0.7, 1, loc=(0, 0, 0.2), scale=(1.2, 1.2, 0.4), color=P["rock_d"], noise=0.2)
        for i in range(7):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.5)
            L = rng.uniform(0.8, 2.0)
            tilt = rng.uniform(0.1, 0.5)
            b.cyl(0.22, 0.0, L, 6, loc=(math.cos(a) * d, math.sin(a) * d, L / 2), rot=(tilt * math.sin(a), -tilt * math.cos(a), 0), color=jitter(P[col_key], rng, 0.05), mat="Glow")
    return fn


def scrap_pile(seed):
    def fn(b):
        rng = b.rng
        for i in range(8):
            b.box((rng.uniform(0.3, 1.2), rng.uniform(0.1, 0.6), rng.uniform(0.05, 0.3)), loc=(rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), rng.uniform(0.1, 0.5)), rot=(rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), rng.uniform(0, 3)), color=P[rng.choice(["hull", "hull_d", "metal_d", "paint"])], mat="Metal")
        b.cyl(0.12, 0.12, 1.3, 6, loc=(0.2, 0.1, 0.3), rot=(1.3, 0.2, 0.4), color=P["metal_d"], mat="Metal")
        b.ico(0.08, 0, loc=(0, 0, 0.7), color=P["paint2"], mat="Glow")
    return fn


def robot_core():
    def fn(b):
        b.box((0.9, 0.9, 0.12), loc=(0, 0, 0.06), color=P["metal_d"], mat="Metal")
        b.ico(0.42, 2, loc=(0, 0, 0.6), color=P["glow_cyan"], mat="Glow")
        b.torus(0.55, 0.06, 16, 6, loc=(0, 0, 0.6), rot=(1.2, 0, 0), color=P["metal"], mat="Metal")
        b.torus(0.55, 0.06, 16, 6, loc=(0, 0, 0.6), rot=(-1.2, 0.5, 0), color=P["metal"], mat="Metal")
        for i in range(4):
            a = i * math.pi / 2 + math.pi / 4
            b.box((0.12, 0.12, 0.5), loc=(math.cos(a) * 0.38, math.sin(a) * 0.38, 0.3), color=P["dark"])
    return fn


def ruin_pillar(seed):
    def fn(b):
        rng = b.rng
        h = rng.uniform(3, 5.5)
        b.box((1.4, 1.4, 0.4), loc=(0, 0, 0.2), color=P["uri_d"])
        b.cyl(0.55, 0.45, h, 6, loc=(0, 0, h / 2 + 0.4), color=P["uri"], jit=0.04)
        b.box((1.3, 1.3, 0.35), loc=(0, 0, h + 0.55), rot=(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 0.3), color=P["uri_d"])
        for k in range(3):
            b.box((0.05, 0.4, 0.2), loc=(0.5, 0, 1 + k * 1.0), color=P["glow_pink"] if k % 2 else P["glow_cyan"], mat="Glow")
        b.ico(0.6, 1, loc=(0.3, 0.2, h * 0.6), scale=(1, 1, 0.4), color=P["moss"], noise=0.3)
    return fn


def ruin_arch(seed):
    def fn(b):
        rng = b.rng
        for s in (-1, 1):
            b.box((0.9, 0.9, 5), loc=(s * 2.2, 0, 2.5), color=P["uri"], jit=0.03)
        b.box((5.5, 1.0, 0.8), loc=(0, 0, 5.3), rot=(0, 0.05, 0), color=P["uri_d"])
        b.torus(1.2, 0.12, 20, 6, loc=(0, 0, 3.2), rot=(math.pi / 2, 0, 0), color=P["glow_pink"], mat="Glow")
        for i in range(5):
            b.box((rng.uniform(0.4, 0.9),) * 3, loc=(rng.uniform(-3, 3), rng.uniform(-2, 2), 0.25), rot=(0, 0, rng.uniform(0, 3)), color=P["uri_d"])
        b.ico(0.7, 1, loc=(2.2, 0.2, 5.6), scale=(1, 1, 0.4), color=P["moss"], noise=0.3)
    return fn


def ruin_altar():
    def fn(b):
        b.cyl(2.2, 2.4, 0.4, 8, loc=(0, 0, 0.2), color=P["uri_d"])
        b.cyl(1.6, 1.8, 0.4, 8, loc=(0, 0, 0.6), color=P["uri"])
        b.box((0.6, 0.3, 1.6), loc=(0, 0, 1.6), color=P["uri_d"])
        b.box((0.45, 0.32, 1.1), loc=(0, 0, 1.6), color=P["glow_cyan"], mat="Glow")
        for i in range(6):
            a = i * math.tau / 6
            b.cyl(0.15, 0.15, 1.5, 5, loc=(math.cos(a) * 2.0, math.sin(a) * 2.0, 1.1), color=P["uri"])
            b.ico(0.18, 1, loc=(math.cos(a) * 2.0, math.sin(a) * 2.0, 1.95), color=P["glow_pink"], mat="Glow")
    return fn


def probe_pod():
    """Sonda vieja de Saily (referencia al original)."""
    def fn(b):
        b.sphere(1.0, 10, 6, loc=(0, 0, 0.9), scale=(1, 1, 0.8), color=P["hull"], mat="Metal")
        b.cyl(1.05, 1.05, 0.15, 10, loc=(0, 0, 0.9), color=P["paint"])
        b.box((0.5, 0.05, 0.3), loc=(0, -0.98, 1.1), color=P["eye"], mat="Glow")
        for i in range(3):
            a = i * math.tau / 3
            b.cyl(0.06, 0.06, 1.2, 4, loc=(math.cos(a) * 0.9, math.sin(a) * 0.9, 0.4), rot=(0.5 * math.sin(a), -0.5 * math.cos(a), 0), color=P["metal_d"], mat="Metal")
        b.cyl(0.03, 0.03, 1.2, 4, loc=(0.3, 0.2, 2.0), rot=(0.3, 0.2, 0), color=P["metal"], mat="Metal")
        b.ico(0.08, 0, loc=(0.48, 0.38, 2.55), color=P["red"], mat="Glow")
    return fn


def hollow_stump():
    def fn(b):
        rng = b.rng
        n = 10
        for i in range(n):
            a = i * math.tau / n
            hgt = rng.uniform(1.2, 2.6)
            b.box((0.5, 0.35, hgt), loc=(math.cos(a) * 1.2, math.sin(a) * 1.2, hgt / 2), rot=(0, 0, a), color=jitter(P["bark"], rng, 0.05))
        b.ico(1.0, 1, loc=(0, 0, 0.2), scale=(1, 1, 0.3), color=P["moss"], noise=0.2)
        for i in range(4):
            b.ico(0.14, 0, loc=(rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 0.5), color=P["glow_green"], mat="Glow")
    return fn


def creature_plumbo():
    """Herbívoro pacífico: bola peluda con patas, deja fibra."""
    def fn(b):
        b.ico(0.6, 2, loc=(0, 0, 0.8), scale=(1.1, 0.9, 0.85), color=P["leaf_l"], noise=0.08)
        b.ico(0.35, 1, loc=(0.55, 0, 1.0), color=P["fiber"])
        b.ico(0.08, 0, loc=(0.82, 0.12, 1.1), color=P["dark"])
        b.ico(0.08, 0, loc=(0.82, -0.12, 1.1), color=P["dark"])
        for sx in (-0.3, 0.3):
            for sy in (-0.3, 0.3):
                b.cyl(0.08, 0.06, 0.4, 5, loc=(sx, sy, 0.2), color=P["bark_dark"])
        for i in range(5):
            b.blade(0.12, 0.4, loc=(-0.2 + i * 0.1, 0, 1.35), rot=(0, -0.4 + i * 0.2, 0), color=P["leaf_pink"])
    return fn


def creature_chispa():
    """Fauna nocturna: libélula eléctrica que roba energía."""
    def fn(b):
        b.ico(0.18, 1, loc=(0, 0, 0), scale=(2.2, 1, 1), color=P["glow_cyan"], mat="Glow")
        b.ico(0.12, 1, loc=(0.42, 0, 0.02), color=P["dark"])
        for s in (-1, 1):
            b.blade(0.25, 0.7, loc=(0, 0, 0.05), rot=(s * 1.5, 0, 0), color=hexcol("bff9ff", 1), mat="Glow")
    return fn


# ----------------------------------------------------------------------------
# Robot protagonista y rover
# ----------------------------------------------------------------------------

def build_robot():
    """El robot protagonista se exporta como varias piezas con nombre para animarlo
    por código: Body, Head, Eye, Wheel, ArmL, ArmR, Antenna."""
    reset_scene()
    parts = []

    def part(name, fn, origin=(0, 0, 0)):
        b = Builder(7)
        fn(b)
        o = b.build(name)
        o.location = origin
        parts.append(o)
        return o

    # Rueda (centro en el eje)
    def wheel(b):
        b.cyl(0.32, 0.32, 0.22, 14, rot=(math.pi / 2, 0, 0), color=P["rubber"])
        b.cyl(0.18, 0.18, 0.26, 10, rot=(math.pi / 2, 0, 0), color=P["paint2"], mat="Metal")
        for i in range(6):
            a = i * math.tau / 6
            b.box((0.06, 0.24, 0.06), loc=(math.cos(a) * 0.3, 0, math.sin(a) * 0.3), rot=(0, -a, 0), color=P["dark"])
    part("Wheel", wheel, (0, 0, 0.32))

    def body(b):
        b.cyl(0.08, 0.08, 0.45, 6, loc=(0, 0, -0.15), color=P["metal_d"], mat="Metal")
        b.box((0.06, 0.32, 0.4), loc=(0, 0.14, -0.25), color=P["metal_d"], mat="Metal")
        b.box((0.06, 0.32, 0.4), loc=(0, -0.14, -0.25), color=P["metal_d"], mat="Metal")
        b.sphere(0.42, 12, 8, loc=(0, 0, 0.25), scale=(0.95, 1.0, 0.85), color=P["paint"])
        b.cyl(0.43, 0.43, 0.08, 12, loc=(0, 0, 0.12), color=P["metal_d"], mat="Metal")
        b.box((0.25, 0.3, 0.2), loc=(-0.35, 0, 0.3), color=P["metal"], mat="Metal")  # mochila
        b.cyl(0.07, 0.07, 0.25, 6, loc=(-0.48, 0.1, 0.45), color=P["dark"])
        b.cyl(0.07, 0.07, 0.25, 6, loc=(-0.48, -0.1, 0.45), color=P["dark"])
        b.box((0.03, 0.18, 0.08), loc=(0.39, 0, 0.18), color=P["paint2"], mat="Glow")  # indicador
        b.cyl(0.1, 0.12, 0.12, 8, loc=(0, 0, 0.62), color=P["metal_d"], mat="Metal")
    part("Body", body, (0, 0, 0.75))

    def head(b):
        b.box((0.5, 0.55, 0.36), loc=(0, 0, 0.18), color=P["hull"], mat="Metal")
        b.box((0.06, 0.45, 0.06), loc=(0.26, 0, 0.36), color=P["paint"])
        b.cyl(0.2, 0.2, 0.08, 14, loc=(0.27, 0, 0.18), rot=(0, math.pi / 2, 0), color=P["dark"])
        b.box((0.06, 0.1, 0.08), loc=(0.2, 0.3, 0.18), color=P["paint2"])
        b.box((0.06, 0.1, 0.08), loc=(0.2, -0.3, 0.18), color=P["paint2"])
    part("Head", head, (0, 0, 1.43))

    def eye(b):
        b.cyl(0.14, 0.14, 0.05, 14, rot=(0, math.pi / 2, 0), color=P["eye"], mat="Glow")
        b.cyl(0.05, 0.05, 0.06, 8, loc=(0.01, 0.0, 0.0), rot=(0, math.pi / 2, 0), color=P["dark"])
    part("Eye", eye, (0.31, 0.0, 1.61))

    def antenna(b):
        b.cyl(0.02, 0.015, 0.5, 4, loc=(0, 0, 0.25), color=P["metal"], mat="Metal")
        b.cyl(0.015, 0.01, 0.3, 4, loc=(0.06, 0, 0.6), rot=(0, 0.5, 0), color=P["metal"], mat="Metal")
        b.ico(0.06, 1, loc=(0, 0, 0.52), color=P["red"], mat="Glow")
    part("Antenna", antenna, (-0.1, 0.15, 1.79))

    def arm(side):
        def fn(b):
            b.sphere(0.09, 8, 5, color=P["metal_d"], mat="Metal")
            b.cyl(0.045, 0.04, 0.42, 6, loc=(0, 0, -0.21), color=P["metal"], mat="Metal")
            b.sphere(0.07, 6, 4, loc=(0, 0, -0.43), color=P["metal_d"], mat="Metal")
            b.box((0.06, 0.04, 0.2), loc=(0.06, 0.03 * side, -0.55), rot=(0, 0.3, 0), color=P["paint2"])
            b.box((0.06, 0.04, 0.2), loc=(-0.04, 0.03 * side, -0.55), rot=(0, -0.3, 0), color=P["paint2"])
        return fn
    part("ArmL", arm(1), (0, 0.45, 1.05))
    part("ArmR", arm(-1), (0, -0.45, 1.05))

    root = bpy.data.objects.new("Robot", None)
    bpy.context.scene.collection.objects.link(root)
    for p in parts:
        p.parent = root
    export("robot", parts + [root])


def build_rover():
    reset_scene()
    parts = []

    def part(name, fn, origin=(0, 0, 0)):
        b = Builder(11)
        fn(b)
        o = b.build(name)
        o.location = origin
        parts.append(o)
        return o

    def chassis(b):
        b.box((2.6, 1.6, 0.4), loc=(0, 0, 0), color=P["paint"])
        b.box((2.7, 1.7, 0.1), loc=(0, 0, -0.22), color=P["metal_d"], mat="Metal")
        b.box((1.0, 1.3, 0.6), loc=(0.2, 0, 0.5), color=P["hull"], mat="Metal")
        b.box((0.05, 1.0, 0.35), loc=(0.72, 0, 0.55), rot=(0, -0.4, 0), color=P["eye"], mat="Glow")
        b.box((0.9, 1.4, 0.3), loc=(-0.85, 0, 0.35), color=P["metal_d"], mat="Metal")
        for s in (-1, 1):
            b.box((0.08, 0.2, 0.12), loc=(1.32, s * 0.6, 0.05), color=P["paint2"], mat="Glow")
            b.box((0.08, 0.2, 0.12), loc=(-1.32, s * 0.6, 0.05), color=P["red"], mat="Glow")
        b.cyl(0.03, 0.03, 1.2, 4, loc=(-1.0, 0.6, 1.0), color=P["metal"], mat="Metal")
        b.ico(0.07, 0, loc=(-1.0, 0.6, 1.6), color=P["red"], mat="Glow")
        b.box((0.6, 0.3, 0.2), loc=(1.0, 0, 0.32), color=P["dark"])
    part("Chassis", chassis, (0, 0, 0.75))

    def wheel(b):
        b.cyl(0.42, 0.42, 0.32, 12, rot=(math.pi / 2, 0, 0), color=P["rubber"])
        b.cyl(0.22, 0.22, 0.34, 8, rot=(math.pi / 2, 0, 0), color=P["paint2"], mat="Metal")
    for i, (x, y) in enumerate([(0.95, 0.9), (0.95, -0.9), (-0.95, 0.9), (-0.95, -0.9)]):
        part("Wheel%d" % i, wheel, (x, y, 0.42))

    root = bpy.data.objects.new("Rover", None)
    bpy.context.scene.collection.objects.link(root)
    for p in parts:
        p.parent = root
    export("rover", parts + [root])


# ----------------------------------------------------------------------------
# Nave y piezas
# ----------------------------------------------------------------------------

def ship_part(kind):
    def fn(b):
        rng = b.rng
        if kind == "ai_core":
            b.box((1.2, 1.2, 1.0), loc=(0, 0, 0.5), color=P["hull_d"], mat="Metal")
            b.ico(0.5, 2, loc=(0, 0, 1.2), color=P["eye"], mat="Glow")
            b.torus(0.7, 0.08, 16, 6, loc=(0, 0, 1.2), rot=(0.4, 0, 0), color=P["paint"])
        elif kind == "hull_panel":
            b.box((3.0, 2.0, 0.2), loc=(0, 0, 0.6), rot=(0.4, 0.2, 0.3), color=P["hull"], mat="Metal")
            b.box((2.8, 0.3, 0.22), loc=(0, 0.2, 0.9), rot=(0.4, 0.2, 0.3), color=P["paint"])
            b.box((0.4, 0.4, 0.4), loc=(1.0, -0.5, 0.2), color=P["dark"])
        elif kind == "reactor":
            b.cyl(0.9, 0.9, 2.0, 12, loc=(0, 0, 0.9), rot=(1.4, 0, 0.3), color=P["hull_d"], mat="Metal")
            b.torus(0.95, 0.12, 16, 6, loc=(0, 0, 0.9), rot=(1.4 + math.pi / 2, 0, 0.3), color=P["paint2"], mat="Glow")
            b.ico(0.5, 1, loc=(0.25, -0.9, 1.0), color=P["glow_cyan"], mat="Glow")
        elif kind == "antenna":
            b.cyl(0.1, 0.06, 3.5, 6, loc=(0, 0, 1.7), rot=(0.25, 0, 0), color=P["metal"], mat="Metal")
            b.sphere(1.0, 12, 5, loc=(0, -0.45, 3.4), scale=(1, 1, 0.3), rot=(0.6, 0, 0), color=P["hull"], mat="Metal")
            b.ico(0.12, 1, loc=(0, -0.75, 3.8), color=P["red"], mat="Glow")
            b.box((1.0, 1.0, 0.3), loc=(0, 0, 0.15), color=P["hull_d"], mat="Metal")
        elif kind == "landing_gear":
            b.cyl(0.15, 0.15, 2.2, 6, loc=(0, 0, 1.0), rot=(0.6, 0, 0), color=P["metal"], mat="Metal")
            b.cyl(0.6, 0.6, 0.4, 10, loc=(0, 0.7, 0.2), rot=(math.pi / 2, 0, 0.4), color=P["rubber"])
            b.box((0.8, 0.5, 0.4), loc=(0, -0.6, 1.9), color=P["hull_d"], mat="Metal")
        elif kind == "heat_shield":
            b.sphere(2.0, 14, 6, loc=(0, 0, 0.2), scale=(1, 1, 0.35), color=P["dark"])
            for i in range(10):
                a = rng.uniform(0, math.tau)
                d = rng.uniform(0.3, 1.8)
                b.box((0.4, 0.4, 0.1), loc=(math.cos(a) * d, math.sin(a) * d, 0.55), color=P["paint"], mat="Glow")
        elif kind == "wing":
            b.box((4.0, 1.6, 0.18), loc=(0, 0, 0.8), rot=(0.25, 0.1, 0.2), color=P["hull"], mat="Metal")
            b.box((3.8, 0.25, 0.2), loc=(0.1, -0.6, 0.65), rot=(0.25, 0.1, 0.2), color=P["paint"])
            b.cyl(0.35, 0.25, 1.2, 8, loc=(-1.8, 0, 0.9), rot=(0, math.pi / 2, 0.2), color=P["metal_d"], mat="Metal")
        elif kind == "jump_engine":
            b.cyl(1.2, 0.8, 2.6, 12, loc=(0, 0, 1.2), rot=(1.3, 0, 0.5), color=P["metal_d"], mat="Metal")
            b.torus(1.25, 0.15, 18, 6, loc=(0, 0.2, 1.2), rot=(1.3 + math.pi / 2, 0, 0.5), color=P["glow_pink"], mat="Glow")
            b.torus(0.9, 0.12, 18, 6, loc=(0, -0.6, 1.3), rot=(1.3 + math.pi / 2, 0, 0.5), color=P["glow_cyan"], mat="Glow")
            b.ico(0.5, 1, loc=(0, -1.2, 1.1), color=P["white"], mat="Glow")
        # escombros alrededor
        for i in range(6):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(1.5, 3.0)
            b.box((rng.uniform(0.2, 0.7), rng.uniform(0.1, 0.5), 0.08), loc=(math.cos(a) * d, math.sin(a) * d, 0.05), rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, 3)), color=P[rng.choice(["hull", "hull_d", "paint"])], mat="Metal")
        b.ico(0.6, 1, loc=(0, 0, -0.05), scale=(3.5, 3.5, 0.12), color=P["bark_dark"], noise=0.2)  # tierra quemada
    return fn


def ship_full(broken=False):
    """La nave de RIKO (Errante). Se usa en la cinemática y en el dique de reparación."""
    def fn(b):
        b.sphere(1.6, 14, 8, loc=(0, 0, 2.2), scale=(2.6, 1.0, 0.8), color=P["hull"], mat="Metal")
        b.box((2.4, 1.6, 0.25), loc=(1.2, 0, 2.7), color=P["paint"])
        b.sphere(0.9, 12, 6, loc=(3.0, 0, 2.7), scale=(1.2, 0.8, 0.6), color=P["eye"], mat="Glow")
        if not broken:
            for s in (-1, 1):
                b.box((2.8, 3.6, 0.18), loc=(-0.5, s * 2.4, 2.0), rot=(s * 0.12, 0, 0), color=P["hull"], mat="Metal")
                b.box((2.6, 0.3, 0.2), loc=(-0.4, s * 3.8, 2.2), color=P["paint"])
                b.cyl(0.45, 0.3, 1.4, 10, loc=(-1.0, s * 3.9, 2.2), rot=(0, math.pi / 2, 0), color=P["metal_d"], mat="Metal")
            b.cyl(1.1, 0.8, 1.6, 14, loc=(-4.2, 0, 2.2), rot=(0, math.pi / 2, 0), color=P["metal_d"], mat="Metal")
            b.torus(1.15, 0.15, 18, 6, loc=(-4.9, 0, 2.2), rot=(0, math.pi / 2, 0), color=P["glow_pink"], mat="Glow")
            for x, y in [(1.5, 1.0), (1.5, -1.0), (-2.0, 1.0), (-2.0, -1.0)]:
                b.cyl(0.1, 0.1, 1.4, 5, loc=(x, y, 0.8), color=P["metal"], mat="Metal")
                b.cyl(0.35, 0.35, 0.12, 8, loc=(x, y, 0.1), color=P["dark"])
        else:
            b.box((2.0, 0.3, 1.2), loc=(-3.6, 0, 2.2), rot=(0, 0, 0.3), color=P["dark"])
    return fn


def ship_vagabundo():
    """Homenaje a las naves de Starvagant: casco en cuña, cabina alta y doble motor."""
    def fn(b):
        b.box((5.0, 2.0, 0.9), loc=(0, 0, 1.5), color=P["metal_d"], mat="Metal")
        b.cyl(1.2, 0.0, 3.0, 4, loc=(3.8, 0, 1.5), rot=(0, math.pi / 2, math.pi / 4), scale=(1, 1, 1), color=P["paint"])
        b.box((1.4, 1.2, 0.8), loc=(1.0, 0, 2.3), color=P["eye"], mat="Glow")
        for s in (-1, 1):
            b.cyl(0.55, 0.55, 2.2, 10, loc=(-2.6, s * 1.4, 1.4), rot=(0, math.pi / 2, 0), color=P["hull_d"], mat="Metal")
            b.cyl(0.45, 0.45, 0.1, 10, loc=(-3.75, s * 1.4, 1.4), rot=(0, math.pi / 2, 0), color=P["glow_cyan"], mat="Glow")
            b.box((2.4, 1.8, 0.15), loc=(-0.6, s * 1.9, 1.3), rot=(s * -0.2, 0, 0), color=P["hull"], mat="Metal")
    return fn


def ship_semilla():
    def fn(b):
        b.sphere(1.6, 12, 8, loc=(0, 0, 1.8), scale=(1.8, 1.3, 1.3), color=hexcol("6fcf8a"))
        b.torus(2.0, 0.18, 20, 6, loc=(0, 0, 1.8), rot=(0, math.pi / 2, 0), color=P["glow_green"], mat="Glow")
        b.cyl(0.6, 0.3, 1.2, 10, loc=(-3.0, 0, 1.8), rot=(0, math.pi / 2, 0), color=P["metal_d"], mat="Metal")
    return fn


def ship_grulla():
    def fn(b):
        b.cyl(0.6, 0.2, 6.0, 8, loc=(0, 0, 2), rot=(0, math.pi / 2, 0), color=P["white"], mat="Metal")
        for s in (-1, 1):
            b.box((1.6, 4.5, 0.12), loc=(-0.4, s * 2.3, 2.1), rot=(s * 0.25, 0, s * 0.3), color=P["hull"], mat="Metal")
            b.box((1.4, 0.2, 0.14), loc=(-0.6, s * 4.3, 2.6), color=P["glow_pink"], mat="Glow")
    return fn


def ship_faro():
    def fn(b):
        b.cyl(1.4, 1.0, 3.0, 10, loc=(0, 0, 1.5), color=P["hull_d"], mat="Metal")
        b.cyl(0.6, 0.6, 2.0, 10, loc=(0, 0, 4.0), color=P["eye"], mat="Glow")
        b.cyl(1.0, 0.2, 0.8, 10, loc=(0, 0, 5.4), color=P["paint"])
        for i in range(3):
            a = i * math.tau / 3
            b.box((0.3, 1.8, 2.4), loc=(math.cos(a) * 1.3, math.sin(a) * 1.3, 1.2), rot=(0, 0, a), color=P["paint2"])
    return fn


# ----------------------------------------------------------------------------
# Edificios de la colonia
# ----------------------------------------------------------------------------

def bld_base(b, w=3.0, d=3.0):
    b.box((w + 0.4, d + 0.4, 0.3), loc=(0, 0, 0.15), color=P["metal_d"], mat="Metal")
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((0.2, 0.2, 0.2), loc=(sx * (w / 2 + 0.05), sy * (d / 2 + 0.05), 0.35), color=P["paint2"])


def building(kind):
    def fn(b):
        rng = b.rng
        if kind == "beacon":
            bld_base(b, 3.2, 3.2)
            b.cyl(1.2, 1.5, 1.4, 8, loc=(0, 0, 1.0), color=P["hull"], mat="Metal")
            b.cyl(0.18, 0.12, 4.0, 6, loc=(0, 0, 3.5), color=P["metal"], mat="Metal")
            b.ico(0.4, 2, loc=(0, 0, 5.6), color=P["paint2"], mat="Glow")
            b.torus(0.9, 0.08, 16, 6, loc=(0, 0, 4.3), color=P["eye"], mat="Glow")
            b.box((1.6, 0.6, 0.6), loc=(0, 1.4, 0.6), color=P["paint"])
            b.box((0.8, 0.05, 0.3), loc=(0, 1.71, 0.7), color=P["eye"], mat="Glow")
        elif kind == "workshop":
            bld_base(b, 4, 3)
            b.box((4, 3, 0.2), loc=(0, 0, 2.6), rot=(0.08, 0, 0), color=P["paint"])
            for sx in (-1.8, 1.8):
                for sy in (-1.3, 1.3):
                    b.cyl(0.1, 0.1, 2.4, 5, loc=(sx, sy, 1.4), color=P["metal_d"], mat="Metal")
            b.box((2.5, 1.0, 0.9), loc=(0, -0.5, 0.75), color=P["wood_plank"])
            b.box((0.6, 0.6, 0.6), loc=(-1.2, 0.8, 0.6), color=P["hull_d"], mat="Metal")
            b.cyl(0.25, 0.25, 0.3, 8, loc=(0.6, -0.5, 1.35), color=P["metal"], mat="Metal")
            b.box((0.4, 0.05, 0.3), loc=(1.5, -1.0, 1.1), color=P["eye"], mat="Glow")
        elif kind == "solar":
            bld_base(b, 2.4, 2.4)
            b.cyl(0.12, 0.12, 1.6, 6, loc=(0, 0, 1.0), color=P["metal"], mat="Metal")
            b.box((2.6, 1.8, 0.08), loc=(0, 0, 1.9), rot=(0.5, 0, 0), color=hexcol("1c3d7a"), mat="Metal")
            for i in range(4):
                b.box((0.04, 1.75, 0.09), loc=(-0.97 + i * 0.65, 0, 1.9), rot=(0.5, 0, 0), color=P["crystal"], mat="Glow")
        elif kind == "battery":
            bld_base(b, 2.4, 2.4)
            for i in range(3):
                b.cyl(0.4, 0.4, 1.8, 10, loc=(-0.8 + i * 0.8, 0, 1.2), color=P["hull_d"], mat="Metal")
                b.cyl(0.42, 0.42, 0.25, 10, loc=(-0.8 + i * 0.8, 0, 1.6), color=P["glow_green"], mat="Glow")
        elif kind == "lamp":
            b.cyl(0.4, 0.5, 0.3, 6, loc=(0, 0, 0.15), color=P["metal_d"], mat="Metal")
            b.cyl(0.08, 0.06, 3.0, 6, loc=(0, 0, 1.6), color=P["wood_plank"])
            b.ico(0.32, 1, loc=(0, 0, 3.2), color=P["paint2"], mat="Glow")
            b.cyl(0.4, 0.1, 0.25, 6, loc=(0, 0, 3.55), color=P["metal_d"], mat="Metal")
        elif kind == "refinery":
            bld_base(b, 4, 3.5)
            b.cyl(1.1, 1.3, 2.6, 10, loc=(-0.8, 0, 1.6), color=P["hull_d"], mat="Metal")
            b.cyl(0.25, 0.25, 2.2, 6, loc=(-0.8, 0.0, 3.8), color=P["metal_d"], mat="Metal")
            b.box((1.6, 2.4, 1.4), loc=(1.1, 0, 1.0), color=P["paint"])
            b.box((0.05, 1.2, 0.4), loc=(1.92, 0, 1.2), color=hexcol("ff9a3a"), mat="Glow")
            b.torus(1.15, 0.08, 16, 5, loc=(-0.8, 0, 2.2), color=hexcol("ff9a3a"), mat="Glow")
        elif kind == "extractor":
            bld_base(b, 3, 3)
            for i in range(3):
                a = i * math.tau / 3
                b.cyl(0.12, 0.08, 4.2, 5, loc=(math.cos(a) * 0.8, math.sin(a) * 0.8, 2.0), rot=(-0.2 * math.sin(a), 0.2 * math.cos(a), 0), color=P["paint2"], mat="Metal")
            b.box((0.9, 0.9, 0.9), loc=(0, 0, 3.7), color=P["hull_d"], mat="Metal")
            b.cyl(0.25, 0.05, 2.0, 8, loc=(0, 0, 1.4), color=P["metal"], mat="Metal")
            b.box((1.0, 0.8, 0.8), loc=(1.1, 1.0, 0.7), color=P["metal_d"], mat="Metal")
        elif kind == "harvester":
            bld_base(b, 3, 3)
            b.box((2.2, 2.2, 1.2), loc=(0, 0, 0.9), color=P["leaf_d"])
            b.cyl(0.08, 0.08, 2.0, 5, loc=(0, 0, 2.3), color=P["metal"], mat="Metal")
            for i in range(4):
                a = i * math.pi / 2
                b.box((1.4, 0.15, 0.05), loc=(math.cos(a) * 0.7, math.sin(a) * 0.7, 3.3), rot=(0, 0.2, a), color=P["paint"])
            b.box((0.05, 1.0, 0.3), loc=(1.12, 0, 1.0), color=P["glow_green"], mat="Glow")
        elif kind == "greenhouse":
            bld_base(b, 4, 4)
            b.sphere(2.0, 12, 6, loc=(0, 0, 0.3), scale=(1, 1, 0.9), color=hexcol("9fe8d8", 1), mat="Glow")
            for i in range(5):
                b.ico(0.4, 1, loc=(rng.uniform(-1, 1), rng.uniform(-1, 1), 0.7), color=P[rng.choice(["leaf_l", "pink", "leaf"])])
        elif kind == "radar":
            bld_base(b, 2.6, 2.6)
            b.cyl(0.6, 0.8, 1.6, 8, loc=(0, 0, 1.1), color=P["hull_d"], mat="Metal")
            b.sphere(1.5, 14, 6, loc=(0, 0, 2.6), scale=(1, 1, 0.35), rot=(0.7, 0, 0), color=P["hull"], mat="Metal")
            b.cyl(0.04, 0.04, 1.2, 4, loc=(0, -0.4, 3.1), rot=(0.7, 0, 0), color=P["metal"], mat="Metal")
            b.ico(0.1, 1, loc=(0, -0.8, 3.6), color=P["red"], mat="Glow")
        elif kind == "garage":
            bld_base(b, 5, 4)
            b.box((5, 4, 0.25), loc=(0, 0, 3.0), color=P["hull_d"], mat="Metal")
            b.box((0.3, 4, 3.0), loc=(-2.35, 0, 1.6), color=P["paint"])
            b.box((5, 0.3, 3.0), loc=(0, 1.85, 1.6), color=P["paint"])
            b.box((0.2, 0.2, 0.2), loc=(2.4, -1.8, 3.2), color=P["paint2"], mat="Glow")
            b.box((0.8, 0.8, 1.2), loc=(-1.6, 1.2, 0.9), color=P["metal_d"], mat="Metal")
        elif kind == "drydock":
            bld_base(b, 9, 7)
            for sx in (-4, 4):
                for sy in (-3, 3):
                    b.cyl(0.25, 0.25, 6.0, 6, loc=(sx, sy, 3.2), color=P["paint2"], mat="Metal")
            for sy in (-3, 3):
                b.box((8.5, 0.35, 0.35), loc=(0, sy, 6.0), color=P["metal_d"], mat="Metal")
            b.box((0.35, 6.5, 0.35), loc=(0, 0, 6.2), color=P["metal_d"], mat="Metal")
            b.box((0.4, 0.4, 1.2), loc=(0, 0, 5.4), color=P["metal"], mat="Metal")
            for sx in (-4, 4):
                b.ico(0.15, 1, loc=(sx, 3, 6.3), color=P["red"], mat="Glow")
        elif kind == "charger":
            b.cyl(0.6, 0.7, 0.2, 8, loc=(0, 0, 0.1), color=P["metal_d"], mat="Metal")
            b.box((0.5, 0.3, 1.4), loc=(0, 0.3, 0.8), color=P["hull"], mat="Metal")
            b.box((0.3, 0.05, 0.4), loc=(0, 0.14, 1.1), color=P["glow_green"], mat="Glow")
            b.torus(0.5, 0.05, 14, 5, loc=(0, 0, 0.25), color=P["glow_green"], mat="Glow")
        elif kind == "pylon":
            b.cyl(0.3, 0.35, 0.2, 6, loc=(0, 0, 0.1), color=P["metal_d"], mat="Metal")
            b.cyl(0.06, 0.06, 3.0, 5, loc=(0, 0, 1.6), color=P["metal"], mat="Metal")
            b.torus(0.25, 0.05, 10, 4, loc=(0, 0, 3.0), color=P["eye"], mat="Glow")
        elif kind == "robot_factory":
            bld_base(b, 6, 5)
            b.box((5, 4, 3), loc=(0, 0, 1.8), color=P["hull_d"], mat="Metal")
            b.box((2.0, 0.1, 2.0), loc=(0, -2.02, 1.4), color=P["dark"])
            b.box((1.8, 0.05, 0.2), loc=(0, -2.08, 2.6), color=P["eye"], mat="Glow")
            b.cyl(0.4, 0.4, 2.0, 8, loc=(1.8, 1.2, 4.0), color=P["metal_d"], mat="Metal")
            b.ico(0.7, 2, loc=(-1.2, 0.6, 3.9), color=P["glow_cyan"], mat="Glow")
            b.torus(0.9, 0.1, 16, 5, loc=(-1.2, 0.6, 3.9), rot=(1.2, 0, 0), color=P["metal"], mat="Metal")
        elif kind == "transmitter":
            bld_base(b, 6, 6)
            b.cyl(0.4, 0.15, 12.0, 6, loc=(0, 0, 6.2), color=P["metal"], mat="Metal")
            b.sphere(3.0, 16, 6, loc=(0, 0, 10.5), scale=(1, 1, 0.3), rot=(0.4, 0, 0), color=P["hull"], mat="Metal")
            b.ico(0.4, 2, loc=(0, -1.0, 12.5), color=P["glow_pink"], mat="Glow")
            for i in range(3):
                a = i * math.tau / 3
                b.cyl(0.15, 0.1, 6.0, 5, loc=(math.cos(a) * 1.5, math.sin(a) * 1.5, 3.0), rot=(0.25 * math.sin(a), -0.25 * math.cos(a), 0), color=P["paint"], mat="Metal")
        elif kind == "node":
            # El nodo: anillo gigante como los del sistema Saily
            b.torus(8.0, 0.9, 40, 10, loc=(0, 0, 10), rot=(math.pi / 2, 0, 0), color=P["hull_d"], mat="Metal")
            b.torus(7.0, 0.2, 40, 6, loc=(0, 0, 10), rot=(math.pi / 2, 0, 0), color=P["glow_pink"], mat="Glow")
            b.torus(8.9, 0.15, 40, 6, loc=(0, 0, 10), rot=(math.pi / 2, 0, 0), color=P["glow_cyan"], mat="Glow")
            for i in range(8):
                a = i * math.tau / 8
                b.box((1.2, 1.2, 1.8), loc=(math.cos(a) * 8.0, 0, 10 + math.sin(a) * 8.0), rot=(0, -a, 0), color=P["paint"], mat="Metal")
            b.box((6, 3, 2), loc=(0, 0, 1.0), color=P["metal_d"], mat="Metal")
            b.cyl(0.6, 0.6, 2.0, 8, loc=(0, 0, 2.5), color=P["metal"], mat="Metal")
    return fn



# ----------------------------------------------------------------------------
# Especiales y planetas 2-4
# ----------------------------------------------------------------------------

def echo_stone():
    """Eco uriano: piedra grabada con un cristal flotante que guarda un recuerdo."""
    def fn(b):
        b.cyl(0.6, 0.7, 0.5, 6, loc=(0, 0, 0.25), color=P["uri_d"])
        b.box((0.5, 0.3, 1.4), loc=(0, 0, 1.1), rot=(0, 0.1, 0.2), color=P["uri"])
        b.box((0.06, 0.32, 0.9), loc=(0.26, 0, 1.1), rot=(0, 0.1, 0.2), color=hexcol("c79cff"), mat="Glow")
        b.ico(0.22, 0, loc=(0, 0, 2.3), scale=(1, 1, 1.8), color=hexcol("c79cff"), mat="Glow")
    return fn


def node_monolith():
    def fn(b):
        b.cyl(1.2, 1.4, 0.4, 8, loc=(0, 0, 0.2), color=P["uri_d"])
        b.cyl(0.5, 0.0, 3.6, 4, loc=(0, 0, 2.2), rot=(0, 0, 0.4), color=hexcol("2a2440"))
        b.torus(0.9, 0.08, 16, 5, loc=(0, 0, 2.0), color=P["glow_pink"], mat="Glow")
        b.ico(0.3, 1, loc=(0, 0, 4.4), color=P["glow_pink"], mat="Glow")
    return fn


def ash_tree(seed):
    def fn(b):
        rng = b.rng
        h = rng.uniform(4, 6.5)
        b.cyl(0.35, 0.12, h, 6, loc=(0, 0, h / 2), rot=(rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), 0), color=hexcol("2a2220"))
        for i in range(4):
            a = rng.uniform(0, math.tau)
            z = h * rng.uniform(0.5, 0.9)
            b.cyl(0.1, 0.03, 1.8, 4, loc=(math.cos(a) * 0.6, math.sin(a) * 0.6, z), rot=(1.0 * math.sin(a), -1.0 * math.cos(a), 0), color=hexcol("2a2220"))
        for i in range(5):
            b.box((0.05, 0.05, rng.uniform(0.4, 1.0)), loc=(0.3 * math.cos(i), 0.3 * math.sin(i), rng.uniform(0.5, h - 1)), color=hexcol("ff6a1a"), mat="Glow")
        b.ico(1.2, 1, loc=(0, 0, h), scale=(1, 1, 0.5), color=hexcol("5a3a30"), noise=0.3)
    return fn


def lava_rock(seed, size=1.0):
    def fn(b):
        rng = b.rng
        for i in range(rng.randint(1, 3)):
            r = rng.uniform(0.6, 1.1) * size
            b.ico(r, 1, loc=(rng.uniform(-0.5, 0.5) * size, rng.uniform(-0.5, 0.5) * size, r * 0.45), scale=(1, rng.uniform(0.7, 1.0), rng.uniform(0.55, 0.85)), color=mix(hexcol("2a2228"), hexcol("3a3030"), rng.random()), noise=0.25)
        for i in range(4):
            b.box((0.05, rng.uniform(0.3, 0.8), 0.05), loc=(rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), rng.uniform(0.3, 0.8) * size), rot=(rng.uniform(0, 3), 0, rng.uniform(0, 3)), color=hexcol("ff5a1a"), mat="Glow")
    return fn


def obsidian_spire(seed):
    def fn(b):
        rng = b.rng
        for i in range(rng.randint(3, 5)):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.7)
            L = rng.uniform(1.5, 4.0)
            t = rng.uniform(0.0, 0.35)
            b.cyl(0.35, 0.0, L, 5, loc=(math.cos(a) * d, math.sin(a) * d, L / 2), rot=(t * math.sin(a), -t * math.cos(a), 0), color=hexcol("1a1424"), mat="Metal")
        b.ico(0.12, 0, loc=(0, 0, 0.3), color=hexcol("b05aff"), mat="Glow")
    return fn


def sulfur_vent():
    def fn(b):
        b.cyl(1.1, 0.5, 1.6, 8, loc=(0, 0, 0.8), color=hexcol("4a4030"))
        b.cyl(0.5, 0.45, 0.2, 8, loc=(0, 0, 1.65), color=hexcol("e8d84a"))
        b.cyl(0.35, 0.35, 0.05, 8, loc=(0, 0, 1.75), color=hexcol("ffb03a"), mat="Glow")
        for i in range(6):
            a = i * math.tau / 6
            b.ico(0.25, 0, loc=(math.cos(a) * 1.0, math.sin(a) * 1.0, 0.2), color=hexcol("e8d84a"))
    return fn


def sulfur_crystal(seed):
    def fn(b):
        rng = b.rng
        for i in range(6):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.4)
            L = rng.uniform(0.5, 1.2)
            b.cyl(0.14, 0.02, L, 4, loc=(math.cos(a) * d, math.sin(a) * d, L / 2), rot=(0.3 * math.sin(a), -0.3 * math.cos(a), 0), color=hexcol("f0e050"), mat="Glow")
        b.ico(0.5, 1, loc=(0, 0, 0.1), scale=(1.2, 1.2, 0.35), color=hexcol("4a4030"))
    return fn


def ash_grass(seed, col):
    def fn(b):
        rng = b.rng
        for i in range(6):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.25)
            b.blade(0.08, rng.uniform(0.3, 0.6), loc=(math.cos(a) * d, math.sin(a) * d, 0), rot=(rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0, math.tau)), color=jitter(col, rng, 0.06))
    return fn


def ember_flower(seed):
    def fn(b):
        rng = b.rng
        for i in range(3):
            a = rng.uniform(0, math.tau)
            x, y = math.cos(a) * 0.2, math.sin(a) * 0.2
            hgt = rng.uniform(0.3, 0.6)
            b.cyl(0.03, 0.02, hgt, 3, loc=(x, y, hgt / 2), color=hexcol("3a2a20"))
            b.ico(0.1, 0, loc=(x, y, hgt), color=hexcol("ff7a2a"), mat="Glow")
    return fn


def ice_spire(seed):
    def fn(b):
        rng = b.rng
        for i in range(rng.randint(2, 4)):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.8)
            L = rng.uniform(2.0, 5.0)
            t = rng.uniform(0.0, 0.25)
            b.cyl(0.6, 0.05, L, 6, loc=(math.cos(a) * d, math.sin(a) * d, L / 2), rot=(t * math.sin(a), -t * math.cos(a), 0), color=hexcol("cfefff"), mat="Metal")
    return fn


def ice_chunk(seed):
    def fn(b):
        rng = b.rng
        for i in range(rng.randint(2, 3)):
            b.box((rng.uniform(0.6, 1.2), rng.uniform(0.6, 1.2), rng.uniform(0.5, 1.0)), loc=(rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), 0.35), rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, 3)), color=hexcol("bfe8ff"), mat="Metal")
        b.ico(0.15, 0, loc=(0, 0, 0.9), color=hexcol("7af0ff"), mat="Glow")
    return fn


def coral_crystal(seed):
    def fn(b):
        rng = b.rng
        def branch(x, y, z, a, t, L, depth):
            dx, dy = math.cos(a) * math.sin(t), math.sin(a) * math.sin(t)
            ex, ey, ez = x + dx * L, y + dy * L, z + math.cos(t) * L
            b.cyl(0.08 * (depth + 1), 0.05 * (depth + 1), L, 5, loc=((x + ex) / 2, (y + ey) / 2, (z + ez) / 2), rot=(-math.sin(a) * t, math.cos(a) * t, 0), color=hexcol("5ae8ff"), mat="Glow")
            if depth > 0:
                for k in range(2):
                    branch(ex, ey, ez, a + rng.uniform(-1.2, 1.2), t + rng.uniform(0.2, 0.5), L * 0.7, depth - 1)
            else:
                b.ico(0.1, 0, loc=(ex, ey, ez), color=hexcol("ff9af0"), mat="Glow")
        for i in range(3):
            branch(0, 0, 0, rng.uniform(0, math.tau), rng.uniform(0.0, 0.3), 0.8, 2)
        b.ico(0.5, 1, loc=(0, 0, 0), scale=(1.2, 1.2, 0.4), color=hexcol("9ac8e8"))
    return fn


def pearl_clam(seed):
    def fn(b):
        b.sphere(0.7, 10, 5, loc=(0, 0, 0.25), scale=(1, 1, 0.35), color=hexcol("e8e0f0"), mat="Metal")
        b.sphere(0.7, 10, 5, loc=(0, -0.15, 0.6), scale=(1, 1, 0.3), rot=(-0.7, 0, 0), color=hexcol("d0c8e8"), mat="Metal")
        b.ico(0.22, 2, loc=(0, 0.1, 0.45), color=hexcol("fff0ff"), mat="Glow")
    return fn


def frost_tree(seed):
    def fn(b):
        rng = b.rng
        h = rng.uniform(5, 8)
        b.cyl(0.3, 0.1, h, 6, loc=(0, 0, h / 2), color=hexcol("6a7a8a"))
        for i in range(5):
            t = i / 4
            z = 1.6 + t * (h - 2)
            r = 2.0 * (1 - t) + 0.4
            b.cyl(r, 0.05, 1.6, 6, loc=(0, 0, z), rot=(0, 0, rng.uniform(0, 1)), color=mix(hexcol("e8f8ff"), hexcol("9ad0f0"), t))
        b.ico(0.15, 0, loc=(0, 0, h + 0.3), color=hexcol("7af0ff"), mat="Glow")
    return fn


def storm_tree(seed):
    def fn(b):
        rng = b.rng
        h = rng.uniform(5, 8)
        x = y = 0.0
        z = 0.0
        segs = 5
        for i in range(segs):
            nx, ny = x + rng.uniform(-0.6, 0.6), y + rng.uniform(-0.6, 0.6)
            nz = z + h / segs
            L = math.sqrt((nx - x) ** 2 + (ny - y) ** 2 + (nz - z) ** 2)
            b.cyl(0.35 * (1 - i / segs) + 0.08, 0.3 * (1 - (i + 1) / segs) + 0.06, L, 5, loc=((x + nx) / 2, (y + ny) / 2, (z + nz) / 2), rot=(-(ny - y) / L, (nx - x) / L, 0), color=hexcol("2a2038"))
            x, y, z = nx, ny, nz
        for i in range(4):
            a = rng.uniform(0, math.tau)
            b.ico(rng.uniform(0.8, 1.4), 1, loc=(x + math.cos(a) * 0.8, y + math.sin(a) * 0.8, z + rng.uniform(-0.6, 0.4)), scale=(1, 1, 0.5), color=hexcol("4a2a6a"), noise=0.25)
        for i in range(5):
            b.ico(0.1, 0, loc=(x + rng.uniform(-1.2, 1.2), y + rng.uniform(-1.2, 1.2), z - rng.uniform(0.3, 1.2)), color=P["glow_pink"], mat="Glow")
    return fn


def exotic_crystal(seed):
    def fn(b):
        rng = b.rng
        b.ico(0.7, 1, loc=(0, 0, 0.2), scale=(1.2, 1.2, 0.4), color=hexcol("2a2440"), noise=0.2)
        for i in range(5):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0, 0.4)
            L = rng.uniform(1.0, 2.2)
            t = rng.uniform(0.1, 0.4)
            b.cyl(0.25, 0.0, L, 4, loc=(math.cos(a) * d, math.sin(a) * d, L / 2 + 0.2), rot=(t * math.sin(a), -t * math.cos(a), 0), color=jitter(hexcol("c25aff"), rng, 0.06), mat="Glow")
        b.ico(0.25, 1, loc=(0, 0, 2.8), color=P["glow_pink"], mat="Glow")
    return fn

# ----------------------------------------------------------------------------
# Main
# ----------------------------------------------------------------------------

def main():
    for i in range(3):
        single("tree_fronda_%d" % i, tree_fronda(i), seed=100 + i)
    single("tree_fronda_blue", tree_fronda(5, 0.9, ("leaf_teal", "leaf_blue", "leaf_d")), seed=105)
    single("tree_fronda_pink", tree_fronda(6, 0.85, ("leaf", "leaf_pink", "leaf_d")), seed=106)
    for i in range(2):
        single("tree_pine_%d" % i, tree_pine(i), seed=120 + i)
    for i in range(2):
        single("tree_giant_%d" % i, tree_giant(i), seed=140 + i)
    for i in range(2):
        single("tree_glow_%d" % i, tree_glow(i), seed=160 + i)
    single("log_fallen", tree_dead(0), seed=170)
    for i in range(2):
        single("bush_fiber_%d" % i, bush_fiber(i), seed=180 + i)
    single("fern", fern(0), seed=190)
    single("grass", grass_clump(0), seed=191)
    single("flower_pink", flower_pink(0), seed=192)
    single("mushroom_glow", mushroom_glow(0), seed=193)
    single("reed", reed(0), seed=194)
    for i in range(3):
        single("rock_%d" % i, rock(i, 1.0 + i * 0.4), seed=200 + i)
    single("pebble", rock(9, 0.35, moss=False), seed=209)
    single("ore_iron", ore(0, P["iron"]), seed=210)
    single("ore_copper", ore(1, P["copper"]), seed=211)
    single("crystal_blue", crystal_cluster(0, "crystal"), seed=212)
    single("scrap_pile", scrap_pile(0), seed=213)
    single("robot_core", robot_core(), seed=214)
    for i in range(2):
        single("ruin_pillar_%d" % i, ruin_pillar(i), seed=220 + i)
    single("ruin_arch", ruin_arch(0), seed=222)
    single("ruin_altar", ruin_altar(), seed=223)
    single("probe_pod", probe_pod(), seed=224)
    single("hollow_stump", hollow_stump(), seed=225)
    single("creature_plumbo", creature_plumbo(), seed=230)
    single("creature_chispa", creature_chispa(), seed=231)
    for k in ["ai_core", "hull_panel", "reactor", "antenna", "landing_gear", "heat_shield", "wing", "jump_engine"]:
        single("part_" + k, ship_part(k), seed=300 + len(k))
    single("ship_errante", ship_full(False), seed=400)
    single("ship_errante_broken", ship_full(True), seed=401)
    single("ship_vagabundo", ship_vagabundo(), seed=402)
    single("ship_semilla", ship_semilla(), seed=403)
    single("ship_grulla", ship_grulla(), seed=404)
    single("ship_faro", ship_faro(), seed=405)
    for k in ["beacon", "workshop", "solar", "battery", "lamp", "refinery", "extractor", "harvester",
              "greenhouse", "radar", "garage", "drydock", "charger", "pylon", "robot_factory", "transmitter", "node"]:
        single("bld_" + k, building(k), seed=500 + len(k))
    single("echo_stone", echo_stone(), seed=600)
    single("node_monolith", node_monolith(), seed=601)
    for i in range(2):
        single("ash_tree_%d" % i, ash_tree(i), seed=610 + i)
        single("lava_rock_%d" % i, lava_rock(i, 1.0 + i * 0.5), seed=612 + i)
        single("obsidian_spire_%d" % i, obsidian_spire(i), seed=614 + i)
        single("ice_spire_%d" % i, ice_spire(i), seed=620 + i)
        single("frost_tree_%d" % i, frost_tree(i), seed=622 + i)
        single("storm_tree_%d" % i, storm_tree(i), seed=630 + i)
    single("sulfur_vent", sulfur_vent(), seed=616)
    single("sulfur_crystal", sulfur_crystal(0), seed=617)
    single("ash_grass", ash_grass(0, hexcol("8a6a50")), seed=618)
    single("ember_flower", ember_flower(0), seed=619)
    single("ice_chunk", ice_chunk(0), seed=624)
    single("coral_crystal", coral_crystal(0), seed=625)
    single("pearl_clam", pearl_clam(0), seed=626)
    single("ice_grass", ash_grass(1, hexcol("a8d8e8")), seed=627)
    single("exotic_crystal", exotic_crystal(0), seed=632)
    single("storm_grass", ash_grass(2, hexcol("7a5aa8")), seed=633)
    single("ore_titanium", ore(2, hexcol("e0e8f8")), seed=634)
    build_robot()
    build_rover()


if __name__ == "__main__":
    main()
