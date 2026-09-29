"""Music and ambience generator (D-043, docs/AUDIO.md): a tiny chiptune tracker that
composes and renders the game's loopable tracks into assets/audio/music/*.ogg and the
ambient beds into assets/audio/ambient/*.ogg.

Every track is ORIGINAL: the melodies are composed here by a seeded phrase generator
(motif -> answer -> contrast -> cadence) over a chord progression chosen per mood, and
played by four retro voices (two pulse waves, a triangle bass, a noise drum kit). The
ambient beds (wind, water, cave drips, town crowd, forest birds) are shaped noise and
synthesized chirps. Nothing is sampled. Seeds come from the track id, so reruns write
the same PCM data (oggenc gets a fixed stream serial too).

    python3 tools/audio/music_gen.py              # all tracks and ambient loops
    python3 tools/audio/music_gen.py town boss    # only these ids
    python3 tools/audio/music_gen.py --wav DIR    # also keep the WAV renders (review)

Loops are seamless: every track is an exact number of bars, echoes wrap around to the
start, and ambient beds crossfade their own tail into their head.
Needs numpy and oggenc (vorbis-tools).
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import (SR, bandpass, echo, env, highpass, lowpass, midi_hz, n_of, normalize, osc, place,
                   seed_of, sweep, t_of, white, write_ogg, write_wav)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_MUSIC = os.path.join(ROOT, "assets", "audio", "music")
OUT_AMB = os.path.join(ROOT, "assets", "audio", "ambient")

MODES = {
    "major": [0, 2, 4, 5, 7, 9, 11],
    "minor": [0, 2, 3, 5, 7, 8, 10],
    "dorian": [0, 2, 3, 5, 7, 9, 10],
    "lydian": [0, 2, 4, 6, 7, 9, 11],
    "harmonic": [0, 2, 3, 5, 7, 8, 11],
    "phrygian_dom": [0, 1, 4, 5, 7, 8, 10],
}

# Mood per area (docs/AUDIO.md). prog: scale degree (0-based) of the chord of each bar.
SONGS = {
    "town":   dict(bpm=104, root=60, mode="major", prog=[0, 4, 5, 3, 0, 3, 4, 0], lead=0.25, bass="walk",
                   harmony="arp8", drums="march", swing=0.0, echo=0.22),
    "forest": dict(bpm=92, root=62, mode="dorian", prog=[0, 3, 0, 6, 2, 3, 4, 0], lead=0.125, bass="roots8",
                   harmony="arp16", drums="soft", swing=0.12, echo=0.3),
    "cave":   dict(bpm=70, root=57, mode="minor", prog=[0, 5, 3, 4, 0, 5, 6, 0], lead=0.5, bass="long",
                   harmony="pad", drums="drip", swing=0.0, echo=0.45, sparse=True),
    "snow":   dict(bpm=80, root=64, mode="lydian", prog=[0, 1, 0, 4, 5, 1, 4, 0], lead=0.125, bass="long",
                   harmony="bells", drums="hats", swing=0.0, echo=0.4),
    "desert": dict(bpm=96, root=62, mode="phrygian_dom", prog=[0, 1, 0, 6, 5, 1, 6, 0], lead=0.25, bass="drone",
                   harmony="arp8", drums="tabla", swing=0.08, echo=0.28),
    "boss":   dict(bpm=144, root=57, mode="harmonic", prog=[0, 0, 5, 4, 0, 3, 4, 4], lead=0.5, bass="drive",
                   harmony="stabs", drums="battle", swing=0.0, echo=0.18),
}
BARS = 16            # 8-bar progression played twice (the second pass varies the melody)
STEPS = 16           # 16th notes per 4/4 bar

# Rhythm cells for a 2-bar phrase (onset steps, 32 steps). Durations run to the next onset.
RHYTHMS = [
    [0, 4, 8, 10, 12, 16, 20, 24],
    [0, 6, 8, 12, 16, 18, 20, 24, 28],
    [0, 2, 4, 8, 12, 16, 22, 24],
    [0, 4, 6, 8, 12, 14, 16, 24],
    [0, 3, 6, 8, 12, 16, 19, 22, 24],
]
SPARSE_RHYTHMS = [[0, 8, 12, 16, 24], [0, 6, 8, 16, 20, 24], [0, 12, 16, 24]]


def chord(song, deg):
    """Triad (midi, around the root) built on scale degree `deg`."""
    sc = MODES[song["mode"]]
    out = []
    for k in (0, 2, 4):
        i = deg + k
        out.append(song["root"] + sc[i % 7] + 12 * (i // 7))
    return out


def scale_notes(song, lo, hi):
    sc = MODES[song["mode"]]
    return [m for m in range(lo, hi + 1) if (m - song["root"]) % 12 in sc]


def compose_melody(song, rng):
    """[(step, length, midi)] for BARS bars: A / A' / B / cadence, twice, varied."""
    pool = scale_notes(song, song["root"] + 2, song["root"] + 19)
    rhythms = SPARSE_RHYTHMS if song.get("sparse") else RHYTHMS
    notes = []
    motif_r = rhythms[rng.randint(len(rhythms))]
    contrast_r = rhythms[rng.randint(len(rhythms))]
    prev = min(pool, key=lambda m: abs(m - song["root"] - 7))
    motif_shape = None
    for half in range(2):
        for phrase in range(4):
            bar0 = half * 8 + phrase * 2
            last = phrase == 3
            if last:
                cells = [0, 4, 8, 16] if half == 0 else [0, 4, 8, 12, 16]
            else:
                cells = motif_r if phrase in (0, 1) else contrast_r
            shape = []
            for j, s in enumerate(cells):
                bar = bar0 + s // STEPS
                ch = chord(song, song["prog"][bar % 8])
                strong = s % 8 == 0
                if phrase == 1 and motif_shape and 0 < j < len(motif_shape) and not (half == 1 and j >= 3):
                    # the answer repeats the motif's contour (in scale steps) from a new chord tone
                    target = pool[int(np.clip(pool.index(prev) + motif_shape[j], 0, len(pool) - 1))]
                elif strong:
                    tones = [m + 12 * o for m in ch for o in (0, 1) if pool[0] <= m + 12 * o <= pool[-1]]
                    target = min(tones, key=lambda m: abs(m - prev) + rng.uniform(0, 4))
                else:
                    i = min(range(len(pool)), key=lambda k: abs(pool[k] - prev))
                    i = int(np.clip(i + rng.choice([-2, -1, -1, 1, 1, 2]), 0, len(pool) - 1))
                    target = pool[i]
                if last and j == len(cells) - 1:
                    # first pass ends open (the chord's third), the loop's end resolves home
                    ends = [chord(song, song["prog"][7])[1] + o for o in (0, 12)] if half == 0 else [song["root"] + 12, song["root"] + 24]
                    target = min(ends, key=lambda m: abs(m - prev))
                target = min(max(target, pool[0]), pool[-1])
                if target not in pool:
                    target = min(pool, key=lambda m: abs(m - target))
                shape.append(pool.index(target) - pool.index(prev) if prev in pool else 0)
                prev = target
                end = cells[j + 1] if j + 1 < len(cells) else 32
                notes.append((bar0 * STEPS + s, end - s, target))
            if phrase == 0:
                motif_shape = shape
    return notes


# ---- instruments ------------------------------------------------------------------------
def inst_pulse(freq, dur, duty, vib=0.0, gain=1.0, sustain=0.55, rel=0.05):
    n = n_of(dur)
    f = np.full(n, freq)
    if vib > 0:
        t = t_of(n)
        f = f * (1 + vib * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.15) / 0.2, 0, 1))
    x = osc("square", f, duty=duty)
    e = env(n, 0.004, decay=0.12, sustain=sustain, curve=1.5)
    k = min(n, n_of(rel))
    e[-k:] *= np.linspace(1, 0, k)
    return x * e * gain


def inst_tri(freq, dur, gain=1.0, sustain=0.8):
    n = n_of(dur)
    x = osc("tri", np.full(n, freq))
    e = env(n, 0.004, decay=0.2, sustain=sustain, curve=1.5)
    k = min(n, n_of(0.03))
    e[-k:] *= np.linspace(1, 0, k)
    return x * e * gain


def inst_bell(freq, dur, gain=1.0):
    n = n_of(dur)
    t = t_of(n)
    x = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(2 * np.pi * freq * 2.76 * t) * np.exp(-t * 9)
    return x * env(n, 0.002, curve=3.0) * gain


def inst_pad(freqs, dur, gain=1.0):
    n = n_of(dur)
    x = sum(osc("tri", np.full(n, f * (1 + 0.002 * i))) for i, f in enumerate(freqs))
    e = env(n, 0.25, decay=dur, sustain=0.7, curve=1.0)
    k = min(n, n_of(0.3))
    e[-k:] *= np.linspace(1, 0, k)
    return lowpass(x * e, 1800) * gain / len(freqs)


def drum(kind, rng):
    if kind == "kick":
        n = n_of(0.16)
        return osc("sine", sweep(n, 150, 40)) * env(n, 0.001, curve=2.5) * 1.0
    if kind == "snare":
        n = n_of(0.14)
        return (highpass(white(n, rng), 1200) * 0.8 + osc("tri", sweep(n, 220, 160)) * 0.4) * env(n, 0.001, curve=3.0)
    if kind == "hat":
        n = n_of(0.04)
        return highpass(white(n, rng), 6000) * env(n, 0.001, curve=3.0) * 0.5
    if kind == "tom":
        n = n_of(0.2)
        return osc("sine", sweep(n, 180, 90)) * env(n, 0.002, curve=2.5) * 0.8
    if kind == "tik":        # hand drum slap
        n = n_of(0.06)
        return (osc("sine", sweep(n, 520, 380)) * 0.6 + highpass(white(n, rng), 3000) * 0.3) * env(n, 0.001, curve=3.0)
    if kind == "drip":
        n = n_of(0.12)
        return osc("sine", sweep(n, 1400, 2100)) * env(n, 0.001, curve=4.0) * 0.35
    raise ValueError(kind)


DRUMS = {   # 16 steps per bar
    "march":  {"kick": [0, 8], "snare": [4, 12], "hat": [2, 6, 10, 14]},
    "soft":   {"kick": [0, 10], "hat": [4, 12], "tik": [7, 15]},
    "drip":   {"drip": [6]},
    "hats":   {"hat": [0, 4, 8, 12], "tom": [14]},
    "tabla":  {"kick": [0, 7], "tik": [3, 4, 10, 12, 14], "hat": [8]},
    "battle": {"kick": [0, 3, 6, 8, 11, 14], "snare": [4, 12], "hat": [0, 2, 4, 6, 8, 10, 12, 14]},
}


def render_song(sid):
    song = SONGS[sid]
    rng = np.random.RandomState(seed_of("music_" + sid))
    step = 60.0 / song["bpm"] / 4
    total = n_of(step * STEPS * BARS)
    buf = {k: np.zeros(total) for k in ("lead", "harm", "bass", "drums")}

    def at_step(s):
        # swing delays the off-beat 8ths a little (forest, desert)
        sw = song["swing"] * step if s % 4 == 2 else 0.0
        return n_of(s * step + sw)

    # lead
    for s, ln, m in compose_melody(song, rng):
        buf["lead"] = place(buf["lead"], inst_pulse(midi_hz(m), ln * step * 0.92, song["lead"], vib=0.006 if ln >= 4 else 0.0,
                                                    gain=0.5), at_step(s))
    # harmony
    for bar in range(BARS):
        ch = chord(song, song["prog"][bar % 8])
        b0 = bar * STEPS
        h = song["harmony"]
        if h in ("arp8", "arp16"):
            every = 2 if h == "arp8" else 1
            order = [0, 1, 2, 1] if h == "arp8" else [0, 1, 2, 3, 2, 1]
            tones = ch + [ch[0] + 12]
            for i, s in enumerate(range(0, STEPS, every)):
                m = tones[order[i % len(order)]] + 12
                buf["harm"] = place(buf["harm"], inst_pulse(midi_hz(m), step * every * 0.7, 0.5, gain=0.14, sustain=0.3), at_step(b0 + s))
        elif h == "pad":
            buf["harm"] = place(buf["harm"], inst_pad([midi_hz(m) for m in ch], step * STEPS, gain=0.5), at_step(b0))
        elif h == "bells":
            for s in (0, 6, 10):
                m = ch[rng.randint(3)] + 24
                buf["harm"] = place(buf["harm"], inst_bell(midi_hz(m), 0.9, gain=0.18), at_step(b0 + s))
            buf["harm"] = place(buf["harm"], inst_pad([midi_hz(m) for m in ch], step * STEPS, gain=0.3), at_step(b0))
        elif h == "stabs":
            for s in (0, 3, 6, 10, 12):
                for m in ch:
                    buf["harm"] = place(buf["harm"], inst_pulse(midi_hz(m + 12), step * 1.2, 0.5, gain=0.07, sustain=0.2), at_step(b0 + s))
    # bass
    for bar in range(BARS):
        ch = chord(song, song["prog"][bar % 8])
        root = ch[0] - 24 if ch[0] - 24 >= 33 else ch[0] - 12
        b0 = bar * STEPS
        pat = {"walk": [(0, 4, 0), (4, 4, 7), (8, 4, 12), (12, 4, 7)],
               "roots8": [(s, 2, 0 if s % 8 == 0 else (12 if s % 4 == 0 else 7)) for s in range(0, 16, 2)],
               "long": [(0, 16, 0)],
               "drone": [(0, 8, 0), (8, 6, 0), (14, 2, 1)],
               "drive": [(s, 2, 0 if s not in (6, 14) else 12) for s in range(0, 16, 2)]}[song["bass"]]
        for s, ln, off in pat:
            buf["bass"] = place(buf["bass"], inst_tri(midi_hz(root + off), ln * step * 0.95, gain=0.55), at_step(b0 + s))
    # drums
    for bar in range(BARS):
        b0 = bar * STEPS
        for kind, steps in DRUMS[song["drums"]].items():
            for s in steps:
                if kind == "drip" and rng.rand() < 0.4:
                    continue
                if kind == "drip":
                    s = rng.randint(0, 16)
                buf["drums"] = place(buf["drums"], drum(kind, rng) * 0.5, at_step(b0 + s))
        if bar % 8 == 7 and song["drums"] in ("march", "battle", "tabla"):
            for s in (12, 13, 14, 15):     # a small fill before the loop turns
                buf["drums"] = place(buf["drums"], drum("tom", rng) * 0.35, at_step(b0 + s))

    lead = echo(buf["lead"], step * 3, feedback=song["echo"], taps=3, wrap=True)
    harm = echo(buf["harm"], step * 3, feedback=song["echo"] * 0.8, taps=2, wrap=True)
    out = lead * 1.0 + harm + buf["bass"] + buf["drums"]
    # naive pulse waves alias above a few kHz at 22 kHz: a gentle low-pass keeps them warm
    return normalize(lowpass(out, 6000), -3.0)


# ---- ambient beds -----------------------------------------------------------------------
def loop_crossfade(x, n, fade):
    """x has n + fade samples: fold the tail over the head so the loop has no seam."""
    f = n_of(fade)
    k = np.linspace(0, 1, f)
    y = x[:n].copy()
    y[:f] = x[:f] * np.sqrt(k) + x[n:n + f] * np.sqrt(1 - k)
    return y


def lfo(n, periods, rng, depth=1.0):
    """Slow wobble made of sines whose periods divide the loop (so it wraps cleanly)."""
    t = t_of(n)
    L = n / SR
    out = np.zeros(n)
    for p in periods:
        out += np.sin(2 * np.pi * t * (round(L / p) / L) + rng.uniform(0, 6.28))
    return out / len(periods) * depth


def amb_wind(rng, L=12.0, cold=False):
    n = n_of(L)
    m = n + n_of(1.0)
    w = white(m, rng)
    gust = lfo(m, [6.0, 4.0, 3.0], rng)
    cut = 500 + 350 * gust if not cold else 900 + 500 * gust
    x = lowpass(lowpass(w, cut), cut * 1.4) * (0.55 + 0.45 * gust)
    if cold:     # a thin howl riding the gusts
        howl = osc("sine", 520 + 90 * gust) * np.clip(gust, 0, 1) ** 2 * 0.06
        x = x + howl
    return normalize(loop_crossfade(x, n, 1.0), -6.0)


def amb_water(rng, L=8.0):
    n = n_of(L)
    m = n + n_of(0.5)
    x = bandpass(white(m, rng), 200, 1500) * (0.4 + 0.1 * lfo(m, [2.0, 4.0], rng))
    for _ in range(int(L * 30)):
        k = n_of(rng.uniform(0.015, 0.05))
        b = osc("sine", sweep(k, rng.uniform(350, 700), rng.uniform(800, 1600))) * env(k, 0.002, curve=2.0)
        x = place(x, b * rng.uniform(0.05, 0.18), rng.randint(0, m - k))
    return normalize(loop_crossfade(x, n, 0.5), -6.0)


def amb_drips(rng, L=12.0):
    n = n_of(L)
    x = lowpass(white(n, rng), 140) * 0.8 * (0.7 + 0.3 * lfo(n, [6.0, 4.0], rng))
    drips = np.zeros(n)
    for _ in range(int(L * 1.3)):
        k = n_of(0.12)
        f = rng.uniform(900, 1700)
        d = osc("sine", sweep(k, f, f * 1.5)) * env(k, 0.001, curve=4.0) * rng.uniform(0.2, 0.5)
        drips = place(drips, d, rng.randint(0, n - k))
    x = x + echo(drips, 0.23, feedback=0.4, taps=4, wrap=True)
    return normalize(x, -6.0)


def amb_crowd(rng, L=12.0):
    """Unintelligible murmur: many little 'voices' of formant-filtered buzz syllables."""
    n = n_of(L)
    m = n + n_of(1.0)
    x = np.zeros(m)
    for v in range(14):
        pitch = rng.uniform(95, 230)
        pos = rng.randint(0, n_of(1.5))
        while pos < m:
            k = n_of(rng.uniform(0.08, 0.22))
            f = pitch * (1 + 0.08 * np.sin(np.linspace(0, rng.uniform(1, 3), k)))
            src = osc("saw", f) * 0.6 + white(k, rng) * 0.15
            f1, f2 = rng.uniform(300, 800), rng.uniform(900, 2100)
            syl = (bandpass(src, f1 * 0.7, f1 * 1.3) + 0.6 * bandpass(src, f2 * 0.8, f2 * 1.2)) * env(k, 0.02, curve=1.5)
            x = place(x, syl * rng.uniform(0.2, 0.6), pos)
            pos += k + (n_of(rng.uniform(0.02, 0.1)) if rng.rand() < 0.8 else n_of(rng.uniform(0.4, 1.4)))
    x = lowpass(x, 2200) + lowpass(white(m, rng), 400) * 0.08
    for _ in range(3):             # a far clink of a mug or a tool
        k = n_of(0.2)
        t = t_of(k)
        c = np.sin(2 * np.pi * rng.uniform(1800, 2600) * t) * np.exp(-t * 25) * 0.08
        x = place(x, c, rng.randint(0, m - k))
    return normalize(loop_crossfade(x, n, 1.0), -6.0)


def amb_birds(rng, L=12.0):
    """Soft forest bed: gentle air plus sparse, made-up bird calls (sine chirps)."""
    n = n_of(L)
    x = amb_wind(rng, L) * 0.35
    for _ in range(int(L * 0.8)):
        base = rng.uniform(2200, 3600)
        pos = rng.randint(0, n - n_of(0.8))
        for c in range(rng.randint(2, 5)):
            k = n_of(rng.uniform(0.05, 0.1))
            up = rng.rand() < 0.5
            f = sweep(k, base * (0.8 if up else 1.2), base * (1.2 if up else 0.8))
            ch = osc("sine", f * (1 + 0.03 * np.sin(2 * np.pi * 60 * t_of(k)))) * env(k, 0.005, curve=1.5) * rng.uniform(0.08, 0.16)
            x = place(x, ch, pos + c * n_of(rng.uniform(0.09, 0.16)))
    return normalize(x, -6.0)


AMBIENT = {
    "wind": lambda r: amb_wind(r),
    "wind_cold": lambda r: amb_wind(r, cold=True),
    "water": amb_water,
    "drips": amb_drips,
    "crowd": amb_crowd,
    "birds": amb_birds,
}


def main(argv):
    wav_dir = None
    if "--wav" in argv:
        i = argv.index("--wav")
        wav_dir = argv[i + 1]
        argv = argv[:i] + argv[i + 2:]
    ids = argv or (list(SONGS) + list(AMBIENT))
    for sid in ids:
        if sid in SONGS:
            x = render_song(sid)
            path = os.path.join(OUT_MUSIC, sid + ".ogg")
        elif sid in AMBIENT:
            x = AMBIENT[sid](np.random.RandomState(seed_of("amb_" + sid)))
            path = os.path.join(OUT_AMB, sid + ".ogg")
        else:
            print("unknown id:", sid)
            continue
        os.makedirs(os.path.dirname(path), exist_ok=True)
        write_ogg(path, x, quality=1 if sid in SONGS else 0, serial=seed_of(sid))
        if wav_dir:
            write_wav(os.path.join(wav_dir, sid + ".wav"), x)
        print("  %-10s %5.1f s  %4d KB  %s" % (sid, len(x) / SR, os.path.getsize(path) // 1024, os.path.relpath(path, ROOT)))


if __name__ == "__main__":
    main(sys.argv[1:])
