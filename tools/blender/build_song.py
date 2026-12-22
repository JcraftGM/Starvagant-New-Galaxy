"""Los instrumentos de «La canción de las ocho voces» y la piedra donde se sienta RIKO.

Uso:
    python tools/blender/build_song.py <carpeta_salida>

Cada robot se ha hecho el suyo con lo que tenía a mano. Ejes de Blender: X la derecha del robot,
Y hacia delante, Z arriba (en Godot, los del esqueleto: +X, -Z, +Y). Los que se sostienen
(`inst_brisa`, `inst_pixel`, `inst_chatarra`, `inst_vigia`) tienen el origen en el hueso «torso»;
los que se apoyan en el suelo, en los pies del robot. scripts/systems/song_stage.gd dice dónde
va cada mano.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import build_models  # noqa: E402,F401  (importa bpy, que trae mathutils, y prepara OUT)

from build_models import P, hexcol, mix, single  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

BRASS, TIN, BONE = hexcol("d9a441"), hexcol("aeb6bd"), hexcol("e9dcc0")
CANE, CANE_D = hexcol("d8c07a"), hexcol("a98a45")
WOOD, WOOD_D, WOOD_L = hexcol("7a5136"), hexcol("4a3226"), hexcol("b98a5c")
STRING = hexcol("f4ead2")


def tube(b, a, c, r1, r2, color, segs=8, mat="Base"):
    """Cilindro de a hasta c."""
    a, c = Vector(a), Vector(c)
    d = c - a
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    b.cyl(r1, r2, d.length, segs, loc=tuple((a + c) / 2), rot=tuple(q.to_euler()), color=color, mat=mat)


def path(b, pts, r, color, segs=7, mat="Base"):
    """Tubo que pasa por varios puntos; r puede ser un número o un radio por punto."""
    rs = r if isinstance(r, (list, tuple)) else [r] * len(pts)
    for i in range(len(pts) - 1):
        tube(b, pts[i], pts[i + 1], rs[i], rs[i + 1], color, segs, mat)
        if 0 < i:
            b.ico(rs[i] * 1.0, 1, loc=pts[i], color=color, mat=mat)


def flauta(b):
    """BRISA: caña de FRONDA con tres anillos de fibra y una hoja atada."""
    top, d = Vector((0, .37, .74)), Vector((0, .42, -.905)).normalized()
    at = lambda t: tuple(top + d * t)
    tube(b, at(-.03), at(.8), .034, .04, CANE, 9)
    for t in (.0, .27, .52, .78):
        tube(b, at(t), at(t + .035), .05, .05, CANE_D, 9)
    for i in range(5):
        p = top + d * (.34 + i * .07) + Vector((0, .036, .017))
        b.ico(.014, 1, loc=tuple(p), color=P["dark"])
    tube(b, at(.8), at(.83), .05, .056, BONE, 9)
    b.blade(.09, .26, loc=at(.79), rot=(2.5, .3, .5), color=P["leaf_l"], bend=.05)
    b.blade(.07, .2, loc=at(.79), rot=(2.8, -.4, -.4), color=P["leaf"], bend=.05)
    b.ico(.024, 1, loc=at(.76), color=P["glow_cyan"], mat="Glow")


def bombo(b):
    """KOBALT: un bidón de la nave con parche tensado y aros de hierro."""
    c = Vector((0, .84, .40))
    b.cyl(.40, .43, .58, 16, loc=tuple(c), color=hexcol("3d5a8f"), jit=.02)
    for z in (-.27, .27):
        b.torus(.425, .035, 16, 6, loc=(c.x, c.y, c.z + z), color=P["iron"], mat="Metal")
    b.cyl(.40, .40, .03, 16, loc=(c.x, c.y, c.z + .30), color=BONE)
    b.cyl(.15, .15, .012, 12, loc=(c.x, c.y, c.z + .32), color=hexcol("cdbb93"))
    for i in range(8):
        a, a2 = i / 8 * math.tau, (i + .5) / 8 * math.tau
        p = lambda an, z: (c.x + math.cos(an) * .445, c.y + math.sin(an) * .445, c.z + z)
        tube(b, p(a, .26), p(a2, -.26), .012, .012, STRING, 5)
        tube(b, p(a2, -.26), p(a + math.tau / 8, .26), .012, .012, STRING, 5)
    for i in range(3):
        a = i / 3 * math.tau + .5
        tube(b, (c.x + math.cos(a) * .3, c.y + math.sin(a) * .3, .12), (c.x + math.cos(a) * .42, c.y + math.sin(a) * .42, 0), .04, .03, P["metal_d"], 6, "Metal")
    b.box((.2, .02, .14), loc=(0, c.y - .435, c.z), color=P["paint2"])
    b.box((.12, .025, .03), loc=(0, c.y - .44, c.z + .02), color=P["eye"], mat="Glow")


def maza(b):
    """Maza de KOBALT: va en la mano y sale hacia abajo (la dirección del antebrazo)."""
    tube(b, (0, 0, .08), (0, .04, -.40), .02, .02, WOOD_L, 6)
    b.ico(.075, 2, loc=(0, .043, -.44), color=BONE)
    b.torus(.045, .012, 8, 5, loc=(0, .035, -.36), color=P["paint"])


def teclado(b):
    """PIXEL: consola de bolsillo con teclas de colores y una antena torcida."""
    o, r = Vector((0, .44, .14)), (.5, 0, 0)
    R = Euler(r).to_matrix()
    at = lambda x, y, z: tuple(o + R @ Vector((x, y, z)))
    b.box((.56, .26, .07), loc=tuple(o), rot=r, color=hexcol("efe9dc"))
    b.box((.58, .05, .09), loc=at(0, .12, .0), rot=r, color=hexcol("ffd84a"))
    for i in range(9):
        c = hexcol("ffffff") if i % 2 == 0 else [hexcol("ff7ab8"), hexcol("5cf3ff"), hexcol("ffd84a"), hexcol("8dff9a")][i // 2]
        b.box((.045, .13, .03), loc=at(-.21 + i * .052, -.045, .045), rot=r, color=c, mat="Base" if i % 2 == 0 else "Glow")
    b.box((.17, .06, .012), loc=at(-.13, .07, .042), rot=r, color=P["dark"])
    b.box((.14, .035, .014), loc=at(-.13, .07, .044), rot=r, color=P["glow_green"], mat="Glow")
    for i in range(3):
        b.cyl(.016, .016, .03, 8, loc=at(.06 + i * .05, .07, .05), rot=r, color=P["paint"])
    tube(b, at(.25, .12, .03), at(.33, .16, .24), .008, .006, P["metal"], 5, "Metal")
    b.ico(.022, 1, loc=at(.33, .16, .25), color=P["red"], mat="Glow")
    path(b, [at(-.27, -.02, 0), (-.30, .2, .42), (-.2, -.02, .52)], .016, P["dark"], 5)
    path(b, [at(.27, -.02, 0), (.30, .2, .42), (.2, -.02, .52)], .016, P["dark"], 5)


def teremin(b):
    """ÓRBITA: caja morada en un trípode, antena recta a la derecha y lazo a la izquierda."""
    y = .56
    b.box((.46, .24, .15), loc=(0, y, .88), color=P["uri"])
    b.box((.48, .26, .03), loc=(0, y, .965), color=P["uri_d"])
    b.box((.26, .01, .07), loc=(0, y - .125, .88), color=P["dark"])
    for i in range(4):
        b.cyl(.017, .017, .03, 8, loc=(-.09 + i * .06, y - .13, .88), rot=(math.pi / 2, 0, 0), color=[P["glow_pink"], P["eye"], P["glow_pink"], P["eye"]][i], mat="Glow")
    tube(b, (0, y, .80), (0, y, .42), .028, .028, P["metal_d"], 8, "Metal")
    for i in range(3):
        a = i / 3 * math.tau + math.pi / 2
        tube(b, (0, y, .46), (math.cos(a) * .3, y + math.sin(a) * .3, 0), .02, .016, P["metal_d"], 6, "Metal")
    tube(b, (.2, y, .97), (.2, y, 1.62), .013, .011, BRASS, 7, "Metal")
    b.ico(.034, 2, loc=(.2, y, 1.64), color=P["glow_pink"], mat="Glow")
    b.torus(.13, .013, 18, 6, loc=(-.36, y, .90), rot=(0, math.pi / 2, math.pi / 2), color=BRASS, mat="Metal")
    tube(b, (-.23, y, .9), (-.2, y, .9), .016, .016, BRASS, 6, "Metal")


def bajo(b):
    """MUSGO: un tronco hueco con cuatro cuerdas, musgo en el hombro y setas que brillan."""
    y = .60
    b.cyl(.27, .22, .5, 10, loc=(0, y, .33), color=P["bark"], jit=.02)
    b.cyl(.22, .27, .48, 10, loc=(0, y, .78), color=P["bark"], jit=.02)
    b.cyl(.275, .275, .05, 10, loc=(0, y, .09), color=P["bark_dark"])
    b.cyl(.255, .21, .09, 10, loc=(0, y, 1.05), color=P["bark_dark"])
    b.cyl(.09, .09, .03, 12, loc=(0, y - .245, .62), rot=(math.pi / 2, 0, 0), color=P["dark"])
    tube(b, (0, y + .02, 1.05), (0, y - .02, 1.98), .06, .045, WOOD, 7)
    b.box((.15, .09, .2), loc=(0, y - .02, 2.02), rot=(-.15, 0, 0), color=WOOD_D)
    b.ico(.075, 1, loc=(0, y - .06, 2.15), color=WOOD_D, noise=.12)
    b.box((.22, .06, .035), loc=(0, y - .26, .42), color=WOOD_L)
    for i in range(4):
        x = -.066 + i * .044
        tube(b, (x * 1.2, y - .285, .42), (x * .62, y - .075, 1.98), .006, .006, STRING, 4)
        b.cyl(.014, .014, .06, 6, loc=(.09 if i % 2 else -.09, y - .02, 1.96 + (i // 2) * .08), rot=(0, math.pi / 2, 0), color=BONE)
    tube(b, (0, y, .07), (0, y, 0), .03, .02, P["metal_d"], 6, "Metal")
    b.ico(.17, 1, loc=(.14, y + .08, 1.04), scale=(1.1, 1, .45), color=P["moss"], noise=.18)
    b.ico(.13, 1, loc=(-.2, y + .02, .32), scale=(.6, 1, 1.2), color=P["moss"], noise=.18)
    for x, z, s in ((.25, 1.02, 1), (.2, 1.0, .7), (-.24, .42, .8)):
        tube(b, (x, y + .02, z), (x * 1.08, y, z + .09 * s), .014, .011, BONE, 5)
        b.cyl(.05 * s, .012, .045 * s, 8, loc=(x * 1.08, y, z + .1 * s), color=P["glow_cyan"], mat="Glow")


def banjo(b):
    """CHATARRA: la tapa de un depósito, un mástil de tubería y cuerdas de cable."""
    c = Vector((.17, .37, .12))
    n = Vector((-.12, 1, .12)).normalized()          # hacia dónde mira la tapa
    q = Vector((0, 0, 1)).rotation_difference(n).to_euler()
    b.cyl(.235, .235, .09, 14, loc=tuple(c), rot=tuple(q), color=TIN, mat="Metal")
    b.torus(.235, .022, 16, 6, loc=tuple(c + n * .045), rot=tuple(q), color=P["paint"])
    b.cyl(.2, .2, .012, 14, loc=tuple(c + n * .05), rot=tuple(q), color=BONE)
    for i in range(8):
        a = i / 8 * math.tau
        p = Matrix.Rotation(0, 4, "Z") @ Vector((math.cos(a) * .215, math.sin(a) * .215, .062))
        b.ico(.017, 1, loc=tuple(c + q.to_matrix() @ p), color=P["metal_d"], mat="Metal")
    head = Vector((-.62, .42, .47))
    u = (head - c).normalized()
    side = u.cross(n).normalized()
    tube(b, c + u * .2, head, .032, .027, P["copper"], 7, "Metal")
    for t in (.36, .46, .55, .63):
        p = c + u * t + n * .02
        tube(b, p - side * .035, p + side * .035, .009, .009, BRASS, 5, "Metal")
    b.box((.17, .055, .09), loc=tuple(head + u * .06), rot=tuple(Vector((1, 0, 0)).rotation_difference(u).to_euler()), color=P["paint2"])
    for i in range(4):
        o = side * (-.024 + i * .016)
        tube(b, c - u * .12 + n * .075 + o * 1.5, head + n * .04 + o, .0045, .0045, STRING, 4)
    b.box((.1, .02, .03), loc=tuple(c - u * .1 + n * .065), rot=tuple(q), color=WOOD_D)
    for s in (-1, 1):
        b.cyl(.022, .022, .05, 6, loc=tuple(head + u * .06 + side * .07 * s), rot=tuple(q), color=P["red"])


def trompa(b):
    """VIGÍA: una vuelta de latón y una campana ancha que mira a un lado, como un faro."""
    c = Vector((.03, .45, .44))
    pts = [(0, .375, .73), (-.03, .44, .69)]
    for i in range(15):
        a = 1.9 + i / 14 * math.tau * 1.02
        pts.append((c.x + math.cos(a) * .19, c.y + .012 * i / 14, c.z + math.sin(a) * .19))
    pts += [(.02, .48, .23), (.17, .49, .16), (.30, .50, .17)]
    path(b, pts, [.014, .015] + [.018 + .008 * i / 14 for i in range(15)] + [.032, .042, .056], BRASS, 8, "Metal")
    tube(b, (0, .355, .745), (0, .378, .728), .026, .015, P["metal"], 8, "Metal")
    d = Vector((.93, .12, .32)).normalized()
    p = Vector((.30, .50, .17))
    for r1, r2, l in ((.056, .08, .09), (.08, .125, .08), (.125, .21, .06)):
        tube(b, p, p + d * l, r1, r2, BRASS, 16, "Metal")
        p = p + d * l
    b.torus(.21, .013, 20, 6, loc=tuple(p), rot=tuple(Vector((0, 0, 1)).rotation_difference(d).to_euler()), color=P["metal"], mat="Metal")
    tube(b, p, p + d * .004, .185, .185, P["paint2"], 16, "Glow")
    for i in range(3):
        b.cyl(.017, .017, .07, 7, loc=(-.03 + i * .05, .47, .47), rot=(math.pi / 2, 0, 0), color=P["hull"], mat="Metal")


def arpa(b):
    """LIRA: arpa de pie, con cuello curvo y once cuerdas de luz."""
    base, top = Vector((0, .36, .30)), Vector((0, .30, 1.62))
    far_b, far_t = Vector((0, 1.02, .22)), Vector((0, 1.06, 1.88))
    neck = [tuple(top), (0, .46, 1.50), (0, .64, 1.47), (0, .84, 1.62), tuple(far_t)]
    path(b, neck, [.055, .05, .046, .046, .05], hexcol("f3e6ff"), 8)
    path(b, [tuple(base), (0, .33, .95), tuple(top)], [.10, .085, .055], hexcol("d9c4f2"), 8)
    path(b, [tuple(far_b), (0, 1.09, .95), tuple(far_t)], [.045, .036, .042], BRASS, 8, "Metal")
    path(b, [tuple(base), (0, .70, .17), tuple(far_b)], [.085, .075, .06], hexcol("d9c4f2"), 8)
    b.torus(.075, .022, 12, 6, loc=(0, 1.08, 1.96), rot=(0, math.pi / 2, 0), color=BRASS, mat="Metal")
    b.ico(.04, 2, loc=(0, 1.08, 1.96), color=P["glow_pink"], mat="Glow")
    cols = [P["glow_cyan"], hexcol("c79cff"), P["glow_pink"]]

    def on_neck(y):
        for (_, y0, z0), (_, y1, z1) in zip(neck, neck[1:]):
            if y0 <= y <= y1:
                return z0 + (z1 - z0) * (y - y0) / (y1 - y0)
        return 1.5
    for i in range(11):
        yy = .44 + i * .052
        tube(b, (0, yy, .20 + .0 * i), (0, yy, on_neck(yy)), .0065, .0065, mix(cols[i % 3], P["white"], .25), 4, "Glow")
    for s in (-1, 1):
        b.box((.26, .1, .05), loc=(0, .5 if s < 0 else .95, .05), color=hexcol("b79ad8"))
        tube(b, (0, .5 if s < 0 else .95, .05), (0, .5 if s < 0 else .95, .2), .04, .04, hexcol("b79ad8"), 6)


def piedra(b):
    """La piedra del canto: un asiento de roca con las vetas de los ecos encendidas."""
    b.cyl(.50, .40, .34, 9, loc=(0, 0, .15), color=P["uri_d"], jit=.02)
    b.cyl(.41, .36, .10, 9, loc=(0, 0, .37), color=P["uri"], jit=.02)
    for i in range(5):
        a = i / 5 * math.tau + .3
        p = (math.cos(a) * .455, math.sin(a) * .455, .17)
        b.box((.035, .16, .035), loc=p, rot=(.5 * (-1) ** i, 0, a), color=P["glow_pink"], mat="Glow")
    b.torus(.30, .014, 24, 5, loc=(0, 0, .422), color=P["glow_pink"], mat="Glow")
    for i, (a, h, r) in enumerate(((2.2, .62, .60), (2.75, .42, .66), (1.7, .34, .67))):
        x, y = math.cos(a) * r, math.sin(a) * r
        b.cyl(.10, .035, h, 6, loc=(x, y, h / 2), rot=(.12 * math.sin(a), -.12 * math.cos(a), a), color=P["uri_d"])
        for k in range(2 if i else 3):
            b.box((.13, .02, .022), loc=(x * .92, y * .92, h * (.35 + .22 * k)), rot=(0, 0, a + math.pi / 2), color=P["glow_pink"], mat="Glow")


MODELS = {
    "inst_brisa": flauta, "inst_kobalt": bombo, "inst_kobalt_hand": maza, "inst_pixel": teclado, "inst_orbita": teremin,
    "inst_musgo": bajo, "inst_chatarra": banjo, "inst_vigia": trompa, "inst_lira": arpa, "song_stone": piedra,
}

if __name__ == "__main__":
    for i, (n, f) in enumerate(MODELS.items()):
        single(n, f, 900 + i)
