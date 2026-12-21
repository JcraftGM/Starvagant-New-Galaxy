"""Genera las texturas procedurales del mundo (suelos, corteza, hojas y ruido).

Uso:
    python tools/textures/build_textures.py [carpeta_salida]

Suelos (ground_*.png, 512×512, se repiten sin costura), empaquetados en RGBA:
    R, G = normal en espacio del suelo (x, z), 0.5 = plano
    B    = luminosidad del detalle (0.5 = color del bioma sin cambios)
    A    = altura (para mezclar unas capas con otras)
Hojas (leaf_*.png, 256×256): RGB = luminosidad y nervios, A = silueta.
Todo es determinista (semilla fija).
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "world")
OUT = os.path.abspath(OUT)
N = 512


def norm(a):
    a = a - a.min()
    return a / max(a.max(), 1e-9)


def spectral(rng, beta, lo=1, hi=256, n=N):
    """Ruido fractal periódico filtrando ruido blanco en frecuencia."""
    f = np.fft.rfft2(rng.standard_normal((n, n)))
    ky = np.fft.fftfreq(n)[:, None] * n
    kx = np.fft.rfftfreq(n)[None, :] * n
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    amp = k ** (-beta / 2.0)
    amp[(k < lo) | (k > hi)] = 0
    return norm(np.fft.irfft2(f * amp, s=(n, n)))


def worley(rng, count, n=N):
    """Distancias al 1.º y 2.º punto más cercanos (periódico) e índice de celda."""
    from scipy.spatial import cKDTree
    pts = rng.random((count, 2)) * n
    tree = cKDTree(pts, boxsize=n)
    yy, xx = np.mgrid[0:n, 0:n]
    d, i = tree.query(np.stack([yy.ravel(), xx.ravel()], 1).astype(float), k=2)
    return d[:, 0].reshape(n, n), d[:, 1].reshape(n, n), i[:, 0].reshape(n, n), pts


def blur(a, s):
    return ndi.gaussian_filter(a, s, mode="wrap")


def warp(a, rng, amount, beta=3.0):
    dx = (spectral(rng, beta, 1, 12) - 0.5) * 2 * amount
    dy = (spectral(rng, beta, 1, 12) - 0.5) * 2 * amount
    yy, xx = np.mgrid[0:N, 0:N]
    return ndi.map_coordinates(a, [yy + dy, xx + dx], order=1, mode="wrap")


def pack(name, height, lum, strength=6.0):
    h = norm(height)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    inv = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    nx, ny = -gx * inv, -gy * inv
    # La media de luminosidad queda en 0.5 para no cambiar el color del bioma.
    lum = np.clip(0.5 + (lum - lum.mean()), 0.02, 0.98)
    img = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, lum, h], -1)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))
    print("textura", name)


def strokes(rng, count, length, width, spread, n=N):
    """Trazos cortos tipo pincel (hierba, musgo, agujas) con altura creciente. Periódico."""
    s = 2
    big = Image.new("L", (n * s, n * s), 0)
    d = ImageDraw.Draw(big)
    ang0 = rng.random() * np.pi
    for k in range(count):
        x, y = rng.random(2) * n
        a = ang0 + rng.normal(0, spread)
        L = length * rng.uniform(0.6, 1.4)
        w = width * rng.uniform(0.6, 1.3)
        v = int(60 + 195 * (k / count) ** 0.8 * rng.uniform(0.75, 1.0))
        dx, dy = np.cos(a), np.sin(a)
        poly = [(x - dy * w, y + dx * w), (x + dy * w, y - dx * w), (x + dx * L, y + dy * L)]
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                p = [((px + ox) * s, (py + oy) * s) for px, py in poly]
                if max(q[0] for q in p) < 0 or min(q[0] for q in p) > n * s or max(q[1] for q in p) < 0 or min(q[1] for q in p) > n * s:
                    continue
                d.polygon(p, fill=v)
    return np.asarray(big.resize((n, n), Image.LANCZOS)).astype(float) / 255.0


# ---------------------------------------------------------------- suelos
def ground_grass():
    rng = np.random.default_rng(11)
    a = strokes(rng, 5200, 26, 2.6, 1.3)
    macro = spectral(rng, 2.6, 1, 10)
    h = a * 0.75 + macro * 0.35
    pack("ground_grass", h, 0.34 * blur(a, 0.8) + 0.16 * macro, 3.2)


def ground_litter():
    """Suelo de bosque: hojas caídas, ramitas y tierra."""
    rng = np.random.default_rng(12)
    base = spectral(rng, 2.0, 2, 90)
    s = 2
    big = Image.new("L", (N * s, N * s), 0)
    d = ImageDraw.Draw(big)
    for k in range(1500):
        x, y = rng.random(2) * N
        a = rng.random() * 2 * np.pi
        L, w = rng.uniform(9, 19), rng.uniform(3.5, 6.5)
        v = int(70 + 185 * (k / 1500) * rng.uniform(0.6, 1.0))
        t = np.linspace(0, 1, 8)
        prof = np.sin(t * np.pi) ** 0.8 * w
        up = [(x + np.cos(a) * L * q - np.sin(a) * p, y + np.sin(a) * L * q + np.cos(a) * p) for q, p in zip(t, prof)]
        dn = [(x + np.cos(a) * L * q + np.sin(a) * p, y + np.sin(a) * L * q - np.cos(a) * p) for q, p in zip(t[::-1], prof[::-1])]
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.polygon([((px + ox) * s, (py + oy) * s) for px, py in up + dn], fill=v)
                d.line([((x + ox) * s, (y + oy) * s), ((x + np.cos(a) * L + ox) * s, (y + np.sin(a) * L + oy) * s)], fill=max(0, v - 45), width=2)
    leaves = np.asarray(big.resize((N, N), Image.LANCZOS)).astype(float) / 255
    h = leaves * 0.7 + base * 0.45
    pack("ground_litter", h, 0.42 * leaves + 0.22 * base, 3.6)


def ground_dirt():
    """Tierra y grava: guijarros redondeados sobre grano fino."""
    rng = np.random.default_rng(13)
    d1, d2, idx, _ = worley(rng, 900)
    size = rng.random(900)
    r = 4.0 + 9.0 * size[idx] ** 3
    peb = np.clip(1 - (d1 / r) ** 2, 0, 1) ** 0.5
    fine = spectral(rng, 1.4, 4, 200)
    macro = spectral(rng, 2.8, 1, 8)
    h = peb * 0.6 + fine * 0.25 + macro * 0.3
    pack("ground_dirt", h, 0.24 * peb * (0.6 + 0.5 * size[idx]) + 0.24 * fine + 0.18 * macro, 4.0)


def ground_rock():
    """Pared rocosa: bloques fracturados con vetas."""
    rng = np.random.default_rng(14)
    d1, d2, idx, _ = worley(rng, 46)
    lvl = rng.random(46)
    e1, e2, idy, _ = worley(rng, 260)
    lvl2 = rng.random(260)
    f1 = warp(np.clip((d2 - d1) / 16, 0, 1), rng, 9)
    f2 = warp(np.clip((e2 - e1) / 6, 0, 1), rng, 6)
    blk = warp(lvl[idx], rng, 9)
    blk2 = warp(lvl2[idy], rng, 6)
    fine = spectral(rng, 1.8, 3, 160)
    h = blk * 0.55 + blk2 * 0.18 + f1 ** 0.5 * 0.35 + f2 ** 0.5 * 0.12 + fine * 0.22
    pack("ground_rock", h, 0.2 * blk + 0.1 * blk2 + 0.26 * f1 ** 0.5 + 0.08 * f2 + 0.2 * fine, 6.0)


def ground_sand():
    """Orilla / ceniza fina: ondas suaves de viento."""
    rng = np.random.default_rng(15)
    yy, xx = np.mgrid[0:N, 0:N] / N
    ph = (spectral(rng, 3.4, 1, 7) - 0.5) * 9.0
    rip = 0.5 + 0.5 * np.sin(2 * np.pi * (13 * yy + 3 * xx) + ph * 2.2)
    rip = rip ** 1.5
    amp = spectral(rng, 3.0, 1, 5)
    grain = rng.random((N, N))
    h = rip * 0.5 * amp + spectral(rng, 2.6, 1, 20) * 0.4 + blur(grain, 0.7) * 0.05
    pack("ground_sand", h, 0.2 * rip * amp + 0.12 * grain + 0.14 * amp, 4.0)


def ground_crust():
    """Costra volcánica: placas agrietadas (la altura baja marca las grietas)."""
    rng = np.random.default_rng(16)
    d1, d2, idx, _ = worley(rng, 70)
    e1, e2, _, _ = worley(rng, 420)
    crack = np.clip((d2 - d1) / 11, 0, 1)
    crack = warp(crack, rng, 10)
    small = warp(np.clip((e2 - e1) / 5, 0, 1), rng, 5)
    lvl = warp(rng.random(70)[idx], rng, 10)
    fine = spectral(rng, 1.8, 3, 180)
    h = crack ** 0.45 * 0.7 + small ** 0.6 * 0.12 + lvl * 0.14 + fine * 0.2
    pack("ground_crust", h, 0.34 * crack ** 0.5 + 0.1 * small + 0.12 * lvl + 0.2 * fine, 5.0)


def ground_snow():
    """Nieve: dunas suaves y grano brillante."""
    rng = np.random.default_rng(17)
    big = spectral(rng, 3.4, 1, 14)
    mid = spectral(rng, 2.6, 6, 60)
    grain = rng.random((N, N))
    h = big * 0.7 + mid * 0.3 + blur(grain, 0.8) * 0.06
    pack("ground_snow", h, 0.12 * big + 0.12 * mid + 0.07 * grain, 5.0)


def ground_ice():
    """Hielo: superficie pulida con grietas finas y ramificadas."""
    rng = np.random.default_rng(18)
    d1, d2, idx, _ = worley(rng, 26)
    e1, e2, _, _ = worley(rng, 120)
    c1 = np.exp(-warp(d2 - d1, rng, 16) / 2.2)
    c2 = np.exp(-warp(e2 - e1, rng, 10) / 1.3) * (spectral(rng, 3, 1, 6) > 0.5)
    c2 = blur(c2.astype(float), 0.6)
    cloud = spectral(rng, 2.8, 1, 24)
    h = cloud * 0.25 - c1 * 0.5 - c2 * 0.25
    pack("ground_ice", h, 0.5 * c1 + 0.3 * c2 + 0.3 * cloud, 3.0)


def ground_moss():
    """Musgo alienígena: cojines redondeados y hebras."""
    rng = np.random.default_rng(19)
    d1, d2, idx, _ = worley(rng, 340)
    r = 12 + 16 * rng.random(340)
    cush = np.sqrt(np.clip(1 - (d1 / r[idx]) ** 2, 0, 1))
    st = strokes(rng, 3200, 12, 1.6, 3.0)
    macro = spectral(rng, 2.8, 1, 8)
    h = cush * 0.55 + st * 0.3 + macro * 0.25
    pack("ground_moss", h, 0.24 * cush + 0.22 * st + 0.14 * macro, 4.0)


# ---------------------------------------------------------------- corteza
def bark():
    rng = np.random.default_rng(21)
    yy, xx = np.mgrid[0:N, 0:N] / N
    ph = (spectral(rng, 3.0, 1, 10) - 0.5) * 7
    ridge = np.abs(np.sin(np.pi * 9 * xx + ph)) ** 0.7
    split = np.abs(np.sin(np.pi * 5 * yy + (spectral(rng, 2.4, 2, 16) - 0.5) * 14)) ** 0.35
    fine = spectral(rng, 1.7, 4, 200)
    h = ridge * 0.6 * split + fine * 0.3
    pack("bark", h, 0.36 * ridge * split + 0.24 * fine, 5.0)


# ---------------------------------------------------------------- hojas
def leaf_shape(d, cx, cy, a, L, w, v, s, tip=0.55):
    t = np.linspace(0, 1, 14)
    prof = (np.sin(np.clip(t, 0, 1) ** tip * np.pi)) * w
    ca, sa = np.cos(a), np.sin(a)
    up = [(cx + ca * L * q - sa * p, cy + sa * L * q + ca * p) for q, p in zip(t, prof)]
    dn = [(cx + ca * L * q + sa * p, cy + sa * L * q - ca * p) for q, p in zip(t[::-1], prof[::-1])]
    d[0].polygon([(x * s, y * s) for x, y in up + dn], fill=v)
    d[1].polygon([(x * s, y * s) for x, y in up + dn], fill=255)
    # media hoja más clara y nervio central
    d[0].polygon([(x * s, y * s) for x, y in up] + [(cx * s, cy * s)], fill=min(255, v + 22))
    d[0].line([(cx * s, cy * s), ((cx + ca * L * 0.92) * s, (cy + sa * L * 0.92) * s)], fill=min(255, v + 44), width=max(1, int(s * 0.9)))


def leaf_card(name, seed, fn, n=256):
    s = 4
    lum = Image.new("L", (n * s, n * s), 120)
    alp = Image.new("L", (n * s, n * s), 0)
    d = (ImageDraw.Draw(lum), ImageDraw.Draw(alp))
    fn(np.random.default_rng(seed), d, n, s)
    a = np.asarray(alp.resize((n, n), Image.LANCZOS)).astype(float) / 255
    m = np.asarray(alp).astype(float) / 255
    v = np.asarray(lum).astype(float)
    # Color bajo los bordes: se extiende para que los mipmaps no dejen halo oscuro.
    k = (n * s) // 16
    num = ndi.uniform_filter(v * m, k)
    den = ndi.uniform_filter(m, k)
    fill = np.where(den > 1e-3, num / np.maximum(den, 1e-3), v[m > 0].mean())
    v = np.where(m > 0.5, v, fill)
    l = np.asarray(Image.fromarray(v.astype(np.uint8)).resize((n, n), Image.LANCZOS))
    rgba = np.stack([l, l, l, (a * 255).astype(np.uint8)], -1)
    Image.fromarray(rgba, "RGBA").save(os.path.join(OUT, name + ".png"))
    print("textura", name)


def cluster_broad(rng, d, n, s):
    """Ramillete de hojas anchas que salen del centro."""
    c = n / 2
    for ring, cnt, r0, L in ((0, 15, 40, 74), (1, 12, 20, 66), (2, 8, 5, 54)):
        for k in range(cnt):
            a = 2 * np.pi * (k + rng.uniform(-0.3, 0.3)) / cnt + ring * 0.4
            v = int(88 + ring * 38 + rng.uniform(-16, 16))
            leaf_shape(d, c + np.cos(a) * r0, c + np.sin(a) * r0, a + rng.normal(0, 0.28), L * rng.uniform(0.8, 1.06), 15 + 3 * rng.random(), v, s)


def cluster_needle(rng, d, n, s):
    """Rama de conífera: raquis con agujas a los lados (apunta hacia abajo en V)."""
    c = n / 2
    for b in range(5):
        off = (b - 2) * 0.42
        x0, y0 = c, 10
        L = 232 - abs(b - 2) * 34
        for k in range(26):
            t = (k + 1) / 27
            px = x0 + np.sin(off) * L * t
            py = y0 + np.cos(off) * L * t
            for side in (-1, 1):
                a = np.pi / 2 - off + side * 0.85
                ll = (34 * (1 - t) + 14) * rng.uniform(0.8, 1.1)
                leaf_shape(d, px, py, a, ll, 3.6, int(92 + 70 * t + rng.uniform(-14, 14)), s, 0.7)


def cluster_feather(rng, d, n, s):
    """Hojas estrechas y rizadas (matorral de tormenta, sauce)."""
    c = n / 2
    for ring, cnt, r0, L in ((0, 26, 30, 92), (1, 18, 10, 80)):
        for k in range(cnt):
            a = 2 * np.pi * (k + rng.uniform(-0.4, 0.4)) / cnt
            leaf_shape(d, c + np.cos(a) * r0, c + np.sin(a) * r0, a + rng.normal(0, 0.35), L * rng.uniform(0.7, 1.05), 6.5, int(92 + ring * 42 + rng.uniform(-18, 18)), s, 0.8)


def frond(rng, d, n, s):
    """Fronda de helecho completa (de abajo, v=1, a arriba, v=0)."""
    c = n / 2
    for k in range(17):
        t = k / 17
        y = n - 6 - t * (n - 24)
        L = 112 * np.sin(np.pi * (0.16 + 0.82 * (1 - t))) ** 0.8 * (1 - 0.25 * t)
        for side in (0, 1):
            a = (-0.38 if side == 0 else np.pi + 0.38)
            leaf_shape(d, c, y, a, L, 8.5 * (1 - 0.35 * t), int(96 + 74 * t + rng.uniform(-12, 12)), s, 0.6)
    d[0].line([(c * s, (n - 1) * s), (c * s, 12 * s)], fill=190, width=5 * s // 2)
    d[1].line([(c * s, (n - 1) * s), (c * s, 12 * s)], fill=255, width=5 * s // 2)


# ---------------------------------------------------------------- ruido y agua
def noise_pack():
    """R nubes suaves · G ruido fino · B celdas (cáusticas) · A remolinos."""
    rng = np.random.default_rng(31)
    n = 256
    r = spectral(rng, 3.0, 1, 24, n)
    g = spectral(rng, 1.9, 2, 90, n)
    d1, d2, _, _ = worley(rng, 42, n)
    b = norm(np.clip(1 - (d2 - d1) / 9.0, 0, 1) ** 2.2)
    a = np.abs(spectral(rng, 2.8, 1, 20, n) - 0.5) * 2
    img = np.stack([norm(r), norm(g), b, 1 - norm(a)], -1)
    Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "noise_pack.png"))
    print("textura noise_pack")


def water_normal():
    rng = np.random.default_rng(32)
    h = spectral(rng, 2.7, 2, 60, N) ** 1.4
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 14
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 14
    inv = 1 / np.sqrt(gx ** 2 + gy ** 2 + 1)
    img = np.stack([-gx * inv * 0.5 + 0.5, -gy * inv * 0.5 + 0.5, inv * 0.5 + 0.5], -1)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGB").resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "water_normal.png"))
    print("textura water_normal")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for f in (ground_grass, ground_litter, ground_dirt, ground_rock, ground_sand, ground_crust, ground_snow, ground_ice, ground_moss, bark, noise_pack, water_normal):
        f()
    leaf_card("leaf_broad", 41, cluster_broad)
    leaf_card("leaf_needle", 42, cluster_needle)
    leaf_card("leaf_feather", 43, cluster_feather)
    leaf_card("leaf_frond", 44, frond)
