"""Modela en Blender la naturaleza del juego (árboles, plantas, rocas, cristales, ruinas).

Uso:
    python tools/blender/build_nature.py [carpeta_salida] [--only=nombre,nombre]

Sustituye a los modelos naturales antiguos de build_models.py. Además de "Base", "Glow" y
"Metal" usa materiales con shader propio en Godot (scripts/world/models.gd):
    LeafBroad / LeafNeedle / LeafFeather / LeafFrond  tarjetas con textura de hojas
    Bark / Rock                                       textura proyectada + musgo o nieve
    Crystal / Ice                                     cristal con brillo interior
Las tarjetas de hojas llevan normales que salen del centro de la copa: cada árbol se
ilumina como un volumen suave en vez de como un montón de planos.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
ONLY = [a[7:].split(",") for a in sys.argv if a.startswith("--only=")]
sys.argv = [a for a in sys.argv if not a.startswith("--only=")]

import build_models as bmod  # noqa: E402
import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402
from build_models import P, hexcol, jitter, mix  # noqa: E402

LEAVES = ("LeafBroad", "LeafNeedle", "LeafFeather", "LeafFrond")
TAU = math.tau


def shade(c, k):
    return (min(1.0, c[0] * k), min(1.0, c[1] * k), min(1.0, c[2] * k), c[3])


class Nature(bmod.Builder):
    MATS = ["Base", "Glow", "Metal", "LeafBroad", "LeafNeedle", "LeafFeather", "LeafFrond", "Bark", "Rock", "Crystal", "Ice"]

    def __init__(self, seed=0):
        super().__init__(seed)
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.nx = self.bm.loops.layers.float_vector.new("cnormal")
        self.smooth = self.bm.faces.layers.int.new("suave")

    # ------------------------------------------------------------- utilidades
    def paint(self, faces, fn):
        """Color por vértice según su posición: fn(co) -> color."""
        for f in faces:
            for lp in f.loops:
                lp[self.col] = fn(lp.vert.co)
        return faces

    def soft(self, faces):
        for f in faces:
            f[self.smooth] = 1
        return faces

    def _new_face(self, vs, mat, color):
        f = self.bm.faces.new(vs)
        f.material_index = self.MATS.index(mat)
        for lp in f.loops:
            lp[self.col] = color
        return f

    # ------------------------------------------------------------- formas
    def tube(self, pts, radii, segs, color, mat="Bark", jag=0.0, cap=True):
        """Tubo que sigue una línea de puntos (troncos, ramas, raíces)."""
        pts = [Vector(p) for p in pts]
        rings, faces = [], []
        side = Vector((1, 0, 0))
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = (side - d * side.dot(d))
            side = side.normalized() if side.length > 1e-4 else d.orthogonal().normalized()
            up = d.cross(side)
            ring = []
            for k in range(segs):
                a = TAU * k / segs
                r = radii[i] * (1 + self.rng.uniform(-jag, jag))
                ring.append(self.bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * r))
            rings.append(ring)
        cols = color if isinstance(color, list) else [color] * len(pts)
        for i in range(len(rings) - 1):
            for k in range(segs):
                q = (rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k])
                f = self._new_face(q, mat, cols[i])
                f.loops[2][self.col] = cols[i + 1]
                f.loops[3][self.col] = cols[i + 1]
                faces.append(f)
        if cap:
            faces.append(self._new_face(rings[0][::-1], mat, cols[0]))
            faces.append(self._new_face(rings[-1], mat, cols[-1]))
        return self.soft(faces)

    def card(self, center, normal, size, colors, mat, sph, roll=None, bend=0.0, blend=0.85, aspect=1.0):
        """Tarjeta cuadrada de hojas. sph = centro del que salen las normales."""
        n = Vector(normal).normalized()
        t = n.orthogonal().normalized()
        t.rotate(Matrix.Rotation(self.rng.uniform(0, TAU) if roll is None else roll, 3, n))
        b = n.cross(t)
        c = Vector(center)
        vs = []
        for (u, v) in ((0, 0), (1, 0), (1, 1), (0, 1)):
            p = c + t * (u - 0.5) * size * aspect + b * (v - 0.5) * size - n * bend * size * ((u - 0.5) ** 2 + (v - 0.5) ** 2) * 2
            vs.append(self.bm.verts.new(p))
        f = self._new_face(vs, mat, colors[0])
        lo, hi = colors
        zmin, zmax = min(v.co.z for v in vs), max(v.co.z for v in vs)
        for lp, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            lp[self.uv].uv = uv
            out = (lp.vert.co - Vector(sph)).normalized()
            lp[self.nx] = (out * blend + n * (1 - blend)).normalized()
            k = (lp.vert.co.z - zmin) / max(zmax - zmin, 1e-3)
            lp[self.col] = mix(lo, hi, k)
        return f

    def strip(self, pts, widths, colors, mat, up, normal_up=0.7):
        """Tira de hojas que sigue una curva (helechos, ramas de pino). UV: v = 0 en la base."""
        pts = [Vector(p) for p in pts]
        prev = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            s = d.cross(Vector(up)).normalized()
            n = s.cross(d).normalized()
            t = i / (len(pts) - 1)
            a = self.bm.verts.new(p - s * widths[i] / 2)
            b = self.bm.verts.new(p + s * widths[i] / 2)
            cur = (a, b, t, (n * (1 - normal_up) + Vector((0, 0, 1)) * normal_up + d * 0.25).normalized(), colors[i])
            if prev:
                f = self._new_face((prev[0], prev[1], b, a), mat, colors[i])
                for lp, (u, q) in zip(f.loops, ((0, prev), (1, prev), (1, cur), (0, cur))):
                    lp[self.uv].uv = (u, q[2])
                    lp[self.nx] = q[3]
                    lp[self.col] = q[4]
            prev = cur

    def blob(self, c, r, lo, hi, cards=26, size=1.5, mat="LeafBroad", squash=0.78, sph=None, tilt=0.55, zref=None, hue=0.035):
        """Masa de hojas: núcleo oscuro y tarjetas repartidas por su superficie."""
        c = Vector(c)
        sph = Vector(sph) if sph else c - Vector((0, 0, r * 0.35))
        z0, z1 = zref or (c.z - r * squash, c.z + r * squash)
        fs = self.ico(r * 0.70, 2, loc=c, scale=(1, 1, squash), color=lo, noise=0.05)
        self.paint(fs, lambda co: shade(mix(lo, hi, max(0.0, min(1.0, (co.z - z0) / max(z1 - z0, 0.01))) ** 1.2), 0.74))
        for f in fs:
            for lp in f.loops:
                lp[self.nx] = (lp.vert.co - sph).normalized()
        g = math.pi * (3 - math.sqrt(5))
        off = self.rng.uniform(0, TAU)
        for i in range(cards):
            # más tarjetas arriba, que es lo que ve la cámara isométrica
            zz = 1 - (i + 0.5) / cards * 1.55
            rr = math.sqrt(max(0.0, 1 - zz * zz))
            d = Vector((math.cos(g * i + off) * rr, math.sin(g * i + off) * rr, zz))
            p = c + Vector((d.x * r, d.y * r, d.z * r * squash)) * self.rng.uniform(0.76, 1.0)
            n = (d + Vector((self.rng.uniform(-1, 1), self.rng.uniform(-1, 1), self.rng.uniform(-0.6, 1))) * tilt)
            k = max(0.0, min(1.0, (p.z - z0) / max(z1 - z0, 0.01)))
            base = jitter(mix(lo, hi, k ** 1.2), self.rng, hue)
            self.card(p, n, size * self.rng.uniform(0.82, 1.15), (shade(base, 0.80), shade(base, 1.14)), mat, sph, bend=0.22)

    def boulder(self, r, loc, scale=(1, 1, 0.8), color=(0.5, 0.5, 0.5, 1), mat="Rock", subd=3, cuts=9, noise=0.05, dark=0.6, rot=None, smooth=True):
        """Roca tallada: esfera recortada por planos al azar, con aristas suaves."""
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=subd, radius=1.0)
        vs = res["verts"]
        planes = []
        for i in range(cuts):
            n = Vector((self.rng.gauss(0, 1), self.rng.gauss(0, 1), self.rng.gauss(0.25, 0.9))).normalized()
            planes.append((n, self.rng.uniform(0.62, 0.90)))
        for v in vs:
            for n, d in planes:
                over = v.co.dot(n) - d
                if over > 0:
                    v.co -= n * over
            v.co *= 1 + self.rng.uniform(-noise, noise) * 0.5
        self._xf(vs, loc, rot or (0, 0, self.rng.uniform(0, TAU)), (scale[0] * r, scale[1] * r, scale[2] * r))
        fs = self._finish(vs, color, mat)
        z0, z1 = min(v.co.z for v in vs), max(v.co.z for v in vs)
        self.paint(fs, lambda co: mix(shade(color, dark), shade(color, 1.12), (co.z - z0) / max(z1 - z0, 0.01)))
        return self.soft(fs) if smooth else fs

    def shard(self, base, direction, length, r, color, mat="Crystal", segs=6, tip=0.28, flat=1.0, top=None, twist=0.0):
        """Prisma con punta (cristales). Facetas planas, color más vivo en la punta."""
        d = Vector(direction).normalized()
        s = d.orthogonal().normalized()
        s.rotate(Matrix.Rotation(self.rng.uniform(0, TAU), 3, d))
        u = d.cross(s)
        base = Vector(base)
        top = top or color
        rows = [(0.0, 0.82), (0.35, 1.0), (1.0 - tip, 0.86)]
        rings = []
        irr = [self.rng.uniform(0.85, 1.12) for _ in range(segs)]
        for t, k in rows:
            ring = []
            for i in range(segs):
                a = TAU * i / segs + twist * t
                ring.append(self.bm.verts.new(base + d * length * t + (s * math.cos(a) + u * math.sin(a) * flat) * r * k * irr[i]))
            rings.append(ring)
        apex = self.bm.verts.new(base + d * length + (s * self.rng.uniform(-0.25, 0.25) + u * self.rng.uniform(-0.25, 0.25)) * r)
        cs = [mix(shade(color, 0.55), top, t) for t, _ in rows]
        for j in range(2):
            for i in range(segs):
                f = self._new_face((rings[j][i], rings[j][(i + 1) % segs], rings[j + 1][(i + 1) % segs], rings[j + 1][i]), mat, cs[j])
                f.loops[2][self.col] = cs[j + 1]
                f.loops[3][self.col] = cs[j + 1]
        for i in range(segs):
            f = self._new_face((rings[2][i], rings[2][(i + 1) % segs], apex), mat, cs[2])
            f.loops[2][self.col] = shade(top, 1.15)
        self._new_face(rings[0][::-1], mat, cs[0])

    def block(self, size, loc, rot=(0, 0, 0), color=(1, 1, 1, 1), mat="Rock", bevel=0.06, chips=0, dark=0.72):
        """Sillar con cantos gastados."""
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        vs = r["verts"]
        self._xf(vs, (0, 0, 0), (0, 0, 0), size)
        edges = list({e for v in vs for e in v.link_edges})
        res = bmesh.ops.bevel(self.bm, geom=edges, offset=min(bevel, min(size) * 0.3), segments=2, affect="EDGES", profile=0.6)
        vs = list({v for f in res["faces"] for v in f.verts} | {v for v in vs if v.is_valid})
        vs = list({v for v0 in vs for f in v0.link_faces for v in f.verts})
        for i in range(chips):
            n = Vector((self.rng.choice((-1, 1)) * size[0], self.rng.choice((-1, 1)) * size[1], self.rng.choice((-1, 1)) * size[2])).normalized()
            m = max(v.co.dot(n) for v in vs) * self.rng.uniform(0.72, 0.9)
            for v in vs:
                o = v.co.dot(n) - m
                if o > 0:
                    v.co -= n * o
        self._xf(vs, loc, rot)
        fs = self._finish(vs, color, mat)
        z0, z1 = min(v.co.z for v in vs), max(v.co.z for v in vs)
        return self.paint(fs, lambda co: mix(shade(color, dark), shade(color, 1.1), (co.z - z0) / max(z1 - z0, 0.01)))

    # ------------------------------------------------------------- salida
    def build(self, name):
        me = bpy.data.meshes.new(name)
        solid = [f for f in self.bm.faces if self.MATS[f.material_index] not in LEAVES]
        bmesh.ops.recalc_face_normals(self.bm, faces=solid)
        self.bm.normal_update()
        smooth = [f[self.smooth] for f in self.bm.faces]
        normals = []
        for f in self.bm.faces:
            for lp in f.loops:
                v = Vector(lp[self.nx])
                if v.length > 0.1:
                    normals.append(v.normalized())
                elif f[self.smooth]:
                    normals.append(lp.vert.normal.copy())
                else:
                    normals.append(f.normal.copy())
        self.bm.to_mesh(me)
        self.bm.free()
        me.attributes.remove(me.attributes["cnormal"])
        me.attributes.remove(me.attributes["suave"])
        ca = me.color_attributes.get("Col")
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = me.color_attributes.find("Col")
        for p, s in zip(me.polygons, smooth):
            p.use_smooth = True
        me.normals_split_custom_set([tuple(n) for n in normals])
        used = sorted({p.material_index for p in me.polygons})
        remap = {m: i for i, m in enumerate(used)}
        idx = [remap[p.material_index] for p in me.polygons]
        for m in used:
            me.materials.append(bmod.get_material(self.MATS[m]))
        for p, i in zip(me.polygons, idx):
            p.material_index = i
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        STATS.append((name, tris))
        return obj


STATS = []


# ----------------------------------------------------------------------------
# Paleta
# ----------------------------------------------------------------------------
C = {
    "bark": hexcol("7a5c44"), "bark_d": hexcol("4e3a2e"), "bark_giant": hexcol("5e4a3c"), "bark_teal": hexcol("4a5450"),
    "green_lo": hexcol("2c6a30"), "green_hi": hexcol("86c04a"), "green2_lo": hexcol("23603a"), "green2_hi": hexcol("62b256"),
    "green3_lo": hexcol("356a26"), "green3_hi": hexcol("a4c44a"),
    "blue_lo": hexcol("22507e"), "blue_hi": hexcol("5aa6e0"), "pink_lo": hexcol("8a3a72"), "pink_hi": hexcol("f08ac8"),
    "pine_lo": hexcol("1c4a40"), "pine_hi": hexcol("4a9270"), "deep_lo": hexcol("1a4a30"), "deep_hi": hexcol("4a9a4e"),
    "willow_lo": hexcol("1c5e5a"), "willow_hi": hexcol("52b49a"),
    "rock": hexcol("8a8e86"), "rock_d": hexcol("6a6e6c"), "rock_w": hexcol("9a9486"),
    "lava": hexcol("4a3e42"), "char": hexcol("3a302e"), "ember": hexcol("ff6a1e"),
    "snow": hexcol("ccdfec"), "ice": hexcol("a4dcf4"), "ice_d": hexcol("5aa6d0"),
    "uri": hexcol("8478b4"), "uri_d": hexcol("5e5490"), "storm_bark": hexcol("463a58"),
    "storm_lo": hexcol("4a2a72"), "storm_hi": hexcol("c06ad0"),
}


# ----------------------------------------------------------------------------
# Árboles
# ----------------------------------------------------------------------------
def curve(b, h, lean, n=5, wob=0.12):
    """Línea de tronco con una curva suave. Devuelve puntos."""
    a = b.rng.uniform(0, TAU)
    pts = []
    for i in range(n):
        t = i / (n - 1)
        off = lean * t * t
        pts.append((math.cos(a) * off + b.rng.uniform(-wob, wob) * t, math.sin(a) * off + b.rng.uniform(-wob, wob) * t, h * t - 0.15))
    return pts


def roots(b, r, n, length, color, z=0.55):
    for i in range(n):
        a = i * TAU / n + b.rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0))
        L = length * b.rng.uniform(0.75, 1.2)
        b.tube([d * r * 0.35 + Vector((0, 0, z)), d * (r + L * 0.35) + Vector((0, 0, z * 0.30)), d * (r + L) + Vector((0, 0, -0.15))],
               [r * 0.48, r * 0.30, r * 0.08], 5, shade(color, 0.85))


def broadleaf(lo, hi, h=(3.2, 4.2), spread=1.0, second=None):
    def fn(b):
        rng = b.rng
        H = rng.uniform(*h)
        pts = curve(b, H, 0.45)
        b.tube(pts, [0.50, 0.34, 0.27, 0.23, 0.16], 8, [shade(C["bark"], 0.7), C["bark"], C["bark"], shade(C["bark"], 0.9), shade(C["bark"], 0.7)], jag=0.06)
        roots(b, 0.42, 5, 0.75, C["bark"])
        top = Vector(pts[-1])
        blobs = [(top + Vector((0, 0, 1.25)), 1.75)]
        n = rng.randint(4, 5)
        a0 = rng.uniform(0, TAU)
        for i in range(n):
            a = a0 + i * TAU / n + rng.uniform(-0.25, 0.25)
            d = rng.uniform(1.25, 1.75) * spread
            c = top + Vector((math.cos(a) * d, math.sin(a) * d, rng.uniform(-0.15, 0.75)))
            blobs.append((c, rng.uniform(1.05, 1.4)))
            b.tube([Vector(pts[3]), (Vector(pts[3]) + c) / 2 + Vector((0, 0, -0.1)), c], [0.15, 0.10, 0.05], 5, shade(C["bark"], 0.8))
        zlo = min(c.z - r * 0.8 for c, r in blobs)
        zhi = max(c.z + r * 0.8 for c, r in blobs)
        mid = Vector((top.x, top.y, (zlo + zhi) / 2 - 0.9))
        for i, (c, r) in enumerate(blobs):
            l, u = (lo, hi)
            if second and i in (1, 3):
                l, u = second
            b.blob(c, r, l, u, cards=int(27 * r), size=1.35, sph=mid, zref=(zlo, zhi))
    return fn


def pine(lo, hi, h=(7.5, 9.5), tips=None, bark="bark_d", radius=2.5, gem=False):
    def fn(b):
        rng = b.rng
        H = rng.uniform(*h)
        b.tube([(0, 0, -0.15), (0.03, 0.02, H * 0.5), (0, 0, H * 0.98)], [0.36, 0.22, 0.04], 7, C[bark])
        roots(b, 0.3, 4, 0.5, C[bark], 0.4)
        tiers = 8
        for i in range(tiers):
            t = i / (tiers - 1)
            z = 1.5 + t * (H - 2.0)
            r = radius * (1 - t) ** 0.85 + 0.42
            n = max(5, int(9 - 4 * t))
            col_lo = mix(lo, hi, t * 0.35)
            col_hi = mix(hi, tips or hi, 0.8 if tips else 0)
            # núcleo oscuro para que no se transparente
            fs = b.cyl(r * 0.62, 0.05, r * 0.75 + 0.4, 7, loc=(0, 0, z + 0.12), rot=(0, 0, rng.uniform(0, 1)), color=shade(col_lo, 0.8), mat="Base")
            b.soft(fs)
            a0 = rng.uniform(0, TAU)
            for k in range(n):
                a = a0 + k * TAU / n + rng.uniform(-0.12, 0.12)
                d = Vector((math.cos(a), math.sin(a), 0))
                L = r * rng.uniform(0.9, 1.12)
                p0 = Vector((0, 0, z + 0.42)) + d * 0.05
                p1 = Vector((0, 0, z + 0.22)) + d * L * 0.55
                p2 = Vector((0, 0, z - 0.32 - 0.18 * L)) + d * L
                w = 1.25 * (0.45 + 0.55 * r / radius) + 0.25
                j = rng.uniform(0.86, 1.12)
                b.strip([p0, p1, p2], [w * 0.8, w, w * 1.02], [shade(col_lo, 0.75 * j), shade(mix(col_lo, col_hi, 0.45), j), shade(col_hi, 1.05 * j)], "LeafNeedle", (0, 0, 1), 0.45)
        for k in range(3):
            a = k * TAU / 3
            d = Vector((math.cos(a), math.sin(a), 0))
            b.strip([Vector((0, 0, H + 0.45)), Vector((0, 0, H)) + d * 0.28, Vector((0, 0, H - 0.65)) + d * 0.5], [0.35, 0.5, 0.6], [hi, hi, lo], "LeafNeedle", (0, 0, 1), 0.4)
        if gem:
            b.shard((0, 0, H + 0.15), (0, 0, 1), 0.7, 0.12, hexcol("7af0ff"), segs=5)
    return fn


def giant():
    def fn(b):
        rng = b.rng
        H = rng.uniform(15.5, 18.5)
        pts = curve(b, H, 0.9, 7, 0.25)
        bc = C["bark_giant"]
        b.tube(pts, [1.95, 1.40, 1.20, 1.08, 0.98, 0.86, 0.6], 11, [shade(bc, 0.55), shade(bc, 0.85), bc, bc, bc, shade(bc, 0.85), shade(bc, 0.6)], jag=0.07)
        for i in range(7):      # contrafuertes
            a = i * TAU / 7 + rng.uniform(-0.2, 0.2)
            d = Vector((math.cos(a), math.sin(a), 0))
            L = rng.uniform(1.9, 3.1)
            b.tube([d * 0.9 + Vector((0, 0, 3.1)), d * 1.55 + Vector((0, 0, 1.35)), d * (1.6 + L * 0.5) + Vector((0, 0, 0.35)), d * (1.6 + L) + Vector((0, 0, -0.3))],
                   [0.32, 0.55, 0.36, 0.10], 6, [shade(bc, 0.9), shade(bc, 0.8), shade(bc, 0.7), shade(bc, 0.6)])
        top = Vector(pts[-1])
        blobs = [(top + Vector((0, 0, 0.6)), 3.4)]
        n = 7
        for i in range(n):
            a = i * TAU / n + rng.uniform(-0.25, 0.25)
            d = rng.uniform(3.4, 5.2)
            c = top + Vector((math.cos(a) * d, math.sin(a) * d, rng.uniform(-1.8, 0.5)))
            blobs.append((c, rng.uniform(2.3, 3.0)))
            q = Vector(pts[5]) - Vector((0, 0, rng.uniform(0.4, 2.2)))
            b.tube([q, (q + c) / 2 + Vector((0, 0, 0.3)), c], [0.42, 0.28, 0.12], 6, shade(bc, 0.8))
        zlo = min(c.z - r * 0.55 for c, r in blobs)
        zhi = max(c.z + r * 0.55 for c, r in blobs)
        mid = Vector((top.x, top.y, zlo - 1.5))
        for c, r in blobs:
            b.blob(c, r, C["deep_lo"], C["deep_hi"], cards=int(17 * r), size=2.35, squash=0.55, sph=mid, zref=(zlo, zhi))
        for i in range(9):      # lianas con farolillos
            c, r = blobs[1 + i % n]
            p = c + Vector((rng.uniform(-1.4, 1.4), rng.uniform(-1.4, 1.4), -r * 0.35))
            L = rng.uniform(2.5, 6.5)
            b.strip([p, p + Vector((0.12, 0.05, -L * 0.5)), p + Vector((0, 0, -L))], [0.34, 0.42, 0.26], [C["deep_lo"], C["deep_hi"], C["deep_hi"]], "LeafFrond", (1, 0.2, 0), 0.3)
            b.ico(0.17, 1, loc=p + Vector((0, 0, -L - 0.1)), scale=(1, 1, 1.35), color=P["glow_cyan"] if i % 3 else P["glow_pink"], mat="Glow")
    return fn


def willow():
    def fn(b):
        rng = b.rng
        H = rng.uniform(4.0, 5.0)
        pts = curve(b, H, 0.8)
        bc = C["bark_teal"]
        b.tube(pts, [0.46, 0.30, 0.24, 0.20, 0.14], 7, [shade(bc, 0.7), bc, bc, bc, shade(bc, 0.8)], jag=0.06)
        roots(b, 0.36, 5, 0.8, bc)
        top = Vector(pts[-1])
        mid = top - Vector((0, 0, 1.2))
        zr = (top.z - 0.9, top.z + 1.5)
        b.blob(top + Vector((0, 0, 0.45)), 1.6, C["willow_lo"], C["willow_hi"], cards=34, size=1.4, mat="LeafFeather", squash=0.62, sph=mid, zref=zr)
        n = 5
        for i in range(n):
            a = i * TAU / n + rng.uniform(-0.2, 0.2)
            c = top + Vector((math.cos(a) * 1.25, math.sin(a) * 1.25, 0.05))
            b.blob(c, 1.0, C["willow_lo"], C["willow_hi"], cards=18, size=1.25, mat="LeafFeather", squash=0.62, sph=mid, zref=zr)
        for i in range(17):      # ramas colgantes con frutos de luz
            a = i * TAU / 17 + rng.uniform(-0.15, 0.15)
            d = rng.uniform(1.35, 2.2)
            p = top + Vector((math.cos(a) * d, math.sin(a) * d, 0.1))
            L = rng.uniform(1.3, 2.7)
            out = Vector((math.cos(a), math.sin(a), 0))
            b.strip([p, p + out * 0.22 + Vector((0, 0, -L * 0.5)), p + out * 0.2 + Vector((0, 0, -L))], [0.30, 0.46, 0.22], [C["willow_lo"], C["willow_hi"], shade(C["willow_hi"], 1.15)], "LeafFrond", (math.sin(a), -math.cos(a), 0.01), 0.35)
            if i % 2 == 0:
                b.ico(0.12, 1, loc=p + out * 0.2 + Vector((0, 0, -L - 0.08)), scale=(1, 1, 1.4), color=P["glow_cyan"] if i % 6 else P["glow_pink"], mat="Glow")
    return fn


def branchy(b, p, d, L, r, depth, color, ends, bendy=0.45):
    """Ramas retorcidas recursivas; guarda las puntas en ends."""
    rng = b.rng
    d = Vector(d).normalized()
    m = p + d * L * 0.5 + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 0.6))) * L * 0.10
    q = p + d * L
    b.tube([p, m, q], [r, r * 0.8, r * 0.58], 6 if r > 0.12 else 5, color)
    if depth == 0:
        ends.append(q)
        return
    n = 2 if depth > 1 else rng.randint(2, 3)
    a0 = rng.uniform(0, TAU)
    for i in range(n):
        a = a0 + i * TAU / n + rng.uniform(-0.4, 0.4)
        nd = d + Vector((math.cos(a), math.sin(a), 0.1)) * rng.uniform(0.7, 1.2) * bendy * 1.7
        branchy(b, q, nd, L * rng.uniform(0.62, 0.8), r * 0.56, depth - 1, color, ends, bendy)


def ash_tree():
    """Árbol calcinado: ramas retorcidas, brasas en las grietas y hojas color óxido."""
    def fn(b):
        rng = b.rng
        ends = []
        col = C["char"]
        roots(b, 0.36, 5, 0.9, col)
        branchy(b, Vector((0, 0, -0.15)), (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 1), rng.uniform(2.0, 2.5), 0.40, 2, col, ends, 0.55)
        zs = [e.z for e in ends]
        zr = (min(zs) - 0.6, max(zs) + 0.9)
        mid = Vector((0, 0, zr[0] - 0.6))
        for e in ends:
            b.blob(e + Vector((0, 0, 0.15)), rng.uniform(0.62, 0.95), hexcol("5a2c22"), hexcol("c8663a"), cards=11, size=1.15, mat="LeafFeather", squash=0.6, sph=mid, zref=zr, hue=0.05)
        for i in range(7):      # grietas con brasas en el tronco
            a = rng.uniform(0, TAU)
            z = rng.uniform(0.2, 1.7)
            rr = 0.385 - 0.075 * z
            d = Vector((math.cos(a), math.sin(a), 0))
            b.shard(d * rr + Vector((0, 0, z)), (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 1), rng.uniform(0.3, 0.75), 0.035, C["ember"], mat="Glow", segs=4)
    return fn


def storm_tree():
    """Árbol de UMBRA: tronco doblado por el viento y copa barrida hacia un lado."""
    def fn(b):
        rng = b.rng
        H = rng.uniform(4.6, 6.4)
        bc = C["storm_bark"]
        a = rng.uniform(0, TAU)
        w = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-w.y, w.x, 0))
        pts = [w * (1.7 * (i / 6) ** 2) + s * math.sin(i * 1.1) * 0.28 + Vector((0, 0, H * (i / 6) - 0.15)) for i in range(7)]
        b.tube(pts, [0.46, 0.34, 0.28, 0.24, 0.20, 0.16, 0.10], 7, [shade(bc, 0.7), bc, bc, bc, bc, bc, bc], jag=0.08)
        roots(b, 0.38, 5, 0.95, bc)
        top = pts[-1]
        zr = (top.z - 1.4, top.z + 1.3)
        mid = top - Vector((0, 0, 1.6))
        for i in range(5):
            c = top + w * (i * 0.62 - 0.7) + s * rng.uniform(-0.95, 0.95) + Vector((0, 0, rng.uniform(-0.55, 0.35)))
            b.blob(c, rng.uniform(0.85, 1.2), C["storm_lo"], C["storm_hi"], cards=17, size=1.4, mat="LeafFeather", squash=0.6, sph=mid, zref=zr, hue=0.05)
        for i in range(7):
            p = top + w * rng.uniform(-0.9, 1.9) + s * rng.uniform(-1.2, 1.2) + Vector((0, 0, -0.6))
            L = rng.uniform(0.5, 1.5)
            b.tube([p + Vector((0, 0, 0.5)), p + w * 0.12 + Vector((0, 0, -L))], [0.018, 0.012], 3, bc, mat="Base")
            b.ico(0.11, 1, loc=p + w * 0.12 + Vector((0, 0, -L)), scale=(1, 1, 1.4), color=P["glow_pink"] if i % 2 else hexcol("a07aff"), mat="Glow")
    return fn


# ----------------------------------------------------------------------------
# Plantas
# ----------------------------------------------------------------------------
def bush(kind):
    def fn(b):
        rng = b.rng
        lo, hi = (C["green3_lo"], hexcol("c2cc56")) if kind == 0 else (hexcol("2e6a3c"), hexcol("9ad06a"))
        for i in range(4):
            a = i * TAU / 4 + rng.uniform(-0.4, 0.4)
            d = 0.0 if i == 0 else 0.45
            r = 0.62 if i == 0 else rng.uniform(0.42, 0.55)
            b.blob((math.cos(a) * d, math.sin(a) * d, 0.42 if i else 0.58), r, lo, hi, cards=11, size=0.78, mat="LeafFeather" if kind == 0 else "LeafBroad", squash=0.85, sph=(0, 0, -0.2), zref=(0.0, 1.15))
        for i in range(9):      # bayas: señal de que se puede cosechar
            a = rng.uniform(0, TAU)
            d = rng.uniform(0.25, 0.78)
            b.soft(b.ico(0.095, 1, loc=(math.cos(a) * d, math.sin(a) * d, 1.12 - d * 0.55), color=hexcol("ffc23a") if kind == 0 else hexcol("ff7a4a")))
    return fn


def fern():
    def fn(b):
        rng = b.rng
        n = 9
        for i in range(n):
            a = i * TAU / n + rng.uniform(-0.18, 0.18)
            d = Vector((math.cos(a), math.sin(a), 0))
            L = rng.uniform(0.95, 1.35) * (0.72 if i % 3 == 0 else 1.0)
            up = rng.uniform(0.55, 0.85)
            pts = [d * 0.04, d * L * 0.36 + Vector((0, 0, up * 0.62)), d * L * 0.74 + Vector((0, 0, up * 0.74)), d * L * 1.08 + Vector((0, 0, up * 0.38))]
            j = rng.uniform(0.85, 1.15)
            b.strip(pts, [0.40, 0.56, 0.56, 0.44], [shade(hexcol("2a5e2c"), j), shade(hexcol("4a9238"), j), shade(hexcol("7ab84a"), j), shade(hexcol("a2d25e"), j)], "LeafFrond", (0, 0, 1), 0.55)
    return fn


def petals(b, c, n, L, w, color, tipc, cup=0.45):
    """Flor: pétalos en rombo, curvados hacia arriba."""
    c = Vector(c)
    a0 = b.rng.uniform(0, TAU)
    for k in range(n):
        a = a0 + k * TAU / n
        d = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-d.y, d.x, 0))
        z = Vector((0, 0, 1))
        p = [c, c + d * L * 0.55 + s * w / 2 + z * L * cup * 0.5, c + d * L + z * L * cup * 0.7, c + d * L * 0.55 - s * w / 2 + z * L * cup * 0.5]
        vs = [b.bm.verts.new(q) for q in p]
        f = b._new_face(vs, "Base", color)
        f.loops[2][b.col] = tipc
        f.loops[0][b.col] = shade(color, 0.7)


def flower_pink():
    def fn(b):
        rng = b.rng
        for i in range(5):
            a = i * TAU / 5 + rng.uniform(-0.3, 0.3)
            d = rng.uniform(0.12, 0.42)
            h = rng.uniform(0.55, 1.05)
            x, y = math.cos(a) * d, math.sin(a) * d
            b.tube([(x * 0.4, y * 0.4, -0.05), (x * 0.8, y * 0.8, h * 0.5), (x, y, h)], [0.030, 0.024, 0.018], 4, hexcol("4a8a3a"), mat="Base")
            petals(b, (x, y, h), 6, 0.27, 0.17, hexcol("e0509c"), hexcol("ffb0e0"))
            petals(b, (x, y, h + 0.03), 5, 0.17, 0.11, hexcol("ff86c8"), hexcol("ffd6f0"), 0.9)
            b.ico(0.055, 1, loc=(x, y, h + 0.07), color=hexcol("ffd0f4"), mat="Glow")
        for i in range(5):
            a = i * TAU / 5 + 0.3
            d = Vector((math.cos(a), math.sin(a), 0))
            b.strip([d * 0.03, d * 0.28 + Vector((0, 0, 0.30)), d * 0.55 + Vector((0, 0, 0.22))], [0.14, 0.24, 0.10], [hexcol("2e6a34"), hexcol("4e9a40"), hexcol("86c456")], "LeafFrond", (0, 0, 1))
    return fn


def wildflower(cols, h=(0.28, 0.6)):
    def fn(b):
        rng = b.rng
        for i in range(7):
            a = rng.uniform(0, TAU)
            d = rng.uniform(0.05, 0.55)
            hh = rng.uniform(*h)
            x, y = math.cos(a) * d, math.sin(a) * d
            b.tube([(x, y, -0.05), (x, y, hh)], [0.014, 0.010], 3, hexcol("4a8a3a"), mat="Base", cap=False)
            c = rng.choice(cols)
            petals(b, (x, y, hh), 5, 0.115, 0.085, shade(c, 0.85), c, 0.3)
            b.ico(0.028, 1, loc=(x, y, hh + 0.02), color=hexcol("ffe27a"))
    return fn


def dome(b, c, r, squash, col_c, col_r, mat, segs=11, rings=3, lip=0.0):
    """Sombrero de seta: cúpula con color del centro al borde y cara de abajo."""
    c = Vector(c)
    prev = None
    faces = []
    apex = b.bm.verts.new(c + Vector((0, 0, r * squash)))
    for j in range(1, rings + 1):
        t = j / rings * math.pi / 2
        ring = [b.bm.verts.new(c + Vector((math.cos(TAU * k / segs) * math.sin(t) * r, math.sin(TAU * k / segs) * math.sin(t) * r, math.cos(t) * r * squash - (lip if j == rings else 0)))) for k in range(segs)]
        ci, co = mix(col_c, col_r, ((j - 1) / rings) ** 1.5), mix(col_c, col_r, (j / rings) ** 1.5)
        for k in range(segs):
            if prev is None:
                f = b._new_face((apex, ring[k], ring[(k + 1) % segs]), mat, co)
                f.loops[0][b.col] = ci
            else:
                f = b._new_face((prev[k], ring[k], ring[(k + 1) % segs], prev[(k + 1) % segs]), mat, co)
                f.loops[0][b.col] = ci
                f.loops[3][b.col] = ci
            faces.append(f)
        prev = ring
    b.soft(faces)
    return prev


def mushroom():
    def fn(b):
        rng = b.rng
        for i in range(5):
            a = i * TAU / 5 + rng.uniform(-0.4, 0.4)
            d = 0.0 if i == 0 else rng.uniform(0.35, 0.65)
            h = rng.uniform(0.75, 1.05) if i == 0 else rng.uniform(0.25, 0.65)
            x, y = math.cos(a) * d, math.sin(a) * d
            r = h * 0.40 + 0.12
            lean = Vector((math.cos(a), math.sin(a), 0)) * d * 0.25
            top = Vector((x, y, h)) + lean
            b.tube([(x, y, -0.05), (x, y, h * 0.5), top], [0.085 + r * 0.08, 0.06, 0.05], 6, [hexcol("9ab8b0"), hexcol("cfe6dc"), hexcol("e6fff4")], mat="Base")
            cold = i % 2 == 0
            dome(b, top - Vector((0, 0, 0.02)), r, 0.62, hexcol("1f8a86") if cold else hexcol("4a9a4a"), hexcol("5ce0cc") if cold else hexcol("b6e86a"), "Crystal")
            # láminas de debajo y lunares: lo que brilla
            b.cyl(r * 0.92, r * 0.2, 0.05, 12, loc=top - Vector((0, 0, 0.055)), rot=(math.pi, 0, 0), color=P["glow_cyan"] if cold else P["glow_green"], mat="Glow")
            for k in range(5):
                t = rng.uniform(0.25, 1.15)
                q = rng.uniform(0, TAU)
                p = top + Vector((math.cos(q) * math.sin(t) * r, math.sin(q) * math.sin(t) * r, math.cos(t) * r * 0.62))
                b.ico(0.02 + r * 0.075, 0 if r < 0.3 else 1, loc=p, scale=(1, 1, 0.6), color=P["glow_cyan"] if cold else P["glow_green"], mat="Glow")
    return fn


def reed():
    def fn(b):
        rng = b.rng
        for i in range(10):      # hojas
            a = rng.uniform(0, TAU)
            d = Vector((math.cos(a), math.sin(a), 0))
            o = d * rng.uniform(0, 0.25)
            L = rng.uniform(0.9, 1.6)
            s = Vector((-d.y, d.x, 0)) * 0.035
            p = [o - s, o + s, o + d * L * 0.12 + s * 0.8 + Vector((0, 0, L * 0.6)), o + d * L * 0.12 - s * 0.8 + Vector((0, 0, L * 0.6)), o + d * L * 0.42 + Vector((0, 0, L))]
            vs = [b.bm.verts.new(q) for q in p]
            c0, c1, c2 = hexcol("2c5a48"), hexcol("4a8a5e"), hexcol("8cc47a")
            f = b._new_face(vs[:4], "Base", c0)
            f.loops[2][b.col] = c1
            f.loops[3][b.col] = c1
            f = b._new_face((vs[3], vs[2], vs[4]), "Base", c1)
            f.loops[2][b.col] = c2
        for i in range(4):       # espigas con punta de luz
            a = i * TAU / 4 + rng.uniform(-0.5, 0.5)
            d = rng.uniform(0.08, 0.3)
            h = rng.uniform(1.25, 1.95)
            x, y = math.cos(a) * d, math.sin(a) * d
            b.tube([(x, y, -0.05), (x * 1.3, y * 1.3, h)], [0.02, 0.014], 3, hexcol("4a7a52"), mat="Base")
            b.soft(b.cyl(0.055, 0.045, 0.30, 6, loc=(x * 1.3, y * 1.3, h), color=hexcol("5a4432")))
            b.ico(0.045, 1, loc=(x * 1.3, y * 1.3, h + 0.2), scale=(1, 1, 1.7), color=P["glow_cyan"], mat="Glow")
    return fn


def ember_flower():
    def fn(b):
        rng = b.rng
        for i in range(4):
            a = i * TAU / 4 + rng.uniform(-0.4, 0.4)
            x, y = math.cos(a) * 0.22, math.sin(a) * 0.22
            h = rng.uniform(0.35, 0.72)
            b.tube([(x * 0.3, y * 0.3, -0.05), (x, y, h * 0.6), (x * 1.3, y * 1.3, h)], [0.03, 0.022, 0.016], 4, hexcol("4a3228"), mat="Base")
            petals(b, (x * 1.3, y * 1.3, h - 0.03), 5, 0.17, 0.12, hexcol("a8361a"), hexcol("ffa04a"), 1.2)
            b.ico(0.055, 1, loc=(x * 1.3, y * 1.3, h + 0.05), scale=(1, 1, 1.4), color=hexcol("ff8a2a"), mat="Glow")
    return fn


# ----------------------------------------------------------------------------
# Rocas, vetas y cristales
# ----------------------------------------------------------------------------
def rock(size, col, n=3, subd=3):
    def fn(b):
        rng = b.rng
        b.boulder(0.95 * size, (0, 0, 0.38 * size), (1.05, 0.88, 0.78), col, subd=subd, cuts=11)
        a0 = rng.uniform(0, TAU)
        for i in range(n - 1):
            a = a0 + i * 2.2 + rng.uniform(-0.4, 0.4)
            r = rng.uniform(0.34, 0.56) * size
            d = rng.uniform(0.80, 1.0) * size
            b.boulder(r, (math.cos(a) * d, math.sin(a) * d, r * 0.30), (1, 0.85, 0.75), shade(col, rng.uniform(0.86, 1.08)), subd=subd, cuts=8)
    return fn


def pebbles():
    def fn(b):
        rng = b.rng
        for i in range(5):
            a = i * TAU / 5 + rng.uniform(-0.5, 0.5)
            d = rng.uniform(0.1, 0.55)
            r = rng.uniform(0.10, 0.27)
            b.boulder(r, (math.cos(a) * d, math.sin(a) * d, r * 0.3), (1, 0.85, 0.65), shade(C["rock"], rng.uniform(0.8, 1.1)), subd=2 if i < 2 else 1, cuts=6)
    return fn


def ore(rock_col, col, col2, glow=None):
    """Roca partida con la veta a la vista: pepitas angulosas de metal saliendo de la grieta."""
    def fn(b):
        rng = b.rng
        b.boulder(1.08, (-0.18, 0, 0.42), (1.0, 1.0, 0.85), rock_col, cuts=11)
        b.boulder(0.72, (0.72, 0.25, 0.25), (1, 0.9, 0.85), shade(rock_col, 0.9), cuts=9)
        a0 = rng.uniform(0, TAU)
        for v in range(3):       # tres vetas que suben por la roca
            a = a0 + v * TAU / 3
            for i in range(4):
                t = 0.30 + i * 0.30
                r = rng.uniform(0.17, 0.31)
                p = Vector((math.cos(a + i * 0.16) * math.cos(t * 0.85) * 1.0 - 0.18, math.sin(a + i * 0.16) * math.cos(t * 0.85) * 0.98, 0.18 + math.sin(t * 0.85) * 0.98))
                b.boulder(r, p, (1, 0.8, 0.9), col if (i + v) % 3 else col2, mat="Metal", subd=2, cuts=7, dark=0.75, smooth=False)
        if glow:
            for i in range(4):
                a = rng.uniform(0, TAU)
                b.ico(0.05, 1, loc=(math.cos(a) * 0.95, math.sin(a) * 0.9, rng.uniform(0.4, 1.0)), color=glow, mat="Glow")
    return fn


def crystals(col, top, n=8, h=(0.9, 2.3), r=0.21, base=None, mat="Crystal", segs=6, spread=0.55, tilt=0.55, twist=0.0, floating=False):
    def fn(b):
        rng = b.rng
        bc = base or C["rock_d"]
        b.boulder(0.85, (0, 0, 0.06), (1.05, 1.0, 0.42), bc, cuts=8)
        for i in range(n):
            t = i / n
            a = i * 2.4 + rng.uniform(-0.3, 0.3)
            d = spread * math.sqrt(t)
            L = (h[1] - (h[1] - h[0]) * t) * rng.uniform(0.85, 1.12)
            out = Vector((math.cos(a), math.sin(a), 0))
            b.shard(out * d + Vector((0, 0, 0.05)), out * tilt * (0.25 + t) + Vector((0, 0, 1)), L, r * (1.15 - 0.5 * t), jitter(col, rng, 0.04), mat, segs, top=top, twist=twist)
        if floating:
            for i in range(3):
                a = i * TAU / 3 + 0.5
                p = Vector((math.cos(a) * 0.55, math.sin(a) * 0.55, h[1] + 0.25 + i * 0.22))
                b.shard(p, (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 1), 0.42, 0.09, col, mat, 4, tip=0.5, top=top)
    return fn


def lava_rock(size):
    def fn(b):
        rng = b.rng
        rock(size, C["lava"], 3)(b)
        for i in range(6):       # fisuras candentes que nacen del suelo
            a = i * TAU / 6 + rng.uniform(-0.3, 0.3)
            d = Vector((math.cos(a), math.sin(a), 0))
            r = 0.92 * size
            b.tube([d * r * 1.12 + Vector((0, 0, -0.02)), d * r * 1.02 + Vector((0, 0, 0.18 * size)), d * r * 0.86 + Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), 0.42 * size))],
                   [0.055, 0.04, 0.012], 4, C["ember"], mat="Glow")
    return fn


def obsidian():
    def fn(b):
        rng = b.rng
        b.boulder(0.95, (0, 0, 0.05), (1.1, 1.0, 0.42), hexcol("3a3044"), cuts=8)
        n = rng.randint(6, 8)
        for i in range(n):
            t = i / n
            a = i * 2.4 + rng.uniform(-0.3, 0.3)
            out = Vector((math.cos(a), math.sin(a), 0))
            L = (4.0 - 2.9 * t) * rng.uniform(0.85, 1.1)
            b.shard(out * 0.75 * math.sqrt(t), out * 0.55 * (0.15 + t) + Vector((0, 0, 1)), L, 0.36 - 0.16 * t, hexcol("2c2438"), "Metal", 5, tip=0.5, flat=0.55, top=hexcol("6a5a88"))
        for i in range(4):
            a = rng.uniform(0, TAU)
            b.shard((math.cos(a) * 0.6, math.sin(a) * 0.6, 0.1), (math.cos(a), math.sin(a), 1.2), 0.5, 0.06, hexcol("b05aff"), "Crystal", 4)
    return fn


def sulfur_vent():
    def fn(b):
        rng = b.rng
        rows = [(1.45, -0.1), (1.25, 0.32), (1.05, 0.42), (0.92, 0.85), (0.78, 0.95), (0.66, 1.42), (0.62, 1.62), (0.44, 1.66), (0.36, 1.2)]
        cols = [hexcol("5a4c38"), hexcol("6a583c"), hexcol("a8923e"), hexcol("6e5a3a"), hexcol("bca444"), hexcol("7a643c"), hexcol("ecd84e"), hexcol("f6e66a"), hexcol("8a5a2a")]
        b.tube([(rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), z) for _, z in rows], [r for r, _ in rows], 13, cols, mat="Rock", jag=0.07, cap=False)
        b.cyl(0.40, 0.40, 0.05, 12, loc=(0, 0, 1.36), color=hexcol("ff9a3a"), mat="Glow")
        for i in range(9):
            a = i * TAU / 9 + rng.uniform(-0.2, 0.2)
            d = rng.uniform(1.15, 1.55)
            out = Vector((math.cos(a), math.sin(a), 0))
            b.shard(out * d, out * 0.5 + Vector((0, 0, 1)), rng.uniform(0.25, 0.55), 0.10, hexcol("e8cc3e"), "Crystal", 4, top=hexcol("fff08a"))
    return fn


def ice_spire():
    def fn(b):
        crystals(C["ice_d"], hexcol("dcf6ff"), n=6, h=(1.8, 5.0), r=0.58, base=hexcol("c4d8e6"), mat="Ice", spread=0.95, tilt=0.38)(b)
    return fn


def ice_chunk():
    def fn(b):
        rng = b.rng
        for i in range(4):
            a = i * TAU / 4 + rng.uniform(-0.4, 0.4)
            d = 0.0 if i == 0 else 0.62
            r = 0.72 if i == 0 else rng.uniform(0.32, 0.48)
            fs = b.boulder(r, (math.cos(a) * d, math.sin(a) * d, r * 0.42), (1, 0.85, 0.85), C["ice_d"], mat="Ice", subd=3 if i == 0 else 2, cuts=12, noise=0.0, smooth=False)
            top = r * 0.9
            b.paint(fs, lambda co: mix(C["ice_d"], hexcol("e4f8ff"), max(0, min(1, co.z / top))))
        b.boulder(0.5, (0, 0, 0.98), (1.05, 0.95, 0.22), C["snow"], cuts=4, dark=0.9)
    return fn


def coral():
    def fn(b):
        rng = b.rng
        b.boulder(0.7, (0, 0, 0.0), (1.1, 1.1, 0.42), hexcol("a8c4d8"), cuts=7)
        lo, hi, tip = hexcol("2a8ab8"), hexcol("7aeaff"), hexcol("ffa8f0")

        def branch(p, d, L, r, depth):
            d = Vector(d).normalized()
            q = p + d * L
            k0, k1 = 1 - (depth + 1) / 4, 1 - depth / 4
            b.tube([p, (p + q) / 2 + Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), 0.02)), q], [r, r * 0.85, r * 0.72], 6, [mix(lo, hi, k0), mix(lo, hi, (k0 + k1) / 2), mix(lo, hi, k1)], mat="Crystal")
            if depth == 0:
                b.soft(b.ico(r * 1.25, 2, loc=q, color=tip, mat="Crystal"))
                return
            a0 = rng.uniform(0, TAU)
            for i in range(2 + (depth == 2)):
                a = a0 + i * TAU / (2 + (depth == 2)) + rng.uniform(-0.3, 0.3)
                branch(q, d + Vector((math.cos(a), math.sin(a), 0.15)) * 0.75, L * rng.uniform(0.62, 0.8), r * 0.70, depth - 1)
        for i in range(3):
            a = i * TAU / 3 + rng.uniform(-0.3, 0.3)
            branch(Vector((math.cos(a) * 0.22, math.sin(a) * 0.22, 0.12)), (math.cos(a) * 0.55, math.sin(a) * 0.55, 1), rng.uniform(0.5, 0.7), 0.12, 2)
    return fn


def pearl_clam():
    """Almeja de nácar: dos valvas con costillas y la perla dentro."""
    def fn(b):
        def valve(open_, col_in, col_out, z):
            nu, nv = 20, 5
            rows = []
            for j in range(nv + 1):
                t = j / nv
                row = []
                for i in range(nu + 1):
                    a = math.pi * (0.04 + 0.92 * i / nu)
                    rib = 1 + 0.07 * math.cos(i * math.pi) * t
                    r = 0.95 * t * rib
                    x, y = math.cos(a) * r, math.sin(a) * r * 0.92 - 0.35
                    dz = 0.34 * math.sin(t * math.pi * 0.62) * (1 + 0.10 * math.cos(i * math.pi) * t)
                    v = Vector((x, y + 0.35, -dz if open_ == 0 else dz))
                    v.rotate(Euler((open_, 0, 0)))
                    row.append(b.bm.verts.new(v + Vector((0, -0.45, z))))
                rows.append(row)
            fs = []
            for j in range(nv):
                for i in range(nu):
                    vs = (rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i])
                    if j == 0:
                        if len({v.co.to_tuple(5) for v in vs}) < 4:
                            vs = (rows[0][i], rows[1][i + 1], rows[1][i])
                    c = mix(col_in, col_out, (j + 0.5) / nv)
                    f = b._new_face(vs, "Base", c)
                    fs.append(f)
            b.soft(fs)
        valve(0, hexcol("ffe8f8"), hexcol("a8a0d0"), 0.36)
        valve(0.95, hexcol("f0dcf8"), hexcol("8e8ac4"), 0.40)
        b.soft(b.ico(0.21, 3, loc=(0, 0.12, 0.44), color=hexcol("ffe6fb"), mat="Crystal"))
    return fn


# ----------------------------------------------------------------------------
# Madera caída y ruinas
# ----------------------------------------------------------------------------
def log_fallen():
    def fn(b):
        rng = b.rng
        bc = C["bark"]
        b.tube([(-2.6, 0.1, 0.42), (-1.2, -0.05, 0.45), (0.6, 0.05, 0.46), (2.4, -0.05, 0.40)], [0.52, 0.55, 0.50, 0.42], 11, [shade(bc, 0.8), bc, bc, shade(bc, 0.85)], jag=0.05)
        for s, r in ((-2.62, 0.44), (2.42, 0.35)):       # corte con anillos
            for k, c in ((1.0, "c8a070"), (0.66, "a8805a"), (0.34, "d8b482")):
                b.cyl(r * k, r * k, 0.05 + 0.02 * (1 - k), 11, loc=(s, 0.08 if s < 0 else -0.04, 0.42 if s < 0 else 0.40), rot=(0, math.pi / 2, 0), color=hexcol(c))
        b.tube([(0.9, 0.1, 0.8), (1.2, 0.35, 1.25), (1.25, 0.6, 1.45)], [0.17, 0.11, 0.05], 6, shade(bc, 0.9))
        b.tube([(-1.0, -0.2, 0.7), (-1.3, -0.75, 0.95)], [0.14, 0.06], 6, shade(bc, 0.9))
        for i in range(5):                                # repisas de hongos con luz
            x = rng.uniform(-2.0, 1.9)
            s = rng.choice((-1, 1))
            dome(b, (x, s * 0.42, 0.62 + rng.uniform(-0.1, 0.15)), rng.uniform(0.13, 0.22), 0.45, hexcol("c88a4a"), hexcol("ffe0a0"), "Base", 9, 3)
            b.ico(0.035, 1, loc=(x, s * 0.60, 0.60), color=P["glow_green"], mat="Glow")
        for i in range(3):
            x = rng.uniform(-1.8, 1.8)
            b.blob((x, rng.uniform(-0.1, 0.1), 0.92), 0.30, C["green3_lo"], C["green3_hi"], cards=5, size=0.55, mat="LeafFrond" if i == 0 else "LeafBroad", squash=0.5)
    return fn


def hollow_stump():
    def fn(b):
        rng = b.rng
        bc = C["bark"]
        n = 18
        prof = [2.1 + 0.55 * math.sin(i * 1.7) + rng.uniform(-0.35, 0.45) for i in range(n)]
        out, inn = [], []
        for i in range(n):
            a = TAU * i / n
            d = Vector((math.cos(a), math.sin(a), 0))
            flare = 1 + 0.16 * math.sin(i * 2.1)
            out.append([b.bm.verts.new(d * r * flare + Vector((0, 0, z))) for r, z in ((1.75, -0.15), (1.36, 0.45), (1.25, prof[i] * 0.6), (1.20, prof[i]))])
            inn.append([b.bm.verts.new(d * r + Vector((0, 0, z))) for r, z in ((0.92, 0.12), (0.98, prof[i] * 0.6), (1.04, prof[i] - 0.05))])
        fs = []
        for i in range(n):
            k = (i + 1) % n
            for j in range(3):
                fs.append(b._new_face((out[i][j], out[k][j], out[k][j + 1], out[i][j + 1]), "Bark", shade(bc, 0.75 + 0.12 * j)))
            for j in range(2):
                fs.append(b._new_face((inn[i][j], inn[i][j + 1], inn[k][j + 1], inn[k][j]), "Bark", shade(C["bark_d"], 0.6 + 0.3 * j)))
            fs.append(b._new_face((out[i][3], out[k][3], inn[k][2], inn[i][2]), "Base", hexcol("c09a6a")))
        b.soft(fs)
        b.cyl(0.98, 0.98, 0.06, 18, loc=(0, 0, 0.14), color=hexcol("2a3a20"))
        roots(b, 1.2, 6, 1.0, bc, 0.5)
        for i in range(7):
            a = rng.uniform(0, TAU)
            d = rng.uniform(0.1, 0.7)
            h = rng.uniform(0.35, 0.8)
            p = Vector((math.cos(a) * d, math.sin(a) * d, h))
            b.tube([(p.x, p.y, 0.1), p], [0.04, 0.03], 5, hexcol("d8f0d8"), mat="Base")
            dome(b, p, 0.16, 0.6, hexcol("6ac04a"), hexcol("d0ff8a"), "Glow", 9, 3)
        for i in range(4):
            a = i * TAU / 4 + 0.5
            b.blob((math.cos(a) * 1.35, math.sin(a) * 1.35, 0.4), 0.34, C["green3_lo"], C["green3_hi"], cards=6, size=0.62, squash=0.6)
    return fn


def glyph(b, p, w, h, rot, col):
    """Trazos luminosos grabados en la piedra uriana."""
    m = Euler((0, 0, rot)).to_matrix()
    for (x, z, sx, sz) in ((0, 0, 0.10, 1.0), (0.32, 0.28, 0.55, 0.12), (-0.30, -0.22, 0.52, 0.12), (0.45, -0.05, 0.10, 0.55)):
        q = Vector(p) + m @ Vector((x * w, 0, z * h))
        b.box((max(0.04, sx * w), 0.05, max(0.04, sz * h)), loc=q, rot=(0, 0, rot), color=col, mat="Glow")


def ruin_pillar():
    def fn(b):
        rng = b.rng
        h = rng.uniform(3.2, 5.6)
        b.block((1.75, 1.75, 0.34), (0, 0, 0.12), color=C["uri_d"], chips=2)
        b.block((1.40, 1.40, 0.30), (0, 0, 0.42), color=C["uri"], chips=1)
        z = 0.56
        k = 0
        while z < h:             # tambores apilados, algo torcidos
            dh = rng.uniform(0.75, 1.15)
            r = 0.56 - 0.035 * k
            fs = b.tube([(rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), z), (0, 0, z + 0.06), (0, 0, z + dh - 0.08), (0, 0, z + dh - 0.02)], [r * 0.92, r, r * 0.98, r * 0.90], 8, [shade(C["uri_d"], 0.8), shade(C["uri"], rng.uniform(0.85, 1.1)), shade(C["uri"], rng.uniform(0.9, 1.1)), C["uri_d"]], mat="Rock")
            for f in fs:
                f[b.smooth] = 0
            if k in (1, 2):
                a = rng.uniform(0, TAU)
                glyph(b, (math.sin(a) * r * 0.95, -math.cos(a) * r * 0.95, z + dh * 0.5), 0.34, 0.55, a, P["glow_pink"] if k % 2 else P["glow_cyan"])
            z += dh
            k += 1
        b.block((1.25, 1.25, 0.32), (0.08, 0.02, z + 0.14), rot=(rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), rng.uniform(0, 0.8)), color=C["uri_d"], chips=3)
        for i in range(3):
            a = rng.uniform(0, TAU)
            b.block((rng.uniform(0.35, 0.7), rng.uniform(0.3, 0.5), rng.uniform(0.25, 0.4)), (math.cos(a) * 1.35, math.sin(a) * 1.35, 0.12), rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), a), color=C["uri_d"], chips=2)
        b.blob((0.1, 0.1, z + 0.38), 0.42, C["green3_lo"], C["green3_hi"], cards=8, size=0.7, squash=0.45)
    return fn


def ruin_arch():
    def fn(b):
        rng = b.rng
        for s in (-1, 1):
            b.block((1.5, 1.5, 0.45), (s * 2.2, 0, 0.12), color=C["uri_d"], chips=2)
            z = 0.32
            while z < 4.6:
                dh = rng.uniform(0.75, 1.1)
                b.block((1.0, 1.0, dh * 0.98), (s * 2.2 + rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), z + dh / 2), rot=(0, 0, rng.uniform(-0.05, 0.05)), color=shade(C["uri"], rng.uniform(0.85, 1.1)), chips=1)
                z += dh
            glyph(b, (s * 2.2, -0.53, 2.3), 0.42, 0.9, 0, P["glow_cyan"])
            glyph(b, (s * 2.2, 0.53, 2.3), 0.42, 0.9, math.pi, P["glow_cyan"])
        n = 7
        for i in range(n):       # dovelas
            t = (i + 0.5) / n
            a = math.pi * t
            x, zz = -math.cos(a) * 2.2, 4.9 + math.sin(a) * 1.15
            if i == n - 2:
                continue         # falta una piedra: está en el suelo
            b.block((1.05, 1.1, 0.75), (x, 0, zz), rot=(0, math.pi / 2 - a, 0), color=shade(C["uri_d"] if i % 2 else C["uri"], rng.uniform(0.9, 1.1)), chips=1)
        b.torus(1.25, 0.07, 28, 6, loc=(0, 0, 2.9), rot=(math.pi / 2, 0, 0), color=P["glow_pink"], mat="Glow")
        for i in range(6):
            a = i * TAU / 6
            b.shard((math.cos(a) * 1.25, 0, 2.9 + math.sin(a) * 1.25), (math.cos(a), 0, math.sin(a)), 0.34, 0.07, hexcol("ff9aec"), "Crystal", 4)
        b.block((1.05, 1.1, 0.75), (2.0, 1.9, 0.28), rot=(0.2, 0.3, 0.7), color=C["uri_d"], chips=2)
        for i in range(5):
            b.block((rng.uniform(0.4, 0.8), rng.uniform(0.35, 0.6), rng.uniform(0.3, 0.5)), (rng.uniform(-3, 3), rng.choice((-1, 1)) * rng.uniform(1.0, 2.2), 0.14), rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, 3)), color=C["uri_d"], chips=2)
        for p in ((2.2, 0.1, 5.2), (-2.2, 0, 5.1), (-0.4, 0, 6.35)):
            b.blob(p, 0.5, C["green3_lo"], C["green3_hi"], cards=9, size=0.8, squash=0.5)
        for i in range(4):
            p = Vector((-2.2 + rng.uniform(-0.4, 0.4), -0.56, 5.0))
            L = rng.uniform(1.2, 2.6)
            b.strip([p, p + Vector((0, -0.12, -L * 0.5)), p + Vector((0, -0.05, -L))], [0.3, 0.42, 0.2], [C["green3_lo"], C["green3_hi"], C["green3_hi"]], "LeafFrond", (1, 0, 0.01), 0.3)
    return fn


def ruin_altar():
    def fn(b):
        rng = b.rng
        for r, z, c in ((2.65, 0.10, "uri_d"), (2.15, 0.40, "uri"), (1.60, 0.70, "uri_d")):
            fs = b.tube([(0, 0, z - 0.22), (0, 0, z - 0.16), (0, 0, z + 0.10), (0, 0, z + 0.16)], [r, r + 0.05, r + 0.05, r - 0.05], 10, [shade(C[c], 0.7), shade(C[c], 0.9), C[c], shade(C[c], 1.12)], mat="Rock")
            for f in fs:
                f[b.smooth] = 0
        b.torus(1.32, 0.045, 30, 5, loc=(0, 0, 0.88), color=P["glow_cyan"], mat="Glow")
        b.block((0.85, 0.5, 2.0), (0, 0, 1.75), color=C["uri_d"], chips=2)
        for s in (0, math.pi):
            glyph(b, (0, -0.26 if s == 0 else 0.26, 1.85), 0.5, 1.15, s, P["glow_cyan"])
        for i in range(6):
            a = i * TAU / 6
            x, y = math.cos(a) * 2.2, math.sin(a) * 2.2
            b.block((0.38, 0.38, 1.35), (x, y, 0.95), rot=(0, 0, a), color=C["uri"], chips=1)
            b.shard((x, y, 1.62), (0, 0, 1), 0.55, 0.13, hexcol("ff8ae6"), "Crystal", 5, top=hexcol("ffd0f8"))
    return fn


MODELS = {}


def add(name, fn, seed):
    MODELS[name] = (fn, seed)


def register():
    add("tree_fronda_0", broadleaf(C["green_lo"], C["green_hi"]), 101)
    add("tree_fronda_1", broadleaf(C["green2_lo"], C["green2_hi"], (3.6, 4.6)), 102)
    add("tree_fronda_2", broadleaf(C["green3_lo"], C["green3_hi"], (2.9, 3.7), 1.12), 103)
    add("tree_fronda_blue", broadleaf(C["blue_lo"], C["blue_hi"], (3.0, 3.8), 0.95, (C["green2_lo"], C["green2_hi"])), 105)
    add("tree_fronda_pink", broadleaf(C["pink_lo"], C["pink_hi"], (2.8, 3.5), 0.95, (C["green_lo"], C["green_hi"])), 106)
    for i in range(2):
        add("tree_pine_%d" % i, pine(C["pine_lo"], C["pine_hi"]), 120 + i)
        add("tree_giant_%d" % i, giant(), 140 + i)
        add("tree_glow_%d" % i, willow(), 160 + i)
        add("ash_tree_%d" % i, ash_tree(), 610 + i)
        add("frost_tree_%d" % i, pine(hexcol("1f5a70"), hexcol("5aa4bc"), (5.6, 7.8), hexcol("c4dcea"), "storm_bark", 2.2, True), 622 + i)
        add("storm_tree_%d" % i, storm_tree(), 630 + i)
        add("bush_fiber_%d" % i, bush(i), 180 + i)
        add("ice_spire_%d" % i, ice_spire(), 620 + i)
        add("obsidian_spire_%d" % i, obsidian(), 614 + i)
        add("lava_rock_%d" % i, lava_rock(1.0 + i * 0.5), 612 + i)
        add("ruin_pillar_%d" % i, ruin_pillar(), 220 + i)
    add("log_fallen", log_fallen(), 170)
    add("hollow_stump", hollow_stump(), 225)
    add("fern", fern(), 190)
    add("flower_pink", flower_pink(), 192)
    add("wildflower_0", wildflower([hexcol("7ab4ff"), hexcol("e8f2ff"), hexcol("9a9aff")]), 195)
    add("wildflower_1", wildflower([hexcol("ffd24a"), hexcol("fff4c0"), hexcol("ff9ad0")]), 196)
    add("mushroom_glow", mushroom(), 193)
    add("reed", reed(), 194)
    add("ember_flower", ember_flower(), 619)
    for i in range(3):
        add("rock_%d" % i, rock(1.0 + i * 0.4, [C["rock"], C["rock_d"], C["rock_w"]][i]), 200 + i)
    add("pebble", pebbles(), 209)
    add("ore_iron", ore(C["rock_d"], hexcol("c0c6d0"), hexcol("b8643a")), 210)
    add("ore_copper", ore(C["rock_w"], hexcol("e08a4a"), hexcol("42c0a0")), 211)
    add("ore_titanium", ore(hexcol("6a6674"), hexcol("eef2ff"), hexcol("a8b4e0"), hexcol("c8d8ff")), 634)
    add("crystal_blue", crystals(hexcol("2f7fe8"), hexcol("a8dcff")), 212)
    add("exotic_crystal", crystals(hexcol("8a2ae0"), hexcol("ff9af4"), 6, (0.9, 2.3), 0.24, hexcol("4a4060"), segs=4, tilt=0.6, twist=0.9, floating=True), 632)
    add("sulfur_crystal", crystals(hexcol("d8a81e"), hexcol("fff08a"), 11, (0.35, 1.15), 0.14, hexcol("6a5a40"), segs=4, tilt=0.9), 617)
    add("ice_chunk", ice_chunk(), 624)
    add("coral_crystal", coral(), 625)
    add("pearl_clam", pearl_clam(), 626)
    add("sulfur_vent", sulfur_vent(), 616)
    add("ruin_arch", ruin_arch(), 222)
    add("ruin_altar", ruin_altar(), 223)


def main():
    register()
    for name, (fn, seed) in MODELS.items():
        if ONLY and name not in ONLY[0]:
            continue
        bmod.reset_scene()
        b = Nature(seed)
        fn(b)
        b.build(name)
        bmod.export(name)
    print("--- triángulos")
    for n, t in STATS:
        print("%-20s %6d" % (n, t))


if __name__ == "__main__":
    main()
