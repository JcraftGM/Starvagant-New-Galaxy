"""Dibuja los iconos de interfaz (glifos blancos de línea) en assets/ui/glyphs/*.png.

Uso: python3 tools/icons/ui_glyphs.py
Se dibujan a 4x y se reducen para suavizar los bordes. Godot los tiñe con modulate.
"""
import math
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui", "glyphs")
os.makedirs(OUT, exist_ok=True)
S = 256
W = 18  # grosor de línea a 4x
C = (255, 255, 255, 255)


def new():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def save(im, name):
    im.resize((64, 64), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))


def line(d, pts, w=W):
    d.line(pts, fill=C, width=w, joint="curve")
    for p in (pts[0], pts[-1]):
        d.ellipse((p[0] - w / 2, p[1] - w / 2, p[0] + w / 2, p[1] + w / 2), fill=C)


def build():
    im, d = new()
    # martillo
    d.polygon([(70, 60), (150, 60), (170, 80), (170, 105), (70, 105)], fill=C)
    line(d, [(115, 105), (115, 215)], 24)
    # llave
    d.ellipse((150, 130, 210, 190), outline=C, width=W)
    save(im, "build")


def inventory():
    im, d = new()
    d.rounded_rectangle((50, 80, 206, 210), 18, outline=C, width=W)
    d.rounded_rectangle((95, 45, 161, 85), 12, outline=C, width=W)
    line(d, [(50, 135), (206, 135)])
    d.rounded_rectangle((112, 122, 144, 150), 6, fill=C)
    save(im, "inventory")


def map_():
    im, d = new()
    pts = [(40, 70), (95, 50), (160, 75), (215, 55), (215, 190), (160, 210), (95, 185), (40, 205)]
    d.polygon(pts, outline=C, width=W)
    line(d, [(95, 50), (95, 185)])
    line(d, [(160, 75), (160, 210)])
    save(im, "map")


def journal():
    im, d = new()
    d.rounded_rectangle((60, 40, 200, 215), 14, outline=C, width=W)
    line(d, [(90, 40), (90, 215)])
    for y in (90, 125, 160):
        line(d, [(115, y), (170, y)], 12)
    save(im, "journal")


def robots():
    im, d = new()
    d.rounded_rectangle((55, 85, 200, 200), 26, outline=C, width=W)
    d.ellipse((90, 120, 120, 150), fill=C)
    d.ellipse((135, 120, 165, 150), fill=C)
    line(d, [(128, 85), (128, 45)])
    d.ellipse((113, 30, 143, 60), fill=C)
    line(d, [(100, 175), (155, 175)], 12)
    save(im, "robots")


def scan():
    im, d = new()
    for r in (95, 60):
        d.arc((128 - r, 128 - r, 128 + r, 128 + r), 200, 340, fill=C, width=W)
        d.arc((128 - r, 128 - r, 128 + r, 128 + r), 20, 160, fill=C, width=W)
    d.ellipse((108, 108, 148, 148), fill=C)
    line(d, [(128, 128), (200, 70)])
    save(im, "scan")


def pulse():
    im, d = new()
    for i in range(8):
        a = i / 8 * math.tau
        line(d, [(128 + math.cos(a) * 55, 128 + math.sin(a) * 55), (128 + math.cos(a) * 100, 128 + math.sin(a) * 100)])
    d.ellipse((98, 98, 158, 158), fill=C)
    save(im, "pulse")


def vehicle():
    im, d = new()
    d.rounded_rectangle((40, 100, 216, 165), 16, outline=C, width=W)
    d.polygon([(80, 100), (100, 65), (165, 65), (185, 100)], outline=C, width=W)
    for x in (80, 176):
        d.ellipse((x - 26, 150, x + 26, 202), fill=C)
    save(im, "vehicle")


def help_():
    im, d = new()
    d.ellipse((30, 30, 226, 226), outline=C, width=W)
    d.arc((88, 62, 168, 142), 190, 400, fill=C, width=W + 4)
    line(d, [(128, 142), (128, 160)], W + 4)
    d.ellipse((114, 178, 142, 206), fill=C)
    save(im, "help")


def gear():
    im, d = new()
    for i in range(8):
        a = i / 8 * math.tau
        x, y = 128 + math.cos(a) * 88, 128 + math.sin(a) * 88
        d.ellipse((x - 20, y - 20, x + 20, y + 20), fill=C)
    d.ellipse((50, 50, 206, 206), fill=C)
    d.ellipse((98, 98, 158, 158), fill=(0, 0, 0, 0))
    save(im, "gear")


def battery():
    im, d = new()
    d.rounded_rectangle((40, 80, 200, 176), 14, outline=C, width=W)
    d.rectangle((200, 108, 222, 148), fill=C)
    d.rectangle((65, 104, 150, 152), fill=C)
    save(im, "battery")


def bolt():
    im, d = new()
    d.polygon([(145, 25), (65, 145), (122, 145), (105, 232), (192, 105), (135, 105)], fill=C)
    save(im, "bolt")


def sun():
    im, d = new()
    d.ellipse((83, 83, 173, 173), fill=C)
    for i in range(8):
        a = i / 8 * math.tau
        line(d, [(128 + math.cos(a) * 70, 128 + math.sin(a) * 70), (128 + math.cos(a) * 105, 128 + math.sin(a) * 105)], 14)
    save(im, "sun")


def moon():
    im, d = new()
    d.ellipse((50, 40, 210, 200), fill=C)
    d.ellipse((90, 20, 240, 170), fill=(0, 0, 0, 0))
    save(im, "moon")


def target():
    im, d = new()
    d.ellipse((50, 50, 206, 206), outline=C, width=W)
    d.ellipse((108, 108, 148, 148), fill=C)
    for p in [((128, 20), (128, 70)), ((128, 186), (128, 236)), ((20, 128), (70, 128)), ((186, 128), (236, 128))]:
        line(d, list(p))
    save(im, "target")


def check():
    im, d = new()
    line(d, [(55, 135), (105, 185), (200, 75)], 26)
    save(im, "check")


def close():
    im, d = new()
    line(d, [(70, 70), (186, 186)], 24)
    line(d, [(186, 70), (70, 186)], 24)
    save(im, "close")


def lock():
    im, d = new()
    d.rounded_rectangle((60, 115, 196, 220), 16, fill=C)
    d.arc((85, 45, 171, 150), 180, 360, fill=C, width=W)
    line(d, [(85, 97), (85, 120)])
    line(d, [(171, 97), (171, 120)])
    save(im, "lock")


def star():
    im, d = new()
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        r = 100 if i % 2 == 0 else 42
        pts.append((128 + math.cos(a) * r, 135 + math.sin(a) * r))
    d.polygon(pts, fill=C)
    save(im, "star")


def heart():
    im, d = new()
    d.ellipse((40, 55, 135, 150), fill=C)
    d.ellipse((121, 55, 216, 150), fill=C)
    d.polygon([(45, 120), (211, 120), (128, 215)], fill=C)
    save(im, "heart")


def arrow():
    im, d = new()
    d.polygon([(60, 40), (210, 128), (60, 216), (95, 128)], fill=C)
    save(im, "arrow")


def ship():
    im, d = new()
    d.polygon([(128, 28), (168, 96), (168, 176), (88, 176), (88, 96)], outline=C, width=W)
    d.polygon([(82, 118), (82, 182), (36, 206)], fill=C)
    d.polygon([(174, 118), (174, 182), (220, 206)], fill=C)
    d.ellipse((108, 84, 148, 124), fill=C)
    line(d, [(108, 198), (108, 226)], 14)
    line(d, [(148, 198), (148, 226)], 14)
    save(im, "ship")


def note():
    im, d = new()
    d.ellipse((44, 168, 108, 218), fill=C)
    d.ellipse((150, 146, 214, 196), fill=C)
    line(d, [(99, 190), (99, 62)], 17)
    line(d, [(205, 168), (205, 40)], 17)
    d.polygon([(91, 58), (213, 34), (213, 74), (91, 98)], fill=C)
    save(im, "note")


def play():
    im, d = new()
    d.polygon([(80, 48), (212, 128), (80, 208)], fill=C)
    line(d, [(80, 52), (208, 128), (80, 204), (80, 52)], 14)
    save(im, "play")


def stop():
    im, d = new()
    d.rounded_rectangle((62, 62, 194, 194), 18, fill=C)
    save(im, "stop")


def dice():
    im, d = new()
    d.rounded_rectangle((46, 46, 210, 210), 32, outline=C, width=W)
    for x, y in ((88, 88), (168, 168), (128, 128), (168, 88), (88, 168)):
        d.ellipse((x - 14, y - 14, x + 14, y + 14), fill=C)
    save(im, "dice")


def flask():
    """Frasco de luz: botella redonda con tapón y un destello dentro."""
    im, d = new()
    d.rounded_rectangle((104, 22, 152, 50), 8, fill=C)
    line(d, [(112, 58), (112, 92)])
    line(d, [(144, 58), (144, 92)])
    d.arc((48, 78, 208, 238), 283, 257, fill=C, width=W)
    pts = []
    for i in range(8):
        a = -math.pi / 2 + i * math.pi / 4
        r = 46 if i % 2 == 0 else 15
        pts.append((128 + math.cos(a) * r, 160 + math.sin(a) * r))
    d.polygon(pts, fill=C)
    save(im, "flask")


for f in [note, play, stop, dice, build, inventory, map_, journal, robots, scan, pulse, vehicle, help_, gear, battery, bolt, sun, moon,
          target, check, close, lock, star, heart, arrow, ship, flask]:
    f()
print("glifos:", len(os.listdir(OUT)))


def checkbox():
    """Casillas de verificación ya coloreadas (el tema no las tiñe)."""
    for name, on in (("checkbox_on", True), ("checkbox_off", False)):
        im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rounded_rectangle((28, 28, 228, 228), 40, fill=(8, 22, 28, 230), outline=(92, 243, 255, 255 if on else 150), width=16)
        if on:
            d.rounded_rectangle((60, 60, 196, 196), 26, fill=(92, 243, 255, 255))
            d.line([(85, 130), (115, 160), (172, 98)], fill=(6, 34, 42, 255), width=22, joint="curve")
        im.resize((24, 24), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))


checkbox()
