"""Backgrounds and illustrations for the menus, plus the store feature graphic.

Usage: python3 art/build_ui.py [modes] [spots] [store]
"""
import base64
import sys

import numpy as np

import build_avatars as av
from whlib import *


def embed(path):
    p = Path(path)
    return "data:image/%s;base64,%s" % (p.suffix[1:], base64.b64encode(p.read_bytes()).decode())


def img(path, x, y, w, h, tr="", extra=""):
    return '<g transform="%s"><image href="%s" x="%g" y="%g" width="%g" height="%g" %s/></g>' % (tr, embed(path), x, y, w, h, extra)


def bust(name):
    """Character without its backdrop, ids made unique so several can share a page."""
    f = {a.__name__: a for a in av.ALL}[name]()
    d, b = f.d, f.b
    ren = lambda s: re.sub(r'(id="|url\(#)(\w+)', lambda m: m.group(1) + name + "_" + m.group(2), s)
    return ren(d), ren(b)


def dither(im, amount=1.6, seed=1):
    """Fine grain: stops dark gradients from banding once compressed."""
    a = np.asarray(im.convert("RGB"), float)
    g = np.random.default_rng(seed).normal(0, amount, a.shape[:2])[..., None]
    return Image.fromarray(np.clip(a + g, 0, 255).round().astype(np.uint8), "RGB")


# ---------------------------------------------------------------- shared props
def lamp(x, y, s, cord):
    """Brass pendant lamp; y is the rim."""
    o = S("M%g %gV%g" % (x, y - cord * s, y - 62 * s), "#0A1114", 5 * s) + S("M%g %gV%g" % (x, y - cord * s, y - 62 * s), "#7A5A26", 2 * s)
    o += P("M%g %gh%gl%g %gh%gZ" % (x - 9 * s, y - 72 * s, 18 * s, 5 * s, 20 * s, -28 * s), BRASS_LO)
    o += P("M%g %gC%g %g %g %g %g %gH%gC%g %g %g %g %g %gZ" % (
        x - 14 * s, y - 56 * s, x - 60 * s, y - 50 * s, x - 82 * s, y - 26 * s, x - 86 * s, y, x + 86 * s, x + 82 * s, y - 26 * s, x + 60 * s, y - 50 * s, x + 14 * s, y - 56 * s),
        "url(#lampg)")
    o += P(el(x, y, 86 * s, 11 * s), "#7A5418") + P(el(x, y + .5 * s, 79 * s, 8.4 * s), "#FFF1C4")
    return o


LAMP_DEFS = (lin("lampg", [(0, "#8E6320"), (.3, "#F4D48A"), (.55, BRASS), (1, "#7C531A")], 0, 0, 1, 0)
             + lin("cone", [(0, "#FFE9B0", .34), (1, "#FFE9B0", 0)])
             + '<filter id="s6" x="-40%" y="-40%" width="180%" height="180%"><feGaussianBlur stdDeviation="6"/></filter>'
             + '<filter id="s20" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="20"/></filter>')


def cardimg(code, x, y, w, rot=0, kind="standard"):
    h = w * 1.4
    return ('<g transform="translate(%g %g) rotate(%g)">' % (x, y, rot)
            + '<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="#000" opacity=".35" filter="url(#s6)"/>' % (-w / 2 + 3, -h / 2 + 7, w, h, w * .07)
            + '<image href="%s" x="%g" y="%g" width="%g" height="%g"/></g>' % (embed(ASSETS / "cards" / kind / (code + ".webp")), -w / 2, -h / 2, w, h))


def stack(v, x, y, n, s):
    """n chips, base centred at x, y."""
    o = P(el(x + 4 * s, y - 34 * s, 84 * s, 45 * s), "#000", 'opacity=".4" filter="url(#s6)"')
    for i in range(n):
        o += '<image href="%s" x="%g" y="%g" width="%g" height="%g"/>' % (
            embed(ASSETS / ("chips/tilt_%d.webp" % v)), x - 80 * s, y - 104 * s - i * 14 * s, 160 * s, 112 * s)
    return o


def el(cx, cy, rx, ry=None):
    return av.el(cx, cy, rx, ry)


def room(w, h, tint):
    d = rad("rm", [(0, light(tint, .16)), (.55, tint), (1, dark(tint, .6))], .5, .32, .82)
    o = P("M0 0H%gV%gH0Z" % (w, h), "url(#rm)")
    # quiet panelling
    for i in range(6):
        x = w * (i + .5) / 6
        o += '<rect x="%g" y="%g" width="%g" height="%g" rx="6" fill="none" stroke="#FFFFFF" stroke-width="2" opacity=".05"/>' % (x - w / 12 + 14, 40, w / 6 - 28, h * .52)
    return d, o


def table_front(w, h, y, felt_c, fd):
    """Near half of an oval table across the bottom of the picture."""
    fd += rad("tf", [(0, light(felt_c, .22)), (.55, felt_c), (1, dark(felt_c, .45))], .5, .28, .75)
    fd += lin("tr", [(0, "#6B4630"), (.35, "#3A2419"), (1, "#1C110C")])
    cx = w / 2
    o = P(el(cx, y + h * .36, w * .64, h * .40), "#000", 'opacity=".55" filter="url(#s20)"')
    o += P(el(cx, y + h * .335, w * .625, h * .395), "url(#tr)") + S(el(cx, y + h * .335, w * .622, h * .391), "#9A6B46", 3, 'opacity=".7"')
    o += P(el(cx, y + h * .345, w * .575, h * .352), "#1A0F0A") + P(el(cx, y + h * .35, w * .568, h * .345), "url(#tf)")
    o += S(el(cx, y + h * .35, w * .515, h * .305), BRASS, 2.6, 'opacity=".55"')
    return fd, o


# ---------------------------------------------------------------- mode cards
def mode_single():
    w, h = 800, 600
    d, o = room(w, h, "#54202E")
    d += LAMP_DEFS
    o += P("M400 84L20 600H780Z", "url(#cone)", 'filter="url(#s20)"')
    for n, x, y, s, fl in (("bruno", 180, 62, .98, 0), ("olive", 620, 62, .98, 0), ("vera", 400, 48, .96, 0)):
        bd, bb = bust(n)
        d += bd
        o += '<g transform="translate(%g %g) scale(%g)">%s</g>' % (x - 160 * s, y, s, bb)
    d, t = table_front(w, h, 336, FELT_HI, d)
    o += t
    o += lamp(400, 46, .86, 120)
    # their cards, the board, your hand
    for x, y, r in ((176, 408, -13), (206, 402, 5), (386, 382, -5), (414, 382, 5), (594, 402, -5), (624, 408, 13)):
        o += '<g transform="translate(%g %g) scale(1 .62) rotate(%g)"><image href="%s" x="-24" y="-33.600" width="48" height="67.200"/></g>' % (
            x, y, r, embed(ASSETS / "cards/backs/brass.webp"))
    o += stack(100, 118, 482, 4, .40) + stack(5, 176, 500, 3, .40) + stack(1000, 690, 482, 5, .40) + stack(25, 630, 500, 2, .40)
    o += cardimg("ah", 352, 540, 132, -11) + cardimg("ks", 446, 540, 132, 9)
    return svg(w, h, o, d)


def phone(x, y, rot, who, bg, uid, s=1.):
    """A handset showing a player."""
    d = rad("ps" + uid, [(0, light(bg, .3)), (.7, bg), (1, dark(bg, .35))], .5, .4, .7)
    d += '<clipPath id="pc%s"><rect x="-92" y="-160" width="184" height="320" rx="18"/></clipPath>' % uid
    d += lin("pb" + uid, [(0, "#4A5B63"), (.5, "#22313A"), (1, "#121B20")], 0, 0, 1, 1)
    bd, bb = bust(who)
    d += bd
    o = '<g transform="translate(%g %g) rotate(%g) scale(%g)">' % (x, y, rot, s)
    o += '<rect x="-102" y="-164" width="210" height="350" rx="32" fill="#000" opacity=".45" filter="url(#s20)"/>'
    o += '<rect x="-106" y="-174" width="212" height="348" rx="30" fill="url(#pb%s)"/><rect x="-100" y="-168" width="200" height="336" rx="25" fill="#080D10"/>' % uid
    o += '<g clip-path="url(#pc%s)"><rect x="-92" y="-160" width="184" height="320" fill="url(#ps%s)"/>' % (uid, uid)
    o += '<g transform="translate(0 -36) scale(.80) translate(-160 -160)">%s</g>' % bb
    o += '<path d="M-92 88H92V160H-92Z" fill="%s"/><path d="M-92 88H92" stroke="%s" stroke-width="4"/>' % (NIGHT, BRASS)
    return d, o


def mode_multi():
    w, h = 800, 600
    d, o = room(w, h, "#2E2446")
    d += LAMP_DEFS
    # table glow
    d2, t = table_front(w, h, 392, "#7A2338", d)
    d = d2
    o += t
    # signal arcs that hand cards across
    for k, (yy, op) in enumerate(((44, .9), (84, .6), (122, .35))):
        o += S("M262 %gQ400 %g 538 %g" % (150 + k * 34, yy + 0 + k * 14, 150 + k * 34), BRASS_HI, 7 - k, 'opacity="%g" stroke-dasharray="1 17"' % op)
    for uid, who, x, rot, bg, cards in (("a", "panda", 178, -9, "#DE7558", ("qh", "jh")), ("b", "tiger", 622, 9, "#167075", ("ts", "th"))):
        pd, po = phone(x, 262, rot, who, bg, uid)
        d += pd
        o += po
        for i, c in enumerate(cards):
            o += cardimg(c, -24 + i * 48, 122, 46, -6 + 12 * i)
        o += "</g></g>"
    o += cardimg("as", 352, 292, 118, -10) + cardimg("ad", 440, 296, 118, 8)
    o += stack(500, 318, 520, 3, .55) + stack(25, 410, 540, 5, .55) + stack(5000, 498, 520, 2, .55)
    return svg(w, h, o, d)


def game_poker():
    """A royal flush under the lamp, on the burgundy cloth."""
    w, h = 800, 600
    d, o = room(w, h, "#5A1F30")
    d += LAMP_DEFS
    o += P("M400 84L-20 600H820Z", "url(#cone)", 'filter="url(#s20)"')
    d, t = table_front(w, h, 300, FELT_HI, d)
    o += t + lamp(400, 58, 1.05, 120)
    o += stack(1000, 112, 392, 5, .62) + stack(100, 196, 436, 3, .62) + stack(25000, 690, 392, 6, .62) + stack(25, 606, 436, 4, .62)
    for i, c in enumerate(("ts", "js", "qs", "ks", "as")):
        k = i - 2
        o += cardimg(c, 400 + k * 88, 318 + k * k * 11, 156, k * 10)
    return svg(w, h, o, d)


def game_blackjack():
    """Silas deals: an ace and a king against his ten."""
    w, h = 800, 600
    d, o = room(w, h, "#23402F")
    d += LAMP_DEFS
    o += P("M400 84L20 600H780Z", "url(#cone)", 'filter="url(#s20)"')
    bd, bb = bust("silas")
    d += bd
    o += '<g transform="translate(%g %g) scale(%g)">%s</g>' % (400 - 160 * 1.12, 34, 1.12, bb)
    d, t = table_front(w, h, 336, "#1F6A46", d)
    o += t + lamp(400, 40, .86, 120)
    o += cardimg("th", 362, 398, 66, -4)
    o += '<g transform="translate(436 398) rotate(4)"><rect x="-30" y="-39" width="66" height="92.400" rx="5" fill="#000" opacity=".35" filter="url(#s6)"/>'
    o += '<image href="%s" x="-33" y="-46.200" width="66" height="92.400"/></g>' % embed(ASSETS / "cards/backs/garnet.webp")
    o += stack(100, 150, 500, 5, .55) + stack(25, 232, 530, 3, .55) + stack(1000, 650, 500, 4, .55) + stack(5, 570, 530, 2, .55)
    o += cardimg("as", 354, 538, 136, -9) + cardimg("kh", 450, 538, 136, 8)
    return svg(w, h, o, d)


# ---------------------------------------------------------------- spot art
def trophy():
    d = lin("cup", [(0, "#8E611C"), (.22, "#F8DE9C"), (.45, "#E1AE49"), (.72, "#B27A28"), (1, "#7A5016")], 0, 0, 1, 0)
    d += lin("cupi", [(0, "#5C3C10"), (1, "#A87327")]) + lin("wood", [(0, "#5A3826"), (1, "#26160E")])
    d += rad("gl", [(0, "#F2CD7E", .42), (1, "#F2CD7E", 0)])
    d += '<filter id="s6" x="-40%" y="-40%" width="180%" height="180%"><feGaussianBlur stdDeviation="6"/></filter>'
    o = '<circle cx="256" cy="230" r="230" fill="url(#gl)"/>'
    # laurel
    lv = ""
    for i in range(9):
        t = math.radians(118 + i * 15.5)
        x, y = 256 + 196 * math.cos(t), 238 + 196 * math.sin(t)
        lv += leaf(x, y, 52, math.degrees(t) + 62, "#5B7F3F" if i % 2 else "#76994F", .30) + leaf(x, y, 46, math.degrees(t) + 128, "#43602F", .30)
    pts = "L".join("%.1f %.1f" % (256 + 196 * math.cos(math.radians(a)), 238 + 196 * math.sin(math.radians(a))) for a in range(100, 250, 4))
    lv = S("M" + pts, "#43602F", 5) + lv
    o += lv + '<g transform="translate(512 0) scale(-1 1)">%s</g>' % lv
    o += P(el(256, 470, 130, 16), "#000", 'opacity=".45" filter="url(#s6)"')
    # handles
    for sd in (-1, 1):
        q = lambda v: 256 + sd * v
        hd = "M%g 132C%g 116 %g 136 %g 176C%g 226 %g 256 %g 262" % (q(104), q(158), q(184), q(178), q(172), q(128), q(84))
        o += S(hd, "#7A5016", 25) + S(hd, "#DBA545", 18) + S("M%g 134C%g 126 %g 142 %g 174" % (q(112), q(150), q(170), q(168)), "#F8DE9C", 5, 'opacity=".8"')
    o += P("M236 318H276L284 386H228Z", "url(#cup)")
    o += P("M146 96C146 210 180 296 236 322H276C332 296 366 210 366 96Z", "url(#cup)")
    o += P("M172 110C176 200 194 262 222 294C196 268 160 214 160 110Z", "#FFFFFF", 'opacity=".45"')
    o += P(el(256, 96, 112, 21), "#8E611C") + P(el(256, 94, 112, 20), "#F6D88F") + P(el(256, 96, 99, 14.5), "url(#cupi)")
    o += '<ellipse cx="256" cy="330" rx="34" ry="11" fill="#F0C766"/><ellipse cx="256" cy="333" rx="34" ry="10" fill="#B27A28"/>'
    dm, m = mark(256, 200, 128, "tm", "#4A1320", "#F9E4AE", 3.4)
    d += dm
    o += '<circle cx="256" cy="200" r="80" fill="#C68F36" opacity=".55"/><circle cx="256" cy="200" r="80" fill="none" stroke="#8E611C" stroke-width="4"/><circle cx="256" cy="200" r="73" fill="none" stroke="#FBE7B2" stroke-width="2.500"/>' + m
    # plinth
    o += P("M196 384H316L326 410H186Z", "url(#cup)") + P("M176 408H336V466Q336 474 328 474H184Q176 474 176 466Z", "url(#wood)")
    o += P("M176 408H336V416H176Z", "#8A5B3E") + '<rect x="208" y="426" width="96" height="32" rx="4" fill="%s"/><rect x="211" y="429" width="90" height="26" rx="3" fill="%s"/>' % (BRASS_LO, BRASS_HI)
    o += "".join(suit(s, 226 + i * 20, 442, 14, "#3A2410") for i, s in enumerate("shdc"))
    # sparkles
    for x, y, z in ((116, 82, 17), (402, 64, 21), (430, 118, 10), (92, 128, 9), (256, 34, 13)):
        o += P("M0 -%gC%g -%g %g -%g %g 0C%g %g %g %g 0 %gC-%g %g -%g %g -%g 0C-%g -%g -%g -%g 0 -%gZ" % (
            z, z * .12, z * .12, z * .12, z * .12, z, z * .12, z * .12, z * .12, z * .12, z, z * .12, z * .12, z * .12, z * .12, z, z * .12, z * .12, z * .12, z * .12, z),
            "#FFF3CC", 'transform="translate(%g %g)"' % (x, y))
    return svg(512, 512, o, d)


def empty_lan():
    d = LAMP_DEFS
    d += rad("tf", [(0, light(FELT_HI, .15)), (.6, FELT_HI), (1, "#3D0D1A")], .5, .35, .7) + lin("tr", [(0, "#6B4630"), (1, "#24150E")])
    d += lin("leg", [(0, "#2A1A12"), (.4, "#5E3D2A"), (1, "#1C110B")], 0, 0, 1, 0) + lin("ch", [(0, "#8A2C42"), (1, "#571A2A")])
    o = P(el(256, 452, 196, 26), "#000", 'opacity=".42" filter="url(#s6)"')
    o += P("M256 112L70 452H442Z", "url(#cone)", 'filter="url(#s6)"')
    # chairs pushed back, nobody home
    def chair(x, sd):
        q = lambda v: x + sd * v
        g = S("M%g 330L%g 446M%g 330L%g 446" % (q(-28), q(-36), q(30), q(36)), "#3A2419", 9)
        g += P("M%g 330V%gC%g 176 %g 176 %g %gV330Z" % (x - 40, 212, x - 40, x + 40, x + 40, 212), "#3A2419")
        g += P("M%g 322V%gC%g 186 %g 186 %g %gV322Z" % (x - 31, 214, x - 31, x + 31, x + 31, 214), "url(#ch)")
        g += "".join('<circle cx="%g" cy="%g" r="3.400" fill="%s"/>' % (x + a, b, BRASS_HI) for a, b in ((-14, 224), (14, 224), (0, 246), (-14, 268), (14, 268)))
        g += '<rect x="%g" y="318" width="96" height="22" rx="10" fill="#7A2439"/><rect x="%g" y="318" width="96" height="9" rx="4.500" fill="#A03850"/>' % (x - 48, x - 48)
        return g
    o += chair(92, -1) + chair(420, 1)
    # table
    o += P("M232 356H280L290 436H222Z", "url(#leg)") + P("M196 452C200 434 226 428 256 428S312 434 316 452Z", "url(#leg)")
    o += P(el(256, 352, 152, 47), "#1A0F0A") + P(el(256, 344, 152, 47), "url(#tr)") + S(el(256, 343.5, 150.5, 45.5), "#9A6B46", 2.4, 'opacity=".8"') + P(el(256, 343, 134, 38), "url(#tf)")
    o += S(el(256, 343, 116, 30), BRASS, 2, 'opacity=".5"')
    o += '<g transform="translate(238 344) scale(1 .5) rotate(-16)"><rect x="-22" y="-28" width="48" height="66" rx="5" fill="#000" opacity=".3"/><image href="%s" x="-24" y="-33.600" width="48" height="67.200"/></g>' % embed(ASSETS / "cards/backs/river.webp")
    o += '<g transform="translate(300 346) scale(1 .55)"><circle cx="1.500" cy="5" r="17" fill="#6B4613"/><image href="%s" x="-17" y="-17" width="34" height="34"/></g>' % embed(ASSETS / "table/dealer.webp")
    o += lamp(256, 120, .92, 140)
    # a call with no answer
    for sd in (-1, 1):
        for i, r in enumerate((104, 134, 164)):
            a0, a1 = math.radians(-26), math.radians(14)
            q = lambda a: (256 + sd * r * math.cos(a), 118 + r * math.sin(a))
            x0, y0 = q(a0); x1, y1 = q(a1)
            o += S("M%.1f %.1fA%g %g 0 0 %d %.1f %.1f" % (x0, y0, r, r, 1 if sd > 0 else 0, x1, y1), MIST, 8, 'opacity="%.2f"%s' % (
                .85 - i * .26, ' stroke-dasharray="1 15"' if i else ""))
    return svg(512, 512, o, d)


def feature():
    """Play Store feature graphic."""
    w, h = 1024, 500
    d, o = room(w, h, "#4B1B28")
    d += LAMP_DEFS
    o += P("M735 60L430 500H1040Z", "url(#cone)", 'filter="url(#s20)"')
    for n, x, y, s in (("olive", 578, 134, .72), ("magnus", 910, 112, .74), ("vera", 735, 96, .86)):
        bd, bb = bust(n)
        d += bd
        o += '<g transform="translate(%g %g) scale(%g)">%s</g>' % (x - 160 * s, y, s, bb)
    d += rad("tf", [(0, light(FELT_HI, .22)), (.55, FELT_HI), (1, "#350A16")], .5, .28, .75) + lin("tr", [(0, "#6B4630"), (.35, "#3A2419"), (1, "#1C110C")])
    o += P(el(745, 520, 420, 208), "#000", 'opacity=".55" filter="url(#s20)"') + P(el(745, 512, 410, 200), "url(#tr)") + S(el(745, 512, 408, 198), "#9A6B46", 3, 'opacity=".7"')
    o += P(el(745, 518, 378, 176), "url(#tf)") + S(el(745, 518, 342, 152), BRASS, 2.4, 'opacity=".55"')
    o += stack(1000, 524, 466, 5, .45) + stack(100, 584, 488, 3, .45) + stack(25000, 960, 470, 4, .45) + stack(5, 900, 490, 2, .45)
    for i, c in enumerate(("ts", "js", "qs", "ks", "as")):
        o += cardimg(c, 735 + (i - 2) * 58, 436 + abs(i - 2) ** 2 * 5, 92, (i - 2) * 7)
    o += lamp(735, 52, .8, 100)
    dm, m = mark(226, 122, 150, "fm")
    d += dm + lin("wb", [(0, "#FBE7B2"), (.42, BRASS_HI), (.58, BRASS), (1, "#A8721F")])
    o += P(el(226, 230, 260, 190), "#12050A", 'opacity=".45" filter="url(#s20)"') + m
    t, tw = lettering("WAR", 226, 212, 64, "url(#wb)", 13)
    t2, _ = lettering("HOUSE", 226, 290, 64, "url(#wb)", 13)
    o += t + t2 + P(COND.text("POKER & BLACKJACK", 226, 394, 27, "middle", 6), IVORY)
    return svg(w, h, o, d)


def main(what):
    tot = 0
    if "modes" in what:
        r = render({"mode_single": (mode_single(), 800, 600), "mode_multi": (mode_multi(), 800, 600),
                    "game_poker": (game_poker(), 800, 600), "game_blackjack": (game_blackjack(), 800, 600)}, "modes", 2)
        for n, im in r.items():
            tot += webp(im.resize((640, 480), Image.LANCZOS), ASSETS / "ui" / (n + ".webp"), 82, opaque=True)
    if "spots" in what:
        r = render({"trophy": (trophy(), 512, 512), "empty_lan": (empty_lan(), 512, 512)}, "spots", 2)
        for n, im in r.items():
            tot += webp(im.resize((384, 384), Image.LANCZOS), ASSETS / "ui" / (n + ".webp"), 86, 90)
    print("ui: %.0f KB" % (tot / 1024))
    if "store" in what:
        r = render({"feature_graphic": (feature(), 1024, 500)}, "store", 2)
        (ART / "store").mkdir(exist_ok=True)
        r["feature_graphic"].convert("RGB").save(ART / "store/feature_graphic.png", optimize=True)


if __name__ == "__main__":
    main(sys.argv[1:] or ["modes", "spots", "store"])
