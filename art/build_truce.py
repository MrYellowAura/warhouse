"""Everything on the bunker table of The Truce: cards, gloves, lamp, candle, enemies and the poster.

Usage: python3 art/build_truce.py [table] [enemies] [poster]
"""
import random
import sys

from build_ui import LAMP_DEFS, dither, el, lamp
from whlib import *

OUT = ASSETS / "truce"
SHARE, BETRAY = "#3E6B57", "#8E2438"
SHADOW = '<filter id="b8" x="-40%" y="-40%" width="180%" height="180%"><feGaussianBlur stdDeviation="8"/></filter>'
OLIVE = ("#5C7D4A", "#7B9C5F")


# ---------------------------------------------------------------- cards, 240 x 336
def branch(cx, cy, k):
    """An olive branch, for peace."""
    o = S("M-58 62C-30 30 10 -8 52 -66", "#4B3A22", 6)
    for i, (x, y, r) in enumerate(((-44, 46, -100), (-30, 30, 0), (-18, 19, -108), (-4, 4, 8), (8, -10, -112), (20, -24, 4), (32, -40, -110), (42, -52, 0), (52, -66, -52))):
        o += leaf(x, y, 46, r, OLIVE[i % 2], .30)
    for x, y in ((-14, 34), (14, 6)):
        o += '<circle cx="%g" cy="%g" r="8" fill="#2F3B22"/><circle cx="%g" cy="%g" r="2.500" fill="#A9BC86"/>' % (x, y, x - 2.5, y - 2.5)
    return '<g transform="translate(%g %g) scale(%g)">%s</g>' % (cx, cy, k, o)


def dagger(cx, cy, k, rot=0):
    o = P("M0 92L-13 66V-22H13V66Z", "url(#bl)") + P("M0 92L0 -22H13V66Z", "#6E7A80", 'opacity=".55"')
    o += P("M-42 -34C-44 -22 -36 -18 -28 -20H28C36 -18 44 -22 42 -34L28 -31H-28Z", BRASS_LO) + P("M-28 -31H28V-27H-28Z", BRASS_HI)
    o += P("M-9 -31L-8 -80H8L9 -31Z", "#2C1712") + "".join(S("M-8.500 %gL8.500 %g" % (y, y - 5), "#6B4030", 3) for y in (-38, -49, -60, -71))
    o += '<circle cx="0" cy="-88" r="12" fill="%s"/><circle cx="-3" cy="-91" r="4" fill="%s"/>' % (BRASS, BRASS_HI)
    return '<g transform="translate(%g %g) rotate(%g) scale(%g)">%s</g>' % (cx, cy, rot, k, o)


def paper(colour, inner):
    d = rad("pp", [(0, "#F7EEDA"), (.7, "#E9DBBD"), (1, "#C9B48C")], .5, .4, .8)
    d += lin("bl", [(0, "#F4F6F5"), (.5, "#C2CBCF"), (1, "#8A979D")], 0, 0, 1, 0)
    o = '<rect x="2" y="2" width="236" height="332" rx="18" fill="url(#pp)"/>'
    o += '<rect x="13" y="13" width="214" height="310" rx="10" fill="none" stroke="%s" stroke-width="5"/>' % colour
    o += '<rect x="21" y="21" width="198" height="294" rx="6" fill="none" stroke="%s" stroke-width="1.500"/>' % colour
    return d, o + inner


def card_share():
    d, o = paper(SHARE, branch(118, 146, 1.08) + P(COND.text("SHARE", 120, 292, 50, "middle", 5), SHARE))
    return svg(240, 336, o, d)


def card_betray():
    drops = "".join(P("M%g %gc-6 10 -8 13 -8 18a8 8 0 0 0 16 0c0 -5 -2 -8 -8 -18Z" % q, BETRAY) for q in ((64, 208), (88, 226)))
    d, o = paper(BETRAY, drops + dagger(124, 138, 1.08, 24) + P(COND.text("BETRAY", 120, 292, 50, "middle", 3), BETRAY))
    return svg(240, 336, o, d)


def card_back():
    d = lin("bk", [(0, "#4A2A22"), (1, "#28140F")])
    d += '<pattern id="hx" width="24" height="24" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><path d="M0 0H24M0 0V24" stroke="%s" stroke-width="1.600" opacity=".35"/></pattern>' % BRASS
    o = '<rect x="2" y="2" width="236" height="332" rx="18" fill="#D9C8A2"/><rect x="12" y="12" width="216" height="312" rx="11" fill="url(#bk)"/>'
    o += '<rect x="12" y="12" width="216" height="312" rx="11" fill="url(#hx)"/><rect x="22" y="22" width="196" height="292" rx="7" fill="none" stroke="%s" stroke-width="2.500"/>' % BRASS
    # wax seal
    o += '<path d="M120 106C141 101 151 113 165 119C181 127 178 143 184 158C190 176 177 187 172 201C165 218 147 216 132 223C115 231 104 219 89 214C71 209 70 194 63 180C54 163 64 152 67 137C71 119 87 118 98 111C105 106 112 108 120 106Z" fill="#7C1B31"/>'
    o += '<circle cx="122" cy="165" r="44" fill="#A92F49"/><circle cx="122" cy="165" r="44" fill="none" stroke="#5E1224" stroke-width="4"/>'
    dm, m = mark(122, 165, 56, "sm", "#6B1629", "#6B1629")
    return svg(240, 336, o + m, d + dm)


# ---------------------------------------------------------------- gloves, 300 x 420, reaching up
def glove(leather, sleeve, trim, ragged):
    hi, lo = light(leather, .28), dark(leather, .5)
    d = lin("sl", [(0, light(sleeve, .1)), (.5, sleeve), (1, dark(sleeve, .55))], 0, 0, 1, 0) + SHADOW
    d += lin("gl", [(0, light(leather, .16)), (.6, leather), (1, dark(leather, .35))], .1, 0, .9, 1)
    fingers = (("M98 214L82 118", 38), ("M130 206L124 82", 40), ("M165 206L168 80", 40), ("M197 216L210 108", 36))
    thumb = "M92 268C64 252 44 226 38 190"
    palm = "M80 212C82 186 214 186 218 214C224 262 214 292 204 322H98C86 292 76 262 80 212Z"
    shade = "".join(S(f, "#000", w + 8) for f, w in fingers) + S(thumb, "#000", 46) + P(palm, "#000")
    o = '<g transform="translate(8 14)" opacity=".42" filter="url(#b8)">%s%s</g>' % (shade, P("M78 330H222L258 420H42Z", "#000"))
    o += P("M92 326H208L246 420H54Z", "url(#sl)") + S("M150 346L152 420", dark(sleeve, .4), 3, 'opacity=".6"')
    o += S(thumb, lo, 45) + S(thumb, leather, 39) + S("M84 256C62 240 50 220 45 196", hi, 5, 'opacity=".55"')
    for f, w in fingers:
        o += S(f, lo, w + 6) + S(f, leather, w)
    o += P(palm, "url(#gl)", 'stroke="%s" stroke-width="3"' % lo)
    # seams, knuckles and folds
    for (f, w), (x, y) in zip(fingers, ((99, 214), (131, 206), (165, 206), (196, 215))):
        o += S("M%g %gq0 -8 -1 -16" % (x, y + 40), lo, 3, 'opacity=".55"')
        o += '<ellipse cx="%g" cy="%g" rx="15" ry="9" fill="%s" opacity=".5"/>' % (x, y, hi)
    for x, y, s in ((86, 142, 1), (125, 122, 1), (168, 120, 1), (205, 142, 1)):
        o += S("M%g %gq10 5 20 0" % (x - 10, y), lo, 3, 'opacity=".6"')
    for x0, y0, x1, y1 in ((74, 124, 82, 176), (114, 86, 118, 156), (158, 84, 156, 154), (202, 112, 194, 172)):
        o += S("M%g %gL%g %g" % (x0, y0, x1, y1), hi, 4.5, 'opacity=".5"')
    # cuff
    o += '<rect x="82" y="308" width="136" height="34" rx="11" fill="%s"/><rect x="82" y="308" width="136" height="12" rx="6" fill="%s"/>' % (dark(trim, .2), light(trim, .12))
    if ragged:
        for x in range(92, 214, 13):
            o += S("M%g 312v24" % x, dark(trim, .5), 2.4, 'opacity=".6"')
    else:
        for y in (356, 378, 400):
            o += '<circle cx="%g" cy="%g" r="6" fill="%s"/><circle cx="%g" cy="%g" r="2" fill="#FBE7B2"/>' % (182 + (y - 356) * .3, y, BRASS, 180 + (y - 356) * .3, y - 2)
    return svg(300, 420, o, d)


# ---------------------------------------------------------------- lamp and candle
def hanging_lamp():
    d = LAMP_DEFS + rad("hg", [(0, "#FFE9B0", .55), (1, "#FFE9B0", 0)])
    return svg(260, 170, '<ellipse cx="130" cy="112" rx="128" ry="56" fill="url(#hg)"/>' + lamp(130, 110, 1, 130), d)


def candle(w=120, h=170, x=60):
    """Without its flame, which the app draws. The wick ends at 60, 32."""
    d = lin("wx", [(0, "#A98F62"), (.3, "#F3E3BD"), (.65, "#DCC594"), (1, "#8D7347")], 0, 0, 1, 0)
    d += lin("tn", [(0, "#4B4F4C"), (.35, "#A3A8A2"), (.7, "#6B706B"), (1, "#2F3230")], 0, 0, 1, 0)
    o = P(el(x + 4, 150, 52, 13), "#000", 'opacity=".45"')
    o += P(el(x, 146, 50, 13), "url(#tn)") + P(el(x, 143, 42, 9), "#2B2E2C") + P("M%g 122H%gV143A24 6 0 0 1 %g 143Z" % (x - 24, x + 24, x - 24), "url(#tn)")
    o += P("M%g 48C%g 44 %g 44 %g 48V124A19 5 0 0 1 %g 124Z" % (x - 19, x - 14, x + 14, x + 19, x - 19), "url(#wx)")
    o += P("M%g 50C%g 78 %g 92 %g 92C%g 92 %g 70 %g 52Z" % (x - 19, x - 20, x - 18, x - 14, x - 10, x - 11, x - 9), "#FBF0D3")
    o += P(el(x, 48, 19, 5), "#FFF3D0") + P(el(x, 48, 12, 3), "#E8C987") + S("M%g 47C%g 42 %g 38 %g 33" % (x, x - 1, x + 1, x), "#2A1A12", 3.4)
    return svg(w, h, o, d)


# ---------------------------------------------------------------- the enemies, 240 x 240
def plate(tint, inner, defs=""):
    """A dark portrait lit from above, to be clipped to a circle."""
    d = rad("bg", [(0, light(tint, .22)), (.6, tint), (1, dark(tint, .7))], .5, .3, .8) + SHADOW + defs
    return svg(240, 240, P("M0 0H240V240H0Z", "url(#bg)") + inner, d)


def coat(col):
    return P("M24 240C28 186 70 172 120 172S212 186 216 240Z", col) + S("M120 176V240", dark(col, .4), 3)


def hood(col, face=""):
    o = coat(dark(col, .2)) + P("M120 34C168 34 186 84 180 132C176 168 158 194 120 196C82 194 64 168 60 132C54 84 72 34 120 34Z", col)
    return o + P("M120 62C150 62 162 98 158 130C154 158 142 176 120 178C98 176 86 158 82 130C78 98 90 62 120 62Z", "#0C0709") + face


def stranger():
    eyes = "".join('<ellipse cx="%g" cy="122" rx="6" ry="3.400" fill="#F2CD7E" opacity=".85"/>' % x for x in (104, 136))
    return plate("#3A2A2E", hood("#4A3A3C", eyes))


def mirror():
    d = lin("gls", [(0, "#EDF5F6"), (.45, "#8FA9B2"), (.55, "#5E7A85"), (1, "#B9CDD3")], 0, 0, 1, 1)
    o = P("M106 178H134L140 236H100Z", BRASS_LO) + P(el(120, 108, 70, 84), BRASS_LO) + P(el(120, 106, 66, 80), BRASS) + P(el(120, 106, 54, 68), "url(#gls)")
    o += P("M120 66C140 66 148 84 145 104C143 118 135 130 128 133C140 138 154 144 158 152C146 166 134 174 120 174S94 166 82 152C86 144 100 138 112 133C105 130 97 118 95 104C92 84 100 66 120 66Z", "#2E434C", 'opacity=".75"')
    o += S("M84 78L104 52M88 96L122 48", "#FFFFFF", 5, 'opacity=".6"') + "".join('<circle cx="%g" cy="%g" r="7" fill="%s"/>' % (120 + 66 * math.cos(a), 106 + 80 * math.sin(a), BRASS_HI) for a in (0, math.pi / 2, math.pi, -math.pi / 2))
    return plate("#33474F", o, d)


def widow():
    o = coat("#17101A") + P("M104 180V150H136V180C128 188 112 188 104 180Z", "#C9AD9E")
    o += P("M120 58C150 58 160 88 157 116C154 142 138 162 120 162S86 142 83 116C80 88 90 58 120 58Z", "#E6CFC0")
    o += P("M99 146C106 139 113 141 120 143C127 141 134 139 141 146C134 153 106 153 99 146Z", "#9B1F3A", 'transform="translate(12 13) scale(.9)"')
    o += S("M96 112q9 -6 18 0M126 112q9 -6 18 0", "#2A1720", 4.5) + S("M104 124C102 132 104 138 101 144", "#6F8FA0", 3, 'opacity=".8"')
    veil = "M120 30C172 30 184 78 184 126C184 140 182 150 180 158C150 140 90 140 60 158C58 150 56 140 56 126C56 78 68 30 120 30Z"
    d = '<pattern id="vl" width="13" height="13" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><path d="M0 0H13M0 0V13" stroke="#0E0910" stroke-width="2.200"/></pattern>'
    o += P(veil, "#120C14", 'opacity=".42"') + P(veil, "url(#vl)", 'opacity=".85"') + P("M62 72C66 34 96 22 120 22S174 34 178 72C150 56 90 56 62 72Z", "#17101A")
    for x, y, r in ((160, 48, 15), (146, 40, 11), (170, 60, 10)):
        o += '<circle cx="%g" cy="%g" r="%g" fill="#8E2438"/><path d="M%g %ga%g %g 0 1 1 %g 0" fill="none" stroke="#C4566C" stroke-width="2.500"/>' % (x, y, r, x - r * .5, y, r * .5, r * .5, r)
    return plate("#4A2C44", o, d)


def snake():
    g, hi, lo = "#5F7F3C", "#94B25A", "#344A22"
    body = "M58 214C120 236 206 218 196 176C188 142 96 164 86 124C80 98 104 86 120 82"
    o = S(body, "#000", 44, 'opacity=".4" filter="url(#b8)" transform="translate(6 10)"') + S(body, lo, 42) + S(body, g, 36) + S(body, hi, 10, 'opacity=".5" stroke-dasharray="2 17"')
    o += P("M120 22C152 22 168 50 160 76C154 98 138 112 120 114C102 112 86 98 80 76C72 50 88 22 120 22Z", g, 'stroke="%s" stroke-width="4"' % lo)
    o += P("M120 30C136 30 144 44 140 60L120 78L100 60C96 44 104 30 120 30Z", hi, 'opacity=".45"')
    for x in (98, 142):
        o += P(el(x, 66, 11, 9), "#F4C64B") + P(el(x, 66, 2.8, 8.4), "#160D05")
    o += S("M120 112V136M120 136L110 150M120 136L130 150", "#C22E48", 5) + S("M112 100h1M127 100h1", lo, 5)
    return plate("#33402A", o)


def gambler():
    o = coat("#2A3B55") + P("M104 160H136V186L120 204L104 186Z", "#E2B491") + P("M96 184L120 212L144 184L152 200L120 236L88 200Z", "#F1E6D0")
    o += P("M120 64C150 64 158 90 154 118C151 144 138 166 120 166S89 144 86 118C82 90 90 64 120 64Z", "#F0C6A2")
    o += P("M44 84C76 70 164 70 196 84C196 96 160 100 120 100S44 96 44 84Z", "#171D29") + P("M78 82C76 44 86 28 98 32C110 36 130 36 142 32C154 28 164 44 162 82C140 92 100 92 78 82Z", "#222B3B") + P("M78 74C100 84 140 84 162 74V84C140 94 100 94 78 84Z", BRASS)
    o += P("M101 143C114 150 128 150 141 138C137 156 107 158 101 143Z", "#7E2432") + S("M97 114h12M131 114h12", "#1D1410", 5) + S("M100 136C110 130 116 134 120 134S130 130 140 136", "#3A2418", 5)
    for x, y, r, pips in ((52, 188, -16, ((0, 0), (-11, -11), (11, 11))), (192, 194, 14, ((-11, -11), (11, 11), (-11, 11), (11, -11), (0, 0)))):
        o += '<g transform="translate(%g %g) rotate(%g)"><rect x="-23" y="-20" width="48" height="48" rx="9" fill="#000" opacity=".4"/><rect x="-24" y="-24" width="48" height="48" rx="9" fill="%s"/>%s</g>' % (
            x, y, r, IVORY, "".join('<circle cx="%g" cy="%g" r="4.600" fill="#8E2438"/>' % p for p in pips))
    return plate("#4F2E1F", o)


def general():
    o = coat("#4A5238") + P("M104 158H136V188H104Z", "#C99B7C") + P("M84 180L120 198L156 180L162 196L120 220L78 196Z", "#39402B")
    o += P("M120 62C150 62 157 90 154 118C151 146 138 168 120 168S89 146 86 118C83 90 90 62 120 62Z", "#DDB192")
    o += P("M68 80C70 46 92 28 120 28S170 46 172 80C150 70 90 70 68 80Z", "#4A5238") + P("M66 78C90 66 150 66 174 78V90C150 80 90 80 66 90Z", "#8E2438") + P("M70 90C96 80 144 80 170 90C160 104 80 104 70 90Z", "#14160F")
    o += P("M120 40l5 10 11 1-8 8 2 11-10-5-10 5 2-11-8-8 11-1Z", BRASS_HI)
    o += P("M88 138C96 126 112 128 120 134C128 128 144 126 152 138C146 152 130 148 120 142C110 148 94 152 88 138Z", "#ECE6DA") + S("M92 108l18 4M148 108l-18 4", "#ECE6DA", 6)
    o += '<circle cx="136" cy="120" r="11" fill="none" stroke="%s" stroke-width="3.500"/><circle cx="104" cy="120" r="3.600" fill="#1D1410"/><circle cx="136" cy="120" r="3.600" fill="#1D1410"/>' % BRASS + S("M147 122C158 140 156 160 150 180", BRASS, 2)
    for i, c in enumerate(("#8E2438", "#2B63A8", BRASS)):
        o += P("M%g 204h13v14h-13Z" % (54 + i * 16), c) + '<circle cx="%g" cy="224" r="6.500" fill="%s"/>' % (60.5 + i * 16, BRASS_HI)
    return plate("#39412E", o)


# ---------------------------------------------------------------- the poster, 800 x 600
def poster(pics):
    """Two gloves, two cards, one lamp. pics: file names of rendered pictures."""
    w, h = 800, 600
    d = LAMP_DEFS + SHADOW + rad("rm", [(0, "#5A3B25"), (.6, "#2C1B14"), (1, "#0E0808")], .5, .5, .75)
    d += rad("fl", [(0, "#FFD98A", .75), (.4, "#FFB45A", .22), (1, "#FFB45A", 0)])
    o = P("M0 0H800V600H0Z", "url(#rm)")
    for i in range(1, 7):
        o += S("M0 %gH800" % (i * 88), "#0B0605", 4, 'opacity=".65"') + S("M0 %gH800" % (i * 88 + 4), "#A0714A", 1.5, 'opacity=".22"')
    r = random.Random(7)
    for _ in range(46):
        x, y, n = r.uniform(-60, 760), r.uniform(6, 594), r.uniform(60, 240)
        o += S("M%g %gq%g %g %g 0" % (x, y, n / 2, r.uniform(-6, 6), n), "#0B0605", 1.6, 'opacity=".28"')
    o += P("M400 90L30 600H770Z", "url(#cone)", 'filter="url(#s20)"')
    img = lambda n, x, y, ww, hh, t="": '<g transform="%s"><image href="%s" x="%g" y="%g" width="%g" height="%g"/></g>' % (t, pics[n], x, y, ww, hh)
    for x, y, n, rot in ((286, 330, "back", -8), (514, 330, "betray", 7)):
        o += '<g transform="translate(%g %g) rotate(%g)"><rect x="-86" y="-114" width="178" height="244" rx="14" fill="#000" opacity=".5" filter="url(#b8)"/>%s</g>' % (x, y, rot, img(n, -86, -120.4, 172, 240.8))
    o += img("glove_other", -110, -154, 220, 308, "translate(118 346) rotate(74)") + img("glove_you", -110, -154, 220, 308, "translate(692 352) rotate(-74) scale(-1 1)")
    o += '<circle cx="400" cy="430" r="190" fill="url(#fl)"/>' + img("candle", 340, 412, 120, 170)
    o += P("M400 372C412 394 418 408 418 420C418 434 410 444 400 444S382 434 382 420C382 408 388 394 400 372Z", "#FFB23E") + P("M400 398C407 412 410 420 410 427C410 436 406 441 400 441S390 436 390 427C390 420 393 412 400 398Z", "#FFF3C4")
    return svg(w, h, o + lamp(400, 66, 1, 120), d)


def table():
    return {"share": (card_share(), 240, 336), "betray": (card_betray(), 240, 336), "back": (card_back(), 240, 336),
            "glove_you": (glove("#6E4427", "#3B4A3A", "#54422F", False), 300, 420), "glove_other": (glove("#2E2B30", "#4B2A2C", "#5C5148", True), 300, 420),
            "lamp": (hanging_lamp(), 260, 170), "candle": (candle(), 120, 170)}


def main(what):
    tot = 0
    if "table" in what:
        for n, im in render(table(), "truce", 2).items():
            tot += webp(im, OUT / (n + ".webp"), 84, 90)
    if "enemies" in what:
        r = render({f.__name__: (f(), 240, 240) for f in (stranger, mirror, widow, snake, gambler, general)}, "enemies", 2)
        for n, im in r.items():
            tot += webp(dither(im, 1), OUT / (n + ".webp"), 80, opaque=True)
    if "poster" in what:
        import build_ui
        pics = {p.stem: build_ui.embed(p) for p in OUT.glob("*.webp")}
        im = render({"game_truce": (poster(pics), 800, 600)}, "truce_poster", 2)["game_truce"]
        tot += webp(im.resize((640, 480), Image.LANCZOS), ASSETS / "ui/game_truce.webp", 80, opaque=True)
    print("truce: %.0f KB" % (tot / 1024))


if __name__ == "__main__":
    main(sys.argv[1:] or ["table", "enemies", "poster"])
