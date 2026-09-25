"""Tiny retro synth shared by sfx_gen.py and music_gen.py (docs/AUDIO.md).

Everything is plain numpy on mono float arrays at SR Hz. No samples, no third-party sound
data: every waveform is computed here from oscillators, noise and envelopes, the way the
old sfxr-style tools do it. Randomness always comes from a numpy RandomState seeded by the
caller, so rerunning a generator writes the same PCM data.
"""
import os
import shutil
import subprocess
import wave
import zlib

import numpy as np

SR = 22050


def seed_of(name):
    """Stable per-sound seed (same name -> same noise, on every machine)."""
    return zlib.crc32(name.encode("utf-8")) & 0x7FFFFFFF


def n_of(dur):
    return max(1, int(round(dur * SR)))


def t_of(n):
    return np.arange(n) / SR


# ---- oscillators ------------------------------------------------------------------------
def phase(freq):
    """Phase (in cycles) of a per-sample frequency curve, so slides stay click-free."""
    return np.cumsum(np.asarray(freq, dtype=np.float64)) / SR


def osc(kind, freq, rng=None, duty=0.5):
    """square | saw | tri | sine | noise (sample-and-hold at `freq`, like sfxr's noise)."""
    freq = np.asarray(freq, dtype=np.float64)
    ph = phase(freq)
    frac = ph % 1.0
    if kind == "square":
        return np.where(frac < duty, 1.0, -1.0)
    if kind == "saw":
        return 2.0 * frac - 1.0
    if kind == "tri":
        return 4.0 * np.abs(frac - 0.5) - 1.0
    if kind == "sine":
        return np.sin(2 * np.pi * ph)
    if kind == "noise":
        rng = rng or np.random.RandomState(1)
        steps = np.floor(ph * 2).astype(np.int64)      # a new random value every half cycle
        steps -= steps[0]
        vals = rng.uniform(-1, 1, int(steps[-1]) + 2)
        return vals[steps]
    raise ValueError(kind)


def white(n, rng):
    return rng.uniform(-1, 1, n)


def sweep(n, a, b, curve="exp"):
    """Value curve from a to b over n samples (exp for pitches, lin for the rest)."""
    x = np.linspace(0.0, 1.0, n)
    if curve == "exp" and a > 0 and b > 0:
        return a * (b / a) ** x
    return a + (b - a) * x


# ---- envelopes & filters ----------------------------------------------------------------
def env(n, attack=0.005, decay=None, sustain=0.0, punch=0.0, curve=2.0):
    """Attack then a power-curve decay to `sustain` (0 = dies out at the end).
    `punch` adds a short overshoot right after the attack, like sfxr."""
    t = t_of(n)
    dur = n / SR
    decay = dur - attack if decay is None else decay
    e = np.ones(n)
    a = t < attack
    e[a] = t[a] / max(attack, 1e-6)
    d = ~a
    x = np.clip((t[d] - attack) / max(decay, 1e-6), 0, 1)
    e[d] = sustain + (1 - sustain) * (1 - x) ** curve
    if punch > 0:
        e *= 1 + punch * np.exp(-t / 0.03)
    return e


def lowpass(x, cutoff):
    """One-pole low-pass; `cutoff` may be a per-sample array (a filter sweep)."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=np.float64), x.shape)
    a = 1.0 - np.exp(-2 * np.pi * np.clip(cutoff, 10, SR * 0.45) / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def crush(x, bits=6):
    """Retro bit reduction (quantise the amplitude)."""
    q = 2 ** (bits - 1)
    return np.round(x * q) / q


def echo(x, delay, feedback=0.35, taps=3, wrap=False):
    """Feedback-style echo. wrap=True folds the tail back to the start (seamless loops)."""
    d = n_of(delay)
    if wrap:
        y = x.copy()
        g = 1.0
        for i in range(1, taps + 1):
            g *= feedback
            y += g * np.roll(x, d * i)
        return y
    y = np.concatenate([x, np.zeros(d * taps)])
    g = 1.0
    for i in range(1, taps + 1):
        g *= feedback
        y[d * i:d * i + len(x)] += g * x
    return y


def place(buf, x, at):
    """Add x into buf starting at sample `at` (clipped at the end)."""
    at = int(at)
    if at >= len(buf):
        return buf
    m = min(len(x), len(buf) - at)
    buf[at:at + m] += x[:m]
    return buf


def mix(*layers):
    n = max(len(l) for l in layers)
    out = np.zeros(n)
    for l in layers:
        out[:len(l)] += l
    return out


def fade_edges(x, ms=3.0):
    """A few ms of fade at both ends: no click when a voice starts or is cut."""
    k = min(len(x) // 2, n_of(ms / 1000.0))
    if k > 0:
        r = np.linspace(0, 1, k)
        x[:k] *= r
        x[-k:] *= r[::-1]
    return x


def normalize(x, peak_db=-1.0):
    p = np.max(np.abs(x)) or 1.0
    return x * (10 ** (peak_db / 20.0) / p)


def trim_tail(x, thresh=0.002):
    """Drop the silent tail (smaller files, voices free up sooner)."""
    idx = np.nonzero(np.abs(x) > thresh)[0]
    if len(idx) == 0:
        return x[:1]
    return x[:min(len(x), idx[-1] + n_of(0.01))]


# ---- output -----------------------------------------------------------------------------
def write_wav(path, x):
    """16-bit mono PCM WAV at SR."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def write_ogg(path, x, quality=1, serial=1):
    """Ogg Vorbis through oggenc (vorbis-tools). A fixed stream serial keeps reruns stable."""
    if shutil.which("oggenc") is None:
        raise SystemExit("oggenc not found: install vorbis-tools (apt install vorbis-tools)")
    tmp = path + ".tmp.wav"
    write_wav(tmp, x)
    try:
        subprocess.run(["oggenc", "-Q", "-q", str(quality), "-s", str(serial), "-o", path, tmp], check=True)
    finally:
        os.remove(tmp)


def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)
