"""Chips (top and three-quarter), felt, leather rail, table emblem and dealer button.

Usage: python3 art/build_table.py [chips] [textures] [emblem]
"""
import sys

import numpy as np

from vrlib import *

# value: label, body, spot, second spot, pattern
CHIPS = {
    1: ("1", "#F1E8D4", "#3E6472", "#3E6472", "four"),
    5: ("5", "#B52E48", "#F8EFDC", "#F8EFDC", "six"),
    25: ("25", "#1F7F4C", "#F8EFDC", "#F8EFDC", "pairs"),
    100: ("100", "#20272E", BRASS_HI, "#8C98A0", "dots"),
    500: ("500", "#6E3A73", "#F8EFDC", "#E7A7C4", "wedge"),
    1000: ("1K", "#E3AE3C", "#20272E", "#FFF6DF", "split"),
    5000: ("5K", "#CF5A28", "#F8EFDC", "#F8EFDC", "comb"),
    25000: ("25K", "#2D86C0", "#F8EFDC", BRASS_HI, "triple"),
}


def spots(pattern, a, b):
    """Edge inserts as (centre angle, half width, colour)."""
    out = []
    if pattern == "four":
        out = [(i * 90 + 45, 15, a) for i in range(4)]
    elif pattern == "six":
        out = [(i * 60 + 30, 11, a) for i in range(6)]
    elif pattern == "pairs":
        out = [(i * 60 + 30 + s, 4.6, a) for i in range(6) for s in (-7, 7)]
    elif pattern == "dots":
        out = [(i * 45 + 22.5, 7.5, a) for i in range(8)]
    elif pattern == "wedge":
        out = [(i * 60 + 30, 13, a) for i in range(6)] + [(i * 60 + 30, 5, b) for i in range(6)]
    elif pattern == "split":
        out = [(i * 60 + 30, 13, a) for i in range(6)] + [(i * 60 + 30, 3.6, b) for i in range(6)]
    elif pattern == "comb":
        out = [(i * 22.5 + 11.25, 4.6, a) for i in range(16)]
    elif pattern == "triple":
        out = [(i * 90 + 45 + s, 4.6, c) for i in range(4) for s, c in ((-13, a), (0, b), (13, a))]
    return out


def sector(cx, cy, r0, r1, a, h):
    p = lambda r, t: (cx + r * math.cos(math.radians(t)), cy + r * math.sin(math.radians(t)))
    q = p(r1, a - h) + (r1, r1) + p(r1, a + h) + p(r0, a + h) + (r0, r0) + p(r0, a - h)
    return "M%.2f %.2fA%g %g 0 0 1 %.2f %.2fL%.2f %.2fA%g %g 0 0 0 %.2f %.2fZ" % q


def chip_face(v, defs):
    """Chip top in a 160 box, centre (80, 80), radius 76."""
    label, body, a, b, pat = CHIPS[v]
    c = 80
    dk = dark(body, .35)
    defs += rad("cb", [(0, light(body, .1)), (.8, body), (1, dark(body, .14))], .4, .35, .75)
    defs += rad("in", [(0, "#FFFCF3"), (1, "#EBE0C8")], .4, .35, .8)
    defs += lin("bev", [(0, "#FFFFFF", .55), (.5, "#FFFFFF", 0), (.5, "#000000", 0), (1, "#000000", .42)], .15, 0, .85, 1)
    o = '<circle cx="80" cy="80" r="76" fill="%s"/><circle cx="80" cy="80" r="75" fill="url(#cb)"/>' % dk
    for an, h, col in spots(pat, a, b):
        o += P(sector(c, c, 57.5, 75, an, h), col)
    if pat == "dots":
        o += "".join('<circle cx="%.1f" cy="%.1f" r="3" fill="%s"/>' % (
            c + 66 * math.cos(math.radians(i * 45)), c + 66 * math.sin(math.radians(i * 45)), b) for i in range(8))
    o += '<circle cx="80" cy="80" r="74.500" fill="none" stroke="url(#bev)" stroke-width="3"/>'
    o += '<circle cx="80" cy="80" r="57.500" fill="none" stroke="%s" stroke-width="2" opacity=".75"/>' % dk
    o += '<circle cx="80" cy="80" r="53" fill="url(#in)" stroke="%s" stroke-width="2.500"/>' % dark(body, .5)
    ring = body if v != 1 else "#3E6472"
    o += '<circle cx="80" cy="80" r="47.500" fill="none" stroke="%s" stroke-width="2.600"/>' % ring
    # value, as large as the inlay allows
    size, sq, tr = {1: (84, 1, 0), 2: (80, .98, -1), 3: (66, .86, -1.5)}[len(label)]
    x0, y0, x1, y1 = COND.bbox(label, size, sq, tr)
    o += P(COND.text(label, c - (x0 + x1) / 2, c - (y0 + y1) / 2, size, "start", tr, sq), INK, 'stroke="%s" stroke-width=".8"' % INK)
    return defs, o


RX, RY, TOP, THICK = 76, 41, 44, 16


def chip_tilt(v):
    """Three-quarter view. Copies stacked 14 px apart cover the one below exactly."""
    label, body, a, b, pat = CHIPS[v]
    defs, f = chip_face(v, "")
    c = 80
    side = "M%g %gV%gA%g %g 0 0 0 %g %gV%gA%g %g 0 0 1 %g %gZ" % (c - RX, TOP, TOP + THICK, RX, RY, c + RX, TOP + THICK, TOP, RX, RY, c - RX, TOP)
    o = P(side, dark(body, .16))
    for an, h, col in spots(pat, a, b):
        t0, t1 = max(an - h, 0), min(an + h, 180)
        if t1 <= 0 or t0 >= 180 or t1 <= t0:
            continue
        n = 10
        up = [(c + RX * math.cos(math.radians(t0 + (t1 - t0) * i / n)), TOP + RY * math.sin(math.radians(t0 + (t1 - t0) * i / n))) for i in range(n + 1)]
        o += P("M" + "L".join("%.2f %.2f" % p for p in up) + "L" + "L".join("%.2f %.2f" % (x, y + THICK) for x, y in reversed(up)) + "Z", dark(col, .1))
    defs += lin("sd", [(0, "#000000", .5), (.22, "#000000", .05), (.36, "#FFFFFF", .22), (.55, "#000000", .02), (1, "#000000", .55)], 0, 0, 1, 0)
    o += P(side, "url(#sd)")
    o += S("M%g %gA%g %g 0 0 0 %g %g" % (c - RX + .6, TOP + THICK - .9, RX - .6, RY - .4, c + RX - .6, TOP + THICK - .9), "#060A0C", 1.8, 'opacity=".55"')
    o += S("M%g %gA%g %g 0 0 0 %g %g" % (c - RX + 1, TOP + 1.2, RX - 1, RY, c + RX - 1, TOP + 1.2), "#FFFFFF", 1.4, 'opacity=".35"')
    o += '<g transform="translate(80 %g) scale(1 %.4f) translate(-80 -80)">%s</g>' % (TOP, RY / RX, f)
    return svg(160, 112, o, defs)


def chips():
    it = {}
    for v in CHIPS:
        d, o = chip_face(v, "")
        it["%d" % v] = (svg(160, 160, o, d), 160, 160)
        it["tilt_%d" % v] = (chip_tilt(v), 160, 112)
    return {("chips/" + k): i for k, i in render(it, "chips", 3, "chips", 1280).items()}


def dealer():
    d = rad("f", [(0, "#FFFDF5"), (1, "#E9DCC0")], .38, .32, .8)
    d += lin("rim", [(0, "#FBE6AC"), (.5, BRASS), (1, "#8A5C1C")], .15, 0, .85, 1)
    o = '<circle cx="64" cy="64" r="62" fill="#5E3D10"/><circle cx="64" cy="64" r="61" fill="url(#rim)"/>'
    o += '<circle cx="64" cy="64" r="51" fill="#8A5C1C"/><circle cx="64" cy="64" r="49.500" fill="url(#f)"/>'
    o += "".join('<circle cx="%.1f" cy="%.1f" r="2.500" fill="#6B4613"/>' % (
        64 + 56 * math.cos(i * math.pi / 8), 64 + 56 * math.sin(i * math.pi / 8)) for i in range(16))
    o += '<circle cx="64" cy="64" r="44.500" fill="none" stroke="%s" stroke-width="2"/>' % BRASS
    x0, y0, x1, y1 = ROBOTO.bbox("D", 84)
    o += P(ROBOTO.text("D", 64 - (x0 + x1) / 2, 64 - (y0 + y1) / 2, 84, "start"), INK, 'stroke="%s" stroke-width="2"' % INK)
    return svg(128, 128, o, d)


def emblem():
    """One colour, meant to sit on the cloth at low opacity."""
    dm, m = mark(400, 118, 208, "em", IVORY, IVORY, 3, None)
    o = m
    t, w = lettering("VELVET RIVER", 400, 262, 74, IVORY, 15, 48)
    o += t
    # water running off to both sides of the mark
    for k, (dy, x0, x1) in enumerate(((104, 520, 742), (124, 512, 792), (144, 520, 742))):
        pts = [(x0 + (x1 - x0) * i / 80, dy + 7 * math.sin(i / 80 * math.pi * 5 + k) * (1 - i / 80) ** .7) for i in range(81)]
        ln = "M" + "L".join("%.1f %.1f" % p for p in pts)
        g = S(ln, IVORY, 4.6 - 1.2 * (k != 1))
        o += g + '<g transform="translate(800 0) scale(-1 1)">%s</g>' % g
    o += P(COND.text("TEXAS HOLD'EM", 400, 385, 27, "middle", 11), IVORY)
    for sd in (-1, 1):
        o += S("M%g 375.500H%g" % (400 + sd * 190, 400 + sd * (w / 2)), IVORY, 2.4) + suit("d", 400 + sd * 172, 375.5, 13, IVORY)
    return svg(800, 400, o, dm)


# ---------------------------------------------------------------- textures (numpy, periodic)
def smooth_noise(n, scale, rng, aniso=(1, 1)):
    """Tileable band-limited noise, unit variance."""
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f, f)
    r = np.hypot(fx * aniso[0], fy * aniso[1]) * scale / n
    spec = np.fft.fft2(rng.standard_normal((n, n))) * np.exp(-r * r * 2)
    z = np.fft.ifft2(spec).real
    return (z - z.mean()) / z.std()


def felt():
    """Neutral grey: mean 128 so an overlay or soft-light blend leaves the cloth colour alone."""
    rng = np.random.default_rng(7)
    n = 512
    z = np.zeros((n, n))
    # thousands of short lint fibres, wrapped at the edges
    m = 26000
    x, y, a = rng.uniform(0, n, m), rng.uniform(0, n, m), rng.uniform(0, 2 * np.pi, m)
    c, ln, s = rng.uniform(-1, 1, m), rng.uniform(3, 10, m), rng.uniform(-.16, .16, m)
    for t in np.linspace(0, 1, 12):
        an = a + s * t * 10
        np.add.at(z, ((y + np.sin(an) * ln * t).astype(int) % n, (x + np.cos(an) * ln * t).astype(int) % n), c)
    z = (z - z.mean()) / z.std()
    k = np.exp(-(np.fft.fftfreq(n)[:, None] ** 2 + np.fft.fftfreq(n)[None, :] ** 2) * 14)
    z = np.fft.ifft2(np.fft.fft2(z) * k).real
    z = z / z.std() + .45 * smooth_noise(n, 1.2, rng) + .14 * smooth_noise(n, 40, rng)
    z = z / z.std()
    g = np.clip(128 + 12.5 * z, 70, 186)
    return Image.fromarray(np.repeat(np.round(g + 128 - g.mean()).astype(np.uint8)[..., None], 3, 2), "RGB")


def rail():
    """Dark pebbled leather from a wrapped cell pattern."""
    rng = np.random.default_rng(3)
    n, g = 512, 40
    cell = n / g
    jx, jy, jh = rng.uniform(.08, .92, (g, g)), rng.uniform(.08, .92, (g, g)), rng.uniform(.75, 1, (g, g))
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    xx = (xx + 3.2 * smooth_noise(n, 22, rng)) % n
    yy = (yy + 3.2 * smooth_noise(n, 22, rng)) % n
    ci, cj = (yy // cell).astype(int), (xx // cell).astype(int)
    d = []
    hs = []
    for di in range(-2, 3):
        for dj in range(-2, 3):
            i, j = ci + di, cj + dj
            px, py = (j + jx[i % g, j % g]) * cell, (i + jy[i % g, j % g]) * cell
            d.append(np.hypot(xx - px, yy - py))
            hs.append(jh[i % g, j % g])
    d = np.array(d)
    o = np.argsort(d, 0)
    f1, f2 = (np.take_along_axis(d, o[k:k + 1], 0)[0] for k in (0, 1))
    top = np.take_along_axis(np.array(hs), o[:1], 0)[0]
    e = np.clip((f2 - f1) / (cell * .5), 0, 1)
    h = (1 - (1 - e) ** 2.6) * top * 4.2 + .34 * smooth_noise(n, 5, rng) + .11 * smooth_noise(n, 1.6, rng)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    nz = 1 / np.sqrt(1 + (gx * .62) ** 2 + (gy * .62) ** 2)
    nx, ny = -gx * .62 * nz, -gy * .62 * nz
    L = np.array([-.42, -.62, .66]); L /= np.linalg.norm(L)
    dif = np.clip(nx * L[0] + ny * L[1] + nz * L[2], 0, 1)
    H = L + [0, 0, 1]; H /= np.linalg.norm(H)
    spec = np.clip(nx * H[0] + ny * H[1] + nz * H[2], 0, 1) ** 26
    tone = 1 + .07 * smooth_noise(n, 70, rng)
    base = np.array([50, 34, 27.]) * (.28 + 1.0 * dif[..., None]) * tone[..., None]
    base *= (.62 + .38 * np.clip(e * 2.4, 0, 1))[..., None]
    rgb = base + spec[..., None] * np.array([46, 38, 31.])
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


def main(what):
    tot = 0
    if "chips" in what:
        for k, im in chips().items():
            tot += webp(im, ASSETS / (k + ".webp"), 90)
    if "emblem" in what:
        r = render({"dealer": (dealer(), 128, 128), "emblem": (emblem(), 800, 400)}, "table", 3, "table")
        tot += webp(r["dealer"], ASSETS / "table/dealer.webp", 92)
        tot += webp(r["emblem"], ASSETS / "table/emblem.webp", 90, 90)
    if "textures" in what:
        tot += webp(felt(), ASSETS / "table/felt.webp", 82, opaque=True)
        tot += webp(rail(), ASSETS / "table/rail.webp", 80, opaque=True)
    print("table and chips: %.0f KB" % (tot / 1024))


if __name__ == "__main__":
    main(sys.argv[1:] or ["chips", "textures", "emblem"])
