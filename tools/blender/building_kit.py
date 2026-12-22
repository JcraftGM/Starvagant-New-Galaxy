"""Piezas comunes para modelar los edificios de la colonia (las usa buildings.py).

Amplía el Kit de ship_parts.py con lo que se repite en todos: plataformas, muros de paneles,
ventanas, rejillas, vigas de celosía, brazos robóticos, bidones, plantas…
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

from ship_parts import (AMBER, BLACK, BLUE, CHROME, COPPER, CYAN, DARK, EMBER, FOIL, GLASS, GLASS_L, GREEN,  # noqa: E402,F401
                        GREY, HOT, ORANGE, PI, PINK, RED, ROCK, STEEL, TAU, WHITE, YELLOW, Kit, polar, xf)
from build_models import hexcol, mix  # noqa: E402

RUBBER = hexcol("23262d")
WOOD = hexcol("8f6c47")
WOOD_D = hexcol("634a34")
WOOD_L = hexcol("b98f60")
LEAF = hexcol("2f8f4e")
LEAF_L = hexcol("5cc45a")
LEAF_D = hexcol("1d5e3a")
SOIL = hexcol("4a3527")
OBSID = hexcol("2b2430")
OBSID_L = hexcol("4d3f55")
PURPLE = hexcol("7a68c0")
PURPLE_D = hexcol("463c7c")
VIOLET = hexcol("8a34d8")          # emisivo
ICE = hexcol("bfeaf5")
ICE_D = hexcol("79c3dc")
PEARL = hexcol("f2ecf4")
CELL = hexcol("173a80")
CELL_L = hexcol("2f66c4")
TEAL = hexcol("7fd0c4")
LIME = hexcol("35b830")            # emisivo
WARM = hexcol("d9822a")            # emisivo: luz de casa
MELT = hexcol("f07a10")            # emisivo: metal fundido


def face(side, dist, z=0.0, cx=0.0):
    """Marco local de un muro: x a lo largo, y hacia arriba, z hacia fuera.
    side: 'f' frente (-Y, el lado que mira a la cámara), 'r' derecha (+X), 'b' fondo, 'l' izquierda."""
    rz = {"f": 0.0, "r": PI / 2, "b": PI, "l": -PI / 2}[side] if isinstance(side, str) else side
    return xf(rot=(0, 0, rz)) @ xf((cx, -dist, z), (PI / 2, 0, 0))


class BKit(Kit):
    def recalc(self):
        """Blender se equivoca con placas curvas y finas (las deja del revés y salen negras):
        aquí se comprueba cada pieza suelta con el signo de su volumen."""
        super().recalc()
        self.bm.normal_update()
        seen = set()
        flip = []
        for f0 in self.bm.faces:
            if f0 in seen:
                continue
            seen.add(f0)
            isle, todo = [], [f0]
            while todo:
                f = todo.pop()
                isle.append(f)
                for e in f.edges:
                    for g in e.link_faces:
                        if g not in seen:
                            seen.add(g)
                            todo.append(g)
            cen = sum((f.calc_center_median() for f in isle), Vector()) / len(isle)
            vol = sum((f.calc_center_median() - cen).dot(f.normal) * f.calc_area() for f in isle)
            if vol < -1e-6:
                flip.extend(isle)
        if flip:
            bmesh.ops.reverse_faces(self.bm, faces=flip)
            self.bm.normal_update()
        self.flipped = len(flip)

    # ---------------------------------------------------------------- básicos en un marco
    def cb(self, m, size, loc=(0, 0, 0), rot=(0, 0, 0), color=WHITE, mat="Base", ch=0.04, jit=0.0):
        q = m @ xf(loc, rot)
        self.cbox(size, q.translation, q.to_euler(), color, mat, ch, jit)

    def rd(self, m, a, b, r=0.06, segs=6, color=STEEL, mat="Metal", r2=None):
        self.rod(m @ Vector(a), m @ Vector(b), r, segs, color, mat, r2)

    def poly(self, m, pts, h0=0.0, h1=0.06, color=AMBER, mat="Glow", side=None):
        """Silueta plana extruida (símbolos de los rótulos). pts en el plano XY del marco, sin cruces."""
        lo = [self.bm.verts.new(m @ Vector((x, y, h0))) for x, y in pts]
        hi = [self.bm.verts.new(m @ Vector((x, y, h1))) for x, y in pts]
        n = len(pts)
        self.paint([self.bm.faces.new(hi)], color, mat)
        self.paint([self.bm.faces.new(lo[::-1])] + [self.bm.faces.new((lo[i], lo[(i + 1) % n], hi[(i + 1) % n], hi[i])) for i in range(n)], side or color, mat if not side else "Base")

    def flat(self, m):
        return lambda u, v, h: m @ Vector((u, v, h))

    # ---------------------------------------------------------------- suelo
    def deck(self, w, d, accent=CYAN, h=0.42, rim=ORANGE, tiles=None, steps=True, foot=None):
        """Plataforma rectangular con losas, cantos y luces, sobre un cimiento de piedra que baja
        `foot` metros para tapar los desniveles (ver Colony.seat_height)."""
        foot = foot or max(2.4, 0.22 * (w + d))
        self.cbox((w - 0.12, d - 0.12, 0.62), (0, 0, h - 0.5), color=DARK, mat="Metal")
        self.cbox((w - 0.3, d - 0.3, foot), (0, 0, h - 0.7 - foot / 2), color=ROCK, ch=0.1)
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.cbox((0.5, 0.5, foot), (sx * (w / 2 - 0.2), sy * (d / 2 - 0.2), h - 0.55 - foot / 2), color=mix(ROCK, GREY, 0.3), ch=0.08)
        nx, ny = tiles or (max(2, round(w / 0.95)), max(2, round(d / 0.95)))
        tw, td = (w - 0.3) / nx, (d - 0.3) / ny
        for i in range(nx):
            for j in range(ny):
                c = [STEEL, GREY, hexcol("6f7884")][(i * 5 + j * 3 + i * j) % 3]
                self.cbox((tw - 0.04, td - 0.04, 0.12), (-w / 2 + 0.15 + (i + 0.5) * tw, -d / 2 + 0.15 + (j + 0.5) * td, h - 0.05), color=c, ch=0.025, jit=0.02, edge=0.12)
        for sd in (-1, 1):
            self.cbox((w, 0.16, 0.26), (0, sd * d / 2, h - 0.1), color=rim, ch=0.04)
            self.cbox((0.16, d, 0.26), (sd * w / 2, 0, h - 0.1), color=rim, ch=0.04)
            for sy in (-1, 1):
                x, y = sd * w / 2, sy * d / 2
                self.cbox((0.42, 0.42, 0.5), (x, y, h - 0.12), color=WHITE, ch=0.08)
                self.cbox((0.2, 0.2, 0.08), (x, y, h + 0.15), color=accent, mat="Glow", ch=0.02)
        n = max(2, int(w / 1.2))
        for i in range(n):
            x = -w / 2 + (i + 0.5) * w / n
            self.cbox((0.34, 0.04, 0.08), (x, -d / 2 - 0.09, h - 0.1), color=accent, mat="Glow", ch=0.01)
        if steps:
            for i in range(2):
                self.cbox((0.95, 0.3, 0.16), (w * 0.22, -d / 2 - 0.2 - i * 0.26, h - 0.2 - i * 0.18), color=DARK, mat="Metal")

    def rdeck(self, r, accent=CYAN, h=0.42, segs=16, rim=ORANGE, foot=2.4):
        """Plataforma redonda sobre cimiento."""
        self.lathe([(r - 0.12, h - 0.6 - foot), (r - 0.12, h - 0.75), (r - 0.05, h - 0.7), (r - 0.05, h - 0.26)], segs,
                   style=lambda j, i: ((ROCK if i % 4 < 2 else mix(ROCK, GREY, 0.2), "Base") if j == 0 else (DARK, "Metal")))
        self.ring(r - 0.22, r + 0.06, h - 0.26, h + 0.03, segs, style=lambda j, i: (((rim if i % 4 < 2 else WHITE), "Base") if j < 3 else (DARK, "Metal")))
        for k in range(segs):
            for q, (r0, r1) in enumerate(((0.0, r * 0.5), (r * 0.5 + 0.03, r - 0.25))):
                if q == 0 and k % 2:
                    continue
                a0, a1 = k * TAU / segs + 0.012, (k + (1 if q else 2)) * TAU / segs - 0.012
                self.panel(lambda u, v, hh: polar(u, v, h - 0.08 + hh), max(r0, 0.02), r1, a0, a1, 0, 0.08, 1, 2, 0,
                           [STEEL, GREY, hexcol("6f7884")][(k * 2 + q) % 3], jit=0.02)
        for k in range(segs // 2):
            a = (k + 0.5) * TAU / (segs // 2)
            self.cbox((0.05, 0.3, 0.09), polar(r + 0.07, a, h - 0.12), (0, 0, a), accent, "Glow", 0.01)

    # ---------------------------------------------------------------- muros y huecos
    def wall(self, m, w, h, nx, nz, col=WHITE, skip=(), th=0.09, z0=0.0, gap=0.018, bolts=True):
        """Paneles sueltos sobre un muro. col: color o función (i, j) -> color."""
        f = self.flat(m)
        for i in range(nx):
            for j in range(nz):
                if (i, j) in skip:
                    continue
                c = col(i, j) if callable(col) else col
                u0, u1 = -w / 2 + i * w / nx, -w / 2 + (i + 1) * w / nx
                v0, v1 = z0 + j * h / nz, z0 + (j + 1) * h / nz
                self.panel(f, u0, u1, v0, v1, 0, th, 1, 1, gap, c, jit=0.015)
                if bolts:
                    for u, v in ((u0 + 0.13, v0 + 0.13), (u1 - 0.13, v1 - 0.13)):
                        self.lathe([(0, 0.03), (0.035, 0.03), (0.035, 0)], 5, m @ Matrix.Translation((u, v, th)), DARK, "Metal")

    def house(self, w, d, h, z=0.42, nx=3, ny=3, nz=2, col=WHITE, skip=None, core=DARK, cx=0.0, cy=0.0, posts=ORANGE):
        """Bloque cerrado: núcleo oscuro, paneles en las cuatro caras y pilares en las esquinas."""
        skip = skip or {}
        self.cbox((w, d, h), (cx, cy, z + h / 2), color=core, mat="Metal", ch=0.03)
        base_m = xf((cx, cy, 0))
        for sd, ww, dd, n in (("f", w, d, nx), ("b", w, d, nx), ("r", d, w, ny), ("l", d, w, ny)):
            self.wall(base_m @ face(sd, dd / 2, z), ww - 0.3, h - 0.1, n, nz, col, skip.get(sd, ()), z0=0.05)
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.cbox((0.26, 0.26, h + 0.06), (cx + sx * w / 2, cy + sy * d / 2, z + h / 2), color=posts, ch=0.06)

    def window(self, m, w, h, color=CYAN, bars=1, frame=DARK, t=0.14):
        self.cb(m, (w + 0.18, h + 0.18, 0.08), (0, 0, 0.02), color=BLACK, ch=0.02)
        self.cb(m, (w, h, 0.06), (0, 0, 0.06), color=color, mat="Glow", ch=0.01)
        for sd in (-1, 1):
            self.cb(m, (w + 0.22, 0.09, t), (0, sd * (h / 2 + 0.05), t / 2), color=frame, mat="Metal", ch=0.02)
            self.cb(m, (0.09, h + 0.2, t), (sd * (w / 2 + 0.05), 0, t / 2), color=frame, mat="Metal", ch=0.02)
        for i in range(bars):
            self.cb(m, (0.05, h, t * 0.8), (-w / 2 + (i + 1) * w / (bars + 1), 0, t / 2), color=frame, mat="Metal", ch=0.01)

    def porthole(self, m, r, color=AMBER, frame=ORANGE):
        self.lathe([(r, -0.02), (r * 1.32, -0.02), (r * 1.32, 0.1), (r, 0.16)], 12, m, frame, closed=True)
        self.lathe([(0, 0.09), (r, 0.04)], 12, m, color, "Glow")
        for k in range(2):
            a = k * PI / 2
            self.rod(m @ polar(r, a, 0.1), m @ polar(-r, a, 0.1), 0.025, 4, DARK)

    def vent(self, m, w, h, n=5, color=WHITE, glow=None):
        self.cb(m, (w, h, 0.07), (0, 0, 0.02), color=glow or BLACK, mat="Glow" if glow else "Base", ch=0.02)
        for i in range(n):
            self.cb(m, (w * 0.92, 0.6 * h / n, 0.05), (0, -h / 2 + (i + 0.5) * h / n, 0.09), (0.6, 0, 0), color, ch=0.012)
        for sd in (-1, 1):
            self.cb(m, (0.07, h + 0.06, 0.16), (sd * w / 2, 0, 0.06), color=DARK, mat="Metal", ch=0.015)

    def door(self, m, w=0.9, h=1.7, color=ORANGE, light=CYAN):
        self.cb(m, (w + 0.24, h + 0.14, 0.12), (0, h / 2, 0.02), color=DARK, mat="Metal", ch=0.05)
        for sd in (-1, 1):
            self.cb(m, (w / 2 - 0.02, h - 0.06, 0.1), (sd * w / 4, h / 2, 0.08), color=color, ch=0.04)
            self.cb(m, (0.07, 0.5, 0.05), (sd * 0.1, h * 0.52, 0.15), color=WHITE, ch=0.01)
        self.cb(m, (w * 0.8, 0.09, 0.1), (0, h + 0.16, 0.1), color=light, mat="Glow", ch=0.01)

    def hazard(self, a, b, w=0.16, h=0.1, n=8, c1=YELLOW, c2=BLACK):
        a, b = Vector(a), Vector(b)
        d = b - a
        rz = math.atan2(d.y, d.x)
        for i in range(n):
            p = a.lerp(b, (i + 0.5) / n)
            self.cbox((d.length / n, w, h), p, (0, 0, rz), c1 if i % 2 == 0 else c2, ch=0.015)

    # ---------------------------------------------------------------- estructuras
    def truss(self, a, b, w=0.4, n=6, color=ORANGE, r=0.045, mat="Base", w2=None, sides=4):
        """Viga de celosía entre dos puntos (cuatro largueros o tres y diagonales)."""
        a, b = Vector(a), Vector(b)
        q = (b - a).to_track_quat("Z", "Y")
        w2 = w if w2 is None else w2

        def at(k, t):
            ang = TAU * k / sides + PI / sides
            rr = (w + (w2 - w) * t) / 2 * 1.414
            return a.lerp(b, t) + q @ Vector((math.cos(ang) * rr, math.sin(ang) * rr, 0))
        for k in range(sides):
            self.rod(at(k, 0), at(k, 1), r * 1.35, 4, color, mat)
            for i in range(n):
                t0, t1 = i / n, (i + 1) / n
                p, s = (at(k, t0), at((k + 1) % sides, t1)) if (i + k) % 2 else (at((k + 1) % sides, t0), at(k, t1))
                self.rod(p, s, r * 0.8, 4, color, mat)
                if i:
                    self.rod(at(k, t0), at((k + 1) % sides, t0), r * 0.8, 4, color, mat)

    def rail(self, pts, h=0.55, color=YELLOW, n=3):
        """Barandilla que sigue los puntos."""
        pts = [Vector(p) for p in pts]
        up = Vector((0, 0, h))
        for p, q in zip(pts, pts[1:]):
            self.rod(p + up, q + up, 0.035, 5, color, "Base")
            self.rod(p + up * 0.55, q + up * 0.55, 0.022, 4, color, "Base")
            for i in range(n + 1):
                s = p.lerp(q, i / n)
                self.rod(s, s + up, 0.028, 4, color, "Base")

    def ladder(self, a, b, w=0.36, color=YELLOW):
        a, b = Vector(a), Vector(b)
        d = b - a
        side = d.cross(Vector((0, 0, 1)))
        side = (side.normalized() if side.length > 0.05 else Vector((1, 0, 0))) * w / 2
        n = max(2, int(d.length / 0.27))
        for sd in (-1, 1):
            self.rod(a + side * sd, b + side * sd, 0.032, 4, color, "Base")
        for i in range(1, n):
            p = a.lerp(b, i / n)
            self.rod(p - side, p + side, 0.022, 4, color, "Base")

    def arm(self, pts, r=0.13, color=ORANGE, tip=None, claw=True):
        """Brazo robótico articulado que pasa por los puntos."""
        pts = [Vector(p) for p in pts]
        for i, (p, q) in enumerate(zip(pts, pts[1:])):
            k = 1.0 - 0.22 * i
            self.rod(p, p.lerp(q, 0.62), r * k, 6, color if i % 2 == 0 else WHITE, "Base")
            self.rod(p, q, r * 0.6 * k, 6, STEEL)
            self.ico(r * 1.55 * k, 1, loc=p, color=DARK, mat="Metal")
        e = pts[-1]
        d = (e - pts[-2]).normalized()
        self.ico(r * 0.9, 1, loc=e, color=DARK, mat="Metal")
        if tip:
            self.rod(e, e + d * 0.22, 0.05, 6, STEEL)
            self.ico(0.09, 1, loc=e + d * 0.28, color=tip, mat="Glow")
        elif claw:
            s = d.orthogonal().normalized()
            for q in (-1, 1):
                self.rod(e, e + d * 0.16 + s * 0.15 * q, 0.04, 5, DARK)
                self.rod(e + d * 0.16 + s * 0.15 * q, e + d * 0.36 + s * 0.05 * q, 0.035, 5, YELLOW, "Base")

    def tank(self, loc, r, h, color=WHITE, band=ORANGE, glow=None, segs=16, m=None):
        """Depósito vertical con tapas abombadas y bandas."""
        m = (m or Matrix.Identity(4)) @ Matrix.Translation(Vector(loc))
        self.lathe([(0, 0), (r * 0.8, 0.02), (r, 0.16), (r, h * 0.3), (r, h * 0.42), (r, h - 0.22), (r * 0.72, h - 0.05), (0, h)], segs, m,
                   style=lambda j, i: ((band, "Base") if j == 3 else ((STEEL, "Metal") if j in (0, 6) else (color, "Base"))))
        for z in (h * 0.3, h * 0.42, h - 0.22):
            self.ring(r - 0.02, r + 0.05, z - 0.04, z + 0.04, segs, m, DARK, "Metal")
        if glow:
            self.cb(m, (0.12, 0.06, h * 0.36), (0, -r - 0.02, h * 0.62), color=glow, mat="Glow", ch=0.01)
            for sd in (-1, 1):
                self.cb(m, (0.05, 0.1, h * 0.42), (sd * 0.1, -r - 0.02, h * 0.62), color=DARK, mat="Metal", ch=0.01)

    def stack(self, loc, r, h, color=GREY, glow=None, r2=None, bands=ORANGE, segs=12):
        """Chimenea con bandas y boca."""
        r2 = r2 or r * 0.85
        m = Matrix.Translation(Vector(loc))
        n = 6

        def rr(t):
            return r + (r2 - r) * t
        self.lathe([(rr(i / n), h * i / n) for i in range(n + 1)], segs, m, style=lambda j, i: ((bands if j in (3, 5) else color), "Base"))
        self.lathe([(r2, h - 0.02), (r2 * 1.25, h), (r2 * 1.25, h + 0.16), (r2 * 0.85, h + 0.16), (r2 * 0.8, h - 0.25), (0, h - 0.25)], segs, m,
                   style=lambda j, i: ((glow, "Glow") if glow and j >= 3 else ((BLACK, "Base") if j >= 3 else (DARK, "Metal"))))
        self.ring(r - 0.02, r + 0.1, -0.02, 0.14, segs, m, DARK, "Metal")

    # ---------------------------------------------------------------- atrezo
    def crate(self, loc, s=0.6, color=ORANGE, rz=0.0, light=None):
        m = xf(loc, (0, 0, rz)) @ Matrix.Translation((0, 0, s / 2))
        self.cb(m, (s, s, s), color=color, ch=s * 0.09)
        for sd in (-1, 1):
            self.cb(m, (s * 1.05, s * 0.16, s * 0.16), (0, sd * s * 0.45, s * 0.45), color=DARK, mat="Metal", ch=0.02)
            self.cb(m, (s * 0.16, s * 1.05, s * 0.16), (sd * s * 0.45, 0, -s * 0.45), color=DARK, mat="Metal", ch=0.02)
        self.cb(m, (s * 0.5, 0.03, s * 0.3), (0, -s * 0.51, 0), color=light or WHITE, mat="Glow" if light else "Base", ch=0.01)

    def barrel(self, loc, r=0.24, h=0.62, color=BLUE, m=None):
        q = (m or Matrix.Identity(4)) @ Matrix.Translation(Vector(loc))
        self.lathe([(0, 0), (r, 0), (r, h), (r * 0.8, h - 0.03), (0, h - 0.03)], 10, q, style=lambda j, i: ((color, "Base") if j < 2 else (DARK, "Metal")))
        for z in (0.06, h * 0.5, h - 0.05):
            self.ring(r - 0.01, r + 0.035, z - 0.03, z + 0.03, 10, q, STEEL, "Metal")

    def console(self, loc, rz=0.0, color=CYAN, w=0.8):
        m = xf(loc, (0, 0, rz))
        self.cb(m, (w, 0.42, 0.7), (0, 0, 0.35), color=WHITE, ch=0.06)
        self.cb(m, (w * 1.05, 0.5, 0.1), (0, -0.06, 0.74), (0.45, 0, 0), DARK, "Metal", 0.03)
        for i in range(4):
            self.cb(m, (0.1, 0.07, 0.05), (-w * 0.36 + i * w * 0.24, -0.12, 0.8), (0.45, 0, 0), [color, AMBER, RED, color][i], "Glow", 0.01)
        self.cb(m, (w * 0.9, 0.08, 0.5), (0, 0.18, 1.15), (-0.12, 0, 0), DARK, "Metal", 0.03)
        self.cb(m, (w * 0.78, 0.04, 0.38), (0, 0.13, 1.15), (-0.12, 0, 0), color, "Glow", 0.01)
        self.rd(m, (0, 0.2, 0.7), (0, 0.2, 1.0), 0.05)

    def plant(self, loc, s=1.0, color=LEAF, n=7, fruit=None):
        for k in range(n):
            a = k * TAU / n + self.rng.uniform(-0.2, 0.2)
            t = self.rng.uniform(0.35, 0.8)
            self.blade(0.24 * s, 0.75 * s * self.rng.uniform(0.75, 1.15), loc, (0, t, a), color if k % 3 else mix(color, LEAF_L, 0.6), bend=0.14 * s)
        if fruit:
            for k in range(3):
                a = k * TAU / 3 + 0.4
                self.ico(0.09 * s, 1, loc=Vector(loc) + polar(0.17 * s, a, 0.34 * s), color=fruit, mat="Glow")

    def pennant(self, base_p, h=1.2, color=ORANGE, stripe=WHITE):
        p = Vector(base_p)
        self.rod(p, p + Vector((0, 0, h)), 0.03, 5, STEEL)

        def f(u, v, hh):
            return p + Vector((u, 0.09 * math.sin(u * 5.5) * u * 1.4 + hh, h - 0.05 - v * (1 - 0.35 * u)))
        self.panel(f, 0.03, 0.95, 0.0, 0.42, 0, 0.03, 6, 2, 0, color)
        self.panel(f, 0.03, 0.8, 0.15, 0.27, -0.01, 0.04, 6, 1, 0, stripe)

    def whip(self, base_p, h=1.4, lean=(0.1, 0.0), light=RED):
        """Antena de varilla a bandas, como las de la Errante."""
        lo = Vector(base_p)
        hi = lo + Vector((lean[0], lean[1], h))
        self.rod(lo, lo.lerp(hi, 0.45), 0.045, 5, ORANGE, "Base")
        self.rod(lo.lerp(hi, 0.4), lo.lerp(hi, 0.8), 0.07, 5, BLACK, "Base")
        self.rod(lo.lerp(hi, 0.8), hi, 0.03, 5, ORANGE, "Base")
        self.ico(0.07, 1, loc=hi, color=light, mat="Glow")

    def dish(self, m, r=0.7, color=WHITE, rim=ORANGE, tip=CYAN):
        self.lathe([(0, 0), (r * 0.55, r * 0.1), (r, r * 0.36), (r, r * 0.44), (r * 0.5, r * 0.18), (0, r * 0.08)], 14, m,
                   style=lambda j, i: ((rim if j == 2 else (GREY if j < 2 else color)), "Base"))
        self.rod(m @ Vector((0, 0, r * 0.08)), m @ Vector((0, 0, r * 0.85)), 0.03, 5, DARK)
        self.ico(r * 0.12, 1, loc=m @ Vector((0, 0, r * 0.9)), color=tip, mat="Glow")

    def crystal(self, loc, h=1.0, r=0.18, color=CYAN, rot=(0, 0, 0), mat="Glow", segs=6):
        m = xf(loc, rot)
        self.lathe([(0, 0), (r * 0.7, 0.02), (r, h * 0.62), (0, h)], segs, m, style=lambda j, i: ((color if i % 2 else mix(color, WHITE, 0.12)), mat))
