"""Card faces (standard and four colour) and the four card backs.

Usage: python3 art/build_cards.py [faces] [backs]
"""
import sys

from vrlib import *

W, H = 360, 504
CX, CY = W / 2, H / 2
RANKS = "a23456789tjqk"
STOCK = lin("stock", [(0, "#FCF7EB"), (1, "#F3EAD5")])


def frame_stock():
    return ('<rect x="1" y="1" width="358" height="502" rx="25" fill="url(#stock)"/>'
            '<rect x="1.500" y="1.500" width="357" height="501" rx="24.500" fill="none" stroke="#B7A37C" stroke-width="3"/>'
            '<rect x="4" y="4" width="352" height="496" rx="22.500" fill="none" stroke="#FFFDF6" stroke-width="2"/>')


def index(rank, s, col):
    """Jumbo corner index: this is what is actually read on a phone."""
    t = "10" if rank == "t" else rank.upper()
    size, base, cx = 131, 116, 54
    sq = {"10": .70, "Q": .98, "J": 1.06, "A": .94, "K": .98}.get(t, 1.04)
    track = -5 if t == "10" else 0
    x0, _, x1, _ = COND.bbox(t, size, sq, track)
    d = COND.text(t, cx - (x0 + x1) / 2, base, size, "start", track, sq)
    sw = 1.6 if t != "10" else .8
    g = ('<path d="%s" fill="%s" stroke="%s" stroke-width="%g" stroke-linejoin="round"/>' % (d, col, col, sw)
         + suit(s, cx, 161, 62, col))
    return g + '<g transform="rotate(180 180 252)">%s</g>' % g


# ---------------------------------------------------------------- number cards
L, R, C = 137, 223, 180
Y1, Y4 = 78, 426
Y2, Y3 = Y1 + 116, Y4 - 116
PIPS = {
    "2": [(C, Y1), (C, Y4)],
    "3": [(C, Y1), (C, CY), (C, Y4)],
    "4": [(L, Y1), (R, Y1), (L, Y4), (R, Y4)],
    "5": [(L, Y1), (R, Y1), (C, CY), (L, Y4), (R, Y4)],
    "6": [(L, Y1), (R, Y1), (L, CY), (R, CY), (L, Y4), (R, Y4)],
    "7": [(L, Y1), (R, Y1), (C, 165), (L, CY), (R, CY), (L, Y4), (R, Y4)],
    "8": [(L, Y1), (R, Y1), (C, 165), (L, CY), (R, CY), (C, 339), (L, Y4), (R, Y4)],
    "9": [(L, Y1), (R, Y1), (L, Y2), (R, Y2), (C, CY), (L, Y3), (R, Y3), (L, Y4), (R, Y4)],
    "t": [(L, Y1), (R, Y1), (C, 136), (L, Y2), (R, Y2), (L, Y3), (R, Y3), (C, 368), (L, Y4), (R, Y4)],
}


def number(rank, s, col):
    n = len(PIPS[rank])
    size = 84 if n < 4 else 68 if n < 7 else 61
    return "".join(suit(s, x, y, size, col, 180 if y > CY + 1 else 0) for x, y in PIPS[rank])


# ---------------------------------------------------------------- aces
def spiral(x, y, r, a0, turns, hand=1, w=3., col=IVORY, taper=.12):
    """A drawn scroll: starts on the outside and winds in to a dot."""
    pts = []
    n = 46
    for i in range(n + 1):
        t = i / n
        a = math.radians(a0) + hand * t * turns * 2 * math.pi
        q = r * (1 - t) ** .85 + r * taper
        pts.append((x + q * math.cos(a), y + q * math.sin(a)))
    d = "M" + "L".join("%.1f %.1f" % p for p in pts)
    return ('<path d="%s" fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round"/>' % (d, col, w)
            + '<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s"/>' % (pts[-1] + (w * 1.1, col)))


def mirror(b, cx=180):
    return b + '<g transform="translate(%g 0) scale(-1 1)">%s</g>' % (cx * 2, b)


def ace(s, col):
    big = {"s": 238, "h": 196, "d": 214, "c": 206}[s]
    cy = {"s": 250, "h": 256, "d": 252, "c": 250}[s]
    deep = dark(col, .45) if s != "s" else "#070D12"
    hi = light(col, .16)
    d = lin("ace", [(0, hi), (.55, col), (1, deep)], .15, 0, .85, 1)
    d += '<clipPath id="ac"><path transform="translate(180 %g) scale(%g) translate(-50 -50)" d="%s"/></clipPath>' % (
        cy, big / 100, SUIT[s])
    k = 100 / big
    b = suit(s, 180, cy, big, BRASS, 0, 'stroke="%s" stroke-width="%.2f" stroke-linejoin="round"' % (BRASS, 19 * k))
    b += suit(s, 180, cy, big, "#F9F2E2", 0, 'stroke="#F9F2E2" stroke-width="%.2f" stroke-linejoin="round"' % (14.5 * k))
    b += suit(s, 180, cy, big, "url(#ace)")
    b += '<g clip-path="url(#ac)">' + suit(s, 180, cy, big, "none", 0, 'stroke="%s" stroke-width="%.2f"' % (BRASS_HI, 19 * k))
    b += suit(s, 180, cy, big, "none", 0, 'stroke="url(#ace)" stroke-width="%.2f"' % (14.5 * k)) + "</g>"
    if s == "s":
        o = ""
        vine = "M180 338C180 300 180 262 180 176"
        o += '<path d="%s" fill="none" stroke="%s" stroke-width="3.500" stroke-linecap="round"/>' % (vine, BRASS_HI)
        side = spiral(219, 287, 25, 150, 1.55, 1, 3.4, BRASS_HI)
        side += spiral(249, 262, 14, 170, 1.3, 1, 2.8, BRASS)
        side += spiral(211, 232, 18, 145, 1.5, 1, 3.2, BRASS_HI)
        side += spiral(197, 191, 10, 150, 1.4, 1, 2.6, BRASS)
        side += leaf(184, 320, 30, -20, BRASS) + leaf(184, 262, 26, -52, BRASS) + leaf(183, 214, 22, -60, BRASS)
        side += leaf(236, 306, 24, 14, BRASS) + leaf(237, 236, 18, -60, BRASS)
        o += mirror(side) + leaf(180, 178, 26, -90, BRASS_HI, .3)
        dm, mk = mark(180, 265, 62, "am")
        d += dm
        o += ('<circle cx="180" cy="266" r="45" fill="%s"/><circle cx="180" cy="266" r="41" fill="none" stroke="%s" '
              'stroke-width="3"/><circle cx="180" cy="266" r="36.500" fill="none" stroke="%s" stroke-width="1.200"/>'
              % ("#0C151B", BRASS_HI, BRASS)) + mk
        z = big / 262
        b += '<g clip-path="url(#ac)"><g transform="translate(180 %g) scale(%.4f) translate(-180 -250)">%s</g></g>' % (cy, z, o)
        # maker's lettering, top and bottom, reads both ways up
        name = COND.text("VELVET RIVER", 214, 62, 25, "middle", 4.6)
        lab = ('<path d="%s" fill="%s"/><path d="M124 78H304M150 84H278" stroke="%s" stroke-width="2"/>' % (name, INK, BRASS))
        b += lab + '<g transform="rotate(180 180 252)">%s</g>' % lab
    else:
        o = ""
        k = BRASS_HI
        if s == "h":
            side = (spiral(214, 236, 28, 165, 1.6, 1, 3.4, k) + spiral(240, 206, 12, 160, 1.3, 1, 2.8, k)
                    + spiral(200, 286, 15, 170, 1.4, 1, 3, k) + leaf(184, 262, 30, -34, BRASS) + leaf(184, 312, 26, -58, BRASS)
                    + leaf(238, 252, 22, 30, BRASS))
            o = '<path d="M180 336V214" stroke="%s" stroke-width="3.400" stroke-linecap="round"/>' % k + mirror(side)
            o += leaf(180, 222, 24, -90, k, .3)
        elif s == "d":
            half = (spiral(202, 216, 16, 150, 1.5, 1, 3.2, k) + spiral(225, 240, 10, 160, 1.3, 1, 2.6, k)
                    + leaf(183, 232, 22, -50, BRASS) + leaf(183, 196, 18, -62, BRASS))
            half = mirror(half)
            o = ('<path d="M180 172V332" stroke="%s" stroke-width="3.400" stroke-linecap="round"/>' % k + half
                 + '<g transform="rotate(180 180 252)">%s</g>' % half
                 + suit("d", 180, 252, 40, k) + suit("d", 180, 252, 24, col))
        else:
            side = (spiral(229, 262, 23, 175, 1.6, 1, 3.4, k) + leaf(184, 268, 22, -14, BRASS) + leaf(186, 262, 26, 24, BRASS))
            o = ('<path d="M180 330V240" stroke="%s" stroke-width="3.400" stroke-linecap="round"/>' % k + mirror(side)
                 + mirror(spiral(191, 200, 13, 150, 1.4, 1, 3, k)) + leaf(180, 236, 24, -90, BRASS, .32)
                 + mirror(leaf(181, 240, 20, -35, BRASS)))
        b += '<g clip-path="url(#ac)">%s</g>' % o
        orn = mirror('<path d="M186 66C200 52 214 78 230 66C240 59 250 62 254 70" fill="none" stroke="%s" stroke-width="3" '
                     'stroke-linecap="round"/><circle cx="256" cy="75" r="3.600" fill="%s"/>' % (BRASS, BRASS)) + suit(
            s, 180, 62, 17, col)
        b += orn + '<g transform="rotate(180 180 252)">%s</g>' % orn
    return d, b


# ---------------------------------------------------------------- court cards
FR = "M94 26H334V306H266V478H26V198H94Z"          # frame, notched for the two indices
WAVE = "M26 216C96 216 128 236 180 252S264 288 334 288"
SKIN, SKIN_LO = "#F4D6B4", "#DDB088"

ROBES = {  # main, second, deep, hair, hair light
    "s": ("#23414F", "#D9A441", "#0F2029", "#2B2A2E", "#4B4B52"),
    "h": ("#B22B46", "#EBC06A", "#74172C", "#B5682A", "#DB9447"),
    "d": ("#C4502B", "#F0CB80", "#7E2A17", "#7A3E1D", "#A5602F"),
    "c": ("#136256", "#DDAA49", "#08332F", "#4A2E1F", "#74503A"),
    "d4": ("#2465AE", "#EFCB82", "#123C70", "#7A3E1D", "#A5602F"),
    "c4": ("#1F8049", "#EBC26E", "#0C4526", "#4A2E1F", "#74503A"),
}


def face(cx, kind, hair):
    """Deco face: one side lit, the shaded side draws the nose."""
    x = lambda v: cx + v
    f = "M%g 88C%g 88 %g 104 %g 130C%g 152 %g 176 %g 180C%g 176 %g 152 %g 130C%g 104 %g 88 %g 88Z"
    if kind == "k":
        w, jaw = 41, 26
    elif kind == "q":
        w, jaw = 38, 19
    else:
        w, jaw = 38, 23
    shape = f % (x(0), x(-w + 6), x(-w), x(-w), x(-w), x(-jaw), x(0), x(jaw), x(w), x(w), x(w), x(w - 6), x(0))
    o = P(shape, SKIN)
    # shaded half, its edge is brow - nose - lip - chin
    o += P("M%g 112C%g 118 %g 122 %g 128L%g 146C%g 151 %g 152 %g 152L%g 160C%g 168 %g 176 %g 180C%g 176 %g 152 %g 130"
           "C%g 104 %g 96 %g 94C%g 98 %g 104 %g 112Z"
           % (x(13), x(8), x(5), x(4), x(9), x(9), x(5), x(1), x(2), x(3), x(1), x(0), x(jaw), x(w), x(w),
              x(w), x(w - 8), x(w - 16), x(20), x(15), x(13)), SKIN_LO)
    o += S("M%g 147C%g 152 %g 153 %g 152" % (x(9), x(6), x(-1), x(-4)), "#B27F58", 2.6)
    for sd in (-1, 1):
        ex, ey = x(sd * 18), 128
        if kind == "q":
            o += P("M%g %gC%g %g %g %g %g %gC%g %g %g %g %g %gZ" % (
                ex - 11, ey + 1, ex - 5, ey - 8, ex + 5, ey - 8, ex + 11, ey, ex + 5, ey + 6, ex - 5, ey + 6, ex - 11, ey + 1), "#FFFDF5")
            o += '<circle cx="%g" cy="%g" r="5" fill="#1B1512"/>' % (ex, ey - .5)
            o += '<circle cx="%g" cy="%g" r="1.500" fill="#fff"/>' % (ex - 1.6, ey - 2.5)
            o += S("M%g %gC%g %g %g %g %g %g" % (ex - sd * 11, ey, ex - sd * 4, ey - 9, ex + sd * 6, ey - 9, ex + sd * 14, ey - 4), "#1B1512", 3.4)
            o += S("M%g %gC%g %g %g %g %g %g" % (ex - sd * 9, ey - 14, ex - sd * 2, ey - 19, ex + sd * 6, ey - 18, ex + sd * 13, ey - 13), dark(hair, .1), 2.8)
        else:
            o += P("M%g %gC%g %g %g %g %g %gC%g %g %g %g %g %gZ" % (
                ex - 10, ey, ex - 5, ey - 7, ex + 5, ey - 7, ex + 10, ey, ex + 5, ey + 5, ex - 5, ey + 5, ex - 10, ey), "#FFFDF5")
            o += '<circle cx="%g" cy="%g" r="4.700" fill="#1B1512"/>' % (ex, ey - 1)
            o += '<circle cx="%g" cy="%g" r="1.400" fill="#fff"/>' % (ex - 1.6, ey - 2.6)
            o += S("M%g %gC%g %g %g %g %g %g" % (ex - 11, ey - 1, ex - 5, ey - 8, ex + 5, ey - 8, ex + 11, ey - 1), "#1B1512", 2.8)
            t = 4.6 if kind == "k" else 3.6
            o += S("M%g %gL%g %g" % (ex - sd * 9, ey - 12, ex + sd * 11, ey - 14 - (2 if kind == "j" else -1)), dark(hair, .1), t)
    if kind == "q":
        o += P("M%g 163C%g 158 %g 158 %g 160C%g 158 %g 158 %g 163C%g 171 %g 171 %g 163Z" % (
            x(-10), x(-6), x(-3), x(0), x(3), x(6), x(10), x(5), x(-5), x(-10)), "#B5283F")
        o += S("M%g 163.500C%g 165 %g 165 %g 163.500" % (x(-9), x(-3), x(3), x(9)), "#7C1628", 1.4)
        o += '<circle cx="%g" cy="150" r="7" fill="#E0785F" opacity=".32"/><circle cx="%g" cy="150" r="7" fill="#C8573F" opacity=".32"/>' % (x(-24), x(24))
    elif kind == "j":
        o += S("M%g 164C%g 167 %g 167 %g 162" % (x(-9), x(-3), x(4), x(10)), "#9C4636", 3.4)
    return o


def fist(x, y, cuff, trim, rot=0):
    """A gloved hand closed round a shaft."""
    g = P("M-24 26L-19 62L21 62L24 26Z", cuff) + P("M-27 18H27V32H-27Z", trim) + S("M-27 25H27", "#FFF6DF", 1.6, 'opacity=".7"')
    g += P("M-17 -18C-22 -8 -22 10 -16 20H15C21 12 22 -6 16 -18Z", SKIN)
    g += P("M4 -18H16C22 -6 21 12 15 20H4Z", SKIN_LO, 'opacity=".75"')
    for i in range(4):
        g += '<rect x="-20" y="%g" width="34" height="10" rx="5" fill="%s" stroke="#A8744E" stroke-width="1.500"/>' % (-19 + i * 9.4, SKIN)
    g += '<rect x="-22" y="-23" width="22" height="10" rx="5" transform="rotate(24 -12 -18)" fill="%s" stroke="#A8744E" stroke-width="1.500"/>' % SKIN
    return '<g transform="translate(%g %g) rotate(%g)">%s</g>' % (x, y, rot, g)


def defs_court(k):
    m, a, dp, hr, hl = ROBES[k]
    d = lin("rb", [(0, light(m, .1)), (1, dark(m, .22))]) + lin("gd", [(0, "#FBE3A6"), (.5, BRASS), (1, "#B07A2A")], 0, 0, 1, 1)
    d += lin("st", [(0, "#F4F6F4"), (.5, "#C6D0D0"), (.5, "#93A4A8"), (1, "#7B8D92")], 0, 0, 1, 0)
    d += lin("hr", [(0, hl), (1, hr)], .2, 0, .8, 1)
    # small lozenge brocade
    d += ('<pattern id="br" width="22" height="22" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">'
          '<path d="M0 0H22M0 0V22" stroke="%s" stroke-width="2.400"/><circle cx="11" cy="11" r="3.200" fill="%s"/></pattern>' % (a, a))
    d += ('<pattern id="st2" width="20" height="20" patternUnits="userSpaceOnUse">'
          '<path d="M0 0H10V20H0Z" fill="%s"/></pattern>' % a)
    return d


def jack(k, s):
    m, a, dp, hr, hl = ROBES[k]
    cx = 184
    o = ""
    # halberd behind the shoulder
    px = 292
    o += P("M%g 60H%gV300H%gZ" % (px - 5, px + 5, px - 5), "#7A4B25") + P("M%g 60H%gV300H%gZ" % (px + 1, px + 5, px + 1), "#5A351A")
    if s in "sc":
        o += P("M%g 32L%g 62L%g 90H%gL%g 62Z" % (px, px + 8, px + 5, px - 5, px - 8), "url(#st)")
        o += P("M%g 76C%g 70 %g 66 %g 60C%g 78 %g 100 %g 116C%g 108 %g 104 %g 102Z" % (
            px - 5, px - 16, px - 26, px - 34, px - 40, px - 40, px - 32, px - 24, px - 14, px - 5), "url(#st)")
        o += P("M%g 80L%g 89L%g 98Z" % (px + 5, px + 26, px + 5), "#93A4A8")
        o += P("M%g 74H%gV104H%gZ" % (px - 7, px + 7, px - 7), "url(#gd)")
    else:
        o += P("M%g 34C%g 50 %g 64 %g 82H%gC%g 64 %g 50 %g 34Z" % (px, px + 15, px + 15, px + 5, px - 5, px - 15, px - 15, px), "url(#st)")
        o += P("M%g 82H%gV94H%gZ" % (px - 8, px + 8, px - 8), "url(#gd)")
        o += P("M%g 96C%g 90 %g 104 %g 96L%g 118L%g 138C%g 146 %g 130 %g 140Z" % (
            px + 4, px + 14, px + 24, px + 38, px + 28, px + 38, px + 24, px + 14, px + 4), m)
        o += suit(s, px + 17, 118, 17, "#FFF3D6")
    # page boy hair
    o += P("M%g 92C%g 96 %g 150 %g 178C%g 192 %g 196 %g 186L%g 186C%g 196 %g 192 %g 178C%g 150 %g 96 %g 92Z" % (
        cx, cx - 52, cx - 54, cx - 56, cx - 54, cx - 34, cx - 24, cx + 24, cx + 34, cx + 54, cx + 56, cx + 54, cx + 52, cx), "url(#hr)")
    for q in (-46, -37, 37, 46):
        o += S("M%g 130C%g 150 %g 168 %g 182" % (cx + q * .92, cx + q, cx + q * 1.02, cx + q * .98), dark(hr, .25), 2.2, 'opacity=".6"')
    # doublet, halved colours
    body = "M%g 186C%g 200 %g 200 %g 206C76 214 48 240 36 300H334C330 246 300 216 %g 206C%g 200 %g 200 %g 186Z" % (
        cx - 16, cx - 20, cx - 40, cx - 62, cx + 62, cx + 40, cx + 20, cx + 16)
    o += P(body, "url(#rb)")
    o += '<clipPath id="jb"><path d="%s"/></clipPath>' % body
    o += '<g clip-path="url(#jb)">' + P("M%g 180H340V310H%gZ" % (cx, cx), a) + P("M%g 180H340V310H%gZ" % (cx, cx), "url(#jst)") + "</g>"
    o += S("M%g 206V300" % cx, "#FFF3D6", 3)
    for y in (226, 246, 266, 286):
        o += '<circle cx="%g" cy="%g" r="4.600" fill="%s" stroke="%s" stroke-width="1.500"/>' % (cx, y, BRASS_HI, dp)
    # neck and scalloped collar
    o += P("M%g 160H%gV196C%g 206 %g 206 %g 196Z" % (cx - 15, cx + 15, cx + 8, cx - 8, cx - 15), SKIN_LO)
    col = "M%g 188C%g 198 %g 198 %g 188L%g 190L%g 210L%g 204L%g 222L%g 210L%g 226L%g 210L%g 222L%g 204L%g 210L%g 190Z" % (
        cx - 18, cx - 10, cx + 10, cx + 18, cx + 44, cx + 52, cx + 38, cx + 26, cx + 16, cx, cx - 16, cx - 26, cx - 38, cx - 52, cx - 44)
    o += P(col, "url(#gd)", 'stroke="%s" stroke-width="2" stroke-linejoin="round"' % dp)
    o += face(cx, "j", hr)
    # fringe
    o += P("M%g 122C%g 104 %g 92 %g 86H%gC%g 92 %g 104 %g 122C%g 112 %g 106 %g 104C%g 108 %g 108 %g 104C%g 108 %g 108 %g 104C%g 106 %g 112 %g 122Z" % (
        cx - 42, cx - 42, cx - 38, cx - 28, cx + 28, cx + 38, cx + 42, cx + 42, cx + 38, cx + 32, cx + 26, cx + 18, cx + 10, cx,
        cx - 10, cx - 18, cx - 26, cx - 32, cx - 38, cx - 42), "url(#hr)")
    # soft cap with a plume
    plume = "M%g 72C%g 44 %g 28 %g 34C%g 40 %g 48 %g 50C%g 58 %g 62 %g 62C%g 74 %g 78 %g 84Z" % (
        cx + 26, cx + 40, cx + 62, cx + 86, cx + 84, cx + 80, cx + 74, cx + 72, cx + 66, cx + 60, cx + 54, cx + 42, cx + 32)
    o += P(plume, "#FFF6E2", 'stroke="%s" stroke-width="2" stroke-linejoin="round"' % dp)
    o += S("M%g 78C%g 60 %g 46 %g 37" % (cx + 30, cx + 44, cx + 60, cx + 80), a, 2.4)
    cap = "M%g 90C%g 78 %g 44 %g 40C%g 34 %g 44 %g 56C%g 66 %g 78 %g 90C%g 82 %g 82 %g 90Z" % (
        cx - 46, cx - 62, cx - 38, cx - 8, cx + 24, cx + 46, cx + 52, cx + 56, cx + 54, cx + 46, cx + 20, cx - 20, cx - 46)
    o += P(cap, "url(#rb)", 'stroke="%s" stroke-width="2"' % dp)
    o += S("M%g 72C%g 58 %g 52 %g 50" % (cx - 40, cx - 30, cx - 16, cx - 4), light(m, .35), 3, 'opacity=".7"')
    o += P("M%g 82C%g 74 %g 74 %g 82L%g 96C%g 88 %g 88 %g 96Z" % (
        cx - 46, cx - 20, cx + 20, cx + 46, cx + 44, cx + 20, cx - 20, cx - 44), "url(#gd)", 'stroke="%s" stroke-width="1.600"' % dp)
    o += suit(s, cx + 27, 78, 20, "#FFF6E2", 0, 'stroke="%s" stroke-width="8"' % dp)
    o += fist(px, 232, m, "url(#gd)")
    return o


def queen(k, s):
    m, a, dp, hr, hl = ROBES[k]
    cx = 184
    o = ""
    # long waved hair behind
    hair = ("M%g 70C%g 72 %g 110 %g 140C%g 168 %g 186 %g 206C%g 230 %g 250 %g 262L%g 262C%g 250 %g 230 %g 206"
            "C%g 186 %g 168 %g 140C%g 110 %g 72 %g 70Z") % (
        cx, cx - 58, cx - 58, cx - 56, cx - 54, cx - 74, cx - 66, cx - 58, cx - 70, cx - 62, cx + 62, cx + 70, cx + 58, cx + 66,
        cx + 74, cx + 54, cx + 56, cx + 58, cx + 58, cx)
    body = "M%g 190C%g 206 %g 206 %g 212C78 220 46 244 34 300H334C330 250 296 222 %g 212C%g 206 %g 206 %g 190Z" % (
        cx - 13, cx - 18, cx - 40, cx - 60, cx + 60, cx + 40, cx + 18, cx + 13)
    o += P(hair, "url(#hr)")
    o += P(body, "url(#rb)") + '<clipPath id="qb"><path d="%s"/></clipPath>' % body
    o += '<g clip-path="url(#qb)">' + P("M0 180H%gC%g 230 %g 262 %g 310H0Z" % (cx - 44, cx - 50, cx - 34, cx - 30), "url(#br)", 'opacity=".9"')
    o += P("M360 180H%gC%g 230 %g 262 %g 310H360Z" % (cx + 44, cx + 50, cx + 34, cx + 30), "url(#br)", 'opacity=".9"') + "</g>"
    # neckline
    o += P("M%g 160H%gC%g 196 %g 204 %g 210C%g 236 %g 250 %g 256C%g 250 %g 236 %g 210C%g 204 %g 196 %g 160Z" % (
        cx - 13, cx + 13, cx + 14, cx + 26, cx + 42, cx + 32, cx + 14, cx, cx - 14, cx - 32, cx - 42, cx - 26, cx - 14, cx - 13), SKIN)
    o += P("M%g 168C%g 186 %g 186 %g 164V182C%g 198 %g 198 %g 184Z" % (cx - 13, cx - 5, cx + 6, cx + 13, cx + 6, cx - 5, cx - 13), SKIN_LO)
    o += S("M%g 209C%g 238 %g 252 %g 258C%g 252 %g 238 %g 209" % (cx - 44, cx - 34, cx - 14, cx, cx + 14, cx + 34, cx + 44), "url(#gd)", 8)
    o += S("M%g 204C%g 222 %g 222 %g 204" % (cx - 28, cx - 14, cx + 14, cx + 28), BRASS, 2.4)
    for t in (-22, -12, 12, 22):
        o += '<circle cx="%g" cy="%g" r="3.600" fill="#FFFBEF" stroke="#B99B63" stroke-width="1"/>' % (cx + t, 218 - abs(t) * .42)
    o += suit(s, cx, 226, 19, SUIT_COL[s] if len(k) == 1 else SUIT_COL4[s], 0, 'stroke="#FBE3A6" stroke-width="9"')
    # front locks
    for sd in (-1, 1):
        q = lambda v: cx + sd * v
        o += P("M%g 84C%g 92 %g 118 %g 142C%g 166 %g 182 %g 200C%g 222 %g 236 %g 250C%g 232 %g 220 %g 204C%g 186 %g 168 %g 146C%g 120 %g 100 %g 84Z" % (
            q(18), q(42), q(41), q(41), q(41), q(50), q(47), q(43), q(53), q(47), q(66), q(60), q(68), q(76), q(57), q(58), q(62), q(48), q(18)), "url(#hr)")
        o += S("M%g 104C%g 130 %g 160 %g 186C%g 204 %g 216 %g 232" % (q(48), q(52), q(48), q(60), q(58), q(52), q(56)), light(hl, .12), 2.4, 'opacity=".75"')
    o += face(cx, "q", hr)
    # centre parting
    for sd in (-1, 1):
        q = lambda v: cx + sd * v
        o += P("M%g 86C%g 96 %g 108 %g 138C%g 116 %g 92 %g 80Z" % (q(0), q(18), q(34), q(41), q(48), q(40), q(0)), "url(#hr)")
    for sd in (-1, 1):
        o += '<circle cx="%g" cy="156" r="4.600" fill="%s" stroke="%s" stroke-width="1.200"/>' % (cx + sd * 41, BRASS_HI, BRASS_LO)
    # crown of arches and pearls
    o += P("M%g 88L%g 58C%g 66 %g 66 %g 52C%g 62 %g 62 %g 44C%g 62 %g 62 %g 52C%g 66 %g 66 %g 58L%g 88C%g 80 %g 80 %g 88Z" % (
        cx - 38, cx - 44, cx - 38, cx - 30, cx - 24, cx - 18, cx - 8, cx, cx + 8, cx + 18, cx + 24, cx + 30, cx + 38, cx + 44, cx + 38,
        cx + 16, cx - 16, cx - 38), "url(#gd)", 'stroke="%s" stroke-width="2" stroke-linejoin="round"' % dp)
    for dx, y, r in ((-44, 54, 5), (-24, 47, 5.6), (0, 38, 6.6), (24, 47, 5.6), (44, 54, 5)):
        o += '<circle cx="%g" cy="%g" r="%g" fill="#FFFBEF" stroke="%s" stroke-width="1.800"/>' % (cx + dx, y, r, dp)
    o += '<ellipse cx="%g" cy="71" rx="6.500" ry="7.500" fill="%s" stroke="#FFF6DF" stroke-width="1.600"/>' % (cx, m)
    for dx in (-22, 22):
        o += '<circle cx="%g" cy="74" r="4" fill="%s" stroke="#FFF6DF" stroke-width="1.200"/>' % (cx + dx, m)
    # the flower
    fx, fy = 292, 142
    o += S("M%g %gC%g 180 %g 210 %g 250" % (fx, fy + 10, fx - 4, fx + 5, fx - 2), "#2F6B45", 5)
    o += leaf(fx, 196, 32, -34, "#3B8156") + leaf(fx - 1, 186, 28, 214, "#2F6B45")
    fc = {"s": "#5B6F9A", "h": "#C8324F", "d": "#E07A3A", "c": "#F3E6C4", "d4": "#4B8FD6", "c4": "#F3E6C4"}[k]
    if s == "h":      # rose
        for i in range(5):
            t = math.radians(i * 72 - 90)
            o += '<circle cx="%.1f" cy="%.1f" r="16" fill="%s" stroke="%s" stroke-width="1.600"/>' % (
                fx + 15 * math.cos(t), fy + 15 * math.sin(t), fc, dark(fc, .35))
        o += '<circle cx="%g" cy="%g" r="15" fill="%s"/>' % (fx, fy, light(fc, .12))
        o += spiral(fx, fy, 11, 200, 1.7, 1, 2.6, dark(fc, .4))
    elif s == "s":    # tulip
        o += P("M%g %gC%g %g %g %g %g %gL%g %gL%g %gL%g %gL%g %gC%g %g %g %g %g %gZ" % (
            fx, fy + 24, fx - 26, fy + 20, fx - 26, fy - 6, fx - 22, fy - 28, fx - 10, fy - 14, fx, fy - 34, fx + 10, fy - 14, fx + 22, fy - 28,
            fx + 26, fy - 6, fx + 26, fy + 20, fx, fy + 24), fc, 'stroke="%s" stroke-width="2" stroke-linejoin="round"' % dark(fc, .45))
        o += P("M%g %gC%g %g %g %g %g %gC%g %g %g %g %g %gZ" % (
            fx, fy + 24, fx - 14, fy + 12, fx - 13, fy - 12, fx, fy - 34, fx + 13, fy - 12, fx + 14, fy + 12, fx, fy + 24), light(fc, .28))
    elif s == "d":    # lily
        for i in range(6):
            o += leaf(fx, fy, 35, i * 60 - 90, fc if i % 2 else light(fc, .25), .36)
        o += "".join('<circle cx="%.1f" cy="%.1f" r="2.600" fill="%s"/>' % (
            fx + 11 * math.cos(math.radians(i * 60 - 60)), fy + 11 * math.sin(math.radians(i * 60 - 60)), BRASS_HI) for i in range(6))
        o += '<circle cx="%g" cy="%g" r="5" fill="#FFF3D0"/>' % (fx, fy)
    else:             # daisy
        for i in range(10):
            o += leaf(fx, fy, 32, i * 36 - 90, fc if i % 2 else "#FFFBF0", .3).replace("/>", ' stroke="#A8925E" stroke-width="1.300"/>')
        o += '<circle cx="%g" cy="%g" r="10" fill="%s" stroke="%s" stroke-width="1.800"/>' % (fx, fy, BRASS, BRASS_LO)
    o += fist(fx, 238, m, "url(#gd)")
    return o


def king(k, s):
    m, a, dp, hr, hl = ROBES[k]
    cx = 184
    o = ""
    px = 292
    # sword for the pointed suits' elder pair, axe for diamonds, sceptre for clubs
    if s in "sh":
        o += P("M%g 34L%g 52V200H%gV52Z" % (px, px + 11, px - 11), "url(#st)", 'stroke="#5F7177" stroke-width="1.500"')
        o += S("M%g 62V190" % px, "#6F8288", 2)
    elif s == "d":
        o += P("M%g 40H%gV300H%gZ" % (px - 5, px + 5, px - 5), "#7A4B25") + P("M%g 40H%gV300H%gZ" % (px + 1, px + 5, px + 1), "#5A351A")
        for sd in (-1, 1):
            q = lambda v: px + sd * v
            o += P("M%g 66C%g 62 %g 54 %g 44C%g 66 %g 94 %g 116C%g 106 %g 98 %g 94Z" % (
                q(4), q(14), q(22), q(28), q(38), q(38), q(28), q(22), q(14), q(4)), "url(#st)", 'stroke="#5F7177" stroke-width="1.500"')
        o += P("M%g 58H%gV102H%gZ" % (px - 7, px + 7, px - 7), "url(#gd)", 'stroke="%s" stroke-width="1.500"' % dp)
        o += P("M%g 34L%g 58H%gZ" % (px, px + 6, px - 6), "url(#gd)")
    else:
        o += P("M%g 104H%gV300H%gZ" % (px - 5, px + 5, px - 5), "url(#gd)", 'stroke="%s" stroke-width="1.500"' % dp)
        for y in (128, 164):
            o += '<rect x="%g" y="%g" width="18" height="8" rx="4" fill="url(#gd)" stroke="%s" stroke-width="1.500"/>' % (px - 9, y, dp)
        o += '<circle cx="%g" cy="84" r="22" fill="%s" stroke="%s" stroke-width="2"/>' % (px, m, dp)
        o += P("M%g 72C%g 68 %g 68 %g 74" % (px - 14, px - 10, px - 5, px - 2), "none", 'stroke="#FFF6DF" stroke-width="3" stroke-linecap="round" opacity=".6"')
        o += S("M%g 86C%g 94 %g 94 %g 86M%g 62V106" % (px - 22, px - 10, px + 10, px + 22, px), "url(#gd)", 5)
        o += P("M%g 36h7v8h7v7h-7v9h-7v-9h-7v-7h7Z" % (px - 3.5), "#FBE3A6", 'stroke="%s" stroke-width="1.600"' % dp)
    # hair and robe
    o += P("M%g 90C%g 92 %g 130 %g 168C%g 192 %g 196 %g 186L%g 186C%g 196 %g 192 %g 168C%g 130 %g 92 %g 90Z" % (
        cx, cx - 54, cx - 54, cx - 58, cx - 58, cx - 40, cx - 26, cx + 26, cx + 40, cx + 58, cx + 58, cx + 54, cx + 54, cx), "url(#hr)")
    body = "M%g 184C%g 200 %g 198 %g 204C70 212 42 238 30 300H334C332 244 300 214 %g 204C%g 198 %g 200 %g 184Z" % (
        cx - 18, cx - 22, cx - 44, cx - 68, cx + 68, cx + 44, cx + 22, cx + 18)
    o += P(body, "url(#rb)") + '<clipPath id="kb"><path d="%s"/></clipPath>' % body
    o += '<g clip-path="url(#kb)">' + P("M0 180H360V310H0Z", "url(#br)", 'opacity=".85"') + P(
        "M%g 180H%gV310H%gZ" % (cx - 24, cx + 24, cx - 24), a) + S("M%g 180V310M%g 180V310" % (cx - 24, cx + 24), dp, 2.4)
    for y in (240, 266, 292):
        o += suit(s, cx, y, 17, m)
    o += "</g>"
    # ermine
    er = "M%g 184C%g 196 %g 194 %g 198C%g 206 %g 214 %g 226C%g 236 %g 244 %g 238C%g 224 %g 216 %g 218C%g 216 %g 224 %g 238C%g 244 %g 236 %g 226C%g 214 %g 206 %g 198C%g 194 %g 196 %g 184Z" % (
        cx - 20, cx - 28, cx - 48, cx - 66, cx - 84, cx - 96, cx - 98, cx - 98, cx - 84, cx - 76, cx - 62, cx - 40, cx, cx + 40, cx + 62, cx + 76,
        cx + 84, cx + 98, cx + 98, cx + 96, cx + 84, cx + 66, cx + 48, cx + 28, cx + 20)
    o += P(er, "#FFFAEE", 'stroke="#C9B68F" stroke-width="2"')
    for dx, y in ((-84, 222), (-64, 210), (-46, 206), (46, 206), (64, 210), (84, 222), (-30, 212), (30, 212)):
        o += P("M%g %gl-3.500 9l3.500 3l3.500 -3Z" % (cx + dx, y - 5), INK)
    o += face(cx, "k", hr)
    # beard, moustache
    beard = "M%g 132C%g 150 %g 160 %g 172C%g 190 %g 204 %g 208C%g 204 %g 220 %g 226C%g 220 %g 204 %g 208C%g 204 %g 190 %g 172C%g 160 %g 150 %g 132C%g 146 %g 152 %g 153C%g 150 %g 150 %g 153C%g 152 %g 146 %g 132Z" % (
        cx - 43, cx - 46, cx - 46, cx - 44, cx - 44, cx - 32, cx - 20, cx - 14, cx - 6, cx, cx + 6, cx + 14, cx + 20, cx + 32, cx + 44, cx + 44,
        cx + 46, cx + 46, cx + 43, cx + 36, cx + 28, cx + 18, cx + 8, cx - 8, cx - 18, cx - 28, cx - 36, cx - 43)
    o += P(beard, "url(#hr)", 'stroke="%s" stroke-width="1.600"' % dark(hr, .3))
    for dx in (-30, -16, 16, 30):
        o += S("M%g 172C%g 184 %g 192 %g %g" % (cx + dx, cx + dx * .96, cx + dx * .8, cx + dx * .66, 204 if abs(dx) > 20 else 210), light(hl, .15), 2.2, 'opacity=".7"')
    o += S("M%g 178V212" % cx, light(hl, .15), 2.2, 'opacity=".7"')
    o += P("M%g 164C%g 170 %g 170 %g 164C%g 176 %g 176 %g 164Z" % (cx - 9, cx - 4, cx + 4, cx + 9, cx + 5, cx - 5, cx - 9), "#A2473A")
    for sd in (-1, 1):
        q = lambda v: cx + sd * v
        o += P("M%g 154C%g 150 %g 152 %g 160C%g 166 %g 166 %g 158C%g 172 %g 176 %g 167C%g 164 %g 160 %g 158Z" % (
            q(0), q(10), q(18), q(24), q(30), q(36), q(39), q(38), q(24), q(14), q(8), q(4), q(0)), light(hl, .1), 'stroke="%s" stroke-width="1.400"' % dark(hr, .2))
    # crown
    o += P("M%g 60C%g 44 %g 44 %g 60Z" % (cx - 30, cx - 18, cx + 18, cx + 30), m)
    o += P("M%g 100L%g 50L%g 72L%g 44L%g 68L%g 40L%g 68L%g 44L%g 72L%g 50L%g 100C%g 92 %g 92 %g 100Z" % (
        cx - 44, cx - 52, cx - 34, cx - 27, cx - 12, cx, cx + 12, cx + 27, cx + 34, cx + 52, cx + 44, cx + 18, cx - 18, cx - 44),
        "url(#gd)", 'stroke="%s" stroke-width="2.200" stroke-linejoin="round"' % dp)
    for dx, y in ((-52, 48), (-27, 42), (27, 42), (52, 48)):
        o += '<circle cx="%g" cy="%g" r="4.600" fill="%s" stroke="%s" stroke-width="1.800"/>' % (cx + dx, y, m, dp)
    o += P("M%g 28h7v6h6v7h-6v6h-7v-6h-6v-7h6Z" % (cx - 3.5), "#FBE3A6", 'stroke="%s" stroke-width="1.800"' % dp)
    o += S("M%g 92C%g 84 %g 84 %g 92" % (cx - 44, cx - 18, cx + 18, cx + 44), dp, 1.8)
    for dx in (-28, 0, 28):
        o += P("M%g 70l6 8l-6 8l-6 -8Z" % (cx + dx), m if dx else "#FFF6DF", 'stroke="#FFF6DF" stroke-width="1.200"')
    # guard, grip
    o += fist(px, 238, m, "url(#gd)")
    if s in "sh":
        o += P("M%g 196C%g 190 %g 196 %g 190V204C%g 210 %g 204 %g 210C%g 204 %g 210 %g 204V190C%g 196 %g 190 %g 196Z" % (
            px, px + 12, px + 20, px + 32, px + 20, px + 12, px, px - 12, px - 20, px - 32, px - 20, px - 12, px), "url(#gd)",
            'stroke="%s" stroke-width="1.800" stroke-linejoin="round"' % dp)
    return o


def ripple(off, phase, amp=2.3, wl=31):
    """A wavy line that follows the river band, `off` px from its middle."""
    seg = [((26, 216), (96, 216), (128, 236), (180, 252)), ((180, 252), (232, 268), (264, 288), (334, 288))]
    pts, dist, last = [], 0, None
    for p0, p1, p2, p3 in seg:
        for i in range(61):
            t = i / 60
            u = 1 - t
            x, y = (u**3 * p0[j] + 3 * u * u * t * p1[j] + 3 * u * t * t * p2[j] + t**3 * p3[j] for j in (0, 1))
            dx, dy = (3 * u * u * (p1[j] - p0[j]) + 6 * u * t * (p2[j] - p1[j]) + 3 * t * t * (p3[j] - p2[j]) for j in (0, 1))
            n = math.hypot(dx, dy) or 1
            dist += math.hypot(x - last[0], y - last[1]) if last else 0
            last = (x, y)
            o = off + amp * math.sin(dist / wl * 2 * math.pi + phase)
            pts.append((x - dy / n * o, y + dx / n * o))
    return "M" + "L".join("%.1f %.1f" % p for p in pts)


def court(rank, s, k):
    m, a, dp, hr, hl = ROBES[k]
    d = defs_court(k)
    d += ('<pattern id="jst" width="26" height="26" patternUnits="userSpaceOnUse" patternTransform="rotate(-38)">'
          '<path d="M0 0H11V26H0Z" fill="%s"/></pattern>' % m)
    d += '<clipPath id="fr"><path d="%s"/></clipPath>' % FR
    d += '<clipPath id="top"><path d="%sV0H0Z"/></clipPath>' % WAVE.replace("M26", "M0 216L26").replace("334 288", "334 288H360")
    # pale panel with rays behind the head
    bg = P("M0 0H360V504H0Z", "#EADBB8")
    rays = "".join("M184 132L%.1f %.1fL%.1f %.1fZ" % (
        184 + 420 * math.cos(math.radians(t)), 132 + 420 * math.sin(math.radians(t)),
        184 + 420 * math.cos(math.radians(t + 6)), 132 + 420 * math.sin(math.radians(t + 6))) for t in range(-201, 30, 12))
    fig = bg + P(rays, "#F3E8CD") + {"j": jack, "q": queen, "k": king}[rank](k, s)
    fig = '<g clip-path="url(#top)">%s</g>' % fig
    b = '<g id="half">%s</g>' % fig
    b = '<g clip-path="url(#fr)">%s<use href="#half" transform="rotate(180 180 252)"/>' % b
    # the river between the two halves
    b += S(WAVE, dp, 30) + S(WAVE, BRASS_HI, 26) + S(WAVE, m, 20)
    for off, ph, op in ((-4.6, 0, .95), (0, 2.2, .5), (4.6, 4.2, .95)):
        b += S(ripple(off, ph), IVORY, 1.7, 'opacity="%g"' % op)
    b += "</g>"
    b += S(FR, BRASS, 4.5) + S(FR, dp, 1.4)
    return d, b


# ---------------------------------------------------------------- assembly
def card(rank, s, four=False):
    col = (SUIT_COL4 if four else SUIT_COL)[s]
    d = STOCK
    if rank == "a":
        dd, b = ace(s, col)
        d += dd
    elif rank in "jqk":
        dd, b = court(rank, s, s + ("4" if four else ""))
        d += dd
    else:
        b = number(rank, s, col)
    return svg(W, H, frame_stock() + b + index(rank, s, col), d)


# ---------------------------------------------------------------- backs
def rot4(b):
    return b + '<g transform="rotate(180 180 252)">%s</g>' % b


def back(name):
    d = STOCK
    pal = {"river": ("#124F4A", "#0A2F2E", "#1F7268"), "garnet": ("#7E2036", "#4A0F20", "#A83550"),
           "midnight": ("#1B2C52", "#0D1730", "#34508A"), "brass": ("#C08F3A", "#8C5F20", "#E3BC6A")}[name]
    base, low, hi = pal
    line = "#3A2A10" if name == "brass" else BRASS
    line2 = "#FBE7B4" if name == "brass" else BRASS_HI
    d += rad("bg", [(0, mix(base, hi, .55)), (.6, base), (1, low)], .5, .5, .72)
    d += '<clipPath id="in"><rect x="38" y="38" width="284" height="428" rx="8"/></clipPath>'
    b = frame_stock() + '<rect x="15" y="15" width="330" height="474" rx="15" fill="url(#bg)"/>'
    p = ""
    if name == "river":
        # overlapping ripples, mirrored about the middle
        for row in range(0, 14):
            y = 252 - row * 18
            for c in range(-1, 9):
                x = c * 42 + (21 if row % 2 else 0) + 12
                p = p + "".join('<circle cx="%g" cy="%g" r="%g" fill="%s" stroke="%s" stroke-width="%g"/>' % (
                    x, y, r, base if i == 0 else "none", BRASS if i == 0 else hi, 1.8 if i == 0 else 1.6) for i, r in enumerate((21, 14.5, 8)))
        p = '<g clip-path="url(#up)">%s</g>' % p
        d += '<clipPath id="up"><rect x="0" y="0" width="360" height="252"/></clipPath>'
        p = rot4(p)
    elif name == "garnet":
        d += ('<pattern id="pt" width="42" height="42" patternUnits="userSpaceOnUse" x="180" y="252">'
              '<path d="M0 0L42 42M42 0L0 42" stroke="%s" stroke-width="2"/>'
              '<path d="M21 6L36 21L21 36L6 21ZM0 -15L15 0L0 15L-15 0ZM42 -15L57 0L42 15L27 0ZM0 27L15 42L0 57L-15 42ZM42 27L57 42L42 57L27 42Z" '
              'fill="none" stroke="%s" stroke-width="1.400"/>'
              '<path d="M21 14C22 18 24 20 28 21C24 22 22 24 21 28C20 24 18 22 14 21C18 20 20 18 21 14Z" fill="%s"/>'
              '<path d="M0 -7C1 -3 3 -1 7 0C3 1 1 3 0 7C-1 3 -3 1 -7 0C-3 -1 -1 -3 0 -7ZM42 -7C43 -3 45 -1 49 0C45 1 43 3 42 7C41 3 39 1 35 0C39 -1 41 -3 42 -7Z'
              'M0 35C1 39 3 41 7 42C3 43 1 45 0 49C-1 45 -3 43 -7 42C-3 41 -1 39 0 35ZM42 35C43 39 45 41 49 42C45 43 43 45 42 49C41 45 39 43 35 42C39 41 41 39 42 35Z" fill="%s"/>'
              '</pattern>' % (hi, BRASS, BRASS_HI, BRASS_HI))
        p = '<rect x="0" y="0" width="360" height="504" fill="url(#pt)"/>'
    elif name == "midnight":
        # deco fans rising from both ends
        ray = ""
        for i in range(48):
            t = math.radians(i * 7.5)
            r0 = 78 if i % 2 else 100
            ray += "M%.1f %.1fL%.1f %.1f" % (180 + r0 * math.cos(t), 252 + r0 * math.sin(t), 180 + 330 * math.cos(t), 252 + 330 * math.sin(t))
        p = S(ray, BRASS, 1.8)
        wedge = "".join("M180 252L%.1f %.1fL%.1f %.1fZ" % (
            180 + 340 * math.cos(math.radians(i * 15)), 252 + 340 * math.sin(math.radians(i * 15)),
            180 + 340 * math.cos(math.radians(i * 15 + 7.5)), 252 + 340 * math.sin(math.radians(i * 15 + 7.5))) for i in range(24))
        p = P(wedge, hi, 'opacity=".35"') + p
        for r in (120, 162, 206):
            p += '<circle cx="180" cy="252" r="%g" fill="none" stroke="%s" stroke-width="%g"/>' % (r, BRASS_HI if r == 162 else BRASS, 3 if r == 162 else 1.6)
        for i in range(24):
            t = math.radians(i * 15 + 3.75)
            for r, z in ((141, 7), (184, 9), (232, 11)):
                x, y = 180 + r * math.cos(t), 252 + r * math.sin(t)
                p += P("M0 %gC%g %g %g %g %g 0C%g %g %g %g 0 %gC%g %g %g %g %g 0C%g %g %g %g 0 %gZ" % (
                    -z, z * .15, -z * .15, z * .15, -z * .15, z, z * .15, z * .15, z * .15, z * .15, z, -z * .15, z * .15, -z * .15, z * .15, -z,
                    -z * .15, -z * .15, -z * .15, -z * .15, -z), BRASS_HI, 'transform="translate(%.1f %.1f) rotate(%.1f)"' % (x, y, i * 15 + 3.75))
    else:
        # interlocked hexagons in ink on brass
        s3 = math.sqrt(3)
        a = 24
        hexes = ""
        for q in range(-9, 10):
            for r in range(-12, 13):
                x = 180 + a * 1.5 * q
                y = 252 + a * s3 * (r + (q % 2) / 2)
                if -40 < x < 400 and -40 < y < 540:
                    for rr, w, c in ((a, 2.6, line), (a * .66, 1.6, line2)):
                        hexes += '<path d="M%sZ" fill="none" stroke="%s" stroke-width="%g"/>' % (
                            "L".join("%.1f %.1f" % (x + rr * math.cos(math.radians(60 * i)), y + rr * math.sin(math.radians(60 * i))) for i in range(6)), c, w)
                    hexes += suit("shdc"[(q + r * 2) % 4], x, y, 15, line)
        p = hexes
    b += '<g clip-path="url(#in)">%s</g>' % p
    # borders
    b += '<rect x="22" y="22" width="316" height="460" rx="11" fill="none" stroke="%s" stroke-width="2.500"/>' % line2
    b += '<rect x="30" y="30" width="300" height="444" rx="8" fill="none" stroke="%s" stroke-width="13"/>' % (low if name != "brass" else "#2B2010")
    b += '<rect x="38" y="38" width="284" height="428" rx="5" fill="none" stroke="%s" stroke-width="2.500"/>' % line2
    dots = ""
    for i in range(1, 14):
        dots += '<circle cx="%g" cy="30" r="2.600"/><circle cx="%g" cy="474" r="2.600"/>' % (30 + i * 300 / 14, 30 + i * 300 / 14)
    for i in range(1, 20):
        dots += '<circle cx="30" cy="%g" r="2.600"/><circle cx="330" cy="%g" r="2.600"/>' % (30 + i * 444 / 20, 30 + i * 444 / 20)
    b += '<g fill="%s">%s</g>' % (line2, dots)
    for x, y in ((30, 30), (330, 30), (30, 474), (330, 474)):
        b += suit("d", x, y, 23, line2)
    # medallion
    med = "#0D1A1F" if name != "brass" else "#1D1509"
    pts = "M" + "L".join("%.2f %.2f" % (180 + (80 + 5.5 * math.cos(i / 240 * 2 * math.pi * 16)) * math.cos(i / 240 * 2 * math.pi),
                                       252 + (80 + 5.5 * math.cos(i / 240 * 2 * math.pi * 16)) * math.sin(i / 240 * 2 * math.pi)) for i in range(240)) + "Z"
    b += P(pts, med, 'stroke="%s" stroke-width="3.500"' % line2)
    b += '<circle cx="180" cy="252" r="68" fill="none" stroke="%s" stroke-width="2"/>' % BRASS
    dm, mk = mark(180, 251, 100, "bk")
    return svg(W, H, b + mk, d + dm)


def main(what):
    out = {}
    if "faces" in what:
        for s in "shdc":
            for r in RANKS:
                out["standard/" + r + s] = (card(r, s), W, H)
        for s in "dc":
            for r in RANKS:
                out["four_color/" + r + s] = (card(r, s, True), W, H)
    if "backs" in what:
        for n in ("river", "garnet", "midnight", "brass"):
            out["backs/" + n] = (back(n), W, H)
    ims, tot = render(out, "cards", 2, "cards"), 0
    for n, im in ims.items():
        tot += webp(im, ASSETS / "cards" / (n + ".webp"), 86)
    print("cards: %d files, %.0f KB" % (len(ims), tot / 1024))
    return ims


if __name__ == "__main__":
    main(sys.argv[1:] or ["faces", "backs"])
