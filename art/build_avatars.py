"""Eighteen character portraits, one illustration style.

Usage: python3 art/build_avatars.py [ids...]
"""
import sys

from vrlib import *

CX = 160


def el(cx, cy, rx, ry=None, rot=0):
    """Ellipse as path data."""
    ry = rx if ry is None else ry
    c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    a = (cx - rx * c, cy - rx * s)
    b = (cx + rx * c, cy + rx * s)
    return "M%.1f %.1fA%g %g %g 1 1 %.1f %.1fA%g %g %g 1 1 %.1f %.1fZ" % (a + (rx, ry, rot) + b + (rx, ry, rot) + a)


def sym(y0, segs, x0=0, cx=CX):
    """Closed left/right symmetric outline. segs are cubic segments of the right half, x measured from cx."""
    pts = [(x0, y0)]
    r = "M%.1f %.1f" % (cx + x0, y0)
    for s in segs:
        r += "C%.1f %.1f %.1f %.1f %.1f %.1f" % (cx + s[0], s[1], cx + s[2], s[3], cx + s[4], s[5])
        pts += [(s[0], s[1]), (s[2], s[3]), (s[4], s[5])]
    q = [(cx - x, y) for x, y in reversed(pts)]
    r += "L%.1f %.1f" % q[0]
    for i in range(1, len(q), 3):
        r += "C%.1f %.1f %.1f %.1f %.1f %.1f" % (q[i] + q[i + 1] + q[i + 2])
    return r + "Z"


def flip(d_or_b):
    return '<g transform="translate(320 0) scale(-1 1)">%s</g>' % d_or_b


class Av:
    def __init__(self, bg, motif="s", glow=.32):
        self.n = 0
        self.b = ""
        self.d = '<filter id="b4" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter>'
        self.d += '<filter id="b9" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="9"/></filter>'
        self.d += rad("bg", [(0, light(bg, glow)), (.62, bg), (1, dark(bg, .34))], .5, .42, .68)
        self.bg = P("M0 0H320V320H0Z", "url(#bg)")
        self.bg += suit(motif, 160, 150, 300, light(bg, .5), 0, 'opacity=".10"')

    def id(self):
        self.n += 1
        return "i%d" % self.n

    def p(self, d, fill, extra=""):
        self.b += P(d, fill, extra)
        return self

    def line(self, d, col, w, extra=""):
        self.b += S(d, col, w, extra)
        return self

    def sh(self, d, col, k=.2, dx=-9, dy=-8, shade=None, inner=""):
        """Shape with a crescent of shade on the side away from the lamp. inner is clipped to the shape."""
        i = self.id()
        self.d += '<clipPath id="%s"><path d="%s"/></clipPath>' % (i, d)
        self.b += P(d, shade or dark(col, k)) + '<g clip-path="url(#%s)">%s%s</g>' % (
            i, P(d, col, 'transform="translate(%g %g)"' % (dx, dy)), inner)
        return self

    def within(self, d, inner):
        i = self.id()
        self.d += '<clipPath id="%s"><path d="%s"/></clipPath>' % (i, d)
        self.b += '<g clip-path="url(#%s)">%s</g>' % (i, inner)
        return self

    def soft(self, d, col, op=.35, big=False, clip=None):
        s = P(d, col, 'opacity="%g" filter="url(#%s)"' % (op, "b9" if big else "b4"))
        if clip:
            return self.within(clip, s)
        self.b += s
        return self

    def raw(self, s):
        self.b += s
        return self

    def eye(self, x, y, rx, ry=None, iris="#3A2A1C", look=(0, 0), lid=0., lidcol="#888888", tilt=0., pupil=.5, ir=.72,
            low=0., white="#FFFDF6", rim=None, slit=False, line="#1A1512", lw=3.4):
        """lid: how far the upper lid comes down (0 to 1); tilt: degrees, positive lowers the inner corner on the right eye."""
        ry = ry or rx
        i = self.id()
        d = el(x, y, rx, ry)
        self.d += '<clipPath id="%s"><path d="%s"/></clipPath>' % (i, d)
        if rim:
            self.b += P(el(x, y, rx + 3.2, ry + 3.2), rim)
        ix, iy = x + look[0] * rx, y + look[1] * ry
        q = rx * ir
        s = P(d, white) + P(el(x, y - ry * .75, rx * 1.3, ry * .55), "#B9C2C4", 'opacity=".45"')
        s += P(el(ix, iy, q), dark(iris, .35)) + P(el(ix, iy + q * .1, q * .86), iris) + P(el(ix, iy + q * .38, q * .55, q * .42), light(iris, .35), 'opacity=".7"')
        s += P(el(ix, iy, q * pupil * (.42 if slit else 1), q * pupil * (1.5 if slit else 1)), "#120D0B")
        s += P(el(ix - q * .34, iy - q * .38, q * .27), "#FFFFFF") + P(el(ix + q * .34, iy + q * .36, q * .12), "#FFFFFF", 'opacity=".85"')
        if lid:
            yl = y - ry + 2 * ry * lid
            s += ('<g transform="rotate(%g %g %g)"><path d="M%g %gH%gV%gH%gZ" fill="%s"/><path d="M%g %gH%g" stroke="%s" stroke-width="%g"/></g>'
                  % (tilt, x, yl, x - 3 * rx, y - 4 * ry, x + 3 * rx, yl, x - 3 * rx, lidcol, x - 3 * rx, yl, x + 3 * rx, line, lw))
        if low:
            yl = y + ry - 2 * ry * low
            s += P("M%g %gQ%g %g %g %gV%gH%gZ" % (x - rx * 1.2, yl + 4, x, yl - 4, x + rx * 1.2, yl + 4, y + 2 * ry, x - rx * 1.2), lidcol)
        self.b += '<g clip-path="url(#%s)">%s</g>' % (i, s)
        return self

    def out(self, backdrop=True):
        return svg(320, 320, (self.bg if backdrop else "") + self.b, self.d)


# ---------------------------------------------------------------- wardrobe
SHOULDERS = sym(236, [(34, 238, 60, 246, 86, 258), (118, 272, 132, 296, 136, 330)], 20)


def suitcoat(a, coat, shirt=IVORY, vest=None, d=SHOULDERS, lapel=None):
    a.sh(d, coat, .28)
    a.p("M126 236L160 334L194 236Z", shirt).p("M160 236L194 236L160 334Z", dark(shirt, .14))
    if vest:
        a.p("M118 258L160 322L202 258L214 330H106Z", vest).p("M160 322L202 258L214 330H160Z", dark(vest, .18))
        for y in (311,):
            a.p(el(160, y + 1, 3.4), BRASS_HI)
    lp = lapel or light(coat, .13)
    a.p("M124 234L100 252L112 272L104 278L152 332L160 326Z", lp).p("M196 234L220 252L208 272L216 278L168 332L160 326Z", dark(lp, .12))


def bow(a, y, col, w=34, h=17, cx=CX):
    dk = dark(col, .28)
    for sd in (-1, 1):
        q = lambda v: cx + sd * v
        a.sh("M%g %gC%g %g %g %g %g %gC%g %g %g %g %g %gC%g %g %g %g %g %gZ" % (
            q(3), y, q(w * .4), y - h * .5, q(w * .8), y - h * 1.15, q(w), y - h, q(w * 1.1), y - h * .4, q(w * 1.1), y + h * .4,
            q(w), y + h, q(w * .8), y + h * 1.15, q(w * .4), y + h * .5, q(3), y), col, .26, -4, -5)
        a.line("M%g %gL%g %g" % (q(9), y - 1, q(w * .62), y - h * .28), dk, 2.4)
    a.sh("M%g %gC%g %g %g %g %g %gV%gC%g %g %g %g %g %gZ" % (
        cx - 8, y - 9, cx - 4, y - 12, cx + 4, y - 12, cx + 8, y - 9, y + 9, cx + 4, y + 12, cx - 4, y + 12, cx - 8, y + 9), light(col, .1), .25, -3, -3)


def visor(a, y, col, w=78):
    """Dealer's eyeshade."""
    a.sh(sym(y - 26, [(w * .5, y - 27, w * .9, y - 18, w, y - 2), (w * 1.02, y + 6, w * 1.0, y + 10, w * .98, y + 14),
                      (w * .7, y - 4, w * .3, y - 8, 0, y - 8)]), INK, .3, -5, -3)
    brim = sym(y - 8, [(w * .4, y - 8, w * .8, y - 2, w * 1.0, y + 12), (w * 1.22, y + 26, w * 1.2, y + 36, w * 1.08, y + 38),
                       (w * .8, y + 22, w * .4, y + 17, 0, y + 17)])
    a.p(brim, col, 'opacity=".94"').within(brim, P(el(CX - 40, y + 2, 60, 10, -8), "#FFFFFF", 'opacity=".28"') + P(
        sym(y + 11, [(w * .4, y + 11, w * .8, y + 16, w * 1.2, y + 34), (w, y + 60, w, y + 60, 0, y + 60)]), dark(col, .35), 'opacity=".5"'))
    a.p(suit("s", 0, 0, 1, "none")[0:0] or el(CX, y - 17, 1), BRASS)
    a.raw(suit("s", CX, y - 16, 14, BRASS_HI))


def bg_cards(a):
    return a


# ---------------------------------------------------------------- the bots
def finn():
    a = Av("#2E8FB3", "h")
    O, OL, OD = "#F28A2E", "#FBC25E", "#D9621C"
    for x, y, r in ((46, 92, 9), (62, 62, 5), (276, 108, 7), (262, 74, 11), (282, 52, 4.5), (36, 132, 4.5)):
        a.p(el(x, y, r), "#FFFFFF", 'opacity=".22"').p(el(x - r * .3, y - r * .3, r * .28), "#FFFFFF", 'opacity=".8"')
    # tail and side fins
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 214C%g 196 %g 196 %g 214C%g 224 %g 232 %g 244C%g 250 %g 264 %g 276C%g 280 %g 268 %g 250Z" % (
            q(68), q(98), q(124), q(142), q(136), q(136), q(140), q(130), q(124), q(116), q(98), q(80), q(62)), OL, .24)
        for k in (0, 1, 2):
            a.line("M%g %gL%g %g" % (q(82 + k * 2), 222 + k * 12, q(122 - k * 6), 214 + k * 22), OD, 3, 'opacity=".55"')
    a.sh(sym(66, [(60, 64, 106, 104, 108, 164), (110, 224, 74, 282, 0, 284)]), O, .2, -12, -10, OD)
    a.p(sym(186, [(50, 186, 84, 200, 88, 214), (72, 262, 40, 282, 0, 282)]), OL)
    a.p(sym(252, [(30, 252, 50, 246, 62, 240), (44, 270, 24, 281, 0, 281)]), dark(OL, .1), 'opacity=".6"')
    for x, y in ((84, 128), (72, 150), (236, 128), (248, 150), (100, 108), (220, 108)):
        a.line("M%g %ga9 9 0 0 0 16 0" % (x - 8, y), OD, 3, 'opacity=".5"')
    # googly eyes
    for sd in (-1, 1):
        x = 160 + sd * 52
        a.sh(el(x, 148, 41), light(O, .12), .22, -5, -5, OD)
        a.eye(x, 146, 33, 33, "#2B6C8F", (-sd * .16, .02), 0, pupil=.6, ir=.66)
    # delighted open mouth
    m = sym(198, [(18, 201, 34, 198, 42, 192), (44, 220, 26, 244, 0, 244)])
    a.p(m, "#8E2B2B").within(m, P(el(160, 246, 26, 17), "#F07A6A") + P(sym(190, [(20, 194, 34, 192, 46, 184), (30, 208, 14, 210, 0, 210)]), "#FFFBEF"))
    a.line("M114 190C128 200 146 202 160 202S192 200 206 190", OD, 5)
    a.p(el(100, 204, 12, 8), "#F0603A", 'opacity=".45"').p(el(220, 204, 12, 8), "#F0603A", 'opacity=".45"')
    # straw boater
    a.soft(sym(92, [(40, 92, 64, 98, 74, 108), (50, 116, 24, 116, 0, 116)]), "#7A2E08", .4)
    a.sh("M116 88L122 44C132 36 188 36 198 44L204 88Z", "#F1D48C", .16, -8, -4)
    a.p("M117.500 80L119.700 62C140 56 180 56 200.300 62L202.500 80C180 74 140 74 117.500 80Z", GARNET)
    a.p("M118.500 73.500L119 68C140 62 180 62 201 68L201.500 73.500C180 67 140 67 118.500 73.500Z", IVORY)
    a.sh(sym(74, [(30, 74, 74, 80, 84, 90), (86, 98, 60, 96, 0, 94)]), "#F5DC9A", .18, -4, -5)
    return a


def tilly():
    a = Av("#C98672", "d")
    G, GL, GD = "#8FA25E", "#BCC58A", "#66783D"
    # shell
    sh = sym(74, [(70, 74, 128, 130, 138, 226), (142, 270, 140, 300, 140, 330)])
    a.sh(sh, "#7A5A34", .3, -10, -8)
    # rim of small scutes round one big plate
    rim = sym(98, [(58, 98, 108, 142, 118, 232), (122, 270, 120, 300, 120, 330)])
    a.within(sh, "".join(S("M160 236L%.1f %.1f" % (160 + 210 * math.cos(math.radians(t)), 236 + 210 * math.sin(math.radians(t))), "#4E3519", 5)
                         for t in range(-200, 30, 20)))
    a.sh(rim, "#8F6C3F", .26, -8, -6)
    a.within(rim, S("M160 90V240M160 130L96 158L78 230M160 130L224 158L242 230M96 158L60 140M224 158L260 140M78 230H20M242 230H300", "#5E421F", 6)
             + P("M58 190C64 160 76 146 90 138L84 152C74 164 68 180 66 196Z", "#C49A5E", 'opacity=".6"'))
    a.line(rim, "#5E421F", 4)
    # neck and knitted shawl
    a.sh("M124 180C122 220 116 246 108 262H212C204 246 198 220 196 180Z", G, .24, -8, 0, GD)
    for y in (222, 234, 246):
        a.line("M%g %gC142 %g 178 %g %g %g" % (126 - (y - 222) * .3, y, y + 9, y + 9, 194 + (y - 222) * .3, y), GD, 3.4, 'opacity=".75"')
    a.sh(sym(250, [(30, 268, 58, 250, 78, 246), (112, 262, 130, 296, 134, 334)], 0), "#33676B", .26)
    knit = "".join(S("M%g %gl8 8l8 -8" % (x, y), "#5C9295", 3) for y in range(262, 330, 15) for x in range(18, 300, 22))
    a.within(sym(250, [(30, 268, 58, 250, 78, 246), (112, 262, 130, 296, 134, 334)], 0), knit)
    a.p(el(160, 280, 15), BRASS_LO).p(el(159, 279, 13), BRASS).p(el(160, 280, 8), "#F6EFDF").p(el(157, 277, 2.5), "#FFFFFF")
    # head: broad, blunt, a little beak
    hd = sym(78, [(48, 78, 82, 104, 84, 146), (86, 188, 56, 216, 0, 216)])
    a.sh(hd, G, .2, -11, -9, GD)
    a.within(hd, P(sym(172, [(34, 162, 62, 168, 90, 158), (90, 230, 40, 230, 0, 230)]), GL) + P(el(214, 200, 40, 30), GD, 'opacity=".28"'))
    for x, y, r in ((108, 110, 6), (122, 98, 4), (96, 126, 4), (212, 108, 6), (198, 97, 4), (224, 126, 4)):
        a.p(el(x, y, r, r * .8), GD, 'opacity=".5"')
    # mouth: cautious straight beak
    a.line("M112 186C122 192 134 188 145 190C152 191 156 194 160 194C164 194 168 191 175 190C186 188 198 192 208 186", "#59442A", 4.6)
    a.line("M152 172l-1 5M168 172l1 5", "#59442A", 4)
    a.line("M106 194l-7 7M214 194l7 7", GD, 3.4)
    # wary eyes, looking sideways
    for sd in (-1, 1):
        x = 160 + sd * 34
        a.p(el(x, 142, 27, 26), GD, 'opacity=".55"')
        a.eye(x, 142, 22, 21, "#6B4A22", (.3, .1), .36, G, sd * 10, low=.12, pupil=.58, ir=.62)
        a.line("M%g 170C%g 175 %g 175 %g 170" % (x - 15, x - 6, x + 6, x + 15), GD, 3)
        a.line("M%g 112C%g 106 %g 108 %g 118" % (160 + sd * 18, 160 + sd * 30, 160 + sd * 46, 160 + sd * 56), GD, 5)
        # half moon spectacles
        a.line("M%g 150C%g 182 %g 182 %g 150Z" % (x - 26, x - 24, x + 24, x + 26), BRASS_HI, 4.4)
        a.p("M%g 152C%g 179 %g 179 %g 152Z" % (x - 24, x - 22, x + 22, x + 24), "#FFFFFF", 'opacity=".2"')
        a.line("M%g 150C%g 148 %g 144 %g 140" % (160 + sd * 60, 160 + sd * 68, 160 + sd * 76, 160 + sd * 82), BRASS, 3.6)
    a.line("M152 151C156 146 164 146 168 151", BRASS_HI, 4.4)
    # cloche hat with a flower
    a.soft(sym(100, [(44, 100, 74, 108, 84, 128), (50, 122, 20, 116, 0, 116)]), "#2D3A14", .5, clip=hd)
    a.sh(sym(40, [(48, 40, 74, 64, 76, 100), (50, 94, 20, 92, 0, 92)]), "#8C3B4E", .26, -9, -7)
    a.sh(sym(84, [(40, 84, 74, 92, 92, 112), (88, 122, 80, 122, 76, 118), (50, 106, 20, 103, 0, 103)]), "#A44A5F", .26, -5, -5)
    a.p(sym(78, [(40, 78, 62, 84, 75, 92), (76, 96, 76, 98, 76, 101), (50, 92, 24, 88, 0, 88)]), BRASS_HI)
    for i in range(5):
        t = math.radians(i * 72 - 90)
        a.p(el(212 + 11 * math.cos(t), 84 + 11 * math.sin(t), 9.5), "#F7EBD0" if i % 2 else "#EADAB6")
    a.p(el(212, 84, 7), BRASS)
    return a


def biscuit():
    a = Av("#74B096", "c")
    F, FD, FL = "#E3BE8E", "#B98A56", "#FBEBD2"
    # one ear up, one folded
    a.sh("M112 104C84 70 74 20 92 8C116 0 138 50 142 96Z", F, .2, -8, -4, FD)
    a.p("M114 88C96 62 90 32 98 24C112 24 124 58 128 86Z", "#E9A48F")
    a.sh("M180 96C184 58 200 22 224 18C236 18 242 28 238 42C232 62 214 82 206 104Z", F, .2, -7, -4, FD)
    a.p("M190 88C194 62 206 38 222 32C222 52 208 72 200 92Z", "#E9A48F")
    a.sh("M226 14C254 18 282 44 288 84C290 98 278 102 268 92C250 78 232 62 214 34C214 22 218 14 226 14Z", light(F, .1), .22, -6, -6, FD)
    # body
    suitcoat(a, "#4C6A76", IVORY, None, lapel="#5F8190")
    hd = sym(78, [(50, 78, 84, 112, 88, 156), (92, 206, 62, 236, 0, 238)])
    a.soft(sym(212, [(50, 212, 70, 226, 70, 246), (40, 262, 20, 262, 0, 262)]), "#1B2B33", .45)
    a.sh(hd, F, .18, -11, -9, FD)
    a.within(hd, P(el(118, 200, 48, 36), FL) + P(el(202, 200, 48, 36), "#F3DDBB") + P(sym(76, [(16, 90, 18, 130, 16, 170), (10, 190, 6, 190, 0, 190)]), FL, 'opacity=".75"'))
    a.p(el(92, 194, 15, 10), "#EE8C74", 'opacity=".5"').p(el(228, 194, 15, 10), "#EE8C74", 'opacity=".5"')
    # startled eyes, tiny pupils
    for sd in (-1, 1):
        x = 160 + sd * 39
        a.eye(x, 146, 28, 32, "#5B3A20", (.0, .02), 0, pupil=.55, ir=.44, rim=FD)
        a.line("M%g %gC%g %g %g %g %g %g" % (160 + sd * 20, 96, 160 + sd * 32, 92, 160 + sd * 48, 96, 160 + sd * 58, 110), "#8A5D30", 6.5)
    # nose, wobbling mouth, teeth
    a.p("M148 180C154 175 166 175 172 180C172 189 164 193 160 195C156 193 148 189 148 180Z", "#D3695D")
    a.p(el(155, 181, 3.6, 2.2), "#FFFFFF", 'opacity=".6"')
    a.p("M147 208H173V222C173 228 161 228 160.500 222C160 228 147 228 147 222Z", "#FFFDF4", 'stroke="#C9A679" stroke-width="2"')
    a.line("M160 209V222", "#C9A679", 2)
    a.line("M160 195V203M124 212C130 202 136 214 143 206C148 200 154 209 160 204C166 209 172 200 177 206C184 214 190 202 196 212", "#7A4B2A", 4.6)
    for sd in (-1, 1):
        for y, e in ((196, 190), (206, 208)):
            a.line("M%g %gL%g %g" % (160 + sd * 62, y, 160 + sd * 104, e), "#FFF8E8", 2.4, 'opacity=".75"')
    # nerves
    a.sh("M246 112C254 124 260 132 260 141A13 13 0 0 1 234 141C234 132 240 124 246 112Z", "#A8DDF0", .22, -4, -4)
    a.p(el(242, 141, 3, 5), "#FFFFFF", 'opacity=".8"')
    bow(a, 256, GARNET, 46, 23)
    for x, y in ((128, 250), (134, 264), (120, 262), (192, 250), (186, 264), (200, 262)):
        a.p(el(x, y, 3), IVORY)
    return a


def rocco():
    a = Av("#D2A03C", "s")
    F, FD, FL, K = "#8F979C", "#646D73", "#EEF0EC", "#2C3136"
    suitcoat(a, "#5A3A2B", "#D9D3C0", "#2C5A57", lapel="#6E4A38")
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 116C%g 84 %g 50 %g 48C%g 50 %g 86 %g 120Z" % (q(46), q(54), q(78), q(98), q(114), q(108), q(94)), F, .24, -6, -4, FD)
        a.p("M%g 108C%g 86 %g 66 %g 64C%g 68 %g 90 %g 112Z" % (q(62), q(68), q(82), q(95), q(102), q(98), q(88)), K)
    hd = sym(82, [(50, 82, 82, 102, 92, 138), (98, 158, 112, 172, 122, 178), (108, 186, 104, 190, 110, 202), (92, 204, 84, 214, 76, 222), (46, 246, 22, 250, 0, 250)])
    a.soft(sym(216, [(50, 216, 74, 230, 70, 246), (40, 266, 20, 266, 0, 266)]), "#1B1210", .5)
    a.sh(hd, F, .2, -10, -8, FD)
    # white brows, black mask, white muzzle
    a.within(hd, P(sym(116, [(20, 104, 66, 98, 92, 142), (112, 170, 124, 180, 130, 180), (110, 240, 40, 262, 0, 262)]), FL)
             + P(sym(128, [(24, 118, 60, 116, 84, 144), (100, 162, 108, 172, 118, 178), (96, 196, 62, 196, 40, 186), (24, 180, 12, 168, 0, 168)]), K)
             + P(sym(80, [(10, 90, 14, 120, 10, 160)]), "#5E676D")
             + P(el(226, 226, 50, 30), "#B9C0C0", 'opacity=".5"'))
    a.sh(sym(164, [(24, 164, 44, 184, 46, 206), (46, 232, 22, 240, 0, 240)]), "#FBFAF4", .13, -6, -5)
    a.p(sym(172, [(14, 172, 21, 178, 20, 184), (16, 194, 6, 199, 0, 199)]), "#1C1F22").p(el(152, 179, 6, 3.4), "#FFFFFF", 'opacity=".55"')
    a.line("M160 198V208M126 206C136 218 150 218 160 208C174 222 196 216 206 194", "#23272A", 5)
    a.p("M184 214L189 226L196 210Z", "#FFFFFF", 'stroke="#23272A" stroke-width="1.600" stroke-linejoin="round"')
    # scheming eyes: one brow up
    a.eye(121, 152, 19, 19, "#B9782A", (.22, .0), .34, "#3D4449", 12, low=.12, pupil=.5, line="#0E1012")
    a.eye(199, 149, 20, 20, "#B9782A", (.2, .0), .2, "#3D4449", -6, low=.12, pupil=.5, line="#0E1012")
    a.line("M100 124C112 124 124 126 136 134", K, 6.5).line("M184 116C194 104 210 102 224 112", K, 6.5)
    # flat cap, tipped, with an ace tucked in
    a.soft("M66 108C100 92 200 84 252 108C220 118 120 122 66 108Z", "#111111", .5, clip=hd)
    a.raw('<g transform="rotate(14 222 44)"><rect x="204" y="14" width="42" height="58" rx="5" fill="#FBF5E6" stroke="#BBA67C" stroke-width="2"/>%s%s</g>'
          % (suit("s", 225, 44, 25, INK), P(COND.text("A", 212, 32, 17), INK)))
    a.sh("M70 98C60 62 100 32 154 32C212 32 254 58 254 92C254 98 250 102 244 100C190 84 120 86 82 104C76 106 72 104 70 98Z", "#76503A", .26, -8, -7)
    tw = "".join(S("M%g 20V120" % x, "#8E6549", 2.6, 'opacity=".8"') + S("M40 %gH270" % (x * .55 - 10), "#5C3B28", 2.2, 'opacity=".6"') for x in range(60, 270, 18))
    a.within("M70 98C60 62 100 32 154 32C212 32 254 58 254 92C254 98 250 102 244 100C190 84 120 86 82 104C76 106 72 104 70 98Z", tw)
    a.line("M156 34C120 42 96 66 88 98M156 34C196 44 220 62 230 92", "#4E3121", 2.8, 'opacity=".7"')
    a.p(el(156, 33, 8, 5), "#5C3B28")
    a.sh("M60 108C84 84 140 78 176 84C190 88 188 98 176 98C136 98 104 106 76 122C62 126 52 118 60 108Z", "#5F3F2C", .3, -4, -5)
    return a


def bruno():
    a = Av("#2F7359", "c")
    F, FD, FL = "#7A4E2E", "#54331C", "#C79A68"
    big = sym(214, [(60, 220, 96, 234, 122, 252), (152, 270, 164, 300, 166, 334)], 40)
    a.sh(big, "#2B333B", .3)
    a.p("M118 228L160 336L202 228Z", IVORY).p("M160 228L202 228L160 336Z", dark(IVORY, .14))
    a.p("M106 258L160 316L214 258L226 334H94Z", GARNET).p("M160 316L214 258L226 334H160Z", GARNET_LO)
    a.p("M112 226L84 248L98 270L88 278L150 336L160 324Z", "#3B4650").p("M208 226L236 248L222 270L232 278L170 336L160 324Z", "#303A43")
    for sd in (-1, 1):
        x = 160 + sd * 84
        a.sh(el(x, 88, 30), F, .24, -6, -6, FD).p(el(x + sd * -2, 91, 17), FL)
    hd = sym(62, [(62, 62, 102, 96, 108, 152), (114, 214, 74, 254, 0, 256)])
    a.soft(sym(226, [(60, 226, 90, 236, 84, 252), (50, 276, 20, 276, 0, 276)]), "#0A0D10", .55)
    a.sh(hd, F, .2, -13, -10, FD)
    a.line("M56 176l-9 12l14 -2l-5 14l14 -5M264 176l9 12l-14 -2l5 14l-14 -5", FD, 4, 'opacity=".55"')
    # muzzle
    a.sh(sym(152, [(36, 152, 62, 172, 62, 200), (62, 230, 34, 244, 0, 244)]), FL, .2, -8, -7)
    a.p(sym(158, [(18, 156, 32, 162, 30, 174), (26, 186, 10, 194, 0, 194)]), "#231712").p(el(149, 166, 10, 5), "#FFFFFF", 'opacity=".4"')
    a.line("M160 194V210M126 226C138 212 150 210 160 210S182 212 194 226", "#3A2112", 6)
    # small, unimpressed eyes under a heavy brow
    for sd in (-1, 1):
        x = 160 + sd * 45
        a.eye(x, 138, 18, 17, "#3B2413", (-sd * .08, .1), .4, F, -sd * 8, pupil=.6, ir=.7, low=.1, line="#2A170B", rim=FD)
        a.sh("M%g 132C%g 118 %g 112 %g 114C%g 116 %g 122 %g 128C%g 124 %g 128 %g 138Z" % (
            160 + sd * 18, 160 + sd * 34, 160 + sd * 54, 160 + sd * 74, 160 + sd * 78, 160 + sd * 78, 160 + sd * 74, 160 + sd * 56, 160 + sd * 38, 160 + sd * 24), "#3E2413", .2, -2, -2)
    a.line("M152 122l3 13M168 122l-3 13", FD, 4, 'opacity=".8"')
    # a bowler two sizes too small
    a.soft(sym(74, [(40, 74, 56, 80, 62, 88), (40, 96, 20, 96, 0, 96)]), "#1C0E05", .6, clip=hd)
    a.sh("M112 74C108 34 130 16 160 16S212 34 208 74Z", "#262C33", .36, -7, -5)
    a.p("M111.500 72C111 65 111.200 61 111.800 56C140 64 180 64 208.200 56C208.800 61 209 65 208.500 72C180 80 140 80 111.500 72Z", GARNET)
    a.p(el(138, 38, 7, 13, 24), "#FFFFFF", 'opacity=".16"')
    a.sh("M94 70C88 62 98 60 106 66C136 78 184 78 214 66C222 60 232 62 226 70C216 88 104 88 94 70Z", "#2F373F", .36, -3, -4)
    return a


def olive():
    a = Av("#42578F", "d")
    F, FD, FL = "#8A6443", "#5E3F27", "#E8D3AC"
    for x, y, r in ((40, 60, 2.6), (68, 34, 2), (270, 44, 2.6), (290, 92, 2), (244, 24, 1.8), (28, 110, 1.8), (100, 22, 1.6)):
        a.p(el(x, y, r), "#FFF3CF", 'opacity=".8"')
    bd = sym(200, [(56, 208, 108, 236, 114, 330)], 40)
    a.sh(bd, F, .22, -10, -6, FD)
    ch = "".join(P("M%g %ga10 11 0 0 0 20 0Z" % (x + (10 if r % 2 else 0), 262 + r * 13), "#B98C5E" if r % 2 else "#C99E6D") for r in range(5) for x in range(100, 216, 20))
    a.p(sym(236, [(40, 240, 62, 280, 60, 330)], 20), FL).within(sym(236, [(40, 240, 62, 280, 60, 330)], 20), ch)
    # head with ear tufts
    hd = sym(74, [(28, 74, 58, 70, 84, 36), (106, 24, 100, 60, 104, 100), (116, 150, 108, 226, 0, 230)])
    a.soft(sym(206, [(50, 206, 84, 216, 80, 236), (50, 252, 20, 252, 0, 252)]), "#1B0F08", .5)
    a.sh(hd, F, .2, -11, -8, FD)
    a.within(hd, "".join(P(el(x, y, 5, 8), FD, 'opacity=".4"') for x, y in ((128, 92), (160, 86), (192, 92), (144, 106), (176, 106), (112, 78), (208, 78)))
             + P("M56 40L86 46L74 90Z", FD, 'opacity=".5"') + P("M264 40L234 46L246 90Z", FD, 'opacity=".5"'))
    # facial discs
    a.p(sym(110, [(14, 92, 40, 90, 60, 100), (100, 116, 104, 176, 74, 202), (46, 222, 14, 214, 0, 192)]), FL)
    for sd in (-1, 1):
        x = 160 + sd * 45
        for k in range(14):
            t = math.radians(k * 360 / 14 + 10)
            a.line("M%.1f %.1fL%.1f %.1f" % (x + 40 * math.cos(t), 152 + 40 * math.sin(t), x + 47 * math.cos(t), 152 + 47 * math.sin(t)), "#C4A06E", 3, 'opacity=".7"')
        a.eye(x, 152, 33, 33, "#EBA92B", (-sd * .06, 0), .12, "#C79C68", 0, pupil=.56, ir=.8, line="#6B4524", lw=3)
    a.p("M118 112C128 100 144 104 156 122L160 136L164 122C176 104 192 100 202 112C188 108 174 116 160 142C146 116 132 108 118 112Z", F)
    # beak
    a.sh("M160 160C172 164 176 174 173 184C170 194 164 200 160 206C156 200 150 194 147 184C144 174 148 164 160 160Z", "#E2952F", .3, -5, -3)
    a.line("M160 164V170", "#8C5312", 2.6)
    # round spectacles
    for sd in (-1, 1):
        x = 160 + sd * 45
        a.raw('<circle cx="%g" cy="152" r="40" fill="#CDE6F2" opacity=".12"/>' % x)
        a.raw('<circle cx="%g" cy="152" r="40" fill="none" stroke="#7A5316" stroke-width="8.500"/>' % x)
        a.raw('<circle cx="%g" cy="152" r="40" fill="none" stroke="%s" stroke-width="5.500"/>' % (x, BRASS_HI))
        a.line("M%g 130C%g 124 %g 122 %g 122" % (x - 27, x - 23, x - 17, x - 10), "#FFFFFF", 5, 'opacity=".7"')
        a.line("M%g 146L%g 134" % (160 + sd * 85, 160 + sd * 101), BRASS, 5)
    a.line("M121 152", BRASS, 1)
    a.line("M155 148C158 144 162 144 165 148", BRASS_HI, 6)
    bow(a, 244, "#2E8478", 40, 19)
    return a


def vera():
    a = Av("#87304C", "h")
    F, FD, FL, K = "#DE6F2C", "#AE4716", "#FFF6E8", "#2A2023"
    # black dress, bare fur shoulders
    a.sh(sym(214, [(40, 222, 84, 244, 104, 262), (124, 280, 130, 300, 132, 334)], 26), F, .22, -9, -7, FD)
    a.p("M134 214H186L204 262C190 296 172 304 160 306C148 304 130 296 116 262Z", FL)
    a.sh("M42 292C80 262 112 270 130 286C142 298 152 304 160 306C168 304 178 298 190 286C208 270 240 262 278 292L292 334H28Z", "#1E262C", .3, -6, -6)
    # ears
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 112C%g 74 %g 40 %g 34C%g 56 %g 92 %g 132Z" % (q(30), q(46), q(74), q(94), q(108), q(110), q(94)), F, .22, -6, -4, FD)
        a.p("M%g 106C%g 82 %g 62 %g 56C%g 74 %g 96 %g 118Z" % (q(52), q(60), q(76), q(88), q(96), q(97), q(88)), K)
    # head: wide cheeks, fine pointed chin
    hd = sym(84, [(44, 84, 82, 104, 92, 142), (96, 158, 108, 170, 124, 178), (100, 192, 60, 206, 38, 226), (24, 242, 12, 250, 0, 250)])
    a.soft(sym(214, [(40, 214, 56, 226, 50, 246), (30, 266, 16, 270, 0, 270)]), "#4A1D10", .5)
    a.sh(hd, F, .18, -9, -8, FD)
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.within(hd, P("M%g 178C%g 172 %g 158 %g 166C%g 182 %g 196 %g 214C%g 240 %g 256 %g 256L%g 250L%g 196Z" % (
            q(130), q(100), q(72), q(46), q(24), q(14), q(12), q(12), q(6), q(0), q(70), q(130)), FL if sd < 0 else "#F1DFCB"))
    a.p(sym(196, [(10, 196, 18, 206, 22, 214), (22, 236, 10, 250, 0, 250)]), FL)
    a.line("M160 96C158 130 158 160 160 190", FD, 0.1)
    # nose, private smile
    a.p(sym(208, [(10, 207, 15, 211, 14, 216), (10, 224, 4, 227, 0, 227)]), K).p(el(155, 212, 4, 2.2), "#FFFFFF", 'opacity=".6"')
    a.line("M160 227V232M140 232C148 240 156 238 160 232C168 240 182 238 192 222", "#6B2A1C", 4.2)
    # half closed eyes with lashes
    for sd in (-1, 1):
        x = 160 + sd * 41
        a.eye(x, 156, 22, 19, "#5B9A4E", (.24, .1), .44, "#C9581D", sd * -10, pupil=.5, ir=.72, line=K, lw=5)
        q = lambda v: x + sd * v
        a.line("M%g 148C%g 144 %g 140 %g 134M%g 154C%g 151 %g 149 %g 145" % (
            q(16), q(22), q(28), q(34), q(20), q(26), q(32), q(37)), K, 4)
        a.line("M%g 128C%g 118 %g 116 %g 122" % (q(-16), q(-4), q(10), q(22)), "#8F3510", 5)
    a.p(el(118, 188, 3, 3), K)
    # wide hat, tipped over one eye
    a.soft("M60 118C110 92 220 90 262 132C230 128 110 130 60 118Z", "#3A0F06", .5, clip=hd)
    a.raw('<g transform="rotate(-9 160 92)">')
    a.sh("M100 92C98 42 116 28 160 28S222 42 220 92Z", "#232B31", .34, -8, -4)
    a.p("M99.500 92C99 82 99.200 76 99.800 70C130 80 190 80 220.200 70C220.800 76 221 82 220.500 92Z", GARNET)
    a.sh("M28 96C24 84 44 82 72 84C120 90 200 90 248 84C276 82 296 84 292 96C270 120 214 112 160 112S50 120 28 96Z", "#2C363D", .34, -4, -6)
    a.sh("M214 86C222 60 246 36 272 32C278 52 256 82 226 92Z", "#E9C574", .24, -4, -3)
    a.line("M218 90C232 68 248 50 266 40", "#9A6A22", 2.4)
    a.p(el(216, 86, 7), BRASS_HI)
    a.raw("</g>")
    # pearls
    for i in range(13):
        t = i / 12
        x = 118 + 84 * t
        y = 262 + 26 * math.sin(math.pi * t)
        a.p(el(x, y, 5.6), "#D9CBB0").p(el(x - .8, y - .8, 4.8), "#FFFBF0")
    return a


def magnus():
    a = Av("#B14D31", "s")
    F, FD, FL, K = "#56626E", "#333D47", "#AEB8BD", "#171C21"
    # fur collar over a black coat
    a.sh(sym(214, [(60, 220, 104, 240, 124, 258), (146, 276, 154, 300, 156, 334)], 30), "#191E24", .3)
    a.p("M124 232L160 336L196 232Z", "#E9E2D2").p("M160 232L196 232L160 336Z", "#C9C0AE")
    a.sh("M150 254H170L176 268L168 332H152L144 268Z", GARNET, .3, -5, -2)
    a.p("M150 248H170L166 262H154Z", light(GARNET, .12))
    a.p("M118 230L92 256L108 274L98 282L152 336L160 322Z", "#2A323A").p("M202 230L228 256L212 274L222 282L168 336L160 322Z", "#222930")
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 116C%g 78 %g 34 %g 22C%g 44 %g 88 %g 130Z" % (q(26), q(38), q(56), q(76), q(96), q(104), q(92)), F, .26, -6, -4, FD)
        a.p("M%g 104C%g 80 %g 56 %g 46C%g 66 %g 92 %g 114Z" % (q(46), q(52), q(64), q(74), q(86), q(90), q(82)), "#A3837C")
    # head with ragged ruff
    hd = sym(80, [(46, 80, 80, 96, 92, 132), (96, 144, 108, 152, 122, 158), (112, 166, 108, 172, 118, 188), (104, 188, 98, 194, 102, 212), (88, 208, 78, 212, 76, 228), (56, 224, 30, 256, 0, 258)])
    a.soft(sym(220, [(60, 220, 80, 232, 76, 250), (40, 270, 20, 270, 0, 270)]), "#000000", .55)
    a.sh(hd, F, .22, -10, -8, FD)
    a.within(hd, P(sym(172, [(30, 150, 66, 160, 130, 156), (120, 240, 60, 270, 0, 270)]), FL) + P(el(236, 214, 44, 50), "#6F7C85", 'opacity=".45"')
             + P(sym(80, [(16, 96, 22, 130, 26, 168), (14, 190, 6, 190, 0, 190)]), FD))
    # muzzle
    a.sh(sym(150, [(18, 150, 30, 172, 42, 194), (46, 226, 24, 242, 0, 242)]), "#C9D0D1", .22, -7, -5)
    a.p(sym(146, [(14, 148, 20, 160, 28, 176), (18, 176, 8, 178, 0, 178)]), F)
    a.p(sym(172, [(16, 171, 25, 177, 23, 185), (18, 197, 8, 202, 0, 202)]), K).p(el(150, 179, 8, 4), "#FFFFFF", 'opacity=".45"')
    a.line("M160 201V214M118 212C130 224 148 222 160 214C172 222 190 224 202 212", K, 5.5)
    a.p("M130 219L135 236L142 221Z", "#FFFDF4").p("M190 219L185 236L178 221Z", "#FFFDF4")
    # narrow amber eyes
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.p("M%g 158C%g 134 %g 128 %g 134C%g 154 %g 166 %g 158Z" % (q(14), q(34), q(58), q(76), q(66), q(40), q(14)), K)
        a.eye(q(43), 147, 19, 17, "#F2B531", (-sd * .12, .16), .4, FD, -sd * 4, pupil=.4, ir=.72, low=.08, line=K, lw=4.5)
        a.p("M%g 150C%g 128 %g 118 %g 118C%g 122 %g 126 %g 130C%g 130 %g 138 %g 150Z" % (q(10), q(30), q(58), q(84), q(84), q(82), q(78), q(58), q(36), q(16)), K)
    a.line("M150 136l5 12M170 136l-5 12", K, 3.6, 'opacity=".7"')
    # the scar
    for d in ("M221 98C216 108 212 116 210 128L204 127C208 114 213 105 221 98Z", "M203 160C201 170 196 180 188 190C190 180 194 168 197 159Z"):
        a.p(d, "#E9BDB0", 'stroke="#2B333B" stroke-width="1.600" stroke-linejoin="round"')
    return a


def silas():
    a = Av("#D9BE88", "d", .4)
    F, FD, FL, K = "#2E3338", "#171B1F", "#F4EFE3", "#0F1214"
    suitcoat(a, "#23292F", "#FFFDF6", "#F1EADA", lapel="#39424A")
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 108C%g 74 %g 42 %g 30C%g 52 %g 88 %g 128Z" % (q(24), q(44), q(68), q(86), q(100), q(102), q(90)), F, .4, -6, -4, FD)
        a.p("M%g 100C%g 80 %g 62 %g 54C%g 70 %g 90 %g 112Z" % (q(46), q(56), q(70), q(82), q(90), q(92), q(84)), "#C98F85")
    hd = sym(80, [(52, 78, 94, 108, 100, 154), (104, 206, 66, 240, 0, 242)])
    a.soft(sym(216, [(56, 216, 74, 226, 70, 244), (40, 260, 20, 260, 0, 260)]), "#000000", .5)
    a.sh(hd, F, .4, -10, -8, FD)
    a.within(hd, P(el(110, 104, 50, 22, -30), "#59626A", 'opacity=".5" filter="url(#b9)"'))
    # calm half-lidded green eyes
    for sd in (-1, 1):
        x = 160 + sd * 43
        a.eye(x, 154, 27, 25, "#A9C95A", (0, .08), .4, "#3A4147", 0, pupil=.62, ir=.92, slit=True, white="#DDE8A8", line=K, lw=5, low=.06)
        a.line("M%g 157C%g 154 %g 150 %g 146" % (160 + sd * 70, 160 + sd * 74, 160 + sd * 78, 160 + sd * 80), K, 4)
    # muzzle, whiskers
    a.p(el(143, 198, 23, 18), FL).p(el(177, 198, 23, 18), "#DDD5C4").p(sym(208, [(16, 208, 16, 224, 0, 226)]), "#E9E2D3")
    a.p("M149 184C154 181 166 181 171 184C170 191 164 195 160 197C156 195 150 191 149 184Z", "#D98A80")
    a.line("M160 196V204M142 206C150 211 156 209 160 204C164 209 170 211 178 206", K, 4)
    for sd in (-1, 1):
        for y, e in ((192, 184), (200, 200), (208, 216)):
            a.line("M%g %gL%g %g" % (160 + sd * 38, y, 160 + sd * 116, e), "#FFFDF6", 2.4, 'opacity=".85"')
    # monocle on a chain
    a.raw('<circle cx="203" cy="154" r="34" fill="#FFFFFF" opacity=".12"/><circle cx="203" cy="154" r="34" fill="none" stroke="#6F4B12" stroke-width="8.500"/>'
          '<circle cx="203" cy="154" r="34" fill="none" stroke="%s" stroke-width="5.500"/>' % BRASS_HI)
    a.line("M183 134C187 129 192 127 197 126", "#FFFFFF", 5, 'opacity=".75"')
    a.raw('<path d="M233 170C254 196 252 232 226 272" fill="none" stroke="%s" stroke-width="3.400" stroke-dasharray="1.500 5.500" stroke-linecap="round"/>' % BRASS_HI)
    bow(a, 250, "#14181C", 38, 18)
    a.p(el(160, 250, 4), BRASS_HI)
    return a


def duchess():
    a = Av("#1C3D5E", "s", .3)
    F, FD, FL, K = "#6C8CA3", "#456277", "#F2F4EE", "#0F171D"
    rays = "".join("M160 150L%.1f %.1fL%.1f %.1fZ" % (160 + 260 * math.cos(math.radians(t)), 150 + 260 * math.sin(math.radians(t)),
                                                    160 + 260 * math.cos(math.radians(t + 7)), 150 + 260 * math.sin(math.radians(t + 7))) for t in range(0, 360, 20))
    a.p(rays, BRASS_HI, 'opacity=".13"')
    # gown
    a.sh(sym(250, [(60, 250, 104, 270, 122, 290), (132, 304, 136, 320, 138, 334)], 40), GARNET, .3)
    # fins at the sides like epaulettes
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 210C%g 196 %g 168 %g 140C%g 176 %g 226 %g 262Z" % (q(80), q(104), q(124), q(134), q(146), q(132), q(98)), F, .24, -6, -5, FD)
    # Elizabethan ruff
    n = 17
    for ring, (ry, rr, c) in enumerate(((258, 17, "#DCD3BF"), (254, 15, "#FFFBF0"))):
        for i in range(n):
            t = math.pi * (i / (n - 1))
            x = 160 - 118 * math.cos(t)
            y = ry + 34 * math.sin(t) - 20
            a.p(el(x, y, rr, rr * 1.15), dark(c, .16)).p(el(x - 2, y - 2, rr * .84, rr * .98), c).p(el(x, y + 1, rr * .36, rr * .5), "#A79B83", 'opacity=".7"')
    # head: a blunt torpedo seen from the front
    hd = sym(66, [(52, 66, 92, 108, 100, 164), (106, 214, 84, 262, 0, 264)])
    a.soft(sym(226, [(60, 226, 98, 226, 104, 236), (70, 282, 30, 284, 0, 284)]), "#1A2430", .5)
    a.sh(hd, F, .22, -11, -8, FD)
    a.within(hd, P(sym(168, [(40, 164, 72, 176, 112, 168), (112, 270, 40, 272, 0, 272)]), FL) + P(el(236, 232, 46, 46), "#B9C6CB", 'opacity=".55"')
             + P(el(116, 96, 44, 20, -34), "#A9C2D0", 'opacity=".5" filter="url(#b9)"'))
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        for k in range(3):
            a.line("M%g %gC%g %g %g %g %g %g" % (q(88 - k * 9), 186 + k * 3, q(82 - k * 9), 198, q(82 - k * 9), 208, q(87 - k * 9), 220 + k * 3), "#8FA6B2", 3.6)
    # snout
    a.p(el(147, 172, 4, 2.8, 20), FD).p(el(173, 172, 4, 2.8, -20), FD)
    # the smile
    m = "M102 196C122 206 140 208 160 208S198 206 218 196C212 228 190 246 160 246S108 228 102 196Z"
    teeth_u = "".join("L%g %g" % (104 + i * 7, (199 + 9 * math.sin(math.pi * i / 16)) + (15 if i % 2 else 0)) for i in range(17))
    teeth_l = "".join("L%g %g" % (118 + i * 6, 252 - 14 * abs(i - 7) ** 1.4 / 15 - (17 if i % 2 else 0)) for i in range(15))
    a.p(m, "#6E1B2C").within(m, P(el(160, 246, 30, 13), "#C64C5C") + P("M96 190%sL224 190Z" % teeth_u, "#FFFFFF") + P("M100 262%sL220 262Z" % teeth_l, "#EEF0EA"))
    a.line("M96 190C104 200 130 208 160 208S216 200 224 190", FD, 5)
    # cold eyes, painted lids
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.eye(q(54), 140, 20, 18, "#D9A441", (-sd * .1, .1), .42, "#8C2B43", -sd * 7, pupil=.55, ir=.78, line=K, lw=5, white="#F6F1E2")
        a.line("M%g 134C%g 130 %g 126 %g 119M%g 140C%g 138 %g 135 %g 130" % (q(70), q(76), q(81), q(85), q(74), q(79), q(84), q(89)), K, 4)
        a.line("M%g 124C%g 112 %g 106 %g 108" % (q(34), q(46), q(62), q(76)), FD, 5.5)
    # crown
    a.soft(sym(82, [(30, 80, 44, 86, 52, 92), (30, 102, 14, 102, 0, 102)]), "#14202B", .5, clip=hd)
    cr = "M104 88L92 34L122 56L134 20L160 48L186 20L198 56L228 34L216 88C190 76 130 76 104 88Z"
    a.sh(cr, "#EDBE57", .3, -6, -4, "#A8741F")
    a.p("M104 88L101.500 77C130 64 190 64 218.500 77L216 88C190 76 130 76 104 88Z", "#B9822A")
    for x, y, r, c in ((92, 32, 6, "#FFFBF0"), (134, 18, 6.5, "#FFFBF0"), (186, 18, 6.5, "#FFFBF0"), (228, 32, 6, "#FFFBF0")):
        a.p(el(x, y, r), "#C9BDA4").p(el(x - 1, y - 1, r * .84), c)
    a.p("M160 48L170 62L160 77L150 62Z", GARNET).p("M160 48L170 62L160 62Z", "#E5788A").p(el(124, 72, 4.6), "#2E8478").p(el(196, 72, 4.6), "#2E8478")
    # ruby at the throat
    a.p(el(160, 288, 14, 16), BRASS_LO).p(el(159, 287, 13, 15), BRASS_HI).p(el(160, 288, 9, 11), GARNET).p(el(157, 283, 3, 4), "#F3A3AE")
    return a


# ---------------------------------------------------------------- the players
def panda():
    a = Av("#DE7558", "c")
    F, FD, K, KL = "#FBF7EC", "#D5CCBA", "#262B30", "#434B52"
    a.sh(SHOULDERS, K, .4)
    a.p(sym(240, [(30, 244, 44, 280, 46, 330)], 20), F).p("M160 240H180C200 262 206 300 206 330H160Z", "#E6DECD")
    for sd in (-1, 1):
        a.sh(el(160 + sd * 74, 84, 31), K, .4, -5, -5).p(el(160 + sd * 72, 88, 15), KL)
    hd = sym(66, [(62, 66, 104, 102, 106, 154), (108, 214, 66, 244, 0, 244)])
    a.soft(sym(218, [(56, 218, 78, 230, 72, 250), (40, 266, 20, 266, 0, 266)]), "#000000", .5)
    a.sh(hd, F, .1, -11, -9, FD)
    for sd in (-1, 1):
        x = 160 + sd * 46
        a.p(el(x + sd * 2, 156, 29, 36, sd * 28), K)
        a.eye(x - sd * 1, 152, 19, 19, "#5C3A1E", (.0, .05), .1, K, 0, pupil=.6, ir=.76, line=K, lw=2)
    a.p(el(96, 198, 14, 9), "#F0896F", 'opacity=".5"').p(el(224, 198, 14, 9), "#F0896F", 'opacity=".5"')
    a.p(sym(182, [(12, 181, 18, 186, 16, 191), (12, 199, 5, 202, 0, 202)]), K).p(el(154, 187, 4.500, 2.6), "#FFFFFF", 'opacity=".5"')
    a.line("M160 201V208M138 208C146 219 156 217 160 208C164 217 174 219 182 208", K, 4.8)
    visor(a, 88, "#2F9468", 92)
    # bamboo sprig
    a.line("M96 316L122 268", "#4F8A3C", 9).line("M104 302l8 4M114 283l8 4", "#2F5E28", 3.4)
    a.raw(leaf(120, 270, 40, -58, "#7DB65A") + leaf(120, 272, 34, -112, "#5F9C46") + leaf(108, 294, 30, -160, "#7DB65A"))
    return a


def tiger():
    a = Av("#167075", "d")
    F, FD, FL, K = "#EE9434", "#C4661C", "#FFF5E3", "#2B2326"
    suitcoat(a, "#7E2238", "#1E262C", None, lapel="#9C3049")
    for sd in (-1, 1):
        x = 160 + sd * 78
        a.sh(el(x, 84, 29), F, .2, -5, -5, FD).p(el(x, 88, 16), FL).p("M%g 58C%g 56 %g 62 %g 70L%g 74C%g 68 %g 66 %g 66Z" % (
            x - 14, x - 2, x + 14, x + 24, x + 18, x + 10, x - 4, x - 14), K)
    hd = sym(68, [(58, 68, 98, 100, 102, 146), (106, 160, 112, 168, 118, 174), (108, 182, 104, 188, 106, 198), (90, 232, 54, 246, 0, 246)])
    a.soft(sym(218, [(56, 218, 78, 230, 72, 250), (40, 266, 20, 266, 0, 266)]), "#000000", .5)
    a.sh(hd, F, .18, -11, -9, FD)
    a.within(hd, P(el(112, 214, 46, 34), FL) + P(el(208, 214, 46, 34), "#F0DDC2") + "".join(
        P(d, K) for d in ("M152 62H168L163 108H157Z", "M128 64L142 66L146 96L140 98Z", "M192 64L178 66L174 96L180 98Z")) + "".join(
        P("M%g %gC%g %g %g %g %g %gC%g %g %g %g %g %gZ" % (160 + s * 126, y - 7, 160 + s * 104, y - 6, 160 + s * 88, y, 160 + s * (76 + k), y + 6,
                                                         160 + s * 90, y + 10, 160 + s * 106, y + 9, 160 + s * 126, y + 9), K)
        for s in (-1, 1) for y, k in ((112, 4), (178, 2), (204, 6))))
    a.sh(sym(180, [(24, 180, 40, 192, 40, 208), (40, 232, 20, 240, 0, 240)]), FL, .12, -5, -5)
    a.p(sym(176, [(14, 175, 21, 180, 19, 187), (14, 197, 6, 201, 0, 201)]), "#C2584E").p(el(152, 182, 5, 2.8), "#FFFFFF", 'opacity=".55"')
    a.line("M160 200V211M130 208C138 222 152 222 160 211C170 224 190 220 198 200", K, 5)
    for x, y in ((138, 200), (130, 206), (140, 210), (182, 200), (190, 206), (180, 210)):
        a.p(el(x, y, 1.9), "#8B5A3A")
    # sunglasses
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        lens = "M%g 130C%g 126 %g 126 %g 132C%g 158 %g 176 %g 176C%g 176 %g 162 %g 130Z" % (q(8), q(30), q(66), q(82), q(80), q(66), q(46), q(20), q(10), q(8))
        a.sh(lens, "#1B2329", .4, -4, -4)
        i = "M%g 130L%g 130L%g 176L%g 176Z" % (160 + sd * 45 - 20, 160 + sd * 45 - 4, 160 + sd * 45 - 24, 160 + sd * 45 - 40)
        a.within(lens, P("M0 168C80 146 240 146 320 168V200H0Z", "#C98A3A", 'opacity=".55"') + P(i, "#FFFFFF", 'opacity=".3"'))
        a.line("M%g 131C%g 126 %g 126 %g 132" % (q(8), q(30), q(66), q(82)), BRASS_HI, 5)
        a.line("M%g 134L%g 142" % (q(82), q(101)), BRASS, 5)
    a.line("M150 133C156 128 164 128 170 133", BRASS_HI, 6)
    # open collar chain
    a.line("M136 246C142 272 152 284 160 288C168 284 178 272 184 246", BRASS_HI, 4.5).raw(suit("d", 160, 296, 20, BRASS_HI))
    return a


def frog():
    a = Av("#E3BC4C", "c")
    F, FD, FL = "#5FA548", "#3E7A30", "#E4EDB0"
    suitcoat(a, "#24404A", "#FFFDF6", "#B9822A", lapel="#335763")
    for sd in (-1, 1):
        a.sh(el(160 + sd * 62, 100, 38), F, .22, -6, -6, FD)
    hd = sym(98, [(66, 98, 124, 118, 128, 168), (130, 214, 84, 244, 0, 244)])
    a.soft(sym(218, [(56, 218, 78, 230, 72, 250), (40, 266, 20, 266, 0, 266)]), "#10201A", .5)
    a.sh(hd, F, .2, -11, -8, FD)
    a.within(hd, P(sym(190, [(50, 190, 90, 184, 130, 168), (134, 256, 60, 256, 0, 256)]), FL) + P(el(238, 214, 44, 30), FD, 'opacity=".22"'))
    for x, y, r in ((78, 144, 7), (66, 158, 4.5), (94, 134, 4), (238, 140, 7), (252, 154, 4.5), (226, 130, 3.6)):
        a.p(el(x, y, r, r * .8), FD, 'opacity=".5"')
    for sd in (-1, 1):
        a.eye(160 + sd * 62, 98, 28, 28, "#D98E2B", (-sd * .08, .05), .13, light(F, .12), sd * 5, pupil=.62, ir=.76, line=FD, lw=4)
    a.line("M50 176C84 206 124 212 160 212S236 206 270 176", "#2C5A22", 6.5)
    a.line("M44 172C46 178 50 180 56 180M276 172C274 178 270 180 264 180", "#2C5A22", 5)
    a.line("M150 166l-2 4M170 166l2 4", "#2C5A22", 5)
    a.p(el(86, 200, 14, 8), "#F0896F", 'opacity=".5"').p(el(234, 200, 14, 8), "#F0896F", 'opacity=".5"')
    # top hat
    a.soft(sym(92, [(20, 92, 30, 96, 36, 102), (24, 110, 14, 110, 0, 110)]), "#10301A", .5)
    a.raw('<g transform="translate(0 -13) rotate(-5 160 100) translate(16 8) scale(.9)">')
    a.sh("M126 96L120 26C132 18 188 18 200 26L194 96Z", "#28323A", .36, -7, -3)
    a.p("M125.500 92L124 74C140 80 180 80 196 74L194.500 92C180 98 140 98 125.500 92Z", GARNET)
    a.p("M132 32L136 72L142 74L139 30Z", "#FFFFFF", 'opacity=".14"')
    a.sh("M104 92C98 84 108 82 116 87C140 98 180 98 204 87C212 82 222 84 216 92C204 112 116 112 104 92Z", "#323E47", .36, -3, -4)
    a.raw("</g>")
    bow(a, 252, GARNET, 36, 17)
    return a


def koala():
    a = Av("#E09F7B", "h")
    F, FD, FL, K = "#98A4AC", "#6E7B84", "#EFF1EC", "#2A2F34"
    # hooded top
    a.sh(sym(226, [(40, 228, 84, 244, 104, 262), (128, 282, 136, 300, 138, 334)], 30), "#2A6B66", .28)
    a.p(sym(240, [(28, 246, 34, 276, 0, 300)], 30), "#1C4C49").line("M140 262V296M180 262V292", IVORY, 5)
    for sd in (-1, 1):
        x = 160 + sd * 92
        a.sh(el(x, 112, 45, 47), F, .22, -7, -7, FD)
        a.p(el(x - sd * 3, 118, 29, 31), FL)
        for k in range(5):
            t = math.radians(40 + k * 25) if sd > 0 else math.radians(140 - k * 25)
        for dx, dy, r in ((-14, 14, 100), (0, 20, 90), (14, 14, 80)):
            a.raw(leaf(x - sd * 3 + dx, 118 + dy, 24, r, FL, .3))
    hd = sym(70, [(56, 70, 92, 104, 94, 154), (96, 212, 60, 244, 0, 244)])
    a.soft(sym(216, [(56, 216, 74, 226, 70, 244), (40, 262, 20, 262, 0, 262)]), "#10201E", .5)
    a.sh(hd, F, .2, -10, -9, FD)
    a.within(hd, P(sym(204, [(40, 204, 62, 216, 74, 228), (50, 256, 20, 256, 0, 256)]), FL, 'opacity=".85"'))
    # sleepy eyes
    for sd in (-1, 1):
        x = 160 + sd * 47
        a.eye(x, 148, 20, 20, "#5A3A20", (0, .15), .44, light(F, .08), sd * 8, pupil=.6, ir=.8, low=.05, line=K, lw=4.5)
        a.line("M%g 118C%g 112 %g 112 %g 118" % (x - 12, x - 4, x + 6, x + 13), FD, 5)
    a.p(el(98, 186, 12, 8), "#EE8C74", 'opacity=".45"').p(el(222, 186, 12, 8), "#EE8C74", 'opacity=".45"')
    a.sh(sym(132, [(20, 132, 27, 152, 26, 174), (25, 194, 12, 200, 0, 200)]), "#30363B", .4, -5, -5).p(el(150, 150, 6, 12, 14), "#FFFFFF", 'opacity=".28"')
    a.line("M136 212C146 222 174 222 184 212", K, 5)
    # headphones
    a.line("M68 150C62 64 116 44 160 44S258 64 252 150", dark("#C98F2E", .3), 17)
    a.line("M67 148C61 62 116 42 160 42S259 62 253 148", BRASS, 12).line("M82 92C94 62 126 49 160 49", BRASS_HI, 4)
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 122C%g 118 %g 122 %g 134V170C%g 184 %g 188 %g 184Z" % (q(80), q(98), q(112), q(114), q(112), q(98), q(80)), "#20282E", .4, -4, -5)
        a.p("M%g 126C%g 124 %g 126 %g 130V176C%g 180 %g 182 %g 180Z" % (q(78), q(82), q(88), q(88), q(88), q(82), q(78)), "#3E4A52")
        a.raw(suit("s", q(100), 152, 17, BRASS_HI))
    return a


def lion():
    a = Av("#2C61A5", "h")
    F, FD, FL, M, MD = "#EDB04C", "#C27F25", "#FFF3DC", "#A24F1E", "#6F3110"
    suitcoat(a, "#EFE7D6", "#FFFDF6", "#25313B", lapel="#FFFBF0")
    # mane: two rings of locks
    for n, r, sz, c, ph in ((17, 101, 31, MD, 0), (17, 93, 29, M, .5), (15, 78, 27, "#BF6728", 0)):
        for i in range(n):
            t = (i + ph) / n * 2 * math.pi - math.pi / 2
            x, y = 160 + r * math.cos(t), 144 + r * .98 * math.sin(t)
            a.raw('<path transform="translate(%.1f %.1f) rotate(%.1f)" d="M-22 -%g C0 -%g %g -14 %g 6C%g 14 6 %g -22 %gZ" fill="%s"/>' % (
                x, y, math.degrees(t), sz * .8, sz, sz * .8, sz + 5, sz * .8, sz * .7, sz * .8, c))
    for sd in (-1, 1):
        a.sh(el(160 + sd * 66, 82, 21), F, .2, -4, -4, FD).p(el(160 + sd * 65, 85, 11), "#8F4A1C")
    hd = sym(72, [(46, 72, 74, 100, 76, 146), (78, 204, 48, 236, 0, 236)])
    a.soft(sym(76, [(56, 74, 86, 104, 88, 150), (88, 214, 50, 248, 0, 248)]), "#3B1604", .55)
    a.sh(hd, F, .16, -10, -8, FD)
    a.within(hd, P(sym(72, [(14, 100, 17, 140, 22, 176), (10, 190, 6, 190, 0, 190)]), light(F, .3), 'opacity=".7"'))
    a.p(el(138, 200, 30, 25), FL).p(el(182, 200, 30, 25), "#EEDCBC").p(sym(212, [(18, 212, 20, 230, 0, 231)]), FL)
    a.p(sym(166, [(16, 165, 25, 170, 23, 178), (18, 190, 8, 195, 0, 195)]), "#7E3A22").p(el(150, 173, 7, 3.4), "#FFFFFF", 'opacity=".4"')
    a.line("M160 194V206M132 206C140 218 154 217 160 206C166 217 180 218 188 206", "#5B2A12", 5)
    for x, y in ((130, 196), (122, 202), (132, 206), (190, 196), (198, 202), (188, 206)):
        a.p(el(x, y, 2), "#B48A5A")
    for sd in (-1, 1):
        x = 160 + sd * 37
        a.eye(x, 144, 18, 18, "#8C5A1C", (0, .05), .24, "#DB9A38", sd * 5, pupil=.55, ir=.76, line="#4A2410", lw=4.4)
        a.line("M%g 118C%g 108 %g 107 %g 114" % (x - sd * 16, x - sd * 4, x + sd * 10, x + sd * 20), M, 7)
    # silk cravat
    a.sh("M128 244C148 254 172 254 192 244L198 262C184 268 176 270 172 272L182 326H138L148 272C144 270 136 268 122 262Z", GARNET, .28, -6, -4)
    a.line("M152 276L148 320M168 276L172 320", GARNET_LO, 3)
    a.p(el(160, 266, 9), BRASS_LO).p(el(159, 265, 8), BRASS_HI).p(el(160, 266, 4.4), "#2E8478")
    return a


def penguin():
    a = Av("#8FC3D8", "s", .45)
    K, KL, W, O = "#232E3A", "#3D4C5B", "#FFFDF6", "#F0A030"
    a.sh(sym(196, [(70, 204, 112, 250, 118, 334)], 50), K, .4, -9, -5)
    a.p(sym(226, [(50, 232, 76, 280, 78, 334)], 30), W).p("M160 226H190C222 250 238 290 238 334H160Z", "#E2E3DC")
    hd = sym(70, [(62, 70, 100, 106, 102, 156), (104, 214, 66, 244, 0, 244)])
    a.soft(sym(222, [(56, 222, 78, 230, 72, 250), (40, 264, 20, 264, 0, 264)]), "#1A2730", .4)
    a.sh(hd, K, .4, -10, -8)
    fc = sym(126, [(10, 104, 40, 96, 60, 108), (92, 128, 92, 186, 72, 212), (50, 236, 20, 238, 0, 238)])
    a.sh(fc, W, .1, -7, -6)
    a.p(el(94, 188, 14, 9), "#F5A08A", 'opacity=".65"').p(el(226, 188, 14, 9), "#F5A08A", 'opacity=".65"')
    for sd in (-1, 1):
        x = 160 + sd * 42
        a.eye(x, 152, 21, 22, "#2F6C92", (-sd * .06, .03), 0, pupil=.7, ir=.92, rim=K)
        a.line("M%g 120C%g 113 %g 113 %g 119" % (x - 13, x - 5, x + 6, x + 13), KL, 5)
    a.sh("M130 180C140 170 152 166 160 166S180 170 190 180C182 196 170 204 160 206C150 204 138 196 130 180Z", O, .26, -5, -5, "#C2701A")
    a.line("M133 181C146 188 174 188 187 181", "#A2560F", 3.6)
    a.p(el(153, 173, 2.4, 1.6), "#A2560F").p(el(167, 173, 2.4, 1.6), "#A2560F")
    # captain's cap
    a.soft(sym(100, [(40, 100, 70, 106, 84, 120), (50, 128, 24, 124, 0, 124)]), "#000000", .5, clip=hd)
    a.sh(sym(32, [(50, 28, 100, 42, 108, 62), (108, 76, 92, 84, 78, 92), (50, 86, 20, 86, 0, 86)]), "#FFFDF6", .14, -8, -5)
    a.sh(sym(76, [(40, 76, 62, 80, 80, 88), (82, 96, 82, 102, 82, 108), (56, 98, 24, 96, 0, 96)]), "#1C3A5C", .3, -5, -3)
    a.p(sym(92, [(30, 92, 60, 96, 82, 105), (82, 107, 82, 108, 82, 110), (56, 101, 24, 98, 0, 98)]), BRASS_HI)
    a.sh(sym(96, [(36, 96, 62, 102, 82, 110), (78, 126, 40, 126, 0, 126)]), "#161E26", .3, -4, -5)
    a.p(el(160, 76, 17), BRASS_LO).p(el(159, 75, 15), BRASS_HI).raw(suit("s", 159.500, 75, 19, "#1C3A5C"))
    bow(a, 256, GARNET, 38, 18)
    return a


def octopus():
    a = Av("#9FD0BB", "d", .4)
    F, FD, FL = "#C9475A", "#8E2A3F", "#F0A29A"
    # tentacles
    def arm(d, w, s=1):
        a.line(d, FD, w + 5).line(d, F, w).raw('<path d="%s" fill="none" stroke="%s" stroke-width="%g" stroke-dasharray=".1 13" stroke-linecap="round" transform="translate(%g 5)" opacity=".9"/>' % (d, FL, w * .3, 0))
    arm("M96 250C40 262 20 220 34 186C42 168 62 170 62 186", 26)
    arm("M224 250C280 262 300 220 286 186C278 168 258 170 258 186", 26)
    # what they hold
    a.raw('<g transform="translate(-7 -14) rotate(-14 60 150)"><rect x="38" y="112" width="50" height="70" rx="6" fill="#FBF5E6" stroke="#B9A47A" stroke-width="2.500"/>%s%s</g>' % (
        suit("h", 65, 152, 32, "#B62740"), P(COND.text("A", 49, 134, 20), "#B62740")))
    a.line("M38 182C44 170 62 170 66 184", FD, 21).line("M38 182C44 170 62 170 66 184", F, 16)
    for i, c in enumerate(("#1B7A45", GARNET, INK, BRASS)):
        y = 168 - i * 14
        a.p("M232 %gV%gA28 11 0 0 0 288 %gV%gZ" % (y, y + 11, y + 11, y), dark(c, .3))
        a.p("M246 %gl0 11q6 3 10 3l0 -11ZM266 %gl0 11q6 -1 11 -4l0 -11Z" % (y + 9, y + 11), IVORY)
        a.p(el(260, y, 28, 11), c).raw('<ellipse cx="260" cy="%g" rx="19" ry="7" fill="none" stroke="%s" stroke-width="2.600"/>' % (y, IVORY))
    a.line("M282 184C276 170 258 172 254 188", FD, 21).line("M282 184C276 170 258 172 254 188", F, 16)
    arm("M120 252C100 300 60 292 40 330", 28)
    arm("M200 252C220 300 260 292 280 330", 28)
    arm("M144 252C140 290 120 300 118 334", 28)
    arm("M176 252C180 290 200 300 202 334", 28)
    hd = sym(44, [(52, 44, 82, 84, 82, 136), (82, 168, 70, 184, 69, 212), (68, 246, 38, 262, 0, 262)])
    a.sh(hd, F, .2, -12, -9, FD)
    for x, y, r in ((102, 124, 7), (94, 144, 4.5), (216, 122, 6), (225, 142, 4.5)):
        a.p(el(x, y, r), FL, 'opacity=".45"')
    for sd in (-1, 1):
        x = 160 + sd * 36
        a.eye(x, 164, 25, 27, "#2E7C86", (sd * .02, .02), .08, light(F, .1), sd * 5, pupil=.6, ir=.78, line="#5E1828", lw=4)
    a.p(el(112, 206, 12, 8), "#F58E7E", 'opacity=".7"').p(el(208, 206, 12, 8), "#F58E7E", 'opacity=".7"')
    m = "M140 210C152 216 168 216 180 210C180 228 172 236 160 236S140 228 140 210Z"
    a.p(m, "#6B1626").within(m, P(el(160, 238, 14, 9), "#F07A6A"))
    # fedora
    a.soft(sym(92, [(44, 92, 74, 98, 88, 112), (50, 120, 24, 118, 0, 118)]), "#3A0A16", .55, clip=hd)
    a.raw('<g transform="rotate(7 160 90)">')
    a.sh("M98 88C98 52 108 28 128 26C142 24 150 34 160 34S178 24 192 26C212 28 222 52 222 88Z", "#D8C396", .2, -8, -4)
    a.line("M160 36C156 46 156 52 160 60", "#A48C58", 3.4)
    a.p("M97.800 88C97.600 78 98 72 98.800 66C130 76 190 76 221.200 66C222 72 222.400 78 222.200 88Z", "#1F3B4A")
    a.sh("M58 92C50 82 64 78 84 82C130 92 190 92 236 82C256 78 270 82 262 92C244 112 76 112 58 92Z", "#E6D3A8", .22, -4, -5)
    a.raw("</g>")
    return a


def dog():
    a = Av("#5B7D9C", "h")
    F, FD, FL, B, BD = "#F7EAD2", "#D3BC94", "#FFFBF1", "#A2622F", "#6F3E1A"
    a.sh(SHOULDERS, "#C08A4B", .26)
    st = "".join(S("M%g 230V340" % x, "#8E5F2C", 3, 'opacity=".55"') + S("M10 %gH310" % y, "#8E5F2C", 3, 'opacity=".55"') for x, y in zip(range(20, 320, 26), range(240, 400, 14)))
    a.within(SHOULDERS, st)
    hd = sym(72, [(50, 72, 82, 100, 84, 144), (86, 206, 60, 246, 0, 248)])
    a.soft(sym(216, [(56, 216, 74, 226, 70, 244), (40, 266, 20, 266, 0, 266)]), "#2B1606", .45)
    a.sh(hd, F, .12, -10, -8, FD)
    a.within(hd, P("M60 60H146C152 96 142 130 134 168C120 190 84 190 60 178Z", B) + P("M260 60H174C168 96 178 130 186 168C200 190 236 190 260 178Z", dark(B, .14)))
    # ears
    for sd in (-1, 1):
        q = lambda v: 160 + sd * v
        a.sh("M%g 96C%g 92 %g 118 %g 158C%g 196 %g 218 %g 214C%g 206 %g 178 %g 150C%g 130 %g 116 %g 96Z" % (
            q(66), q(92), q(116), q(122), q(126), q(112), q(98), q(84), q(82), q(80), q(78), q(72), q(66)), B, .24, -6, -5, BD)
    a.sh(sym(168, [(26, 166, 48, 184, 48, 206), (48, 236, 22, 246, 0, 246)]), FL, .12, -6, -5)
    a.p(sym(168, [(17, 166, 26, 173, 24, 182), (18, 194, 8, 199, 0, 199)]), "#241A17").p(el(151, 176, 7, 3.6), "#FFFFFF", 'opacity=".5"')
    tg = "M148 218H172V234C172 248 148 248 148 234Z"
    a.p(tg, "#E57F78").line("M160 220V234", "#B9504C", 2.6)
    a.line("M160 198V212M124 208C132 222 152 224 160 212C168 224 188 222 196 208", "#3A241A", 5)
    for sd in (-1, 1):
        x = 160 + sd * 39
        a.eye(x, 150, 20, 21, "#5A3516", (0, .02), .06, B, sd * 5, pupil=.62, ir=.84, line="#3A1D0A", lw=3.4, rim=BD)
        a.line("M%g 122C%g 113 %g 112 %g 119" % (x - sd * 13, x - sd * 4, x + sd * 8, x + sd * 15), "#FBE8C8", 6)
    # stetson
    a.soft(sym(92, [(40, 92, 70, 98, 84, 108), (50, 122, 24, 122, 0, 122)]), "#2B1003", .5, clip=hd)
    a.sh("M104 88C104 52 112 26 132 26C146 26 150 38 160 38S174 26 188 26C208 26 216 52 216 88Z", "#6D4226", .28, -8, -4)
    a.line("M160 40C156 50 156 56 160 62", "#472510", 3.6)
    a.p("M103.800 90C103.600 82 104 76 104.600 70C130 80 190 80 215.400 70C216 76 216.400 82 216.200 90Z", GARNET)
    a.p("M160 72l3.200 7l7.600 .8l-5.700 5.100l1.700 7.500l-6.800 -3.900l-6.800 3.900l1.700 -7.500l-5.700 -5.100l7.600 -.8Z", BRASS_HI)
    a.sh("M30 74C24 62 40 62 52 72C84 94 236 94 268 72C280 62 296 62 290 74C276 112 210 110 160 110S44 112 30 74Z", "#7F4F2F", .28, -4, -6)
    # neckerchief
    a.sh("M104 244C130 262 190 262 216 244L222 258C204 284 180 300 160 316C140 300 116 284 98 258Z", GARNET, .28, -6, -5)
    for x, y in ((130, 266), (160, 272), (190, 266), (146, 286), (174, 286), (160, 300), (112, 258), (208, 258)):
        a.p(el(x, y, 3.2), IVORY)
    return a


ALL = [finn, tilly, biscuit, rocco, bruno, olive, vera, magnus, silas, duchess,
       panda, tiger, frog, koala, lion, penguin, octopus, dog]


def main(names):
    out = {f.__name__: (f().out(), 320, 320) for f in ALL if not names or f.__name__ in names}
    ims, tot = render(out, "avatars", 2, "avatars", 1920), 0
    for n, im in ims.items():
        tot += webp(im, ASSETS / "avatars" / (n + ".webp"), 90, opaque=True)
    print("avatars: %d files, %.0f KB" % (len(ims), tot / 1024))
    return ims


if __name__ == "__main__":
    main(sys.argv[1:])
