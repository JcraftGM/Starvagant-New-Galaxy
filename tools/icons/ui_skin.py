"""Texturas 9-slice de la interfaz (paneles, botones, ranuras) en assets/ui/skin/.

Uso: python3 tools/icons/ui_skin.py
Estilo: cristal oscuro azul verdoso, borde fino cian y esquinas en escuadra más brillantes
(guiño a las consolas de la nave). Se dibuja a 4x y se reduce.
"""
import os
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui", "skin")
os.makedirs(OUT, exist_ok=True)
K = 4


def rgba(h, a=255):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (a,)


def panel(name, size, top, bottom, border, corner, radius=10, bw=1, bracket=10, glow=None, bracket_w=2):
    w, h = size
    W, H = w * K, h * K
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # degradado vertical dentro de un rectángulo redondeado
    grad = Image.new("RGBA", (W, H))
    gd = ImageDraw.Draw(grad)
    for y in range(H):
        t = y / max(1, H - 1)
        c = tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(4))
        gd.line([(0, y), (W, y)], fill=c)
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, W - 1, H - 1), radius * K, fill=255)
    im.paste(grad, (0, 0), mask)
    d = ImageDraw.Draw(im)
    if glow:
        g = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(g).rounded_rectangle((K * 2, K * 2, W - K * 2, H - K * 2), radius * K, outline=glow, width=K * 3)
        g = g.filter(ImageFilter.GaussianBlur(K * 2))
        im.alpha_composite(g)
        d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, W - 1, H - 1), radius * K, outline=border, width=bw * K)
    if bracket:
        b = bracket * K
        bw2 = bracket_w * K
        r = radius * K
        # escuadras en las cuatro esquinas
        for (x0, y0, sx, sy) in [(0, 0, 1, 1), (W - 1, 0, -1, 1), (0, H - 1, 1, -1), (W - 1, H - 1, -1, -1)]:
            off = r * 0.3
            d.line([(x0 + sx * off, y0 + sy * (r + b * 0.2)), (x0 + sx * off, y0 + sy * off), (x0 + sx * (r + b * 0.2), y0 + sy * off)], fill=corner, width=bw2, joint="curve")
    im = im.resize((w, h), Image.LANCZOS)
    im.save(os.path.join(OUT, name + ".png"))


CY = "5cf3ff"
panel("panel", (64, 64), rgba("0c1a22", 236), rgba("06101a", 236), rgba(CY, 70), rgba(CY, 210), radius=12, bracket=12)
panel("panel_soft", (48, 48), rgba("0c1a22", 200), rgba("06101a", 200), rgba(CY, 40), rgba(CY, 0), radius=10, bracket=0)
panel("card", (48, 48), rgba("13262e", 235), rgba("0b1a22", 235), rgba(CY, 45), rgba(CY, 120), radius=10, bracket=8)
panel("card_hover", (48, 48), rgba("1a3a44", 245), rgba("102a34", 245), rgba(CY, 150), rgba(CY, 255), radius=10, bracket=8, glow=rgba(CY, 90))
panel("card_locked", (48, 48), rgba("141a1e", 220), rgba("0c1014", 220), rgba("8fa8a4", 30), rgba("8fa8a4", 0), radius=10, bracket=0)
panel("button", (40, 40), rgba("1d4a52", 245), rgba("123238", 245), rgba(CY, 110), rgba(CY, 0), radius=9, bracket=0)
panel("button_hover", (40, 40), rgba("277080", 250), rgba("1a4c58", 250), rgba(CY, 230), rgba(CY, 0), radius=9, bracket=0, glow=rgba(CY, 110))
panel("button_pressed", (40, 40), rgba("4a2a50", 250), rgba("2c1832", 250), rgba("ff7ae0", 230), rgba(CY, 0), radius=9, bracket=0)
panel("button_disabled", (40, 40), rgba("1a2226", 200), rgba("12181c", 200), rgba("8fa8a4", 40), rgba(CY, 0), radius=9, bracket=0)
panel("button_primary", (40, 40), rgba("3ad8e8", 255), rgba("1fa0b8", 255), rgba("c8fbff", 255), rgba(CY, 0), radius=9, bracket=0)
panel("button_primary_hover", (40, 40), rgba("6af0ff", 255), rgba("2cc0d8", 255), rgba("ffffff", 255), rgba(CY, 0), radius=9, bracket=0, glow=rgba("ffffff", 90))
panel("slot", (40, 40), rgba("0a161c", 230), rgba("0e1e26", 230), rgba(CY, 35), rgba(CY, 0), radius=8, bracket=0)
panel("tab", (40, 40), rgba("0c1a22", 200), rgba("0c1a22", 200), rgba(CY, 30), rgba(CY, 0), radius=8, bracket=0)
panel("tab_active", (40, 40), rgba("1d4a52", 250), rgba("143840", 250), rgba(CY, 200), rgba(CY, 0), radius=8, bracket=0)
panel("tooltip", (32, 32), rgba("081218", 245), rgba("081218", 245), rgba(CY, 140), rgba(CY, 0), radius=6, bracket=0)
panel("keycap", (32, 32), rgba("e8f4f0", 255), rgba("b8c8c4", 255), rgba("ffffff", 255), rgba(CY, 0), radius=6, bracket=0)
panel("tutorial", (64, 64), rgba("1a1030", 240), rgba("0c0a1c", 240), rgba("ff7ae0", 120), rgba("ff7ae0", 255), radius=12, bracket=12)
print("skin:", sorted(os.listdir(OUT)))
