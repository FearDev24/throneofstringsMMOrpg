"""Audio proof run (D-043, docs/AUDIO.md): the real client against the real server under
xvfb with Godot's Dummy audio driver. The client is started with --audio-log=<file>, so
the AudioService writes every sound, music track and ambient bed it starts. A scripted
session (--say timeline, like tools/anim_proof.py) walks through town, a door, an NPC,
the Sound window, the hunting grounds, spells, runes, loot, a level up, every biome, the
boss lair and a near-death fight.

    GODOT=/path/to/godot python3 tools/audio/audio_proof.py

Writes docs/audio/session_audio.log (the log), docs/audio/session_summary.txt (counts per
sound) and docs/audio/sound_settings.png (the Sound window). Linux only (xvfb-run).
"""
import collections
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GODOT = os.environ.get("GODOT", "godot")
OUT = os.path.join(ROOT, "docs", "audio")
TMP = os.environ.get("TMP_AUDIO", "/tmp/audio_proof")
PORT = 17990

# (chat line or dev action, seconds). Chat lines stay >= 0.5 s apart (server rate limit).
SAY = [
    ("!tap 745,383", 3.9),                               # keep the HUD (dismiss the question)
    ("!key down Down", 4.6), ("!key up Down", 6.4),      # temple floor -> door -> town square
    ("/tp town 31 22", 7.2),                             # by the fountain (water bed)
    ("!tap 640,282", 8.2),                               # talk to the warden two tiles up
    ("!tap 896,153", 9.4),                               # close the dialog
    ("!menu", 10.0), ("!menu", 10.8), ("!sound", 11.4),  # Menu, then Menu > Sound
    ("!sound", 13.4),
    ("/give leather_helmet 1", 13.8), ("!inventory", 14.6),  # equip by dragging it onto the head slot
    ("!drag 297,254>93,210", 15.4), ("!inventory", 16.4),
    ("/give health_potion 5", 17.0), ("/tp greenwood 20 31", 17.6),
    ("!key down Right", 18.6), ("!key up Right", 19.6),  # grass footsteps
    ("/spawn orc 3", 20.4), ("!target", 20.9),           # a level-1 mage is in trouble...
    ("!key F1", 30.0), ("!key F1", 32.5),                # potions while the heart pounds
    ("/level 80", 35.4), ("/heal", 36.0), ("/skill magic 30", 36.6), ("/freeze", 37.2),
    ("/tp greenwood 20 31", 37.8),                       # (the fight above usually ends at the temple)
    ("/give rune_ember_burst 2", 38.4), ("/give blank_rune 2", 39.0),
    ("/spawn rat 3", 39.6), ("!target", 40.1), ("ist pyra", 40.6),
    ("/spawn rat 3", 42.4), ("!target", 42.9), ("!rune rune_ember_burst", 43.4),
    ("/spawn rat 3", 45.0), ("!target", 45.5), ("unda pyra", 46.0), ("radi vol dur", 48.2),
    ("vaen mor", 48.8), ("fabra runa pyra", 49.6), ("!key F", 50.6), ("/freeze", 51.0),
    ("/xp 400000", 51.8),
    ("/tp frostfen_reach", 53.5), ("!key down Right", 54.5), ("!key up Right", 55.6),
    ("/tp sunscar_wastes", 57.5), ("!key down Right", 58.5), ("!key up Right", 59.6),
    ("/tp mossy_cave", 61.5), ("!key down Right", 62.5), ("!key up Right", 63.6),
    ("/freeze", 65.0), ("/tp orc_lair", 65.5),           # boss on screen -> boss theme
    ("/tp town", 73.0),
]
SHOTS = [("sound_settings", 12.6), ("session_greenwood", 41.5), ("session_boss", 69.0)]
QUIT = 80.0


def main():
    shutil.rmtree(TMP, ignore_errors=True)
    os.makedirs(TMP)
    os.makedirs(OUT, exist_ok=True)
    log = os.path.join(TMP, "session_audio.log")
    srv = subprocess.Popen([GODOT, "--headless", "--path", ROOT, "--", "--server", "--port=%d" % PORT,
                            "--data-dir=" + os.path.join(TMP, "srv"), "--no-backup", "--quiet"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(5)
    say = "|".join("%s@%.2f" % (ln, t) for ln, t in SAY)
    shots = ",".join("%s/%s.png@%.2f" % (TMP, n, t) for n, t in SHOTS) + ",quit@%.2f" % QUIT
    cmd = ["xvfb-run", "-a", "-s", "-screen 0 1280x720x24", GODOT, "--audio-driver", "Dummy", "--path", ROOT, "--",
           "--port=%d" % PORT, "--register", "--auto=dev:pw123456:Tester:mage",
           "--audio-log=" + log, "--say=" + say, "--shot=" + shots]
    with open(os.path.join(TMP, "client.out"), "w") as out:
        try:
            subprocess.run(cmd, stdout=out, stderr=subprocess.STDOUT, timeout=QUIT + 60)
        finally:
            srv.terminate()
            srv.wait()
    lines = open(log).read().splitlines()
    t0 = int(lines[0].split()[0]) if lines else 0
    header = ["# Audio proof session (tools/audio/audio_proof.py): real client + real server, xvfb, Dummy audio driver.",
              "# Columns: seconds since the first sound, kind (sfx / music / amb), id, bus, file.",
              "# Scripted timeline: " + " | ".join("%s@%.1f" % (ln, t) for ln, t in SAY), ""]
    body = []
    for ln in lines:
        p = ln.split(None, 1)
        body.append("%7.2f  %s" % ((int(p[0]) - t0) / 1000.0, p[1] if len(p) > 1 else ""))
    open(os.path.join(OUT, "session_audio.log"), "w").write("\n".join(header + body) + "\n")
    counts = collections.Counter(ln.split()[2] for ln in lines if len(ln.split()) > 2)
    kinds = collections.Counter(ln.split()[1] for ln in lines if len(ln.split()) > 1)
    summary = ["%d events: %s" % (len(lines), ", ".join("%s %d" % kv for kv in sorted(kinds.items()))), ""]
    summary += ["%-16s %d" % kv for kv in sorted(counts.items())]
    warn = [l for l in open(os.path.join(TMP, "client.out")).read().splitlines() if "audio:" in l or "SCRIPT ERROR" in l]
    summary += ["", "client audio warnings / script errors: %d" % len(warn)] + warn[:20]
    open(os.path.join(OUT, "session_summary.txt"), "w").write("\n".join(summary) + "\n")
    for n, _ in SHOTS:
        src = os.path.join(TMP, n + ".png")
        if os.path.exists(src):
            shutil.copy(src, os.path.join(OUT, n + ".png"))
    print("\n".join(summary))


if __name__ == "__main__":
    sys.exit(main())
