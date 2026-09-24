#!/usr/bin/env python3
"""Animation proof runs (docs/ANIMATION.md): real client + real server under xvfb.

For each scenario: a fresh local server (dev mode, temp data dir) and one client that
logs in with --auto, plays a --say timeline (admin commands, spell words, dev actions;
chat lines >= 0.5 s apart) and saves bursts of --shot screenshots. Each clip (a burst)
then becomes a labelled frame strip and a real-time GIF through tools/anim_strip.py.

  python3 tools/anim_proof.py [scenario ...]    # default: all
  GODOT=/path/to/godot OUT=docs/art_screens/animations python3 tools/anim_proof.py

Set REBUILD=1 to only rebuild strips/GIFs from the last run's screenshots.
Linux only (xvfb-run). Screenshots are 1280x720; the player stands at the window centre.
"""
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import anim_strip  # noqa: E402

GODOT = os.environ.get("GODOT", "godot")
OUT = os.environ.get("OUT", os.path.join(ROOT, "docs", "art_screens", "animations"))
TMP = os.environ.get("TMP_SHOTS", "/tmp/anim_proof")
PORT = 17990
ME = (640, 352)            # the player's feet-centre in window pixels (camera follows)

# Opening every scenario: dismiss the HUD question, level up, freeze monsters.
INTRO = [("!tap 745,383", 3.9)]


def burst(name, t0, t1, dt=0.07, box=(640, 344, 288, 160), cols=5, every=2, scale=2):
    return {"name": name, "t0": t0, "t1": t1, "dt": dt, "box": box, "cols": cols, "every": every, "scale": scale}


def spell_timeline(start, lines, gap):
    """[(line, t)] with `gap` seconds between spells (attack group cooldown is 2 s)."""
    return [(ln, start + i * gap) for i, ln in enumerate(lines)]


SCENARIOS = {}

# ---- mage: lance, wave, beam, ultimate, heal, haste, ward, conjure -------------------
_m = [("/tp greenwood 20 31", 4.0), ("/level 100", 4.6), ("/freeze", 5.2), ("/give blank_rune 3", 5.8)]
_mage_casts = [("/spawn rat 3", 6.6), ("!target", 7.3), ("ist pyra", 8.0),
               ("/spawn rat 3", 9.4), ("!target", 9.9), ("unda pyra", 10.5),
               ("/spawn rat 3", 11.9), ("!target", 12.4), ("radi vol dur", 13.0),
               ("/spawn rat 4", 14.4), ("!target", 14.9), ("tempes pyra", 15.5),
               ("vaen mor", 17.6), ("velo dur", 18.8), ("aeg arcana", 21.0), ("fabra runa pyra", 23.2),
               ("/spawn rat 2", 24.6), ("!target", 25.1), ("ist pyra mor", 25.7)]
SCENARIOS["mage"] = {
    "voc": "mage", "say": INTRO + _m + _mage_casts, "quit": 27.5,
    "clips": [burst("lance", 7.95, 8.6), burst("wave", 10.45, 11.25), burst("beam", 12.95, 13.6),
              burst("ultimate", 15.45, 16.4, box=(640, 344, 384, 224), every=2),
              burst("supreme_heal", 17.55, 18.4), burst("haste", 18.75, 19.5), burst("mana_ward", 20.95, 21.7),
              burst("conjure", 23.15, 24.0), burst("supreme_lance", 25.65, 26.3)],
}

# ---- cleric: ice/earth, party heal, blessing -----------------------------------------
_c = [("/tp greenwood 20 31", 4.0), ("/level 100", 4.6), ("/freeze", 5.2)]
SCENARIOS["cleric"] = {
    "voc": "cleric", "say": INTRO + _c + [
        ("/spawn rat 3", 6.6), ("!target", 7.3), ("ist gel", 8.0),
        ("/spawn rat 3", 9.4), ("!target", 9.9), ("unda gel", 10.5),
        ("/spawn rat 3", 11.9), ("!target", 12.4), ("unda terr", 13.0),
        ("/spawn rat 4", 14.4), ("!target", 14.9), ("tempes gel", 15.5),
        ("vaen tul", 17.6), ("tul vaen", 19.8), ("vaen min", 21.0)], "quit": 22.5,
    "clips": [burst("frost_lance", 7.95, 8.6), burst("frost_wave", 10.45, 11.25), burst("quake_wave", 12.95, 13.75),
              burst("endless_winter", 15.45, 16.4, box=(640, 344, 384, 224)),
              burst("circle_of_life", 17.55, 18.4), burst("blessing", 19.75, 20.5), burst("patch_up", 20.95, 21.6)],
}

# ---- warrior: melee poses, strikes, cleave, crit pop, death fade, loot sparkle, level up
_w = [("/tp greenwood 20 31", 4.0), ("/level 120", 4.6), ("/skill sword 90", 5.2)]
# monsters are not frozen here: the rats walk up so melee, Cleave and the death fade land
SCENARIOS["warrior"] = {
    "voc": "warrior", "say": INTRO + _w + [
        ("/spawn rat 2", 6.0), ("!target", 6.8),
        ("/spawn rat 3", 9.0), ("!target", 9.6), ("kor fer", 10.2),
        ("kor vas", 12.4), ("/spawn wolf 1", 13.6), ("!target", 14.4), ("kor mor", 14.9),
        ("velo kor", 16.8), ("aeg fer", 19.0), ("/xp 12000", 20.6)], "quit": 22.6,
    "clips": [burst("melee_attack", 6.8, 8.8, dt=0.06, every=3), burst("crushing_blow", 10.15, 10.9),
              burst("cleave_death_fade", 12.35, 13.4, every=2), burst("executioner", 14.85, 15.6),
              burst("rush", 16.75, 17.5), burst("iron_bastion", 18.95, 19.7),
              burst("level_up", 20.55, 21.7, every=2, box=(640, 330, 288, 192))],
}

# ---- archer: shots, holy bolt/nova, walk and blink ------------------------------------
_a = [("/tp greenwood 20 31", 4.0), ("/level 100", 4.6), ("/freeze", 5.2)]
SCENARIOS["archer"] = {
    "voc": "archer", "say": INTRO + _a + [
        ("/spawn wolf 1", 6.0), ("!target", 6.6),
        ("ist sanc", 9.0), ("/spawn rat 4", 10.6), ("tempes sanc min", 11.2),
        ("ist sag dur", 13.4), ("velo sanc", 15.6),
        ("!key down Right", 17.6), ("!key up Right", 18.9)], "quit": 21.0,
    "clips": [burst("shots", 6.6, 8.6, dt=0.06, every=3), burst("holy_bolt", 8.95, 9.6),
              burst("holy_nova", 11.15, 12.1), burst("piercing_spirit", 13.35, 14.0), burst("fleet_foot", 15.55, 16.3),
              burst("walk", 17.6, 19.0, dt=0.05, every=2), burst("idle_blink", 19.0, 20.9, dt=0.1, every=2)],
}

# ---- runes: bursts over the classic SQM areas, bombs, walls, shock cross -------------
_r = [("/tp greenwood 20 31", 4.0), ("/level 100", 4.6), ("/skill magic 20", 5.2),   # runes need magic level
      ("/give rune_ember_burst 2", 5.8), ("/give rune_frost_burst 2", 6.3), ("/give rune_shock_burst 2", 6.8),
      ("/give rune_cinder_bomb 2", 7.3), ("/give rune_venom_wall 2", 7.8), ("/give rune_storm_burst 2", 8.3)]
SCENARIOS["runes"] = {
    "voc": "mage", "say": INTRO + _r + [
        ("/spawn rat 3", 8.9), ("!target", 9.5), ("!rune rune_ember_burst", 10.0),
        ("/spawn rat 3", 11.6), ("!target", 12.1), ("!rune rune_frost_burst", 12.6),
        ("/spawn rat 3", 14.2), ("!target", 14.7), ("!rune rune_shock_burst", 15.2),
        ("/spawn rat 2", 16.8), ("!target", 17.3), ("!rune rune_cinder_bomb", 17.8),
        ("!rune rune_venom_wall", 20.0), ("!tap 768,352", 20.5),
        ("/spawn rat 3", 22.2), ("!target", 22.7), ("!rune rune_storm_burst", 23.2)], "quit": 25.0,
    "clips": [burst("ember_burst", 9.95, 10.9, box=(672, 344, 384, 224)),
              burst("frost_burst", 12.55, 13.5, box=(672, 344, 384, 224)),
              burst("shock_burst", 15.15, 15.9, box=(672, 344, 320, 192)),
              burst("cinder_bomb", 17.75, 18.7, box=(672, 344, 320, 192)),
              burst("venom_wall", 20.45, 21.4, box=(704, 344, 320, 192)),
              burst("storm_burst", 23.15, 24.1, box=(672, 344, 384, 224))],
}

# ---- scenery: water, chimney smoke, torches and embers, fireflies ---------------------
SCENARIOS["scenery"] = {
    "voc": "mage", "say": INTRO + [("/tp greenwood 55 30", 4.0), ("/tp town 24 15", 8.0),
                                   ("/tp mossy_cave 6 22", 12.0)], "quit": 16.4,
    "clips": [burst("water_leaves", 5.2, 7.8, dt=0.1, every=4, box=(640, 344, 480, 288)),
              burst("town_smoke", 9.2, 11.8, dt=0.1, every=4, box=(800, 260, 480, 288)),
              burst("cave_torches", 13.2, 16.0, dt=0.1, every=4, box=(640, 344, 480, 288))],
}


def run(name, sc):
    tmp = os.path.join(TMP, name)
    if os.environ.get("REBUILD"):
        return make_outputs(name, sc, tmp)
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    data = os.path.join(tmp, "srv")
    srv = subprocess.Popen([GODOT, "--headless", "--path", ROOT, "--", "--server", "--port=%d" % PORT,
                            "--data-dir=" + data, "--no-backup", "--quiet"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(5)
    shots = []
    for c in sc["clips"]:
        t = c["t0"]
        while t <= c["t1"] + 1e-6:
            shots.append("%s/%s_%07.3f.png@%.3f" % (tmp, c["name"], t, t))
            t += c["dt"]
    shots.append("quit@%.2f" % sc["quit"])
    say = "|".join("%s@%.2f" % (ln, t) for ln, t in sc["say"])
    cmd = ["xvfb-run", "-a", "-s", "-screen 0 1280x720x24", GODOT, "--path", ROOT, "--",
           "--port=%d" % PORT, "--register", "--auto=dev:pw123456:Tester:%s" % sc["voc"],
           "--say=" + say, "--shot=" + ",".join(shots)]
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=sc["quit"] + 60)
    finally:
        srv.terminate()
        srv.wait()
    make_outputs(name, sc, tmp)


def make_outputs(name, sc, tmp):
    os.makedirs(OUT, exist_ok=True)
    for c in sc["clips"]:
        frames = anim_strip.load_frames("%s/%s_*.png" % (tmp, c["name"]), c["box"], c["scale"])
        if not frames:
            print("  %s/%s: no frames" % (name, c["name"]))
            continue
        base = os.path.join(OUT, "%s_%s" % (name, c["name"]))
        anim_strip.make_strip(frames[::c["every"]], c["cols"]).save(base + "_strip.png", optimize=True)
        # GIF at window resolution (the game already draws the art at 2x): small files
        anim_strip.make_gif(anim_strip.load_frames("%s/%s_*.png" % (tmp, c["name"]), c["box"], 1), base + ".gif")
        print("  %s -> %s_strip.png / .gif (%d frames)" % (c["name"], os.path.relpath(base, ROOT), len(frames)))


def main():
    names = sys.argv[1:] or list(SCENARIOS)
    for n in names:
        print(n)
        run(n, SCENARIOS[n])


if __name__ == "__main__":
    main()
