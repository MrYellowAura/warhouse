"""Shared toolkit for the War House art generators.

* a tiny TrueType reader, so lettering is baked into vector outlines
* hand drawn suit glyphs and the brand mark
* `render()`: many SVGs -> one headless Chrome page -> cropped images
"""
import html
import math
import os
import re
import shutil
import struct
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "art"
SRC = ART / "src"
ASSETS = ROOT / "assets"
TMP = Path(os.environ.get("WH_TMP", tempfile.gettempdir())) / "wh_art"
TMP.mkdir(parents=True, exist_ok=True)

# ---------------------------------------------------------------- palette
NIGHT, SLATE, SLATE_HI = "#16080D", "#2A1218", "#3D1C25"
FELT, FELT_HI = "#5E1628", "#842A3E"
BRASS, BRASS_HI, BRASS_LO = "#D9A441", "#F2CD7E", "#9A6A22"
IVORY, IVORY_LO = "#F6EFDF", "#E4D7BC"
GARNET, GARNET_LO = "#B3324A", "#7C1F33"
MIST = "#B79DA2"
INK = "#14212A"


def hex2rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    """Blend two hex colours; t=0 gives a, t=1 gives b."""
    ca, cb = hex2rgb(a), hex2rgb(b)
    return "#%02X%02X%02X" % tuple(round(x + (y - x) * t) for x, y in zip(ca, cb))


def dark(c, t=.25):
    return mix(c, "#0A1015", t)


def light(c, t=.25):
    return mix(c, "#FFF8E8", t)


# ---------------------------------------------------------------- lettering
class Font:
    """Minimal glyf-table reader: enough for Latin capitals and digits."""

    def __init__(self, path):
        d = self.d = Path(path).read_bytes()
        n = struct.unpack(">H", d[4:6])[0]
        self.t = {}
        for i in range(n):
            tag, _, off, ln = struct.unpack(">4sIII", d[12 + i * 16:28 + i * 16])
            self.t[tag.decode()] = (off, ln)
        h = self.t["head"][0]
        self.upem = struct.unpack(">H", d[h + 18:h + 20])[0]
        self.long = struct.unpack(">h", d[h + 50:h + 52])[0]
        self.nhm = struct.unpack(">H", d[self.t["hhea"][0] + 34:self.t["hhea"][0] + 36])[0]
        self._cmap()

    def _cmap(self):
        d, c = self.d, self.t["cmap"][0]
        self.map = {}
        for i in range(struct.unpack(">H", d[c + 2:c + 4])[0]):
            _, _, off = struct.unpack(">HHI", d[c + 4 + i * 8:c + 12 + i * 8])
            s = c + off
            if struct.unpack(">H", d[s:s + 2])[0] != 4:
                continue
            sc = struct.unpack(">H", d[s + 6:s + 8])[0] // 2
            rd = lambda o, f: struct.unpack(">%d%s" % (sc, f), d[o:o + sc * 2])
            end = rd(s + 14, "H")
            start = rd(s + 16 + sc * 2, "H")
            delta = rd(s + 16 + sc * 4, "h")
            ro = s + 16 + sc * 6
            rng = rd(ro, "H")
            for k in range(sc):
                for ch in range(start[k], min(end[k], 0x2100) + 1):
                    if rng[k] == 0:
                        g = (ch + delta[k]) & 0xFFFF
                    else:
                        p = ro + k * 2 + rng[k] + (ch - start[k]) * 2
                        g = struct.unpack(">H", d[p:p + 2])[0]
                        g = (g + delta[k]) & 0xFFFF if g else 0
                    if g:
                        self.map[ch] = g
            return

    def adv(self, g):
        o = self.t["hmtx"][0] + min(g, self.nhm - 1) * 4
        return struct.unpack(">H", self.d[o:o + 2])[0]

    def contours(self, g):
        d, lo, gl = self.d, self.t["loca"][0], self.t["glyf"][0]
        if self.long:
            a, b = struct.unpack(">II", d[lo + g * 4:lo + g * 4 + 8])
        else:
            a, b = (x * 2 for x in struct.unpack(">HH", d[lo + g * 2:lo + g * 2 + 4]))
        if a == b:
            return []
        p = gl + a
        nc = struct.unpack(">h", d[p:p + 2])[0]
        p += 10
        if nc < 0:
            out = []
            while True:
                fl, gi = struct.unpack(">HH", d[p:p + 4])
                p += 4
                if fl & 1:
                    dx, dy = struct.unpack(">hh", d[p:p + 4]); p += 4
                else:
                    dx, dy = struct.unpack(">bb", d[p:p + 2]); p += 2
                if fl & 8:
                    p += 2
                elif fl & 0x40:
                    p += 4
                elif fl & 0x80:
                    p += 8
                out += [[(x + dx, y + dy, o) for x, y, o in c] for c in self.contours(gi)]
                if not fl & 0x20:
                    return out
        ends = struct.unpack(">%dH" % nc, d[p:p + nc * 2])
        p += nc * 2
        p += 2 + struct.unpack(">H", d[p:p + 2])[0]
        n, flags = ends[-1] + 1, []
        while len(flags) < n:
            f = d[p]; p += 1
            flags.append(f)
            if f & 8:
                flags += [f] * d[p]; p += 1
        def coords(short, same):
            nonlocal p
            v, out = 0, []
            for f in flags[:n]:
                if f & short:
                    v += d[p] if f & same else -d[p]; p += 1
                elif not f & same:
                    v += struct.unpack(">h", d[p:p + 2])[0]; p += 2
                out.append(v)
            return out
        xs = coords(2, 16)
        ys = coords(4, 32)
        out, s = [], 0
        for e in ends:
            out.append([(xs[i], ys[i], flags[i] & 1) for i in range(s, e + 1)])
            s = e + 1
        return out

    def glyph(self, ch, ox, oy, sx, sy):
        """Path data for one character with its baseline origin at (ox, oy)."""
        P = lambda x, y: "%.2f %.2f" % (ox + x * sx, oy - y * sy)
        out = []
        for c in self.contours(self.map[ord(ch)]):
            pts = []
            for i, (x, y, on) in enumerate(c):
                px, py, pon = c[i - 1]
                if not on and not pon:
                    pts.append(((x + px) / 2, (y + py) / 2, 1))
                pts.append((x, y, on))
            k = next(i for i, q in enumerate(pts) if q[2])
            pts = pts[k:] + pts[:k + 1]
            s, i = "M" + P(*pts[0][:2]), 1
            while i < len(pts):
                if pts[i][2]:
                    s += "L" + P(*pts[i][:2]); i += 1
                else:
                    s += "Q%s %s" % (P(*pts[i][:2]), P(*pts[i + 1][:2])); i += 2
            out.append(s + "Z")
        return "".join(out)

    def text(self, s, x, y, size, anchor="middle", track=0, squeeze=1):
        """Outline of a string. size is the em size, track is extra px per letter."""
        k = size / self.upem
        w = sum(self.adv(self.map[ord(c)]) * k * squeeze + track for c in s) - track
        cx = x - (w / 2 if anchor == "middle" else w if anchor == "end" else 0)
        out = ""
        for c in s:
            out += self.glyph(c, cx, y, k * squeeze, k)
            cx += self.adv(self.map[ord(c)]) * k * squeeze + track
        return out

    def bbox(self, s, size, squeeze=1, track=0):
        """Tight ink box of a string set at the origin: x0, y0, x1, y1."""
        d = self.text(s, 0, 0, size, "start", track, squeeze)
        v = [float(q) for q in re.findall(r"-?\d+\.\d+", d)]
        return min(v[::2]), min(v[1::2]), max(v[::2]), max(v[1::2])


COND = Font(ASSETS / "fonts/RobotoCondensed-Bold.ttf")
ROBOTO = Font(ASSETS / "fonts/Roboto-Bold.ttf")

# Capital height of Roboto is 0.711 em.
CAP = .711

# ---------------------------------------------------------------- suits (100 x 100 box)
SUIT = {
    "s": "M50 2C45 16 7 37 7 62C7 76 17 84 28 84C37 84 44 79.500 47.300 73C46.800 85 43 92.500 34 98L66 98"
         "C57 92.500 53.200 85 52.700 73C56 79.500 63 84 72 84C83 84 93 76 93 62C93 37 55 16 50 2Z",
    "h": "M50 97C44 85 5 61 5 32C5 15 16 5 29 5C39 5 46.500 11 50 20C53.500 11 61 5 71 5C84 5 95 15 95 32"
         "C95 61 56 85 50 97Z",
    "d": "M50 1C57 19 71 37 87 50C71 63 57 81 50 99C43 81 29 63 13 50C29 37 43 19 50 1Z",
    "c": "M50 3A21.500 21.500 0 0 1 65.500 39.400C63.500 41.500 61.500 43 60.500 44.800C63.500 42 68.500 40.500 73 40.500"
         "A21.500 21.500 0 1 1 53 69.500C53.500 84 57 92.500 66 98L34 98C43 92.500 46.500 84 47 69.500"
         "A21.500 21.500 0 1 1 27 40.500C31.500 40.500 36.500 42 39.500 44.800C38.500 43 36.500 41.500 34.500 39.400"
         "A21.500 21.500 0 0 1 50 3Z",
}
SUIT_COL = {"s": INK, "c": INK, "h": "#B62740", "d": "#B62740"}
SUIT_COL4 = {"d": "#1D5FA8", "c": "#1B7A45"}


def suit(s, cx, cy, size, fill, rot=0, extra=""):
    k = size / 100
    r = " rotate(%g)" % rot if rot else ""
    return ('<path transform="translate(%.2f %.2f)%s scale(%.4f) translate(-50 -50)" d="%s" fill="%s" %s/>'
            % (cx, cy, r, k, SUIT[s], fill, extra))


def P(d, fill, extra=""):
    return '<path d="%s" fill="%s" %s/>' % (d, fill, extra)


def S(d, col, w, extra=""):
    return ('<path d="%s" fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round" stroke-linejoin="round" %s/>'
            % (d, col, w, extra))


def leaf(x, y, ln, rot, col, fat=.34):
    return ('<path transform="translate(%.1f %.1f) rotate(%.1f)" d="M0 0C%.1f %.1f %.1f %.1f %.1f 0C%.1f %.1f %.1f %.1f 0 0Z" '
            'fill="%s"/>' % (x, y, rot, ln * .3, -ln * fat, ln * .75, -ln * fat * .7, ln, ln * .75, ln * fat * .7, ln * .3,
                             ln * fat, col))


def svg(w, h, body, defs="", vb=None):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s">'
            '<defs>%s</defs>%s</svg>' % (w, h, vb or "0 0 %d %d" % (w, h), defs, body))


def lin(i, stops, x1=0, y1=0, x2=0, y2=1, extra=""):
    s = "".join('<stop offset="%g" stop-color="%s"%s/>' % (o, c, ' stop-opacity="%g"' % a[0] if a else "")
                for o, c, *a in stops)
    return '<linearGradient id="%s" x1="%g" y1="%g" x2="%g" y2="%g" %s>%s</linearGradient>' % (i, x1, y1, x2, y2, extra, s)


def rad(i, stops, cx=.5, cy=.5, r=.5, extra=""):
    s = "".join('<stop offset="%g" stop-color="%s"%s/>' % (o, c, ' stop-opacity="%g"' % a[0] if a else "")
                for o, c, *a in stops)
    return '<radialGradient id="%s" cx="%g" cy="%g" r="%g" %s>%s</radialGradient>' % (i, cx, cy, r, extra, s)


# ---------------------------------------------------------------- rendering
def _chrome(page, png, w, h, scale):
    prof = tempfile.mkdtemp(prefix="chrome", dir=TMP)
    try:
        subprocess.run(["google-chrome", "--headless=new", "--no-first-run", "--disable-gpu", "--hide-scrollbars",
                        "--user-data-dir=" + prof, "--default-background-color=00000000",
                        "--allow-file-access-from-files", "--force-device-scale-factor=%g" % scale,
                        "--window-size=%d,%d" % (w, h), "--screenshot=" + str(png), page.as_uri()],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=110)
    finally:
        shutil.rmtree(prof, ignore_errors=True)


def render(items, tag, scale=2, save=None, maxw=3000):
    """items: {name: (svg_text, w, h)} -> {name: RGBA image of w x h}.

    Everything is drawn on one page at `scale` times its size and reduced with Lanczos.
    save: folder under art/src that receives the SVG sources.
    """
    d = TMP / tag
    shutil.rmtree(d, ignore_errors=True)
    d.mkdir(parents=True)
    x = y = rowh = pw = 0
    pos, out = {}, []
    for n, (s, w, h) in items.items():
        f = n.replace("/", "_") + ".svg"
        (d / f).write_text(s)
        if save:
            t = SRC / save / f
            t.parent.mkdir(parents=True, exist_ok=True)
            t.write_text(s)
        if x and x + w > maxw:
            x, y, rowh = 0, y + rowh, 0
        pos[n] = (x, y, w, h)
        out.append('<img src="%s" style="left:%dpx;top:%dpx;width:%dpx;height:%dpx">' % (html.escape(f), x, y, w, h))
        x += w
        pw, rowh = max(pw, x), max(rowh, h)
    page = d / "page.html"
    page.write_text("<!doctype html><style>html,body{margin:0;background:transparent}"
                    "img{position:absolute;display:block}</style>" + "".join(out))
    png = d / "page.png"
    _chrome(page, png, max(pw, 500), y + rowh, scale)
    sheet = Image.open(png).convert("RGBA")
    res = {}
    for n, (x, y, w, h) in pos.items():
        im = sheet.crop((x * scale, y * scale, (x + w) * scale, (y + h) * scale))
        if scale != 1:
            # premultiply so transparent edges do not darken
            im = im.convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA")
        res[n] = im
    return res


def webp(im, path, q=88, alpha_q=100, opaque=False):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    if opaque:
        im = im.convert("RGB")
    im.save(path, "WEBP", quality=q, alpha_quality=alpha_q, method=4)
    return path.stat().st_size


def sheet(images, path, cols, bg=(24, 36, 42), pad=8, size=None):
    """Contact sheet for review."""
    ims = [i if size is None else i.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA") for i in images]
    w, h = ims[0].size
    rows = math.ceil(len(ims) / cols)
    s = Image.new("RGBA", (cols * (w + pad) + pad, rows * (h + pad) + pad), bg + (255,))
    for k, im in enumerate(ims):
        s.alpha_composite(im.convert("RGBA"), (pad + (k % cols) * (w + pad), pad + (k // cols) * (h + pad)))
    s.convert("RGB").save(path)


# ---------------------------------------------------------------- brand mark
# Spade body without a stem: a castle tower becomes the stem.
SPADE_BODY = ("M50 1C45 16 6 37 6 62C6 77 17 85 28.500 85C38 85 45 80 50 70"
              "C55 80 62 85 71.500 85C83 85 94 77 94 62C94 37 55 16 50 1Z")
TOWER_HULL = ("M35.500 33H42V39H46.750V33H53.250V39H58V33H64.500V47L60 53V80C60 88.500 65.500 95 73 99H27"
              "C34.500 95 40 88.500 40 80V53L35.500 47Z")
# Gate and arrow slit are holes.
TOWER = TOWER_HULL + "M44 99V84A6 6 0 0 1 56 84V99ZM48 55H52V68H48Z"


def mark(cx, cy, size, uid="m", lobes=None, tower=None, gap=2.6, gate=True):
    """The War House mark in a `size` square centred on (cx, cy). Returns (defs, body)."""
    defs = ""
    if lobes is None:
        defs += lin(uid + "l", [(0, "#F7DA94"), (.45, BRASS), (1, "#B67E2B")], .2, 0, .8, 1)
        lobes = "url(#%sl)" % uid
    if tower is None:
        defs += lin(uid + "r", [(0, "#D65A72"), (.5, "#A92F49"), (1, "#7C1B31")])
        tower = "url(#%sr)" % uid
    defs += ('<mask id="%sk" maskUnits="userSpaceOnUse" x="-10" y="-10" width="120" height="120">'
             '<path d="M-10-10h120v120h-120Z" fill="#fff"/>'
             '<path d="%s" fill="#000" stroke="#000" stroke-width="%g" stroke-linejoin="miter"/></mask>'
             % (uid, TOWER_HULL, gap * 2))
    b = ('<g transform="translate(%.2f %.2f) scale(%.4f) translate(-50 -50)">'
         '<path d="%s" fill="%s" mask="url(#%sk)"/><path d="%s" fill="%s" fill-rule="evenodd"/>'
         % (cx, cy, size / 100, SPADE_BODY, lobes, uid, TOWER if gate else TOWER_HULL, tower))
    return defs, b + "</g>"


# ---------------------------------------------------------------- display lettering
# The house capitals, drawn for the name only: 100 units tall, y down. (path, advance)
_STEM = "M%g 0H%gV3.500C%g 4.500 %g 7 %g 14V86C%g 93 %g 95.500 %g 96.500V100H%gV96.500C%g 95.500 %g 93 %g 86V14C%g 7 %g 4.500 %g 3.500Z"


def _stem(x):
    return _STEM % tuple(x + v for v in (0, 36, 29, 26.5, 26.5, 26.5, 29, 36, 0, 7, 9.5, 9.5, 9.5, 7, 0))


def _vee(x, k=1., turn=False):
    """A V, or turned over the legs of an A."""
    pts = ((0, 0), (36, 0), (36, 3.5), (28, 4), (27, 6.5), (29, 12), (53, 76), (74.5, 14), (77, 7), (75, 4), (66, 3.5), (66, 0), (92, 0),
           (92, 3.5), (85, 4.5), (82, 8), (79.5, 15), (49, 101), (44.5, 101), (10.5, 13), (8, 6.5), (6, 4.5), (0, 3.5))
    q = ["%.2f %.2f" % ((x + (92 - a) * k, 100 - b) if turn else (x + a * k, b)) for a, b in pts]
    return ("M%s L%s L%s C%s %s %s L%s L%s C%s %s %s L%s L%s L%s C%s %s %s L%s L%s L%s C%s %s %sZ" % tuple(q))


# (path, advance); overlapping parts turn the same way and holes the other way
LETTER = {
    "W": (_vee(0, .86) + _vee(47, .86), 126),
    "A": (_vee(0, 1, True) + "M22 61.500H56V66H22Z", 92),
    "R": ("M0 0H40C60 0 70.500 10 70.500 26C70.500 40 61 48.500 46 51C54 53 57 57 62 66L72 85C76 92.500 79 96 86 96.500V100H64"
          "C60 98 58 95 55 89L42 62C38.500 55 36 52.500 30 52.500H26.500V86C26.500 93 29 95.500 36 96.500V100H0V96.500C7 95.500 9.500 93 9.500 86"
          "V14C9.500 7 7 4.500 0 3.500ZM26.500 4.500V48H35C47 48 52 40 52 26C52 12 47 4.500 36 4.500Z", 84),
    "H": (_stem(0) + _stem(52) + "M20 46H70V50.500H20Z", 88),
    "O": ("M46 -1.500C70.500 -1.500 90 20 90 50S70.500 101.500 46 101.500S2 80 2 50S21.500 -1.500 46 -1.500Z"
          "M46 3C29 3 20.500 20 20.500 50S29 97 46 97S71.500 80 71.500 50S63 3 46 3Z", 92),
    "U": ("M0 0H36V3.500C29 4.500 26.500 7 26.500 14V66C26.500 86 33 95 47 95C61 95 68.500 86 68.500 66V14C68.500 7 66 4.500 59 3.500V0H83"
          "V3.500C76 4.500 73.500 7 73.500 14V66C73.500 90 63 101.500 43.500 101.500C21 101.500 9.500 90 9.500 67V14C9.500 7 7 4.500 0 3.500Z", 83),
    "S": ("M53 0L56 31H52.500C49 13 42 3 31 3C21 3 16 9 16 17C16 27 23 31 37 38C55 47 63 56 63 72C63 90 50 101.500 32 101.500"
          "C23 101.500 17 99 12 96.500C9 95 7.500 96 6.500 100H3L1 66H4.500C9 86 18 97 31.500 97C42 97 48 91 48 82C48 72 41 67 28 60"
          "C10 51 2.500 43 2.500 28C2.500 10 14 -1.500 31 -1.500C38 -1.500 43 .5 46.500 2C49 3 49.500 2 50.500 0Z", 65),
    "E": ("M0 0H64L66 24H62.500C60 10 54 4.500 42 4.500H26.500V46H36C43 46 46 42 46.500 35H50V63H46.500C46 55 43 50.500 36 50.500"
          "H26.500V95.500H43C56 95.500 63 88 66 73H69.500L67 100H0V96.500C7 95.500 9.500 93 9.500 86V14C9.500 7 7 4.500 0 3.500Z", 69),
}
KERN = {"WA": -20, "AR": -2, "OU": -1}


def lettering(text, cx, top, cap, fill, track=11, space=44, extra=""):
    """The house capitals centred on cx, `cap` px tall, cap line at `top`. Returns (svg, width)."""
    k, x, out = cap / 100, 0, []
    for i, c in enumerate(text):
        if c == " ":
            x += space
            continue
        out.append((x, LETTER[c][0]))
        x += LETTER[c][1] + track + KERN.get(text[i:i + 2], 0)
    w = (x - track) * k
    g = "".join('<path transform="translate(%.2f 0)" d="%s"/>' % o for o in out)
    return ('<g transform="translate(%.2f %.2f) scale(%.4f)" fill="%s" fill-rule="%s" %s>%s</g>'
            % (cx - w / 2, top, k, fill, "nonzero", extra, g), w)
