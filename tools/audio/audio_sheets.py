"""Review sheets for the generated audio (D-043): waveform + spectrogram of every sound.

    python3 tools/audio/audio_sheets.py      # -> docs/audio/sfx_sheet_*.png, music_sheet.png, ambient_sheet.png

Reads the files listed in resources/data/audio.json (WAV directly, OGG through oggdec).
Needs numpy + matplotlib, and oggdec (vorbis-tools) for the OGG files.
"""
import json
import os
import subprocess
import tempfile
import wave

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "docs", "audio")
INK = "#2f4b7c"          # one neutral hue for every waveform
MUTED = "#6b6b6b"


def res_path(p):
    return os.path.join(ROOT, p.replace("res://", ""))


def read_audio(path):
    if path.endswith(".ogg"):
        with tempfile.TemporaryDirectory() as d:
            tmp = os.path.join(d, "x.wav")
            subprocess.run(["oggdec", "-Q", "-o", tmp, path], check=True)
            return read_audio(tmp)
    with wave.open(path) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float64) / 32768.0
        if w.getnchannels() > 1:
            x = x.reshape(-1, w.getnchannels()).mean(axis=1)
        return x, w.getframerate()


def sheet(items, title, path, cols, max_sec=None):
    rows = (len(items) + cols - 1) // cols
    fig = plt.figure(figsize=(cols * 3.1, rows * 2.05), dpi=90)
    fig.suptitle(title, fontsize=11, color="#222222", x=0.01, ha="left")
    gs = fig.add_gridspec(rows * 2, cols, height_ratios=[1, 1.4] * rows, hspace=0.55, wspace=0.18)
    for i, (name, fpath) in enumerate(items):
        x, sr = read_audio(fpath)
        if max_sec:
            x = x[:int(max_sec * sr)]
        t = np.arange(len(x)) / sr
        r, c = divmod(i, cols)
        ax = fig.add_subplot(gs[r * 2, c])
        ax.plot(t, x, color=INK, linewidth=0.6)
        ax.set_xlim(0, t[-1] if len(t) > 1 else 1)
        ax.set_ylim(-1, 1)
        ax.set_title("%s  %.2fs  %dKB" % (name, len(x) / sr, os.path.getsize(fpath) // 1024), fontsize=7, color="#222222", loc="left")
        ax.axis("off")
        ax2 = fig.add_subplot(gs[r * 2 + 1, c])
        nfft = 256 if len(x) > 512 else 64
        ax2.specgram(x + 1e-9, NFFT=nfft, Fs=sr, noverlap=nfft // 2, cmap="Blues", vmin=-110, vmax=-20)
        ax2.set_ylim(0, sr / 2)
        ax2.tick_params(labelsize=5, colors=MUTED)
        ax2.set_yticks([0, 5000, 10000])
        ax2.set_yticklabels(["0", "5k", "10k"])
        for s in ax2.spines.values():
            s.set_visible(False)
    fig.savefig(path, bbox_inches="tight", facecolor="white")
    plt.close(fig)
    print("  ->", os.path.relpath(path, ROOT))


def main():
    d = json.load(open(os.path.join(ROOT, "resources", "data", "audio.json")))
    os.makedirs(OUT, exist_ok=True)
    sfx = [(k, res_path(v["file"])) for k, v in sorted(d["sfx"].items())]
    per = 24
    for p in range(0, len(sfx), per):
        sheet(sfx[p:p + per], "Generated SFX %d-%d of %d (waveform, spectrogram 0-11 kHz)" % (p + 1, min(p + per, len(sfx)), len(sfx)),
              os.path.join(OUT, "sfx_sheet_%d.png" % (p // per + 1)), cols=6)
    sheet([(k, res_path(v)) for k, v in d["music"].items()], "Music loops (full length)", os.path.join(OUT, "music_sheet.png"), cols=3)
    sheet([(k, res_path(v)) for k, v in d["ambient"].items()], "Ambient beds (full length)", os.path.join(OUT, "ambient_sheet.png"), cols=3)


if __name__ == "__main__":
    main()
