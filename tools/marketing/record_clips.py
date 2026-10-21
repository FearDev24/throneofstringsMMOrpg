#!/usr/bin/env python3
"""Records real gameplay clips for the channel (docs/marketing/CHANNELS.md).

For each scene: a fresh local dev server and one client recorded with Godot's Movie Maker
(--write-movie, fixed 24 fps, which runs in real time at 1280x720 under xvfb, so server-driven
movement keeps its real speed). The client plays a --say timeline (admin commands, spell words,
dev actions). Then ffmpeg makes, per scene:
  <scene>_16x9.mp4   1920x1080, the full game screen with its HUD (YouTube videos)
  <scene>_9x16.mp4   1080x1920, the map around the character, above the chat box, with a
                     caption at the top (Shorts, Reels, TikTok)
  <scene>_thumb.png  one frame at 1920x1080 (thumbnail base)

  python3 tools/marketing/record_clips.py [scene ...]      # default: all scenes
  OUT=/some/dir GODOT=/path/to/godot python3 tools/marketing/record_clips.py tour
  RENDER_ONLY=1 python3 tools/marketing/record_clips.py tour   # re-encode the last recording

Needs: Linux, xvfb-run, Godot 4.7.1, Pillow and imageio-ffmpeg (pip install pillow imageio-ffmpeg).
The rendered videos are NOT committed (they are large): they go to OUT (default
docs/marketing/clips/, git-ignored).
"""
import os
import shutil
import subprocess
import sys
import time

from PIL import Image, ImageDraw, ImageFont
import imageio_ffmpeg

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GODOT = os.environ.get("GODOT", "godot")
OUT = os.environ.get("OUT", os.path.join(ROOT, "docs", "marketing", "clips"))
TMP = os.environ.get("TMP_CLIPS", "/tmp/clips")
FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()
PORT = 17990
FPS = 24
PREFS = os.path.expanduser("~/.local/share/godot/app_userdata/Throne of Strings/ui_prefs.cfg")
# Recording mix only (the game's own default mix is much quieter); the file is restored after.
REC_PREFS = '[ui]\n\nhud="mobile"\nnever_ask=true\n\n[audio]\n\nmaster=0.9\nmusic=0.55\nsfx=0.8\nambient=0.5\nui=0.6\nmuted=false\n'
# 9:16 window on the 1280x720 screen: the map between the side panels and above the chat box,
# centred on the character (feet at about 640,352).
CROP = (471, 0, 338, 600)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# Every scene starts the same way: the tutorial of a brand-new account is skipped (Skip, then
# "Sure?" on the same button; the card is on screen from about 3.5 s).
INTRO = [("!tap 305,152", 3.8), ("!tap 305,152", 4.2)]

SCENES = {}

# ---- the world: one teleport every 3 s through the regions (monsters frozen) ---------
_stops = ["town 30 29", "greenwood 37 12", "bramble_hills 21 18", "mossy_cave 41 36",
          "frostfen_reach 24 16", "frostfen_reach 23 29", "sunscar_wastes 23 9",
          "ashen_dungeon 35 10", "orc_lair 14 10"]
SCENES["tour"] = {
    "voc": "mage", "start": 5.6, "length": 27.0,
    "say": INTRO + [("/level 150", 4.6), ("/freeze", 5.1)] + [("/tp " + s, 5.6 + i * 3.0) for i, s in enumerate(_stops)],
    "caption": "Um mundo costurado\ncom pedaços de outros mundos",
}

# ---- mage spells on a pack of rats (frozen so every spell lands) -----------------------
SCENES["mage"] = {
    "voc": "mage", "start": 6.2, "length": 20.0,
    "say": INTRO + [("/tp greenwood 20 31", 4.6), ("/level 100", 5.1), ("/freeze", 5.6), ("/nocd on", 6.0),
                    ("/spawn rat 3", 6.4), ("!target", 7.0), ("ist pyra", 7.6),
                    ("/spawn rat 3", 9.2), ("!target", 9.7), ("unda pyra", 10.3),
                    ("/spawn rat 3", 11.9), ("!target", 12.4), ("radi vol dur", 13.0),
                    ("/spawn rat 5", 14.6), ("!target", 15.1), ("tempes pyra", 15.7),
                    ("vaen mor", 18.2), ("/spawn wolf 2", 19.4), ("!target", 20.0), ("ist pyra mor", 20.6),
                    ("/spawn rat 4", 22.4), ("!target", 22.9), ("tempes pyra", 23.5)],
    "caption": "As magias do Mago",
}

# ---- a boss: the Hoarfrost Wyrm, burned down with fire, on the creature-free showcase map so
# the target is always the boss (god mode + no cooldowns keep the fight going on camera) ----
_casts = ["ist pyra", "unda pyra", "tempes pyra", "ist pyra mor", "radi vol dur", "unda pyra",
          "tempes pyra", "ist pyra mor", "unda pyra", "tempes pyra", "ist pyra mor", "unda pyra"]
SCENES["boss"] = {
    "voc": "mage", "segments": [(7.0, 12.0), (0.0, 0.0)],   # end segment filled in below
    "say": INTRO + [("/tp kit_showcase 28 21", 4.6), ("/level 300", 5.1), ("/god on", 5.6), ("/nocd on", 6.1), ("/skill magic 120", 6.4),
                    ("/spawn hoarfrost_wyrm 1", 6.6), ("!target", 7.2)]
           + [(w, 8.0 + i * 1.8) for i, w in enumerate(_casts * 3)]
           + [("!gotit", 9.0 + i * 3.0) for i in range(22)] + [("/heal", 12.9 + i * 8.0) for i in range(7)],
    "caption": "Chefe: Hoarfrost Wyrm",
    "thumb_at": 0.3,
}
# the kill lands around 43 s: the second segment shows the last third of its life and the body
SCENES["boss"]["segments"][1] = (float(os.environ.get("BOSS_END_AT", "32.0")), 13.0)

# ---- runes over the classic areas ------------------------------------------------------
SCENES["runes"] = {
    "voc": "mage", "start": 9.4, "length": 16.0,
    "say": INTRO + [("/tp greenwood 20 31", 4.6), ("/level 100", 5.1), ("/skill magic 20", 5.6), ("/freeze", 6.1),
                    ("/give rune_ember_burst 2", 6.6), ("/give rune_frost_burst 2", 7.1), ("/give rune_shock_burst 2", 7.6),
                    ("/give rune_cinder_bomb 2", 8.1), ("/give rune_storm_burst 2", 8.6), ("!gotit", 9.0), ("!gotit", 10.9), ("!gotit", 13.9),
                    ("/spawn rat 3", 9.4), ("!target", 9.9), ("!rune rune_ember_burst", 10.4),
                    ("/spawn rat 3", 12.4), ("!target", 12.9), ("!rune rune_frost_burst", 13.4),
                    ("/spawn rat 3", 15.4), ("!target", 15.9), ("!rune rune_shock_burst", 16.4),
                    ("/spawn rat 3", 18.4), ("!target", 18.9), ("!rune rune_cinder_bomb", 19.4),
                    ("/spawn rat 4", 21.4), ("!target", 21.9), ("!rune rune_storm_burst", 22.4)],
    "caption": "Runas de área",
}

# ---- warrior: melee and strikes on sturdier creatures that walk in (no freeze) ------------
SCENES["warrior"] = {
    "voc": "warrior", "start": 6.4, "length": 17.0,
    "say": INTRO + [("/tp greenwood 20 31", 4.6), ("/level 120", 5.1), ("/skill sword 90", 5.6), ("/nocd on", 6.0),
                    ("/spawn wolf 3", 6.3), ("!target", 6.9), ("kor fer", 8.0), ("!target", 9.8), ("kor vas", 10.2),
                    ("/spawn goblin 3", 12.0), ("!target", 12.6), ("kor mor", 13.0), ("!target", 15.0), ("kor vas", 15.4),
                    ("/spawn orc 2", 17.0), ("!target", 17.6), ("kor fer", 18.2), ("!target", 20.0), ("kor mor", 20.4),
                    ("!target", 21.8), ("kor vas", 22.2)],
    "caption": "Guerreiro na linha de frente",
}


def ff(*args):
    subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


def caption_png(text, path, w=1080):
    """A top band with outlined text (drawn here: this ffmpeg build has no drawtext)."""
    img = Image.new("RGBA", (w, 480), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    lines = text.split("\n")
    size = 64
    while size > 30:   # shrink until the widest line fits with a margin
        font = ImageFont.truetype(FONT, size)
        if max(d.textlength(ln, font=font) for ln in lines) <= w - 80:
            break
        size -= 2
    y = 130   # below the target frame (top centre), above the server messages
    for ln in lines:
        tw = d.textlength(ln, font=font)
        d.text(((w - tw) / 2, y), ln, font=font, fill=(251, 242, 54, 255), stroke_width=7, stroke_fill=(20, 12, 28, 255))
        y += int(size * 1.25)
    img.save(path)


def record(name, sc):
    tmp = os.path.join(TMP, name)
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    srv = subprocess.Popen([GODOT, "--headless", "--path", ROOT, "--", "--server", "--port=%d" % PORT,
                            "--data-dir=" + os.path.join(tmp, "srv"), "--no-backup", "--quiet"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(5)
    end = max(a + n for a, n in sc["segments"]) if "segments" in sc else sc["start"] + sc["length"]
    quit_at = end + 0.5
    say = "|".join("%s@%.2f" % (ln, t) for ln, t in sc["say"])
    avi = os.path.join(tmp, "raw.avi")
    cmd = ["xvfb-run", "-a", "-s", "-screen 0 1280x720x24", GODOT, "--path", ROOT,
           "--write-movie", avi, "--fixed-fps", str(FPS), "--max-fps", str(FPS), "--",
           "--port=%d" % PORT, "--register", "--auto=dev:pw123456:Aren:%s" % sc["voc"],
           "--say=" + say, "--shot=quit@%.2f" % quit_at]
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=quit_at + 90)
    finally:
        srv.terminate()
        srv.wait()
    return avi


def length_of(sc):
    return sum(b for _, b in sc["segments"]) if "segments" in sc else sc["length"]


def cut_source(name, sc, avi):
    """The scene's footage as one file at 1280x720: one range, or several ranges joined with hard
    cuts ("segments": [(start, length), ...]) for fights too long for a Short."""
    out = os.path.join(TMP, name, "cut.mkv")
    segs = sc["segments"] if "segments" in sc else [(sc["start"], sc["length"])]
    parts, labels = [], ""
    for i, (a, n) in enumerate(segs):
        parts.append("[0:v]trim=start=%.2f:duration=%.2f,setpts=PTS-STARTPTS[v%d];"
                     "[0:a]atrim=start=%.2f:duration=%.2f,asetpts=PTS-STARTPTS[a%d]" % (a, n, i, a, n, i))
        labels += "[v%d][a%d]" % (i, i)
    graph = ";".join(parts) + ";%sconcat=n=%d:v=1:a=1[v][a]" % (labels, len(segs))
    ff("-i", avi, "-filter_complex", graph, "-map", "[v]", "-map", "[a]",
       "-c:v", "libx264", "-crf", "8", "-preset", "fast", "-c:a", "pcm_s16le", out)
    return out


def render(name, sc, avi):
    os.makedirs(OUT, exist_ok=True)
    base = os.path.join(OUT, name)
    src = cut_source(name, sc, avi)
    length = length_of(sc)
    cut = ["-i", src]
    enc = ["-c:v", "libx264", "-preset", "slow", "-crf", "20", "-pix_fmt", "yuv420p", "-r", str(FPS),
           "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart"]
    fade = "afade=t=in:d=0.4,afade=t=out:st=%.2f:d=0.8" % (length - 0.8)
    ff(*cut, "-vf", "scale=1920:1080:flags=neighbor", "-af", fade, *enc, base + "_16x9.mp4")
    cap = os.path.join(TMP, name, "caption.png")
    caption_png(sc["caption"], cap)
    x, y, w, h = CROP
    ff(*cut, "-i", cap, "-filter_complex",
       "[0:v]crop=%d:%d:%d:%d,scale=1080:1920:flags=neighbor[v];[v][1:v]overlay=0:0" % (w, h, x, y),
       "-af", fade, *enc, base + "_9x16.mp4")
    ff("-ss", "%.2f" % (length * sc.get("thumb_at", 0.55)), "-i", src, "-frames:v", "1",
       "-vf", "scale=1920:1080:flags=neighbor", base + "_thumb.png")
    for suffix in ("_16x9.mp4", "_9x16.mp4"):
        print("  %s%s  %.1f MB" % (name, suffix, os.path.getsize(base + suffix) / 1e6))


def main():
    names = sys.argv[1:] or list(SCENES)
    saved = open(PREFS).read() if os.path.exists(PREFS) else None
    os.makedirs(os.path.dirname(PREFS), exist_ok=True)
    try:
        with open(PREFS, "w") as f:
            f.write(REC_PREFS)
        for n in names:
            print(n)
            avi = os.path.join(TMP, n, "raw.avi")
            if not (os.environ.get("RENDER_ONLY") and os.path.exists(avi)):
                avi = record(n, SCENES[n])
            render(n, SCENES[n], avi)
    finally:
        if saved is None:
            os.remove(PREFS)
        else:
            with open(PREFS, "w") as f:
                f.write(saved)


if __name__ == "__main__":
    main()
