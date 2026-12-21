"""Las 8 piezas de la nave Errante repartidas por FRONDA, más el cráter donde caen.

Uso:
    python tools/blender/ship_parts.py <carpeta_salida> [pieza ...]

Son los objetos principales de la exploración, así que son grandes (6-8 m, el robot mide
2,3 m) y mucho más detalladas que el resto: paneles sueltos, costillas, mangueras, tornillos
y luces. Todas comparten la librea de la Errante (casco crema, naranja, oscuro y luces cian) y
llevan la oclusión ambiental horneada en el color de los vértices.

Medidas: la base está en z=0 y el núcleo cabe en el radio de choque de "part"
(scripts/world/kinds.gd). El cráter va aparte (part_crater) para que quede en el suelo al
recoger la pieza y no salga en los iconos ni en la intro.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import build_models as base  # noqa: E402  (importa bpy y prepara OUT)

import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Euler, Matrix, Vector, noise  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

from build_models import hexcol, jitter, mix  # noqa: E402

TAU = math.tau
PI = math.pi

# Librea de la Errante (la Traveler del Starvagant original): crema, naranja, oscuro y luces cian
WHITE = hexcol("ece4d4")
GREY = hexcol("c2bdb2")
STEEL = hexcol("8d96a3")
DARK = hexcol("2c3139")
BLACK = hexcol("1a1d23")
ORANGE = hexcol("e8641c")
YELLOW = hexcol("ffc531")
COPPER = hexcol("d98245")
FOIL = hexcol("e0a83c")
CHROME = hexcol("e8eef6")
BLUE = hexcol("3c6fd0")
GLASS = hexcol("2b62ad")
GLASS_L = hexcol("6aa6ea")
ROCK = hexcol("5c5148")
# Los "Glow" se dibujan muy brillantes: colores oscuros y saturados para que no se quemen a blanco
RED = hexcol("dc1c0c")
CYAN = hexcol("0c98c4")
GREEN = hexcol("14b050")
PINK = hexcol("cc1a8c")
AMBER = hexcol("e68408")
EMBER = hexcol("e23c08")
HOT = hexcol("ffc478")


def xf(loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
    return Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Scale(scale, 4)


def polar(r, a, z=0.0):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


class Kit(base.Builder):
    """Builder con piezas de más detalle: cajas biseladas, tornos, tubos y paneles curvos."""

    def paint(self, faces, color, mat="Base", jit=0.0):
        c = jitter(color, self.rng, jit) if jit else color
        mi = self.MATS.index(mat)
        for f in faces:
            f.material_index = mi
            for loop in f.loops:
                loop[self.col] = c

    def add(self, sub, matrix):
        """Une otro Kit ya modelado aplicándole una transformación."""
        me = bpy.data.meshes.new("tmp")
        bmesh.ops.recalc_face_normals(sub.bm, faces=sub.bm.faces[:])
        sub.bm.to_mesh(me)
        sub.bm.free()
        me.transform(matrix)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def cbox(self, size, loc=(0, 0, 0), rot=(0, 0, 0), color=WHITE, mat="Base", ch=0.05, jit=0.0, edge=0.22):
        """Caja con aristas biseladas; el bisel va más claro, como pintura gastada."""
        h = [s / 2 for s in size]
        ch = min(ch, min(h) * 0.6)
        m = xf(loc, rot)
        pts = {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    s = (sx, sy, sz)
                    for k in range(3):
                        co = Vector([s[i] * (h[i] if i == k else h[i] - ch) for i in range(3)])
                        pts[(s, k)] = self.bm.verts.new(m @ co)
        main, bevel = [], []
        for k in range(3):
            i, j = [x for x in range(3) if x != k]
            for sk in (-1, 1):
                quad = []
                for si, sj in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    s = [0, 0, 0]
                    s[k], s[i], s[j] = sk, si, sj
                    quad.append(pts[(tuple(s), k)])
                main.append(self.bm.faces.new(quad))
            for si in (-1, 1):
                for sj in (-1, 1):
                    a, b = [0, 0, 0], [0, 0, 0]
                    a[i], a[j], a[k] = si, sj, -1
                    b[i], b[j], b[k] = si, sj, 1
                    a, b = tuple(a), tuple(b)
                    bevel.append(self.bm.faces.new((pts[(a, i)], pts[(b, i)], pts[(b, j)], pts[(a, j)])))
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    s = (sx, sy, sz)
                    bevel.append(self.bm.faces.new((pts[(s, 0)], pts[(s, 1)], pts[(s, 2)])))
        c = jitter(color, self.rng, jit) if jit else color
        self.paint(main, c, mat)
        self.paint(bevel, c if mat == "Glow" else mix(c, WHITE, edge), mat)

    def lathe(self, prof, segs=16, m=None, color=WHITE, mat="Base", a0=0.0, a1=TAU, closed=False, style=None, wob=0.0):
        """Perfil (r, z) girado alrededor de Z. style(i_perfil, i_ángulo) -> (color, material)."""
        m = m or Matrix.Identity(4)
        full = abs(a1 - a0 - TAU) < 1e-5
        n = segs if full else segs + 1
        rows = []
        for r, z in prof:
            if r < 1e-5 and full:
                rows.append([self.bm.verts.new(m @ Vector((0, 0, z)))] * n)
                continue
            row = []
            for i in range(n):
                k = 1.0 + (self.rng.uniform(-wob, wob) if wob else 0.0)
                row.append(self.bm.verts.new(m @ polar(r * k, a0 + (a1 - a0) * i / segs, z)))
            rows.append(row)
        np = len(prof)
        for j in range(np if closed else np - 1):
            ra, rb = rows[j], rows[(j + 1) % np]
            for i in range(segs):
                i2 = (i + 1) % n
                vs = []
                for v in (ra[i], ra[i2], rb[i2], rb[i]):
                    if v not in vs:
                        vs.append(v)
                if len(vs) < 3:
                    continue
                f = self.bm.faces.new(vs)
                c, mt = style(j, i) if style else (color, mat)
                self.paint([f], c, mt)
        if closed and not full:
            for i in (0, n - 1):
                f = self.bm.faces.new([row[i] for row in rows])
                c, mt = style(0, min(i, segs - 1)) if style else (color, mat)
                self.paint([f], c, mt)

    def ring(self, r0, r1, z0, z1, segs=24, m=None, color=WHITE, mat="Base", style=None, a0=0.0, a1=TAU):
        """Aro macizo de sección rectangular."""
        self.lathe([(r0, z0), (r1, z0), (r1, z1), (r0, z1)], segs, m, color, mat, a0, a1, True, style)

    def rod(self, a, b, r=0.08, segs=6, color=STEEL, mat="Metal", r2=None):
        a, b = Vector(a), Vector(b)
        d = b - a
        m = Matrix.Translation(a) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        r2 = r if r2 is None else r2
        self.lathe([(0, 0), (r, 0), (r2, d.length), (0, d.length)], segs, m, color, mat)

    def tube(self, pts, r=0.07, segs=6, color=BLACK, mat="Base", sub=5, bands=None):
        """Manguera suave que pasa por los puntos. bands = color alterno cada 3 tramos."""
        pts = [Vector(p) for p in pts]
        ext = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
        path = []
        for i in range(1, len(ext) - 2):
            p0, p1, p2, p3 = ext[i - 1:i + 3]
            for s in range(sub):
                t = s / sub
                path.append(0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
        path.append(pts[-1])
        rows, prev = [], None
        for i, p in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            if prev is None:
                n = d.orthogonal().normalized()
            else:
                n = (prev - d * prev.dot(d)).normalized()
            prev = n
            bn = d.cross(n)
            rows.append([self.bm.verts.new(p + (n * math.cos(TAU * k / segs) + bn * math.sin(TAU * k / segs)) * r) for k in range(segs)])
        for i in range(len(rows) - 1):
            fs = [self.bm.faces.new((rows[i][k], rows[i][(k + 1) % segs], rows[i + 1][(k + 1) % segs], rows[i + 1][k])) for k in range(segs)]
            self.paint(fs, bands if bands and i % 4 == 0 else color, mat)
        for row in (rows[0], rows[-1]):
            self.paint([self.bm.faces.new(row)], color, mat)

    def panel(self, f, u0, u1, v0, v1, h0=0.0, h1=0.12, nu=2, nv=2, gap=0.0, color=WHITE, mat="Base", jit=0.0, side=None, inner=None, torn=None):
        """Placa con grosor sobre la superficie f(u, v, altura). torn: borde ('u0','u1','v0','v1') desgarrado."""
        c = jitter(color, self.rng, jit) if jit else color
        u0, u1, v0, v1 = u0 + gap, u1 - gap, v0 + gap, v1 - gap
        off = {}
        for e in torn or ():
            n = nv if e[0] == "u" else nu
            off[e] = [self.rng.uniform(0.0, 0.55) * (u1 - u0 if e[0] == "u" else v1 - v0) for _ in range(n + 1)]
        lay = []
        for h in (h0, h1):
            g = []
            for i in range(nu + 1):
                row = []
                for j in range(nv + 1):
                    ua = u0 + (off["u0"][j] if "u0" in off else 0.0)
                    ub = u1 - (off["u1"][j] if "u1" in off else 0.0)
                    va = v0 + (off["v0"][i] if "v0" in off else 0.0)
                    vb = v1 - (off["v1"][i] if "v1" in off else 0.0)
                    row.append(self.bm.verts.new(f(ua + (ub - ua) * i / nu, va + (vb - va) * j / nv, h)))
                g.append(row)
            lay.append(g)
        bot, top = lay
        ft, fb, fs = [], [], []
        for i in range(nu):
            for j in range(nv):
                ft.append(self.bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1])))
                fb.append(self.bm.faces.new((bot[i][j], bot[i][j + 1], bot[i + 1][j + 1], bot[i + 1][j])))
        rim = [(i, 0) for i in range(nu)] + [(nu, j) for j in range(nv)] + [(i, nv) for i in range(nu, 0, -1)] + [(0, j) for j in range(nv, 0, -1)]
        for a, b in zip(rim, rim[1:] + rim[:1]):
            fs.append(self.bm.faces.new((bot[a[0]][a[1]], bot[b[0]][b[1]], top[b[0]][b[1]], top[a[0]][a[1]])))
        self.paint(ft, c, mat)
        self.paint(fs, side or (c if mat == "Glow" else mix(c, WHITE, 0.25)), mat)
        self.paint(fb, inner or side or c, mat)

    def bolts(self, r, z, n, size=0.07, m=None, color=STEEL, h=0.07, a0=0.0):
        m = m or Matrix.Identity(4)
        for i in range(n):
            p = polar(r, a0 + TAU * i / n, z)
            self.lathe([(0, h), (size, h), (size, 0)], 6, m @ Matrix.Translation(p), color, "Metal")

    def lamp(self, loc, r, color, rot=(0, 0, 0), frame=DARK):
        """Luz redonda encajada en un marco; mira hacia +Z local."""
        m = xf(loc, rot)
        self.lathe([(r, 0), (r * 1.35, 0), (r * 1.35, 0.12), (r, 0.12)], 12, m, frame, "Metal", closed=True)
        self.lathe([(0, 0.1), (r * 0.7, 0.08), (r, 0.03)], 12, m, color, "Glow")

    def twin_light(self, loc, rot=(0, 0, 0)):
        """Foco doble cian, el detalle más repetido en el casco de la Errante. Mira a +Z local."""
        m = xf(loc, rot)
        self.lathe([(0.42, 0), (0.36, 0.14), (0, 0.14)], 6, m @ Matrix.Diagonal((1.25, 0.75, 1, 1)), DARK, "Metal")
        for x in (-0.18, 0.18):
            self.lathe([(0, 0.2), (0.11, 0.19), (0.13, 0.12)], 10, m @ Matrix.Translation((x, 0, 0)), CYAN, "Glow")

    def bake_ao(self, dist=2.2, rays=20, dark=0.36, probes=(0.12,)):
        """Oscurece los rincones (oclusión ambiental) en el color de los vértices. Se mide un poco
        hacia el centro de la cara; con varios `probes`, si el punto cae dentro de otra pieza
        (un tornillo, un aro) se prueba con el siguiente, más adentro."""
        self.bm.faces.ensure_lookup_table()
        self.bm.normal_update()
        self.recalc()
        tree = BVHTree.FromBMesh(self.bm)
        dirs = []
        for i in range(rays):
            z = 1.0 - (i + 0.5) / rays * 0.94
            a = i * 2.399963
            s = math.sqrt(1 - z * z)
            dirs.append(Vector((s * math.cos(a), s * math.sin(a), z)))
        tot = sum(d.z for d in dirs)
        glow = self.MATS.index("Glow")
        for f in self.bm.faces:
            if f.material_index == glow or f.calc_area() < 1e-7:
                continue
            n = f.normal
            q = n.to_track_quat("Z", "Y")
            wd = [(q @ d, d.z) for d in dirs]
            cen = f.calc_center_median()
            for loop in f.loops:
                for t in probes:
                    p = loop.vert.co.lerp(cen, t) + n * 0.02
                    hit = tree.ray_cast(p, n, dist) if len(probes) > 1 else (None,)
                    if hit[0] is None or hit[1].dot(n) < 0.0:
                        break
                occ = 0.0
                for d, w in wd:
                    hit = tree.ray_cast(p, d, dist)
                    if hit[0] is not None:
                        occ += w * (1.0 - hit[3] / dist) ** 0.6
                k = 1.0 - (1.0 - dark) * min(1.0, occ / tot * 1.25)
                c = loop[self.col]
                loop[self.col] = (c[0] * k, c[1] * k, c[2] * min(1.0, k * 1.05), 1.0)


# ----------------------------------------------------------------------------
# 1. Núcleo de IA: cápsula abierta como una flor con el cerebro de la nave dentro
# ----------------------------------------------------------------------------
def ai_core(b):
    rng = b.rng

    def ped(j, i):
        if j == 2:
            return (ORANGE if i % 4 < 2 else WHITE), "Base"
        if j == 4:
            return CYAN, "Glow"
        return (DARK if j in (0, 3, 5) else STEEL), "Metal"
    b.lathe([(2.5, -0.5), (2.5, 0.25), (2.2, 0.42), (2.2, 0.8), (1.95, 0.9), (1.95, 1.0), (1.7, 1.15), (0, 1.15)], 24, style=ped)
    b.bolts(2.35, 0.3, 24, 0.06)

    # Pétalos del blindaje
    for k in range(6):
        a = k * TAU / 6
        lean = [0.62, 0.8, 0.55, 1.32, 0.7, 0.9][k]
        s = Kit(k)

        def petal(u, v, h):
            w = 1.12 * (1.0 - 0.5 * v ** 2.2)
            return Vector((0.35 * math.sin(v * PI) * 0.9 + h - 0.12 * u * u, u * w, v * 3.0))
        broken = k == 3
        for i in range(3):
            v0, v1 = i / 3, (i + 1) / 3
            if broken and i == 2:
                break
            for sd in (-1, 1):
                b_col = ORANGE if i == 2 else WHITE
                s.panel(petal, *(sorted((sd * 0.06, sd * 1.0))), v0, v1, 0.0, 0.16, 3, 3, 0.02, b_col, jit=0.02,
                        torn=("v1",) if broken and i == 1 else None)
        s.panel(petal, -0.86, 0.86, 0.03, 0.62 if broken else 0.93, -0.12, -0.01, 3, 6, 0, DARK, "Metal")
        for sd in (-0.45, 0.0, 0.45):
            s.panel(petal, sd - 0.05, sd + 0.05, 0.12, 0.55 if broken else 0.78, -0.17, -0.1, 1, 6, 0, CYAN, "Glow")
        s.cbox((0.35, 1.5, 0.3), (0.05, 0, 0.0), color=STEEL, mat="Metal")
        for v in (0.18, 0.5):
            for u in (-0.75, 0.75):
                s.lathe([(0, 0.07), (0.07, 0.07), (0.07, 0)], 6, Matrix.Translation(petal(u, v, 0.15)) @ Euler((0, PI / 2, 0)).to_matrix().to_4x4(), STEEL, "Metal")
        b.add(s, xf(rot=(0, 0, a)) @ xf((1.95, 0, 0.75), (0, lean, 0)))
        # Pistón que sujeta el pétalo
        pa = polar(1.75, a + 0.2, 1.05)
        reach = 1.0
        pb = polar(1.95 + math.sin(lean) * reach * 0.9, a + 0.12, 0.75 + math.cos(lean) * reach + 0.1)
        b.rod(pa, pa.lerp(pb, 0.6), 0.1, 8, DARK)
        b.rod(pa, pb, 0.055, 6, GREY)

    # Torres de procesadores
    for k in range(6):
        a = (k + 0.5) * TAU / 6
        h = [1.5, 1.0, 1.75, 1.25, 1.6, 0.9][k]
        p = polar(1.3, a, 1.15 + h / 2)
        b.cbox((0.5, 0.7, h), p, (0, 0, a), DARK, "Metal", 0.05)
        for i in range(int(h / 0.24)):
            z = 1.32 + i * 0.24
            b.cbox((0.06, 0.52, 0.09), polar(1.56, a, z), (0, 0, a), [CYAN, CYAN, YELLOW, CYAN, PINK][rng.randrange(5)], "Glow", 0.01)
        b.cbox((0.56, 0.76, 0.1), polar(1.3, a, 1.15 + h), (0, 0, a), ORANGE if k % 2 else WHITE)

    # Cuello y cerebro
    b.lathe([(1.0, 1.15), (0.75, 1.5), (0.5, 1.7), (0.5, 2.2), (0.8, 2.5), (0.95, 2.75), (0.7, 2.85), (0, 2.85)], 16,
            style=lambda j, i: ((CYAN, "Glow") if j == 2 and i % 2 else ((WHITE, "Base") if j == 4 else (STEEL, "Metal"))))
    cz = 4.05
    b.ico(0.92, 3, loc=(0, 0, cz), color=CYAN, mat="Glow")
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=1, radius=1.16)
    for e in tmp.edges:
        b.rod(e.verts[0].co + Vector((0, 0, cz)), e.verts[1].co + Vector((0, 0, cz)), 0.045, 5, DARK)
    for v in tmp.verts:
        b.ico(0.12, 1, loc=v.co + Vector((0, 0, cz)), color=ORANGE)
    tmp.free()
    # Giróscopo
    for r, rot, col in ((1.5, (0.5, 0.15, 0), WHITE), (1.78, (-0.75, 0.35, 0), ORANGE), (2.06, (0.15, -0.5, 0), WHITE)):
        m = xf((0, 0, cz), rot)
        b.ring(r, r + 0.15, -0.13, 0.13, 40, m, style=lambda j, i, c=col: ((c if i % 10 else DARK), "Base"))
        b.ring(r - 0.02, r + 0.17, -0.035, 0.035, 40, m, CYAN, "Glow")
        for i in range(4):
            a = i * TAU / 4
            b.cbox((0.34, 0.42, 0.4), m @ polar(r + 0.08, a), (Matrix(m).to_3x3() @ Euler((0, 0, a)).to_matrix()).to_euler(), DARK, "Metal")
    # Garra superior
    for k in range(3):
        a = k * TAU / 3 + PI / 6
        path = [polar(1.75, a, 1.0), polar(2.35, a, 2.4), polar(2.45, a, 4.2), polar(1.7, a, 5.8), polar(0.45, a, 6.35)]
        b.tube(path, 0.14, 8, WHITE, sub=4, bands=ORANGE)
        b.tube([p + polar(0.2, a) for p in path[:4]], 0.05, 5, BLACK, sub=4)
    b.lathe([(0, 5.7), (0.25, 5.75), (0.55, 6.1), (0.7, 6.3), (0.7, 6.5), (0.4, 6.7), (0.15, 6.8), (0.1, 7.3), (0, 7.3)], 16,
            style=lambda j, i: ((CYAN, "Glow") if j < 2 else ((ORANGE, "Base") if j == 4 else (DARK, "Metal"))))
    b.ico(0.17, 2, loc=(0, 0, 7.4), color=RED, mat="Glow")
    # Restos de la cúpula de cristal azul de la cabina, con sus nervios
    def dome(a, t, h):
        return Vector((0, 0, 3.7)) + Vector((math.cos(a) * math.cos(t), math.sin(a) * math.cos(t), math.sin(t) * 1.0)) * (2.62 + h)
    for i in range(3):
        for j in range(3):
            if (i, j) in ((0, 2), (2, 2), (2, 1)):
                continue
            a = PI / 6 + 0.12 + i * 0.62
            b.panel(dome, a, a + 0.6, -0.45 + j * 0.42, -0.05 + j * 0.42, 0, 0.07, 3, 3, 0.0, GLASS_L if (i + j) % 3 == 0 else GLASS, "Metal",
                    torn=("v1",) if (i, j) in ((0, 1), (1, 2), (2, 0)) else None)
    for i in range(4):
        a = PI / 6 + 0.11 + i * 0.62
        b.panel(dome, a - 0.035, a + 0.035, -0.5, [0.45, 0.75, 0.8, 0.35][i], -0.05, 0.12, 1, 6, 0, BLACK)
    b.panel(dome, PI / 6 + 0.05, PI / 6 + 2.02, -0.55, -0.45, -0.08, 0.14, 10, 1, 0, ORANGE)
    # Cables arrancados
    for k in range(6):
        a = k * TAU / 6 + 0.42
        r = rng.uniform(3.4, 4.1)
        b.tube([polar(1.9, a, 0.8), polar(2.7, a + 0.05, 0.75), polar(3.0, a + 0.15, 0.12), polar(r, a + rng.uniform(-0.1, 0.4), 0.08)], 0.09, 6,
               [BLACK, ORANGE, BLUE][k % 3], bands=DARK if k % 3 else None)


# ----------------------------------------------------------------------------
# 2. Panel del casco: media sección del fuselaje con costillas y ventanillas
# ----------------------------------------------------------------------------
def hull_panel(b):
    rng = b.rng
    R = 3.7
    s = Kit(12)

    def f(x, a, h):
        return Vector((x, math.cos(a) * (R + h), math.sin(a) * (R + h)))
    a0, a1 = 0.04, 2.35
    cols, rows = 6, 5
    L = 4.1
    skip = {(0, 4), (5, 0), (4, 4), (0, 3)}
    windows = {(1, 2), (2, 2), (4, 2)}
    bands = {3}                 # banda naranja que rodea el fuselaje
    dx = 2 * L / cols
    da = (a1 - a0) / rows
    for i in range(cols):
        for j in range(rows):
            if (i, j) in skip:
                continue
            x0, x1 = -L + i * dx, -L + (i + 1) * dx
            v0, v1 = a0 + j * da, a0 + (j + 1) * da
            torn = []
            if i == 0 or (i - 1, j) in skip:
                torn.append("u0")
            if i == cols - 1 or (i + 1, j) in skip:
                torn.append("u1")
            if j == rows - 1 or (i, j + 1) in skip:
                torn.append("v1")
            col = ORANGE if i in bands or (j == 4 and i < 3) else (GREY if (i * 7 + j * 3) % 5 == 0 else WHITE)
            g = 0.015
            if (i, j) in windows:
                # Marco: cuatro tiras alrededor de la ventanilla
                xm, vm = (x0 + x1) / 2, (v0 + v1) / 2
                wx, wv = 0.4, 0.115
                s.panel(f, x0 + g, xm - wx, v0 + g / 3, v1 - g / 3, 0, 0.16, 1, 3, 0, col)
                s.panel(f, xm + wx, x1 - g, v0 + g / 3, v1 - g / 3, 0, 0.16, 1, 3, 0, col)
                s.panel(f, xm - wx, xm + wx, v0 + g / 3, vm - wv, 0, 0.16, 1, 1, 0, col)
                s.panel(f, xm - wx, xm + wx, vm + wv, v1 - g / 3, 0, 0.16, 1, 1, 0, col)
                s.panel(f, xm - wx - 0.1, xm + wx + 0.1, vm - wv - 0.03, vm + wv + 0.03, -0.05, 0.06, 2, 3, 0, BLACK)
                s.panel(f, xm - wx + 0.05, xm + wx - 0.05, vm - wv + 0.014, vm + wv - 0.014, 0.05, 0.1, 2, 3, 0, CYAN, "Glow")
                for q in (vm - wv - 0.012, vm + wv - 0.012):
                    s.panel(f, xm - wx - 0.08, xm + wx + 0.08, q, q + 0.024, 0.1, 0.23, 2, 1, 0, DARK, "Metal")
                for q in (xm - wx - 0.08, xm + wx - 0.02):
                    s.panel(f, q, q + 0.1, vm - wv, vm + wv, 0.1, 0.23, 1, 3, 0, DARK, "Metal")
            else:
                s.panel(f, x0, x1, v0, v1, 0, 0.16, 3, 4, g, col, jit=0.02, torn=torn)
                if not torn:
                    for u, v in ((0.12, 0.12), (0.88, 0.12), (0.12, 0.88), (0.88, 0.88)):
                        p = f(x0 + dx * u, v0 + da * v, 0.15)
                        s.lathe([(0, 0.05), (0.055, 0.05), (0.055, 0)], 6, Matrix.Translation(p) @ Euler((v0 + da * v - PI / 2, 0, 0)).to_matrix().to_4x4(), DARK, "Metal")
    # Filos oscuros a los lados de la banda naranja
    for i in bands:
        for x in (-L + i * dx, -L + (i + 1) * dx):
            s.panel(f, x - 0.07, x + 0.07, a0, a0 + 4.0 * da, 0.12, 0.21, 1, 12, 0, BLACK)

    def on(x, a, h=0.16):
        return Matrix.Translation(f(x, a, h)) @ Euler((a - PI / 2, 0, 0)).to_matrix().to_4x4()
    # Flecha naranja del costado, rejillas y focos dobles
    s.panel(f, -3.3, 0.0, a0 + 1.45 * da, a0 + 1.62 * da, 0.15, 0.22, 6, 2, 0, ORANGE)
    s.panel(f, -2.6, 0.0, a0 + 1.25 * da, a0 + 1.33 * da, 0.15, 0.2, 6, 1, 0, BLACK)
    for x, q in ((-3.3, 3.45), (0.65, 3.45)):
        m = on(x, a0 + q * da)
        s.cbox((1.05, 0.72, 0.1), m.translation, m.to_euler(), BLACK, ch=0.03)
        for k in range(5):
            pm = m @ Matrix.Translation((-0.38 + k * 0.19, 0, 0.07))
            s.cbox((0.08, 0.58, 0.12), pm.translation, (pm.to_3x3() @ Euler((0, 0.5, 0)).to_matrix()).to_euler(), WHITE, ch=0.02)
    for x, q in ((2.05, 1.5), (-2.05, 0.5)):
        m = on(x, a0 + q * da)
        s.twin_light(m.translation, m.to_euler())
    # Costillas y largueros
    for i in range(cols + 1):
        x = -L + i * dx + (0.25 if i == 0 else (-0.25 if i == cols else 0))
        end = a1 - rng.uniform(-0.22, 0.1)
        s.panel(f, x - 0.1, x + 0.1, 0.0, end, -0.42, -0.02, 1, 12, 0, STEEL, "Metal")
        s.panel(f, x - 0.2, x + 0.2, 0.0, end - 0.05, -0.5, -0.4, 1, 12, 0, ORANGE)
    for j in range(rows + 1):
        a = a0 + j * da
        s.tube([f(-L - rng.uniform(0, 0.6), a, -0.25), f(0, a, -0.25), f(L + rng.uniform(-0.3, 0.6), a, -0.25)], 0.08, 6, DARK, "Metal", 2)
    # Aislante dorado, luces y tuberías por dentro
    for i in range(cols):
        for j in range(rows):
            if (i, j) in skip or (i, j) in windows or rng.random() < 0.25:
                continue
            s.panel(f, -L + i * dx + 0.24, -L + (i + 1) * dx - 0.24, a0 + j * da + 0.05, a0 + (j + 1) * da - 0.05, -0.2, -0.08, 2, 3, 0, FOIL if (i + j) % 3 else DARK, "Metal", jit=0.05)
    s.panel(f, -2.9, 2.6, a0 + 4 * da - 0.05, a0 + 4 * da + 0.03, -0.62, -0.52, 6, 1, 0, CYAN, "Glow")
    for q, c in ((0.35, COPPER), (0.42, GREY), (0.5, RED)):
        s.tube([f(-L - 0.3, q, -0.62), f(-1.5, q, -0.62), f(1.2, q + 0.03, -0.62), f(L + 0.4, q - 0.05, -0.7)], 0.06, 6, c, "Metal", 3)
    # Exterior: escotilla, propulsores de maniobra, asideros, antenita
    m = Matrix.Translation(f(-1.35, a0 + 3.5 * da, 0.16)) @ Euler((a0 + 3.5 * da - PI / 2, 0, 0)).to_matrix().to_4x4()
    s.lathe([(0.6, 0), (0.6, 0.1), (0.5, 0.18), (0.2, 0.2), (0, 0.2)], 12, m, style=lambda j, i: ((YELLOW, "Base") if j == 1 and i % 2 else (DARK, "Metal")))
    for i in range(3):
        t = 1.0 + i * 0.62
        a = a0 + 0.55 * da
        p = f(t, a, 0.15)
        n = (f(t, a, 1) - f(t, a, 0)).normalized()
        s.rod(p, p + n * 0.42, 0.13, 10, DARK, r2=0.25)
        s.rod(p + n * 0.38, p + n * 0.44, 0.19, 10, EMBER, "Glow")
    for i in range(4):
        a = a0 + 3.15 * da + i * 0.13
        s.tube([f(1.3, a, 0.14), f(1.32, a, 0.36), f(1.85, a, 0.36), f(1.87, a, 0.14)], 0.035, 5, YELLOW, sub=3)
    for x in (1.7, 2.5):
        p = f(x, 1.75, 0.1)
        s.rod(p, p + Vector((0.15, 0, 0.6)), 0.06, 6, ORANGE, "Base")
        s.rod(p + Vector((0.15, 0, 0.6)), p + Vector((0.3, 0, 1.2)), 0.1, 6, BLACK, "Base")
        s.rod(p + Vector((0.3, 0, 1.2)), p + Vector((0.4, 0, 1.6)), 0.05, 6, ORANGE, "Base")
    # Suelo de la cubierta roto
    for i in range(7):
        for j in range(3):
            if (i, j) in ((0, 2), (6, 2), (6, 1), (3, 2)):
                continue
            s.cbox((1.05, 1.02, 0.16), (-3.3 + i * 1.1, 2.7 - j * 1.06, 0.28 + rng.uniform(-0.03, 0.05)), (rng.uniform(-0.03, 0.03), 0, 0), DARK if (i + j) % 2 else STEEL, "Metal", 0.04)
    s.cbox((7.4, 0.25, 0.3), (0, 3.45, 0.1), color=DARK, mat="Metal")
    s.cbox((6.2, 0.25, 0.3), (-0.3, 1.0, 0.1), color=DARK, mat="Metal")
    # Asiento de tripulante y consola: se nota que es el interior de la nave
    s.cbox((0.8, 0.75, 0.25), (-1.6, 1.9, 0.75), color=ORANGE)
    s.cbox((0.22, 0.75, 1.0), (-2.0, 1.9, 1.25), (0, -0.2, 0), ORANGE)
    s.rod((-1.6, 1.9, 0.3), (-1.6, 1.9, 0.7), 0.12, 8, STEEL)
    s.cbox((0.5, 1.2, 0.8), (-0.2, 1.9, 0.7), color=WHITE)
    s.cbox((0.08, 1.0, 0.5), (-0.44, 1.9, 1.25), (0, 0.35, 0), CYAN, "Glow", 0.02)
    # Cables colgando del borde superior
    for x in (-2.4, -0.4, 0.6, 2.2):
        p = f(x, a1 - 0.05, -0.2)
        s.tube([p, p + Vector((0.1, -0.35, -0.5)), p + Vector((-0.1, -0.3, -1.2 - rng.random()))], 0.05, 5, rng.choice([BLACK, RED, YELLOW]), sub=4)
    b.add(s, xf((0, -0.9, -0.15), (0.06, -0.07, 0)))


# ----------------------------------------------------------------------------
# 3. Reactor: toro de plasma con bobinas, columna de energía y radiadores
# ----------------------------------------------------------------------------
def reactor(b):
    rng = b.rng
    s = Kit(33)
    s.lathe([(2.55, -0.7), (2.55, 0.35), (2.35, 0.5), (2.35, 0.85), (2.1, 1.0), (0, 1.0)], 32,
            style=lambda j, i: (((YELLOW if i % 4 < 2 else BLACK), "Base") if j == 2 else ((STEEL if j == 1 else DARK), "Metal")))
    s.bolts(2.22, 0.95, 24, 0.06)
    # Toro: plasma por dentro, bobinas por fuera
    zt = 1.95
    s.torus(1.72, 0.5, 40, 10, loc=(0, 0, zt), color=AMBER, mat="Glow")
    n = 12
    for k in range(n):
        a = k * TAU / n
        m = xf(polar(1.72, a, zt), (PI / 2, 0, a))
        s.ring(0.5, 0.74, -0.2, 0.2, 12, m, style=lambda j, i, k=k: ((ORANGE if k % 3 == 0 else WHITE) if j == 1 else DARK, "Base" if j == 1 else "Metal"))
        s.ring(0.5, 0.82, -0.05, 0.05, 12, m, COPPER, "Metal")
        s.rod(polar(1.72, a, 1.0), polar(1.72, a, 1.3), 0.14, 8, STEEL)
    # Columna de plasma
    prof = [(0, 1.0)] + [(0.5 + 0.13 * math.sin(i * 1.9), 1.0 + i * 0.3) for i in range(15)] + [(0, 5.2)]
    s.lathe(prof, 12, style=lambda j, i: ((HOT if (i + j) % 5 == 0 else AMBER), "Glow"))
    for k in range(8):
        a = k * TAU / 8 + 0.2
        s.rod(polar(1.0, a, 1.0), polar(1.0, a, 5.3), 0.075, 6, STEEL)
    for z in (2.9, 3.65, 4.4):
        s.ring(0.88, 1.16, z - 0.1, z + 0.1, 24, style=lambda j, i: ((ORANGE if i % 6 < 3 else WHITE), "Base"))
        for k in range(4):
            a = k * TAU / 4 + 0.2
            s.cbox((0.3, 0.34, 0.36), polar(1.16, a, z), (0, 0, a), DARK, "Metal")
            s.cbox((0.06, 0.16, 0.16), polar(1.33, a, z), (0, 0, a), AMBER, "Glow", 0.01)
    # Cabezal
    s.lathe([(0.7, 5.05), (1.45, 5.2), (1.6, 5.4), (1.6, 5.75), (1.35, 5.95), (0.9, 6.05), (0.9, 6.4), (0.6, 6.55), (0, 6.55)], 24,
            style=lambda j, i: ((WHITE, "Base") if j == 2 else ((ORANGE, "Base") if j == 3 else ((AMBER, "Glow") if j == 5 and i % 3 else (DARK, "Metal")))))
    for k in range(16):
        a = k * TAU / 16
        s.cbox((0.35, 0.07, 0.5), polar(1.68, a, 5.55), (0, 0, a), STEEL, "Metal", 0.02)
    s.rod((0.35, 0, 6.5), (0.35, 0, 7.0), 0.16, 8, COPPER)
    s.tube([(0.35, 0, 6.9), (0.4, 0, 7.4), (0.9, 0.1, 7.55), (1.3, 0.15, 7.35)], 0.13, 8, COPPER, "Metal")
    s.ico(0.14, 1, loc=(1.33, 0.15, 7.33), color=HOT, mat="Glow")
    s.rod((-0.3, 0.2, 6.5), (-0.35, 0.25, 7.1), 0.1, 8, RED)
    # Radiadores
    for k in range(4):
        a = k * TAU / 4 + PI / 4
        r = Kit(40 + k)
        bent = k == 2
        for i in range(7):
            if bent and i > 4:
                continue
            z = 0.25 + i * 0.44
            r.cbox((1.15, 0.1, 0.34), (0.62, 0, z), (0.5, 0, 0), WHITE if i % 2 else GREY)
        for x in (0.08, 1.2):
            r.cbox((0.12, 0.24, 2.1 if bent else 3.2), (x, 0, 1.05 if bent else 1.55), color=ORANGE if x > 1 else DARK)
        r.panel(lambda u, v, h: Vector((u, h, v)), 0.14, 1.14, 0.1, 2.0 if bent else 3.0, -0.03, 0.03, 1, 1, 0, EMBER, "Glow")
        b_m = xf(rot=(0, 0, a)) @ xf((2.05, 0, 1.55), (0, 0.85 if bent else 0.16, 0))
        s.add(r, b_m)
        s.rod(polar(1.9, a, 0.9), polar(2.35, a, 1.75), 0.13, 8, DARK)
        s.rod(polar(1.05, a, 4.4), polar(2.45, a, 3.9 if not bent else 2.4), 0.08, 6, COPPER)
    # Tuberías gruesas hasta el suelo
    for k in range(4):
        a = k * TAU / 4
        s.tube([polar(1.5, a, 5.3), polar(2.2, a + 0.12, 4.6), polar(2.55, a + 0.2, 2.6), polar(2.75, a + 0.2, 1.0), polar(3.3, a + 0.3, 0.15)], 0.13, 8, [GREY, RED, GREY, BLUE][k], sub=5, bands=DARK)
    b.add(s, xf((0, 0, 0), (0.1, -0.08, 0)))
    for k in range(5):
        a = rng.uniform(0, TAU)
        b.cyl(0.3, 0.3, 0.7, 10, loc=polar(3.5, k * TAU / 5 + 0.5, 0.25), rot=(PI / 2, 0, a), color=[YELLOW, ORANGE, WHITE][k % 3])


# ----------------------------------------------------------------------------
# 4. Antena: plato parabólico enorme sobre un mástil de celosía
# ----------------------------------------------------------------------------
def antenna(b):
    rng = b.rng
    b.lathe([(2.5, -0.6), (2.5, 0.3), (2.3, 0.45), (1.5, 0.55), (1.5, 0.95), (1.25, 1.05), (0, 1.05)], 8,
            style=lambda j, i: ((WHITE if i % 2 else ORANGE, "Base") if j == 1 else (DARK, "Metal")))
    b.lathe([(1.35, 0.95), (1.35, 1.2), (1.1, 1.3), (0, 1.3)], 20, style=lambda j, i: ((CYAN, "Glow") if j == 0 and i % 2 else (STEEL, "Metal")))
    # Mástil
    top = 4.1
    legs = 4
    for k in range(legs):
        a, a2 = k * TAU / legs, (k + 1) * TAU / legs
        b.rod(polar(1.05, a, 1.2), polar(0.45, a, top), 0.1, 6, WHITE, "Base")
        lv = 4
        for i in range(lv):
            t0, t1 = i / lv, (i + 1) / lv
            r0, r1 = 1.05 - 0.6 * t0, 1.05 - 0.6 * t1
            z0, z1 = 1.2 + (top - 1.2) * t0, 1.2 + (top - 1.2) * t1
            b.rod(polar(r0, a, z0), polar(r1, a2, z1), 0.05, 5, ORANGE, "Base")
            b.rod(polar(r0, a2, z0), polar(r1, a, z1), 0.05, 5, ORANGE, "Base")
            b.rod(polar(r1, a, z1), polar(r1, a2, z1), 0.05, 5, STEEL)
    b.tube([(0, 0, 1.2), (0.05, 0, 2.6), (0, 0, top)], 0.16, 8, BLACK, bands=YELLOW)
    b.lathe([(0.65, top - 0.1), (0.75, top + 0.05), (0.75, top + 0.35), (0.5, top + 0.5), (0, top + 0.5)], 16, color=DARK, mat="Metal")
    # Plato
    d = Kit(44)
    Rd, depth, sec = 3.35, 1.05, 16

    def f(r, a, h):
        return Vector((math.cos(a) * r, math.sin(a) * r, depth * (r / Rd) ** 2 - h))
    radii = [0.55, 1.45, 2.4, Rd]
    for i in range(3):
        for k in range(sec):
            if (i, k) in ((2, 5), (2, 6), (1, 6)):
                continue
            torn = ("u1",) if (i, k) in ((1, 5), (0, 6)) else (("v0",) if (i, k) == (2, 7) else None)
            col = WHITE if i != 2 else (ORANGE if k % 4 == 0 else WHITE)
            d.panel(f, radii[i] + 0.02, radii[i + 1] - 0.02, k * TAU / sec + 0.012, (k + 1) * TAU / sec - 0.012, 0, 0.09, 2, 2, 0, col, jit=0.02, inner=GREY if i % 2 else hexcol("dfe5ee"), torn=torn)
    for k in range(sec):
        a = k * TAU / sec
        end = 2.5 if k in (6,) else Rd + 0.06
        d.panel(lambda r, w, h, a=a: f(r, a, h) + Vector((-math.sin(a), math.cos(a), 0)) * w, 0.4, end, -0.05, 0.05, 0.08, 0.34, 6, 1, 0, DARK, "Metal")
    for r in (1.45, 2.4):
        d.lathe([(r - 0.05, depth * (r / Rd) ** 2 - 0.3), (r + 0.05, depth * (r / Rd) ** 2 - 0.3), (r + 0.05, depth * (r / Rd) ** 2 - 0.1), (r - 0.05, depth * (r / Rd) ** 2 - 0.1)], 32, color=STEEL, mat="Metal", closed=True)
    gap0, gap1 = 7 * TAU / sec, 5 * TAU / sec + TAU
    d.ring(Rd - 0.03, Rd + 0.12, depth - 0.12, depth + 0.1, 42, a0=gap0, a1=gap1, style=lambda j, i: ((ORANGE if i % 6 < 3 else WHITE), "Base"))
    for k in range(sec):
        if k in (5, 6):
            continue
        a = (k + 0.5) * TAU / sec
        d.cbox((0.12, 0.22, 0.12), polar(Rd + 0.12, a, depth), (0, 0, a), CYAN, "Glow", 0.02)
    # Foco
    d.lathe([(0.6, -0.1), (0.6, 0.12), (0.45, 0.25), (0.3, 0.25)], 16, color=DARK, mat="Metal")
    d.lathe([(0.3, 0.25), (0.0, 0.3)], 16, color=CYAN, mat="Glow")
    for k in range(3):
        a = k * TAU / 3 + 0.3
        d.rod(f(2.2, a, 0), polar(0.22, a, 2.75), 0.06, 6, ORANGE, "Base")
    d.lathe([(0.0, 2.2), (0.42, 2.25), (0.3, 2.6), (0.3, 3.0), (0.2, 3.15), (0.08, 3.2), (0.05, 3.75), (0, 3.75)], 14,
            style=lambda j, i: ((CYAN, "Glow") if j == 0 else ((WHITE, "Base") if j == 2 else (DARK, "Metal"))))
    d.ico(0.2, 2, loc=(0, 0, 3.85), color=RED, mat="Glow")
    # Montura trasera
    d.lathe([(0.7, -0.35), (0.7, 0.0)], 16, color=DARK, mat="Metal")
    d.cbox((1.1, 1.3, 0.7), (0, 0, -0.55), color=WHITE)
    for sd in (-1, 1):
        d.cbox((0.7, 0.1, 0.35), (0, sd * 0.68, -0.55), color=ORANGE)
        d.cbox((0.5, 0.05, 0.08), (0, sd * 0.74, -0.55), color=CYAN, mat="Glow", ch=0.01)
    b.add(d, xf((0.35, 0, 5.15), (0, 0.72, 0)))
    # Horquilla
    for sd in (-1, 1):
        b.cbox((0.5, 0.18, 1.3), (0.08, sd * 0.85, top + 0.6), (0, 0.25, 0), ORANGE)
        b.twin_light((0.9 * sd, 1.75, 0.5), (0, 0, 0))
        b.lathe([(0.32, -0.1), (0.32, 0.1), (0, 0.1)], 12, xf((0.15, sd * 0.95, top + 0.75), (-sd * PI / 2, 0, 0)), STEEL, "Metal")
    b.cbox((0.6, 1.9, 0.25), (0, 0, top + 0.12), color=DARK, mat="Metal")
    b.rod((-0.9, 0, 3.4), (-0.35, 0, 4.6), 0.12, 8, STEEL)
    b.rod((-0.55, 0, 2.2), (-0.9, 0, 3.5), 0.17, 8, DARK)
    # Antena pequeña y varillas laterales
    s = Kit(45)
    s.lathe([(0.0, 0.0), (0.45, 0.08), (0.85, 0.32), (0.85, 0.4), (0.4, 0.16), (0, 0.09)], 14, style=lambda j, i: ((ORANGE if j < 2 else WHITE), "Base"))
    s.rod((0, 0, 0.05), (0, 0, 0.75), 0.04, 5, DARK)
    s.ico(0.1, 1, loc=(0, 0, 0.8), color=AMBER, mat="Glow")
    b.rod((-1.7, 0.9, 0.4), (-1.9, 1.0, 2.1), 0.09, 6, STEEL)
    b.add(s, xf((-1.9, 1.0, 2.15), (0.6, -0.7, 0)))
    for x, y, h in ((-1.6, -1.1, 3.4), (-1.25, -1.5, 2.5), (1.5, 1.35, 2.0)):
        lo, hi = Vector((x, y, 0.4)), Vector((x * 1.1, y * 1.12, h))
        b.rod(lo, lo.lerp(hi, 0.45), 0.07, 6, ORANGE, "Base")
        b.rod(lo.lerp(hi, 0.4), lo.lerp(hi, 0.8), 0.11, 6, BLACK, "Base")
        b.rod(lo.lerp(hi, 0.8), hi, 0.05, 6, ORANGE, "Base")
        b.ico(0.11, 1, loc=(x * 1.1, y * 1.12, h), color=RED, mat="Glow")
    # Armarios de electrónica
    for a, c in ((0.6, WHITE), (2.6, ORANGE), (4.5, WHITE)):
        p = polar(1.95, a, 0.85)
        b.cbox((0.6, 0.9, 0.85), p, (0, 0, a), c)
        for i in range(3):
            b.cbox((0.05, 0.6, 0.07), polar(2.26, a, 0.65 + i * 0.2), (0, 0, a), [CYAN, AMBER, CYAN][i], "Glow", 0.01)
        b.tube([polar(1.75, a + 0.2, 0.9), polar(1.5, a + 0.35, 1.5), polar(1.0, a + 0.3, 1.35)], 0.06, 5, BLACK)
    # El trozo de plato que se partió, clavado al lado
    c = Kit(46)
    c.panel(f, 1.5, Rd, 0.0, TAU / sec * 1.8, 0, 0.09, 3, 3, 0, WHITE, torn=("u0",), inner=GREY)
    c.panel(f, 2.95, Rd + 0.02, 0.0, TAU / sec * 1.8, -0.03, 0.12, 1, 3, 0, ORANGE)
    b.add(c, xf((-1.6, -3.0, -0.6), (0.3, -1.25, 0.5)))


# ----------------------------------------------------------------------------
# 5. Tren de aterrizaje: el patín gigante de la Errante con sus dos patas hidráulicas
# ----------------------------------------------------------------------------
def landing_gear(b):
    s = Kit(55)
    # Patín: viga oscura con la punta levantada (a lo largo de X, la suela hacia -Z)

    def ski(x, y, h):
        up = 0.0 if x < 2.9 else 0.42 * (x - 2.9) ** 1.7
        return Vector((x, y * (1.0 - 0.16 * max(0.0, x - 2.9)), up + h))
    s.panel(ski, -3.6, 4.4, -0.72, 0.72, 0.0, 0.42, 16, 2, 0, DARK)
    s.panel(ski, -3.5, 4.3, -0.5, 0.5, 0.42, 0.56, 16, 1, 0, WHITE)
    s.panel(ski, -3.68, 4.48, -0.84, -0.66, 0.08, 0.34, 16, 1, 0, ORANGE)
    s.panel(ski, -3.68, 4.48, 0.66, 0.84, 0.08, 0.34, 16, 1, 0, ORANGE)
    for i in range(15):
        x = -3.3 + i * 0.52
        s.panel(ski, x - 0.09, x + 0.09, -0.62, 0.62, -0.16, 0.02, 1, 2, 0, STEEL if i % 2 else BLACK, "Metal")
    for i in range(9):
        x = -3.1 + i * 0.75
        for y in (-0.36, 0.36):
            s.lathe([(0, 0.07), (0.07, 0.07), (0.07, 0)], 6, Matrix.Translation(ski(x, y, 0.55)), DARK, "Metal")
    for sd in (-1, 1):
        s.panel(ski, -2.9, 2.6, sd * 0.86 - 0.03, sd * 0.86 + 0.03, 0.16, 0.26, 10, 1, 0, CYAN, "Glow")
    s.cbox((0.5, 1.7, 0.7), (-3.6, 0, 0.22), color=ORANGE, ch=0.12)
    # Dos patas: pistón cromado, muelle, camisa crema y collar cian
    for n, x in enumerate((-1.7, 1.5)):
        s.cbox((1.1, 1.05, 0.5), (x, 0, 0.75), color=ORANGE, ch=0.1)
        s.rod((x, -0.75, 0.95), (x, 0.75, 0.95), 0.2, 12, STEEL)
        m = xf((x, 0, 0.9))
        s.lathe([(0.24, 0), (0.24, 2.2)], 14, m, CHROME, "Metal")
        for i in range(8):
            s.torus(0.36, 0.06, 16, 6, loc=(x, 0, 1.25 + i * 0.17), color=YELLOW)
        s.lathe([(0.24, 1.75), (0.5, 1.75), (0.5, 1.95), (0.42, 2.0), (0.42, 2.25), (0.42, 3.0), (0.56, 3.1), (0.56, 3.4), (0.4, 3.5)], 16, m,
                style=lambda j, i: ((CYAN, "Glow") if j == 3 or j == 4 else ((ORANGE, "Base") if j in (1, 6, 7) else (WHITE, "Base"))))
        for sd in (-1, 1):
            s.rod((x + 0.35, sd * 0.24, 1.15), (x + 1.0, sd * 0.24, 1.95), 0.09, 6, DARK)
            s.rod((x + 1.0, sd * 0.24, 1.95), (x + 0.4, sd * 0.24, 2.75), 0.09, 6, DARK)
            s.rod((x - 0.1, sd * 0.45, 2.9), (x - 0.3, sd * 1.25, 4.3), 0.1, 6, STEEL)
        s.rod((x + 1.0, -0.36, 1.95), (x + 1.0, 0.36, 1.95), 0.13, 10, ORANGE, "Base")
        for q, c in ((-0.3, RED), (0.3, BLUE)):
            s.tube([(x - 0.35, q, 4.2), (x - 0.75, q * 1.4, 3.3), (x - 0.55, q, 2.2), (x - 0.8, q, 1.5), (x - 0.35, q, 0.95)], 0.06, 6, c, sub=5)
    # Tirante diagonal entre las patas
    s.rod((-1.4, 0, 1.3), (1.1, 0, 3.9), 0.13, 8, DARK)
    s.rod((-0.7, 0, 2.03), (0.5, 0, 3.28), 0.21, 10, WHITE, "Base")
    s.rod((-0.2, 0, 2.55), (0.0, 0, 2.76), 0.24, 10, CYAN, "Glow")
    # Trozo de la panza de la nave de donde se arrancó
    s.cbox((5.0, 2.3, 0.28), (-0.1, 0, 4.4), color=DARK, mat="Metal")
    for i in range(6):
        s.cbox((0.14, 2.6, 0.62), (-2.3 + i * 0.88, 0, 4.75), color=STEEL, mat="Metal")
    for sd in (-1, 1):
        s.cbox((5.3, 0.14, 0.5), (-0.1, sd * 1.05, 4.75), color=ORANGE)

    def belly(u, v, h):
        return Vector((u, v, 5.12 + h - 0.16 * v * v))
    for i in range(5):
        for j in range(3):
            if (i, j) in ((4, 2), (0, 0)):
                continue
            torn = [e for e, on in (("u0", i == 0 or (i, j) == (1, 0)), ("u1", i == 4 or (i, j) == (3, 2))) if on]
            s.panel(belly, -2.8 + i * 1.08, -2.8 + (i + 1) * 1.08, -1.65 + j * 1.1, -0.55 + j * 1.1, 0, 0.14, 3, 3, 0.02, ORANGE if i == 2 else WHITE, torn=torn or None)
    for x in (-0.66, 0.46):
        s.panel(belly, x - 0.05, x + 0.05, -1.65, 1.65, 0.1, 0.19, 1, 6, 0, BLACK)
    s.twin_light((-1.3, 0.5, 5.24))
    s.twin_light((1.2, -0.4, 5.24))
    # Compuerta desencajada, abierta hacia fuera

    def door(u, v, h):
        return Vector((u, 1.3 + h + 0.3 * math.sin(v * PI) + 1.5 * v, 4.5 - v * 2.2))
    s.panel(door, -2.0, 1.7, 0.0, 1.0, 0, 0.12, 4, 6, 0, WHITE, inner=DARK)
    s.panel(door, -2.0, 1.7, 0.6, 0.8, 0.1, 0.15, 4, 2, 0, ORANGE)
    for k in range(5):
        s.panel(door, -1.6 + k * 0.6, -1.35 + k * 0.6, 0.25, 0.46, 0.1, 0.15, 1, 2, 0, BLACK if k % 2 else YELLOW)
    for u in (-1.5, 0.0, 1.3):
        s.panel(door, u - 0.07, u + 0.07, 0.05, 0.95, -0.16, 0.0, 1, 6, 0, STEEL, "Metal")
        s.rod((u, 0.95, 4.35), (u, 2.2, 3.35), 0.06, 6, STEEL)
    # Clavado de cola: el patín apunta al cielo
    b.add(s, xf((0.55, -0.2, 1.5), (0.0, -math.radians(56), 0)) @ xf((0.6, 0, -2.3)))
    for x, y, r in ((2.4, 1.7, 0.7), (-1.6, 2.1, 0.6), (-2.3, -1.6, 0.8), (1.9, -1.9, 0.65), (3.0, 0.1, 0.55)):
        b.ico(r, 1, loc=(x, y, 0.1), color=ROCK, noise=0.18)
    for sd in (-1, 1):
        b.tube([(-1.5, sd * 0.7, 1.7), (-2.3, sd * 1.3, 1.2), (-2.6, sd * 2.0, 0.15), (-2.1, sd * 2.8, 0.1)], 0.1, 7, BLACK, bands=YELLOW)


# ----------------------------------------------------------------------------
# 6. Escudo térmico: domo de losetas hexagonales aún al rojo
# ----------------------------------------------------------------------------
def heat_shield(b):
    s = Kit(66)
    rng = s.rng
    Rm, Rc = 3.75, 5.6

    def cap(x, y, h):
        # Punto sobre el casquete, h por encima de su superficie
        z = math.sqrt(Rc * Rc - x * x - y * y) - Rc
        n = Vector((x, y, z + Rc)).normalized()
        return Vector((x, y, z)) + n * h
    # Capa incandescente bajo las losetas: más caliente en el centro
    nr, na = 9, 36
    g = []
    for i in range(nr + 1):
        r = Rm * i / nr
        g.append([s.bm.verts.new(cap(math.cos(a * TAU / na) * r, math.sin(a * TAU / na) * r, 0.0)) for a in range(na)] if i else [s.bm.verts.new(cap(0, 0, 0))] * na)
    for i in range(nr):
        for a in range(na):
            vs = []
            for v in (g[i][a], g[i][(a + 1) % na], g[i + 1][(a + 1) % na], g[i + 1][a]):
                if v not in vs:
                    vs.append(v)
            t = i / nr
            s.paint([s.bm.faces.new(vs)], mix(mix(AMBER, EMBER, min(1, t * 2)), hexcol("8a1a08"), max(0.0, t * 1.5 - 0.6)), "Glow")
    size = 0.46
    w = math.sqrt(3) * size
    for j in range(-8, 9):
        for i in range(-8, 9):
            x = w * (i + 0.5 * (j % 2))
            y = 1.5 * size * j
            r = math.hypot(x, y)
            if r > Rm - 0.24:
                continue
            q = noise.noise(Vector((x * 0.5 + 4.0, y * 0.5, 1.7)))
            if q > 0.4 or rng.random() < 0.035:
                # Loseta perdida: se ve la celda metálica
                if rng.random() < 0.6:
                    s.lathe([(size * 0.5, 0), (size * 0.8, 0), (size * 0.8, 0.09), (size * 0.5, 0.09)], 6, Matrix.Translation(cap(x, y, 0)) @ Vector((x, y, Rc)).to_track_quat("Z", "Y").to_matrix().to_4x4(), STEEL, "Metal", closed=True)
                continue
            h = 0.24 + rng.uniform(-0.04, 0.05)
            k = 0.93 - 0.07 * max(0.0, 1.0 - r / Rm)
            col = mix(hexcol("2b2a30"), hexcol("6d6a70"), max(0.0, min(1.0, r / Rm * 0.8 + rng.uniform(-0.25, 0.2))))
            if rng.random() < 0.09:
                col = hexcol("c9b8a8")
            lo, hi, bev = [], [], []
            for c in range(6):
                a = c * TAU / 6 + PI / 6
                dx, dy = math.cos(a) * size, math.sin(a) * size
                lo.append(s.bm.verts.new(cap(x + dx * k, y + dy * k, 0.0)))
                bev.append(s.bm.verts.new(cap(x + dx * k, y + dy * k, h - 0.05)))
                hi.append(s.bm.verts.new(cap(x + dx * k * 0.86, y + dy * k * 0.86, h)))
            s.paint([s.bm.faces.new(hi)], col)
            s.paint([s.bm.faces.new((bev[c], bev[(c + 1) % 6], hi[(c + 1) % 6], hi[c])) for c in range(6)], mix(col, HOT, 0.28))
            s.paint([s.bm.faces.new((lo[c], lo[(c + 1) % 6], bev[(c + 1) % 6], bev[c])) for c in range(6)], mix(col, EMBER, 0.35))
    # Aro exterior con la librea y abrazaderas
    zr = cap(Rm, 0, 0).z
    s.lathe([(Rm - 0.12, zr - 0.35), (Rm + 0.22, zr - 0.35), (Rm + 0.28, zr - 0.05), (Rm + 0.12, zr + 0.26), (Rm - 0.12, zr + 0.26)], 48, closed=True,
            style=lambda j, i: ((ORANGE if i % 8 < 4 else WHITE, "Base") if j in (1, 2) else (DARK, "Metal")))
    for i in range(12):
        a = i * TAU / 12
        s.cbox((0.55, 0.42, 0.62), polar(Rm + 0.1, a, zr - 0.03), (0, 0, a), DARK, "Metal", 0.07)
        s.cbox((0.1, 0.2, 0.2), polar(Rm + 0.4, a, zr), (0, 0, a), CYAN, "Glow", 0.02)
    # Reverso: estructura y anclajes
    s.lathe([(Rm - 0.1, zr - 0.2), (2.6, -0.95), (1.3, -0.4), (0, -0.28)], 24, color=hexcol("565d68"), mat="Metal")
    for i in range(12):
        a = i * TAU / 12
        s.rod(polar(0.6, a, -0.62), polar(Rm - 0.05, a, zr - 0.3), 0.1, 6, WHITE, "Base")
    for r, z in ((1.4, -0.78), (2.6, -1.08)):
        s.ring(r - 0.1, r + 0.1, z - 0.12, z + 0.1, 24, color=ORANGE)
    s.lathe([(0.8, -0.3), (0.8, -1.0), (0.5, -1.2), (0.5, -1.5), (0, -1.5)], 16, style=lambda j, i: ((YELLOW if i % 2 else BLACK, "Base") if j == 0 else (DARK, "Metal")))
    for k in range(4):
        a = k * TAU / 4 + 0.4
        s.rod(polar(1.9, a, -1.0), polar(2.3, a, -2.0 - (k % 2) * 0.5), 0.12, 8, STEEL)
        s.rod(polar(1.9, a, -1.0), polar(2.15, a, -1.6), 0.18, 8, ORANGE, "Base")
    b.add(s, xf((0.55, 0, 2.75), (0, 0.92, 0)))
    # Puntales y rocas que lo sostienen, losetas caídas
    b.rod((-0.4, 1.4, 2.7), (-2.5, 1.9, -0.2), 0.17, 8, WHITE, "Base")
    b.rod((-0.4, -1.4, 2.7), (-2.6, -1.7, -0.2), 0.17, 8, WHITE, "Base")
    b.rod((-1.45, 1.65, 1.25), (-1.45, -1.55, 1.25), 0.1, 6, ORANGE, "Base")
    for x, y, r in ((-1.7, 0.5, 0.9), (-2.5, -0.7, 0.65), (1.9, 2.6, 0.55), (2.2, -2.5, 0.7)):
        b.ico(r, 1, loc=(x, y, 0.15), scale=(1.1, 1, 0.8), color=ROCK, noise=0.18)
    for i in range(7):
        a = b.rng.uniform(-0.9, 0.9)
        r = b.rng.uniform(3.2, 4.4)
        b.lathe([(0, 0.2), (size * 0.8, 0.2), (size * 0.92, 0.14), (size * 0.92, 0)], 6, xf(polar(r, a, 0.05), (b.rng.uniform(-0.4, 0.4), b.rng.uniform(-0.3, 0.3), a)),
                style=lambda j, k, i=i: ((EMBER, "Glow") if j == 2 and i % 2 else (hexcol("3a383e"), "Base")))


# ----------------------------------------------------------------------------
# 7. Ala: clavada en el suelo como una vela, con su motor auxiliar
# ----------------------------------------------------------------------------
def wing(b):
    s = Kit(77)
    rng = s.rng
    S = 6.8

    def chord(x):
        return 5.4 - 2.7 * x / S

    def lead(x):
        return 2.7 - 2.5 * x / S

    def thick(c):
        return 0.3 * (math.sin(PI * min(1.0, c ** 0.62)) * 0.9 + 0.1 * (1 - c))

    def surf(sd):
        def f(x, c, h):
            return Vector((x, lead(x) - c * chord(x), sd * (thick(c) * chord(x) / 3.4 + h)))
        return f
    # Alma oscura por dentro para que las juntas se vean
    for sd in (-1, 1):
        s.panel(surf(sd), 0.1, S - 0.1, 0.03, 0.8, -0.14, -0.05, 10, 7, 0, DARK, "Metal")
    cuts_c = [0.09, 0.36, 0.66, 0.8]
    cuts_x = [0.0, 1.1, 2.25, 3.4, 4.55, 5.7, S]
    for sd in (-1, 1):
        f = surf(sd)
        for i in range(6):
            for j in range(3):
                if (sd, i, j) in ((1, 2, 1), (-1, 4, 0)):
                    # Hueco: costillas y luz interior a la vista
                    for k in range(4):
                        x = cuts_x[i] + 0.18 + k * 0.35
                        s.panel(f, x - 0.04, x + 0.04, cuts_c[j], cuts_c[j + 1], -0.05, 0.02, 1, 3, 0, STEEL, "Metal")
                    s.panel(f, cuts_x[i] + 0.1, cuts_x[i + 1] - 0.1, cuts_c[j] + 0.1, cuts_c[j] + 0.14, -0.05, 0.0, 2, 1, 0, CYAN, "Glow")
                    continue
                col = ORANGE if (j == 1 and i in (3, 4, 5)) or (i == 0 and j == 2) else (GREY if (i + j) % 4 == 3 else WHITE)
                s.panel(f, cuts_x[i], cuts_x[i + 1], cuts_c[j] + 0.004, cuts_c[j + 1] - 0.004, -0.02, 0.08, 3, 3, 0.02 if j else 0.02, col, jit=0.015, torn=("u0",) if i == 0 else None)
        # Borde de ataque oscuro y tiras de luz
        s.panel(f, 0.0, S, 0.0, 0.085, -0.05, 0.1, 12, 2, 0, BLACK)
        s.panel(f, 0.4, S - 0.2, 0.098, 0.112, 0.07, 0.115, 12, 1, 0, CYAN, "Glow")
        for i in range(5):
            x = 0.55 + i * 1.15
            for c in (0.15, 0.6):
                p = f(x, c, 0.07)
                s.lathe([(0, 0.05), (0.055, 0.05), (0.055, 0)], 6, Matrix.Translation(p) @ (Matrix.Identity(4) if sd > 0 else xf(rot=(PI, 0, 0))), DARK, "Metal")
    # Alerones: tres, uno caído
    for i, (x0, x1, tilt) in enumerate(((0.4, 2.35, 0.2), (2.5, 4.35, -0.75), (4.5, 6.4, 0.1))):
        xm = (x0 + x1) / 2
        fl = Kit(80 + i)
        cw = chord(xm) * 0.2
        fl.cbox((x1 - x0, cw, 0.2), (0, -cw / 2, 0), color=WHITE if i != 1 else ORANGE, ch=0.06)
        fl.cbox((x1 - x0 - 0.3, 0.14, 0.24), (0, -cw + 0.12, 0), color=BLACK if i != 1 else WHITE, ch=0.04)
        for q in (-0.7, 0.0, 0.7):
            fl.cbox((0.12, cw * 1.1, 0.34), (q, -cw * 0.35, 0), color=DARK, mat="Metal", ch=0.04)
        sl = math.atan2(lead(x1) - 0.8 * chord(x1) - lead(x0) + 0.8 * chord(x0), x1 - x0)
        s.add(fl, xf((xm, lead(xm) - 0.81 * chord(xm), 0), (tilt, 0, sl)))
    # Punta: la gran deriva naranja de la Errante, con filo oscuro, ranura cian y luz verde
    yt, ct = lead(S), chord(S)
    s.cbox((0.45, ct * 1.05, 0.5), (S + 0.05, yt - ct / 2, 0), color=DARK, mat="Metal", ch=0.1)

    def fin(u, v, h):
        # u: de proa a popa; v: altura (hacia +Z del ala); h: grosor
        return Vector((S + 0.18 + 0.1 * v + h, yt + 0.25 - 0.62 * v - u * (ct * 1.15 - 0.42 * v), -0.75 + v))
    for i in range(3):
        for j in range(2):
            s.panel(fin, 0.13 + j * 0.435, 0.13 + (j + 1) * 0.435, i * 1.45, (i + 1) * 1.45, 0, 0.3, 2, 2, 0.008, ORANGE, jit=0.015)
    s.panel(fin, 0.0, 0.13, 0.0, 4.35, -0.04, 0.34, 1, 6, 0, BLACK)
    s.panel(fin, 0.97, 1.03, 0.0, 4.35, -0.02, 0.32, 1, 6, 0, DARK)
    s.panel(fin, 0.2, 0.32, 1.9, 3.9, -0.05, 0.35, 1, 4, 0, CYAN, "Glow")
    s.panel(fin, 0.5, 0.86, 0.9, 1.3, -0.04, 0.34, 2, 1, 0, WHITE)
    s.panel(fin, 0.0, 1.0, 4.3, 4.5, -0.05, 0.35, 3, 1, 0, WHITE)
    s.ico(0.26, 2, loc=fin(0.5, 4.65, 0.15), color=GREEN, mat="Glow")
    # Motor auxiliar bajo el ala
    m = xf((2.9, 0.1, -1.4), (PI / 2, 0, 0))   # eje a lo largo de la cuerda
    s.lathe([(0.0, -1.0), (0.62, -1.05), (0.78, -1.65), (0.95, -1.75), (1.02, -1.5), (1.02, 0.1), (0.86, 0.8), (0.7, 1.3), (0.6, 1.3), (0.55, 0.6), (0, 0.5)], 24, m,
            style=lambda j, i: ((DARK, "Metal") if j in (0, 1, 8) else ((ORANGE, "Base") if j in (2, 3) else ((CYAN, "Glow") if j == 9 else ((STEEL, "Metal") if j in (6, 7) else ((WHITE if i % 6 else GREY), "Base"))))))
    for i in range(14):
        a = i * TAU / 14
        s.cbox((0.5, 0.05, 0.16), m @ polar(0.42, a, -1.2), (m.to_3x3() @ Euler((0.6, 0, a)).to_matrix()).to_euler(), STEEL, "Metal", 0.01)
    s.lathe([(0, -1.65), (0.16, -1.45), (0.2, -1.15)], 12, m, ORANGE)
    s.ring(1.0, 1.07, -0.55, -0.4, 24, m, CYAN, "Glow")
    s.ring(1.0, 1.08, -0.1, 0.05, 24, m, DARK, "Metal")
    s.cbox((0.5, 2.0, 0.9), (2.9, 0.0, -0.6), color=WHITE, ch=0.1)
    s.cbox((0.56, 1.4, 0.2), (2.9, 0.0, -0.66), color=ORANGE, ch=0.05)
    # Largueros arrancados en la raíz
    for c, ln in ((0.2, 1.2), (0.45, 1.7), (0.72, 0.9)):
        y = lead(0) - c * chord(0)
        for z in (-0.2, 0.2):
            s.cbox((ln + 1.0, 0.34, 0.09), (0.4 - ln / 2, y, z), color=ORANGE, ch=0.03)
        s.cbox((ln + 1.0, 0.1, 0.4), (0.4 - ln / 2, y, 0), color=STEEL, mat="Metal", ch=0.02)
    tilt = math.radians(62)
    b.add(s, xf((-1.7, 0, 0.75), (0, -tilt, 0)))
    # Raíz: carenado del fuselaje donde iba encajada
    r = Kit(78)
    r.cbox((3.0, 5.8, 0.55), (-1.5, 0, 0.15), (0.03, 0.1, 0), DARK, "Metal", 0.1)
    for i in range(6):
        y = -2.4 + i * 0.96
        r.cbox((2.4, 0.16, 0.95), (-1.75, y, 0.6), (0, 0.12, 0), STEEL, "Metal")

    def skin(u, v, h):
        return Vector((-2.9 + 0.5 * math.sin(v * 2.4) - h, u, v * 1.9))
    for i in range(5):
        r.panel(skin, -2.9 + i * 1.16, -2.9 + (i + 1) * 1.16, 0.0, 1.0, 0, 0.14, 3, 4, 0.02, ORANGE if i == 3 else WHITE, torn=("v1",))
    for i in range(5):
        y = -1.7 + i * 0.8
        r.tube([(-1.9, y, 0.9), (-1.2, y + 0.1, 1.9), (-0.3, y + 0.3, 1.5), (0.3 + 0.2 * i, y + 0.1, 0.2)], 0.075, 6, [RED, BLACK, YELLOW, BLACK, BLUE][i])
    r.twin_light((-3.0, 1.75, 0.75), (0, -PI / 2, PI / 2))
    r.twin_light((-3.0, -1.75, 0.75), (0, -PI / 2, PI / 2))
    b.add(r, xf())
    for i in range(3):
        b.ico(0.5 + 0.15 * i, 1, loc=(0.9 + rng.uniform(-0.3, 0.3), -1.8 + i * 1.7, 0.1), color=ROCK, noise=0.18)


# ----------------------------------------------------------------------------
# 8. Motor de salto: la pieza más imponente, con anillos de campo y tobera encendida
# ----------------------------------------------------------------------------
def jump_engine(b):
    s = Kit(88)
    # Núcleo de energía visible entre las placas
    s.lathe([(0, -0.6), (1.0, -0.4), (1.28, 0.2), (1.34, 2.0), (1.28, 3.7), (1.0, 4.1)], 24, style=lambda j, i: ((CYAN if (i + j * 2) % 6 < 3 else PINK), "Glow"))
    for k in range(12):
        a = k * TAU / 12
        s.cbox((0.34, 0.26, 4.3), polar(1.42, a, 1.8), (0, 0, a), DARK, "Metal", 0.05)
    for k in range(12):
        a0, a1 = k * TAU / 12 + 0.12, (k + 1) * TAU / 12 - 0.12

        def f(a, z, h):
            return polar(1.52 + h, a, z)
        for i, (z0, z1) in enumerate(((-0.25, 0.7), (1.35, 1.9), (2.55, 3.05), (3.65, 4.0))):
            if (k, i) in ((2, 1), (3, 1), (7, 2)):
                continue
            s.panel(f, a0, a1, z0, z1, 0, 0.12, 2, 1, 0, ORANGE if (k + i) % 6 == 0 else WHITE)
    # Morro: toma con turbina
    s.lathe([(0.35, -1.5), (0.9, -1.45), (1.05, -1.75), (1.3, -1.8), (1.42, -1.55), (1.5, -0.9), (1.68, -0.35), (1.55, -0.2)], 28,
            style=lambda j, i: ((ORANGE, "Base") if j in (2, 3) else ((WHITE, "Base") if j == 4 else ((PINK, "Glow") if j == 0 else (DARK, "Metal")))))
    for i in range(16):
        a = i * TAU / 16
        s.cbox((0.62, 0.05, 0.3), polar(0.62, a, -1.6), (0.7, 0, a), STEEL, "Metal", 0.01)
    s.lathe([(0, -2.1), (0.2, -1.95), (0.36, -1.5)], 14, color=ORANGE)
    # Anillos de campo
    for z, R, c1, c2, tilt in ((0.98, 2.35, CYAN, WHITE, 0.0), (2.2, 2.6, PINK, ORANGE, 0.0), (3.35, 2.35, CYAN, WHITE, 0.09)):
        m = xf((0, 0, z), (tilt, 0, 0))
        s.ring(R - 0.18, R + 0.18, -0.27, 0.27, 48, m, style=lambda j, i, c=c2: ((c, "Base") if j == 1 and i % 8 not in (0, 1) else (DARK, "Metal")))
        s.ring(R - 0.1, R + 0.215, -0.08, 0.08, 48, m, c1, "Glow")
        s.ring(R - 0.215, R - 0.1, -0.16, 0.16, 48, m, c1, "Glow")
        for k in range(6):
            a = k * TAU / 6 + 0.13
            s.rod(m @ polar(1.45, a), m @ polar(R - 0.12, a), 0.13, 8, STEEL)
            s.cbox((0.5, 0.62, 0.78), m @ polar(R + 0.08, a), (0, 0, a), WHITE if c2 == ORANGE else ORANGE, ch=0.1)
            s.cbox((0.08, 0.3, 0.34), m @ polar(R + 0.34, a), (0, 0, a), c1, "Glow", 0.02)
    # Tobera: pétalos de metal, interior al rojo vivo
    prof = [(1.0, 3.9), (1.15, 4.3), (1.0, 4.6), (1.35, 5.2), (1.85, 6.0), (2.15, 6.8)]
    s.lathe(prof, 32, style=lambda j, i: ((ORANGE, "Base") if j == 1 else (hexcol("6a6f7a") if i % 2 else hexcol("555a64"), "Metal")))
    s.lathe([(2.15, 6.8), (2.02, 6.8), (1.72, 6.0), (1.22, 5.2), (0.85, 4.7), (0, 4.6)], 32,
            style=lambda j, i: ((WHITE, "Base") if j == 0 else ((DARK, "Metal") if j == 1 and i % 2 else ((PINK if j < 3 else (hexcol("ff70c8") if j == 3 else HOT)), "Glow"))))
    for k in range(16):
        a = k * TAU / 16
        for (r0, z0), (r1, z1) in zip(prof[2:-1], prof[3:]):
            s.rod(polar(r0 + 0.06, a, z0), polar(r1 + 0.06, a, z1), 0.07, 5, STEEL)
    for r, z in ((1.42, 5.2), (1.92, 6.0)):
        s.ring(r - 0.05, r + 0.13, z - 0.08, z + 0.08, 32, color=ORANGE)
    s.ring(2.02, 2.42, 6.45, 6.85, 32, color=CYAN, mat="Glow")
    s.ring(2.0, 2.5, 6.88, 7.18, 32, style=lambda j, i: ((WHITE if i % 4 else ORANGE), "Base"))
    s.ring(2.06, 2.46, 6.28, 6.45, 32, color=DARK, mat="Metal")
    for k in range(8):
        a = k * TAU / 8 + 0.2
        s.cbox((0.34, 0.26, 1.05), polar(2.5, a, 6.72), (0, 0, a), DARK, "Metal", 0.06)
        s.cbox((0.2, 0.16, 0.2), polar(2.62, a, 7.1), (0, 0, a), WHITE, ch=0.04)
    s.lathe([(0.55, 4.6), (0.4, 5.3), (0.12, 6.1), (0, 6.3)], 12, color=HOT, mat="Glow")
    # Condensadores y tuberías
    for k in range(4):
        a = k * TAU / 4 + 0.65
        m = Matrix.Translation(polar(1.95, a, 4.6))
        s.lathe([(0, -0.75), (0.3, -0.7), (0.36, -0.55), (0.36, 0.45), (0.3, 0.6), (0, 0.65)], 12, m, style=lambda j, i: ((YELLOW, "Base") if j == 1 else (WHITE, "Base")))
        s.ring(0.34, 0.41, -0.15, 0.05, 12, m, PINK, "Glow")
        s.rod(polar(1.1, a, 4.4), polar(1.7, a, 4.5), 0.09, 6, STEEL)
        s.tube([polar(1.95, a, 5.2), polar(1.9, a + 0.2, 5.6), polar(1.5, a + 0.3, 5.4)], 0.07, 6, COPPER, "Metal")
        s.tube([polar(1.95, a, 3.9), polar(2.15, a + 0.2, 2.8), polar(1.75, a + 0.3, 1.6), polar(1.95, a + 0.25, 0.2), polar(1.55, a + 0.2, -0.7)], 0.09, 6, [RED, BLACK, COPPER, BLACK][k], sub=6, bands=GREY if k % 2 else None)
    elev = math.radians(40)
    b.add(s, xf((-1.75, 0, 1.75), (0, PI / 2 - elev, 0)))
    # Cuna: pilón arrancado que lo mantiene levantado
    for sd in (-1, 1):
        b.rod((1.6, sd * 1.5, 3.0), (2.4, sd * 2.2, -0.3), 0.2, 8, WHITE, "Base")
        b.rod((0.3, sd * 1.7, 2.2), (2.25, sd * 2.05, 0.4), 0.12, 6, STEEL)
        b.cbox((1.1, 0.9, 0.3), (2.45, sd * 2.25, 0.05), color=DARK, mat="Metal")
        b.rod((2.1, sd * 1.95, 1.0), (2.3, sd * 2.1, 0.2), 0.27, 8, ORANGE, "Base")
    b.rod((2.2, -2.0, 0.7), (2.2, 2.0, 0.7), 0.13, 8, ORANGE, "Base")
    for i, (x, y) in enumerate(((-3.1, 1.2), (-3.2, -1.0), (-1.8, 2.3), (-1.6, -2.4))):
        b.ico(0.75 - 0.08 * i, 1, loc=(x, y, 0.05), color=ROCK, noise=0.18)
    for sd in (-1, 1):
        b.tube([(-1.8, sd * 1.4, 1.6), (-2.2, sd * 2.4, 1.0), (-1.6, sd * 3.0, 0.12), (-0.6, sd * 3.5, 0.1)], 0.12, 7, BLACK, bands=YELLOW)


# ----------------------------------------------------------------------------
# Cráter común: tierra levantada y quemada con restos de la nave
# ----------------------------------------------------------------------------
def crater(b):
    rng = b.rng
    na = 40
    rs = [0.0, 1.4, 2.8, 3.8, 4.5, 5.1, 5.7, 6.5]
    zs = [0.10, 0.10, 0.08, 0.10, 0.30, 0.34, 0.08, -0.45]
    burnt, soil, dry = hexcol("30271f"), hexcol("54402f"), hexcol("7a6248")
    rows = []
    for i, r in enumerate(rs):
        row = []
        for k in range(na):
            a = k * TAU / na
            n1 = noise.noise(Vector((math.cos(a) * 2.2, math.sin(a) * 2.2, i * 0.7)))
            rr = r * (1.0 + 0.12 * n1 * (1 if i > 3 else 0.3))
            row.append(b.bm.verts.new(polar(rr, a, zs[i] + (0.22 * n1 if 3 < i < 7 else 0.02 * n1))))
            if i == 0:
                row = row * na
                break
        rows.append(row)
    cols = [burnt, burnt, mix(burnt, soil, 0.35), mix(burnt, soil, 0.7), soil, mix(soil, dry, 0.5), dry]
    for i in range(len(rs) - 1):
        for k in range(na):
            vs = []
            for v in (rows[i][k], rows[i][(k + 1) % na], rows[i + 1][(k + 1) % na], rows[i + 1][k]):
                if v not in vs:
                    vs.append(v)
            streak = noise.noise(Vector((math.cos(k * TAU / na) * 6, math.sin(k * TAU / na) * 6, 3.0)))
            b.paint([b.bm.faces.new(vs)], mix(cols[i], burnt, max(0.0, min(0.75, streak * 1.6))), jit=0.012)
    # Terrones, brasas y chatarra alrededor
    for k in range(26):
        a = k * TAU / 26 + rng.uniform(-0.1, 0.1)
        b.ico(rng.uniform(0.16, 0.42), 1, loc=polar(rng.uniform(4.5, 5.6), a, 0.28), scale=(1, 1, 0.75), color=mix(soil, dry, rng.random()), noise=0.22, jit=0.03)
    for k in range(9):
        b.ico(rng.uniform(0.08, 0.15), 0, loc=polar(rng.uniform(3.4, 4.6), rng.uniform(0, TAU), 0.2), color=EMBER, mat="Glow")
    for k in range(11):
        a = k * TAU / 11 + rng.uniform(-0.2, 0.2)
        c = [WHITE, ORANGE, GREY, DARK][k % 4]

        def plate(u, v, h, a=a, r=rng.uniform(4.2, 5.4), t=rng.uniform(-0.5, 0.5), q=rng.uniform(0.35, 0.65)):
            return xf(polar(r, a, 0.32), (t, 0.25, a * 2.3)) @ Vector((u * q, v * q * 0.8, h + 0.1 * u * u))
        b.panel(plate, -1, 1, -1, 1, 0, 0.07, 3, 2, 0, c, torn=("u1", "v0"))


PARTS = {
    "ai_core": ai_core, "hull_panel": hull_panel, "reactor": reactor, "antenna": antenna,
    "landing_gear": landing_gear, "heat_shield": heat_shield, "wing": wing, "jump_engine": jump_engine,
    "crater": crater,
}


def build_all(only=()):
    for i, (name, fn) in enumerate(PARTS.items()):
        if only and name not in only:
            continue
        base.reset_scene()
        b = Kit(300 + i)
        fn(b)
        b.bake_ao()
        tris = sum(len(f.verts) - 2 for f in b.bm.faces)
        zs = [v.co.z for v in b.bm.verts]
        rad = max(math.hypot(v.co.x, v.co.y) for v in b.bm.verts)
        b.build("part_" + name)
        base.export("part_" + name)
        print("part_%s: %d triángulos, alto %.1f m, radio %.1f m" % (name, tris, max(zs), rad))


if __name__ == "__main__":
    build_all([a for a in sys.argv[2:] if a in PARTS])
