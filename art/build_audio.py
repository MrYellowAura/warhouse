"""All sound, synthesised with numpy and encoded with ffmpeg.

Usage: python3 art/build_audio.py [names...]
"""
import subprocess
import sys

import numpy as np

from whlib import ASSETS, TMP

SR = 44100
OUT = ASSETS / "audio"


def rng(seed):
    return np.random.default_rng(seed)


def t_(d):
    return np.arange(int(d * SR)) / SR


def band(x, lo, hi, order=4):
    """Zero-phase band-pass through the FFT."""
    f = np.fft.rfftfreq(len(x), 1 / SR) + 1e-6
    g = 1 / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def noise(d, lo, hi, seed, order=3):
    n = band(rng(seed).standard_normal(int(d * SR) + 2048), lo, hi, order)[1024:1024 + int(d * SR)]
    return n / np.abs(n).max()


def env(d, a, r, curve=2.):
    """Fast attack a, decay to zero over the rest with the given curve."""
    t = t_(d)
    return np.minimum(1, t / max(a, 1e-4)) * np.clip(1 - np.maximum(0, t - a) / max(r, 1e-4), 0, 1) ** curve


class Mix:
    def __init__(self, d, ch=1):
        self.x = np.zeros(int(d * SR))

    def add(self, at, s, g=1.):
        i = int(at * SR)
        n = min(len(s), len(self.x) - i)
        if n > 0:
            self.x[i:i + n] += s[:n] * g
        return self


# ---------------------------------------------------------------- objects
def modes(d, fs, taus, amps, seed=0):
    t = t_(d)
    r = rng(seed)
    return sum(a * np.exp(-t / tau) * np.sin(2 * np.pi * f * t + r.uniform(0, .5)) for f, tau, a in zip(fs, taus, amps))


def chip(seed, bright=1.):
    """One clay chip landing on another: inharmonic, gone in about 30 ms, with a small rebound."""
    r = rng(seed)
    f0 = r.uniform(2350, 3300) * bright
    d = .085
    fs = f0 * np.array([1, 1.47, 2.09, 2.83, .43])
    ta = np.array([.0105, .0075, .005, .0032, .013]) * r.uniform(.85, 1.2)
    am = np.array([1, .62, .42, .22, .55]) * r.uniform(.7, 1.15, 5)
    x = modes(d, fs, ta, am, seed)
    x += .75 * noise(d, 1800, 9000, seed + 1) * np.exp(-t_(d) / .0022)
    b = int(r.uniform(.017, .030) * SR)
    y = x.copy()
    y[b:] += .32 * x[:-b]
    y[:18] *= np.linspace(0, 1, 18)
    return y


def slide(d, lo, hi, seed, up=True):
    """Card stock moving over cloth: two noise bands cross-fading as it speeds up or slows down."""
    t = np.linspace(0, 1, int(d * SR))
    a, b = noise(d, lo, hi * .6, seed), noise(d, lo * 1.8, hi, seed + 5)
    mix = t if up else 1 - t
    flutter = 1 + .35 * np.interp(t, np.linspace(0, 1, 14), rng(seed + 9).uniform(-1, 1, 14))
    return (a * (1 - mix) + b * mix) * np.sin(np.pi * t ** .62) ** 1.4 * flutter


def snap(seed, body=210., bright=5200, low=.30):
    """Stiff card meeting a surface."""
    d = .07
    x = noise(d, 1300, bright, seed) * np.exp(-t_(d) / .0042)
    x += low * modes(d, [body, body * 1.9, 940], [.017, .010, .006], [1, .6, .6], seed)
    x[:14] *= np.linspace(0, 1, 14)
    return x


def knock(seed, f=205.):
    """Knuckle on a padded wooden rail."""
    d = .19
    x = modes(d, [f, f * 1.72, f * 2.63, f * 4.1, f * 6.3], [.040, .026, .017, .010, .006], [.85, .9, .72, .46, .28], seed)
    x += .42 * noise(d, 250, 2600, seed) * np.exp(-t_(d) / .0065)
    x[:22] *= np.linspace(0, 1, 22)
    return x


def ep(f, d, vel=.7, rel=.12, tine=1.):
    """Electric piano: sine body, FM tine that dies first, a hint of bark when struck harder."""
    t = t_(d + rel)
    k = np.clip(330 / f, .5, 1.8)
    body = np.exp(-t / (1.55 * k)) * .8 + np.exp(-t / (.34 * k)) * .2
    ix = vel * (1.05 * np.exp(-t / (.55 * k)) + .15)
    x = np.sin(2 * np.pi * f * t + ix * np.sin(2 * np.pi * f * t + .3)) * body
    x += tine * .11 * vel * np.sin(2 * np.pi * f * 14.01 * t if f * 14 < 9000 else 2 * np.pi * f * 7.02 * t) * np.exp(-t / .055)
    x += .10 * np.sin(2 * np.pi * 2.003 * f * t) * np.exp(-t / (.8 * k))
    e = np.minimum(1, t / .004)
    n = int(rel * SR)
    e[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2
    return x * e * vel


def bell(f, d, seed=0):
    t = t_(d)
    x = modes(d, [f, f * 2.0, f * 2.76, f * 4.07, f * .5], [.34, .20, .085, .035, .30], [1, .34, .20, .10, .22], seed)
    return x * np.minimum(1, t / .003) * np.clip((d - t) / .12, 0, 1)


def midi(n):
    return 440 * 2 ** ((n - 69) / 12)


def verb(x, tail=.5, wet=.16, seed=77, lo=200, hi=5200):
    """Small warm room, for the tonal cues."""
    ir = noise(tail, lo, hi, seed) * np.exp(-t_(tail) / (tail / 5.5))
    ir /= np.sqrt((ir ** 2).sum())
    n = len(x) + len(ir)
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[:len(x)]
    return x + wet * y


# ---------------------------------------------------------------- one-shots
def s_deal():
    m = Mix(.21)
    m.add(0, slide(.135, 1500, 7200, 21), .95).add(.112, snap(3, 230, 4600), .70)
    return m.x


def s_flip():
    m = Mix(.20)
    m.add(0, snap(12, 420, 7800), .42).add(.012, slide(.085, 1900, 8800, 31), .80).add(.078, snap(14, 300, 6200, .24), .95)
    return m.x


def s_check():
    m = Mix(.36)
    m.add(0, knock(5, 212), .86).add(.132, knock(8, 202), 1.0)
    return m.x


def clicks(m, times, g0=1., seed=100):
    r = rng(seed)
    for i, t in enumerate(times):
        m.add(t, chip(seed + i * 3, r.uniform(.86, 1.16)), g0 * r.uniform(.55, 1.))
    return m


def s_bet():
    m = clicks(Mix(.34), [0, .041, .088, .121, .176], 1., 210)
    m.add(0, modes(.12, [150, 262], [.022, .014], [1, .6]), .30)
    return m.x


def s_collect():
    r = rng(4)
    ts = np.sort(np.concatenate([[0], r.beta(1.5, 2.1, 17) * .56 + .01]))
    m = clicks(Mix(.78), ts, .8, 400)
    m.add(0, slide(.56, 700, 4200, 44), .20)
    return m.x


def s_allin():
    r = rng(6)
    ts = np.sort(np.concatenate([[.02], r.beta(1.9, 1.7, 25) * .66 + .03, .80 + r.uniform(0, .16, 6)]))
    m = clicks(Mix(1.25), ts, .74, 700)
    m.add(0, slide(.74, 500, 3600, 54), .30)
    t = t_(.42)
    m.add(.70, np.sin(2 * np.pi * (62 * t + 26 * .05 * (1 - np.exp(-t / .05)))) * np.exp(-t / .085) * np.minimum(1, t / .004), .95)
    m.add(.70, knock(17, 128), .40)
    return m.x


def s_fold():
    m = Mix(.32)
    m.add(0, slide(.23, 550, 3400, 61, up=False), .75).add(.19, band(np.pad(snap(23, 150, 2400), (4000, 4000)), 60, 2600)[3960:3960 + int(.1 * SR)], .62)
    return m.x


def s_turn():
    m = Mix(1.0)
    m.add(0, bell(midi(76), .85, 1), .80).add(.145, bell(midi(81), .85, 2), .92)
    return verb(m.x, .45, .14)


def s_tick():
    d = .055
    x = modes(d, [1480, 2390, 3720], [.0085, .005, .003], [1, .5, .25], 2) + .3 * noise(d, 1500, 6500, 71) * np.exp(-t_(d) / .0016)
    x[:12] *= np.linspace(0, 1, 12)
    return x


def s_win():
    m = Mix(2.1)
    for i, (n, at) in enumerate(((50, 0), (57, .07), (62, .15), (66, .24), (69, .33), (73, .43), (76, .54))):
        m.add(at, ep(midi(n), 1.95 - at, .62 + .02 * i, .35, .8), [.55, .42, .5, .52, .52, .50, .62][i])
    m.add(.54, bell(midi(88), 1.2, 4), .10)
    return verb(m.x, .9, .20)


def s_lose():
    m = Mix(1.45)
    for n, at, g in ((69, 0, .8), (72, 0, .42), (67, .24, .74), (70, .24, .40), (62, .50, .85), (65, .50, .5), (50, .50, .45)):
        m.add(at, ep(midi(n), .22 if at < .5 else .72, .42, .16, .15), g)
    return verb(band(np.pad(m.x, (0, 4000)), 60, 1900, 2)[:len(m.x)], .6, .16)


def s_tap():
    d = .06
    x = modes(d, [620, 1180, 2050], [.010, .006, .0035], [1, .42, .2], 3) + .22 * noise(d, 900, 5200, 81) * np.exp(-t_(d) / .0018)
    x[:20] *= np.linspace(0, 1, 20)
    return x


def s_join():
    m = Mix(.62)
    m.add(0, ep(midi(67), .16, .55, .12, .9), .8).add(.105, ep(midi(74), .34, .6, .16, .9), .95)
    return verb(m.x, .35, .12)


def s_leave():
    m = Mix(.62)
    m.add(0, ep(midi(74), .16, .45, .12, .5), .8).add(.115, ep(midi(67), .34, .45, .16, .5), .9)
    return verb(band(np.pad(m.x, (0, 3000)), 80, 3000, 2)[:len(m.x)], .35, .12)


def s_emote():
    d = .15
    t = t_(d)
    f = 340 + 620 * (1 - np.exp(-t / .030))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .034) * np.minimum(1, t / .003)
    m = Mix(.24).add(0, x, .9).add(.068, np.sin(2 * np.pi * np.cumsum(f * 1.34) / SR) * np.exp(-t / .028) * np.minimum(1, t / .003), .75)
    return m.x


def s_heart():
    """Two beats, felt more than heard."""
    m = Mix(.62)
    for at, g in ((0, 1), (.21, .72)):
        t = t_(.24)
        x = np.sin(2 * np.pi * (52 * t + 34 * .03 * (1 - np.exp(-t / .03)))) * np.exp(-t / .060) * np.minimum(1, t / .006)
        # Small speakers have no bass, so a little of the body sits higher.
        m.add(at, x + .28 * modes(.24, [128, 196], [.034, .022], [1, .5], 9), g)
    return m.x


def s_share():
    m = Mix(1.25)
    for i, n in enumerate((62, 69, 74, 78)):
        m.add(.05 * i, ep(midi(n), .75, .5, .3, .5), .5)
    return verb(m.x, .6, .2)


def s_betray():
    """A blade out of its sheath, and a low cluster under it."""
    m = Mix(1.2)
    d = .34
    m.add(0, slide(d, 2200, 9500, 91), .55)
    m.add(.05, modes(.6, [3150, 4720, 6240], [.13, .09, .05], [.5, .35, .2], 12) * np.minimum(1, t_(.6) / .03), .30)
    for n, g in ((38, .9), (39, .7), (45, .5)):
        m.add(.20, ep(midi(n), .7, .8, .28, .2), g)
    m.add(.20, knock(31, 92), .7)
    return verb(m.x, .5, .16)


# peak in dBFS: struck objects sit at -3, sustained tones a little lower so they do not sound louder
SHOTS = {"deal": (s_deal, -3), "flip": (s_flip, -3), "check": (s_check, -3), "bet": (s_bet, -3), "collect": (s_collect, -3),
         "fold": (s_fold, -3), "turn": (s_turn, -5), "tick": (s_tick, -3), "win": (s_win, -4), "lose": (s_lose, -4.5),
         "tap": (s_tap, -4), "allin": (s_allin, -3), "join": (s_join, -5), "leave": (s_leave, -5), "emote": (s_emote, -4),
         "heart": (s_heart, -3), "share": (s_share, -5), "betray": (s_betray, -4)}


def finish(x, peak, fade=.012):
    """No rumble, no offset, starts at once, ends silent, exact peak."""
    n = len(x)
    f = np.fft.rfftfreq(n * 2, 1 / SR)
    x = np.fft.irfft(np.fft.rfft(x, n * 2) * (f ** 4 / (f ** 4 + 34. ** 4)), n * 2)[:n]
    top = np.abs(x).max()
    i = max(0, int(np.argmax(np.abs(x) > top * .012)) - 24)
    x = x[i:]
    x[:24] *= np.linspace(0, 1, 24)
    e = len(x) - int(np.argmax(np.abs(x[::-1]) > top * .0012))
    x = x[:min(len(x), e + int(.01 * SR))]
    k = min(len(x), int(fade * SR))
    x[-k:] *= np.linspace(1, 0, k)
    x -= x.mean()
    x[-k:] *= np.linspace(1, 0, k)
    return x / np.abs(x).max() * 10 ** (peak / 20)


def encode(x, name, rate):
    """x: mono (n,) or stereo (n, 2)."""
    ch = 1 if x.ndim == 1 else 2
    pcm = (np.clip(x, -1, 1) * 32767).round().astype("<i2").tobytes()
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-map_metadata", "-1",
                    "-c:a", "libmp3lame", "-b:a", rate, "-id3v2_version", "0", "-write_xing", "1", str(OUT / (name + ".mp3"))],
                   input=pcm, check=True)


def decode(path, ch=1):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", str(ch), "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").astype(float)
    return x if ch == 1 else x.reshape(-1, ch)


# ---------------------------------------------------------------- the lounge bed
BPM = 72
BEAT = 60 / BPM
# (bass root, voicing) one bar each, sixteen bars in C with a borrowed iv
CHORDS = [
    (38, (53, 57, 60, 64)), (43, (53, 57, 59, 64)), (36, (52, 55, 59, 62)), (33, (55, 60, 64, 71)),
    (38, (53, 57, 60, 64)), (43, (53, 56, 59, 64)), (40, (55, 59, 62, 66)), (33, (55, 58, 61, 66)),
    (41, (52, 57, 60, 67)), (41, (51, 56, 60, 67)), (40, (55, 59, 62, 67)), (45, (55, 58, 61, 64)),
    (38, (53, 57, 60, 65)), (43, (53, 57, 60, 64)), (36, (52, 57, 59, 62)), (36, (52, 55, 57, 62)),
]
# sparse top line: (bar, beat, note, length in beats, velocity)
LINE = [(1, 2.5, 76, 1.2, .34), (2, 0.0, 74, 2.5, .36), (3, 2.0, 72, .8, .28), (3, 3.0, 76, 1.6, .34), (5, 1.5, 77, .8, .30), (5, 2.5, 76, 1.4, .32),
        (6, 2.0, 74, 2.0, .30), (8, 1.0, 79, 1.0, .34), (8, 2.5, 76, 1.8, .34), (9, 2.0, 75, 1.8, .32), (10, 1.5, 74, 1.6, .30), (11, 2.0, 73, 1.6, .28),
        (12, 1.0, 77, 1.2, .32), (13, 0.5, 76, .8, .30), (13, 2.0, 74, 1.4, .32), (14, 0.5, 71, 2.6, .30)]


def bass(f, d, vel):
    t = t_(d + .08)
    x = (np.sin(2 * np.pi * f * t) + .34 * np.sin(4 * np.pi * f * t + .4) * np.exp(-t / .5) + .13 * np.sin(6 * np.pi * f * t) * np.exp(-t / .22))
    x *= np.exp(-t / 1.25) * np.minimum(1, t / .012)
    n = int(.08 * SR)
    x[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2
    return x * vel


def lounge():
    N = int(round(len(CHORDS) * 4 * BEAT * SR))
    L, R, dry = np.zeros(N), np.zeros(N), np.zeros(N)
    r = rng(2024)

    def put(buf, at, s, g):
        idx = (int(at * SR) + np.arange(len(s))) % N          # everything wraps, so the tail meets the head
        np.add.at(buf, idx, s * g)

    last = len(CHORDS) - 1
    for b, (root, v) in enumerate(CHORDS):
        t0 = b * 4 * BEAT
        hits = [(0, 3.5 if b % 4 == 2 and b != last else 2.3, .50)] + ([(2.5, 1.35, .36)] if b % 4 != 2 and b != last else []) + ([(1.5, .7, .24)] if b % 4 == 1 else [])
        for at, ln, vel in hits:
            for i, n in enumerate(v):
                p = .5 + (n - 60) / 60
                s = ep(midi(n), ln * BEAT, vel * r.uniform(.88, 1.08), .55, .55)
                a = t0 + at * BEAT + i * r.uniform(.010, .022) + r.uniform(0, .008)
                put(L, a, s, .30 * math_pan(1 - p))
                put(R, a, s, .30 * math_pan(p))
        five = root + 7 if root + 7 < 47 else root - 5
        walk = [(0, root, 1.9, .62)]
        if b != last:
            walk += [(2, five, 1.3, .46)]
            nx = CHORDS[(b + 1) % len(CHORDS)][0]
            if b % 2 == 1:
                walk += [(3.5, nx + (1 if b % 4 == 1 else -1), .45, .34)]
        for at, n, ln, vel in walk:
            put(dry, t0 + at * BEAT, bass(midi(n), ln * BEAT, vel), .29)
        # brushes: a breath on two and four, a soft sweep under the bar
        if b != last:
            for bt in (1, 3):
                d = .24
                s = noise(d, 2600, 9000, 900 + b * 7 + bt, 2) * env(d, .012, .2, 2.4)
                put(L, t0 + bt * BEAT, s, .017 * r.uniform(.8, 1.1)); put(R, t0 + bt * BEAT + .0004, s, .021)
    for b, bt, n, ln, vel in LINE:
        s = ep(midi(n), ln * BEAT, vel, .7, .7)
        put(L, (b * 4 + bt) * BEAT + .012, s, .26); put(R, (b * 4 + bt) * BEAT + .012, s, .33)
    # slow stereo tremolo, a whole number of cycles per loop
    cyc = round(N / SR * .9)
    ph = 2 * np.pi * cyc * np.arange(N) / N
    L, R = L * (1 + .13 * np.sin(ph)), R * (1 - .13 * np.sin(ph))
    # circular room
    F = np.fft.rfft
    out = []
    for ch, x in enumerate((L, R)):
        d = 2.2
        ir = noise(d, 220, 3600, 500 + ch, 2) * np.exp(-t_(d) / .42)
        ir[:int(.018 * SR)] = 0
        ir /= np.sqrt((ir ** 2).sum())
        q = np.zeros(N); q[:len(ir)] = ir
        out.append(x + np.fft.irfft(F(x + .15 * dry) * F(q), N) * .30 + dry)
    y = np.stack(out, 1)
    # roll off the top, remove rumble (circular, so still seamless)
    f = np.fft.rfftfreq(N, 1 / SR)
    g = (f ** 4 / (f ** 4 + 32. ** 4)) / np.sqrt(1 + (f / 6500) ** 4)
    y = np.fft.irfft(np.fft.rfft(y, axis=0) * g[:, None], N, axis=0)
    # start the file at the quietest instant just before the first bar
    e = np.convolve((y ** 2).sum(1), np.ones(1102) / 1102, "same")
    w = int(.30 * SR)
    k = N - w + int(np.argmin(e[N - w:N - int(.03 * SR)]))
    y = np.roll(y, -k, 0)
    return y / np.abs(y).max() * 10 ** (-9 / 20)


def math_pan(p):
    return float(np.sin(np.clip(p, .2, .8) * np.pi / 2) * 1.2)


def stats(name):
    ch = 2 if name == "lounge" else 1
    x = decode(OUT / (name + ".mp3"), ch)
    m = x if ch == 1 else x.mean(1)
    pk = np.abs(x).max()
    w = min(len(m), int(.05 * SR))
    p = np.convolve(m * m, np.ones(w) / w, "valid").max()
    sp = np.abs(np.fft.rfft(m * np.hanning(len(m)))) ** 2
    f = np.fft.rfftfreq(len(m), 1 / SR)
    db = lambda v: 20 * np.log10(max(v, 1e-9))
    lead = np.argmax(np.abs(m) > pk * .05) / SR * 1000
    print("%-8s %6.2f s  peak %6.1f dB  rms %6.1f dB  loudest 50ms %6.1f dB  centroid %5.0f Hz  dc %+.5f  onset %4.1f ms  %4.0f KB" % (
        name, len(m) / SR, db(pk), db(np.sqrt((m ** 2).mean())), db(np.sqrt(p)), (sp * f).sum() / sp.sum(), m.mean(), lead,
        (OUT / (name + ".mp3")).stat().st_size / 1024))
    if name == "lounge":
        a, b = x[-1], x[0]
        step = np.abs(np.diff(x, axis=0)).max()
        edge = lambda q: db(np.sqrt((q ** 2).mean()))
        print("  loop: jump %.5f (largest step inside the piece %.5f), level last 50 ms %.1f dB, first 50 ms %.1f dB, whole %.1f dB" % (
            np.abs(a - b).max(), step, edge(x[-2205:]), edge(x[:2205]), edge(x)))


if __name__ == "__main__":
    names = sys.argv[1:] or list(SHOTS) + ["lounge"]
    for n in names:
        if n == "lounge":
            encode(lounge(), n, "96k")
        else:
            fn, pk = SHOTS[n]
            encode(finish(fn(), pk), n, "96k")
        stats(n)
