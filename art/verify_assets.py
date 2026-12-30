#!/usr/bin/env python3
"""Checks every asset promised in docs/ARCHITECTURE.md section 4, plus the launcher and splash files.

Exit code 0 when everything is present, the right size, decodable and inside the budget.
"""
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
A = ROOT / "assets"
BUDGET = 6 * 1024 * 1024
RANKS, SUITS = "a23456789tjqk", "shdc"
errors = []
checked = 0


def bad(msg):
    errors.append(msg)


def image(path, w, h, alpha=None):
    """alpha: True needs transparent pixels, False needs a fully opaque image, None does not care."""
    global checked
    checked += 1
    path = Path(path)
    if not path.is_file():
        return bad("missing   %s" % path.relative_to(ROOT))
    try:
        im = Image.open(path)
        im.load()
    except Exception as e:
        return bad("unreadable %s (%s)" % (path.relative_to(ROOT), e))
    if im.size != (w, h):
        bad("size      %s is %dx%d, expected %dx%d" % (path.relative_to(ROOT), *im.size, w, h))
    lo = im.convert("RGBA").getchannel("A").getextrema()[0]
    if alpha is True and lo == 255:
        bad("opaque    %s should have transparency" % path.relative_to(ROOT))
    if alpha is False and lo < 255:
        bad("alpha     %s must be opaque" % path.relative_to(ROOT))
    if alpha == "none" and im.mode not in ("RGB", "L", "P"):
        bad("channel   %s must not carry an alpha channel" % path.relative_to(ROOT))


def audio(name, lo, hi, channels):
    global checked
    checked += 1
    p = A / "audio" / (name + ".mp3")
    if not p.is_file():
        return bad("missing   assets/audio/%s.mp3" % name)
    info = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=codec_name,sample_rate,channels", "-of", "json", str(p)],
                          capture_output=True, text=True)
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", str(p), "-f", "f32le", "-ac", str(channels), "-"], capture_output=True)
    if info.returncode or r.returncode or r.stderr:
        return bad("decode    %s.mp3 %s" % (name, r.stderr.decode()[:120]))
    s = json.loads(info.stdout)["streams"][0]
    if (s["codec_name"], s["sample_rate"], s["channels"]) != ("mp3", "44100", channels):
        bad("format    %s.mp3 is %s" % (name, s))
    x = np.frombuffer(r.stdout, "<f4").astype(float).reshape(-1, channels)
    d, peak = len(x) / 44100, np.abs(x).max()
    if not lo <= d <= hi:
        bad("length    %s.mp3 is %.2f s, expected %.2f to %.2f" % (name, d, lo, hi))
    if peak > 10 ** (-1 / 20) or peak < 10 ** (-12 / 20):
        bad("level     %s.mp3 peaks at %.1f dBFS" % (name, 20 * np.log10(max(peak, 1e-9))))
    if abs(x.mean()) > .002:
        bad("offset    %s.mp3 has a DC offset of %.4f" % (name, x.mean()))
    if name == "lounge":
        jump, step = np.abs(x[-1] - x[0]).max(), np.abs(np.diff(x, axis=0)).max()
        if jump > step:
            bad("loop      lounge.mp3 jumps %.4f at the loop point" % jump)
    elif int(np.argmax(np.abs(x).max(1) > .05 * peak)) > .03 * 44100:
        bad("late      %s.mp3 starts with silence" % name)


# cards
for s in SUITS:
    for r in RANKS:
        image(A / "cards/standard" / (r + s + ".webp"), 360, 504, True)
for s in "dc":
    for r in RANKS:
        image(A / "cards/four_color" / (r + s + ".webp"), 360, 504, True)
for n in ("river", "garnet", "midnight", "brass"):
    image(A / "cards/backs" / (n + ".webp"), 360, 504, True)
# avatars
for n in ("finn tilly biscuit rocco bruno olive vera magnus silas duchess "
          "panda tiger frog koala lion penguin octopus dog").split():
    image(A / "avatars" / (n + ".webp"), 320, 320, False)
# chips, table, brand, menus
for v in (1, 5, 25, 100, 500, 1000, 5000, 25000):
    image(A / "chips" / ("%d.webp" % v), 160, 160, True)
    image(A / "chips" / ("tilt_%d.webp" % v), 160, 112, True)
image(A / "table/felt.webp", 512, 512, False)
image(A / "table/rail.webp", 512, 512, False)
image(A / "table/emblem.webp", 800, 400, True)
image(A / "table/dealer.webp", 128, 128, True)
image(A / "brand/mark.webp", 384, 384, True)
image(A / "brand/wordmark.webp", 1120, 336, True)
image(A / "brand/wordmark_light.webp", 1120, 336, True)
for n in ("single", "multi", "blackjack"):
    image(A / ("ui/mode_%s.webp" % n), 640, 480, False)
image(A / "ui/trophy.webp", 384, 384, True)
image(A / "ui/empty_lan.webp", 384, 384, True)
# The Truce
for n in ("share", "betray", "back"):
    image(A / ("truce/%s.webp" % n), 240, 336, True)
for n in ("glove_you", "glove_other"):
    image(A / ("truce/%s.webp" % n), 300, 420, True)
image(A / "truce/lamp.webp", 260, 170, True)
image(A / "truce/candle.webp", 120, 170, True)
for n in "stranger mirror widow snake gambler general".split():
    image(A / ("truce/%s.webp" % n), 240, 240, False)
image(A / "ui/game_truce.webp", 640, 480, False)
# sound
for n in "deal flip check bet collect fold turn tick win lose tap allin join leave emote heart share betray".split():
    audio(n, .04, 2.6, 1)
audio("lounge", 40, 60, 2)

# launcher icons and splash
R = ROOT / "android/app/src/main/res"
for q, k in (("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)):
    image(R / ("mipmap-%s/ic_launcher.png" % q), int(48 * k), int(48 * k), True)
    for layer, al in (("foreground", True), ("monochrome", True), ("background", False)):
        image(R / ("mipmap-%s/ic_launcher_%s.png" % (q, layer)), int(108 * k), int(108 * k), al)
    image(R / ("drawable-%s/splash_mark.png" % q), int(144 * k), int(144 * k), True)
    image(R / ("drawable-%s/splash_icon.png" % q), int(288 * k), int(288 * k), True)
import xml.dom.minidom
for f in ("mipmap-anydpi-v26/ic_launcher.xml", "drawable/launch_background.xml", "drawable-v21/launch_background.xml", "values/styles.xml",
          "values-night/styles.xml", "values-v31/styles.xml", "values-night-v31/styles.xml", "values/splash_colors.xml"):
    checked += 1
    try:
        t = (R / f).read_text()
        xml.dom.minidom.parseString(t)
        if f.endswith("styles.xml") and not ('"LaunchTheme"' in t and '"NormalTheme"' in t):
            bad("theme     %s lost a theme name" % f)
    except Exception as e:
        bad("xml       %s (%s)" % (f, e))
I = ROOT / "ios/Runner/Assets.xcassets"
for e in json.loads((I / "AppIcon.appiconset/Contents.json").read_text())["images"]:
    n = round(float(e["size"].split("x")[0]) * int(e["scale"][0]))
    image(I / "AppIcon.appiconset" / e["filename"], n, n, "none")
for s in ("", "@2x", "@3x"):
    n = 160 * int(s[1] if s else 1)
    image(I / ("LaunchImage.imageset/LaunchImage%s.png" % s), n, n, True)
for n in (192, 512):
    image(ROOT / ("web/icons/Icon-%d.png" % n), n, n)
    image(ROOT / ("web/icons/Icon-maskable-%d.png" % n), n, n, False)
for n in (16, 24, 32, 48, 64, 128, 256, 512):
    image(ROOT / ("linux/icons/hicolor/%dx%d/apps/com.warhouse.app.png" % (n, n)), n, n, True)
image(ROOT / "web/favicon.png", 48, 48)
image(ROOT / "art/store/feature_graphic.png", 1024, 500, "none")
image(ROOT / "art/store/icon_512.png", 512, 512, "none")

# budget
total = 0
for d in sorted(p for p in A.iterdir() if p.is_dir()):
    n = sum(f.stat().st_size for f in d.rglob("*") if f.is_file())
    total += n
    print("%-8s %6.0f KB" % (d.name, n / 1024))
print("%-8s %6.0f KB of %d KB" % ("total", total / 1024, BUDGET / 1024))
if total > BUDGET:
    bad("budget    assets are over 6 MB")
print("%d files checked, %d problems" % (checked, len(errors)))
for e in errors:
    print("  " + e)
sys.exit(1 if errors else 0)
