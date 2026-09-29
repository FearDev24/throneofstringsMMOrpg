#!/usr/bin/env python3
"""Onboarding proof runs (docs/ONBOARDING.md): real client + real server under xvfb.

  mobile  a brand-new account on the Mobile HUD (1280x720): creates a mage through the
          character screen (a refused name first), then plays the whole tutorial with
          taps on the real buttons, and opens the Help & Codex.
  pc      a brand-new account on the PC HUD (1920x1080): creates a warrior, plays the
          tutorial with the keyboard hotkeys and mouse clicks, opens Help.
  tips    first-time tips on a dev-mode admin account: level-up, rune, party invite
          (from a second client), low health and death.

Each scenario starts a fresh local server (temp data dir). The HUD layout is written to
the client's ui_prefs.cfg before the run, exactly what Menu > HUD saves (the game never
switches it by itself). Taps are window pixels; "!tile x,y" taps a map tile.

  python3 tools/onboarding_proof.py [mobile|pc|tips ...]     # default: all
  GODOT=/path/to/godot OUT=docs/art_screens/onboarding python3 tools/onboarding_proof.py

Linux only (xvfb-run).
"""
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", "godot")
OUT = os.environ.get("OUT", os.path.join(ROOT, "docs", "art_screens", "onboarding"))
TMP = os.environ.get("TMP_SHOTS", "/tmp/onboarding_proof")
PORT = 17990
USER_DIR = os.path.expanduser("~/.local/share/godot/app_userdata/Throne of Strings")

# ---- mobile HUD, 1280x720 (2x): new mage, taps only ------------------------------------
MOBILE = {
    "size": (1280, 720), "hud": "mobile", "account": "rowan_m",
    "steps": [
        (3.2, "shot", "01_create_empty"),
        (3.5, "!tap 817,155"), (4.0, "!type Ro2"), (4.8, "!tap 859,240"),       # name field, Mage
        (5.5, "shot", "02_create_name_refused"),
        (6.0, "!key BackSpace"), (6.3, "!type wan"),
        (7.0, "shot", "03_create_ready"),
        (7.5, "!tap 817,561"), (9.0, "!tap 351,155"),                           # Create, enter
        (11.5, "shot", "04_step1_move_joystick"),
        (12.0, "!key down S"), (13.1, "!key up S"),
        (14.5, "shot", "05_step2_talk_to_wren"),
        (15.0, "!tile npc:guide"),                                               # tap Wren
        (18.5, "shot", "06_step3_wren_dialog"),
        (19.0, "!npc"), (19.5, "!tile 40,19"),
        (23.0, "shot", "07_step3_compass_to_yard"),
        (26.5, "!tile 58,23"), (32.5, "!tile 59,28"),
        (35.5, "!tap 1222,662"),                                                 # ATK
        (36.5, "shot", "08_step3_fight"),
        (40.0, "shot", "09_step4_loot"),
        (40.5, "!tile corpse"),                                                  # tap the remains
        (43.0, "shot", "10_step4_remains_open"),
        (43.5, "!tap 1006,622"),                                                 # LOOT
        (45.0, "shot", "11_step5_equip_menu"),
        (45.5, "!tap 1100,30"),                                                  # MENU
        (46.5, "shot", "12_step5_menu_inventory"),
        (47.0, "!tap 632,153"),                                                  # Inventory
        (48.5, "shot", "13_step5_cap_in_backpack"),
        (49.0, "!tap 298,262"),                                                  # the cap
        (50.0, "shot", "14_step5_equip_button"),
        (50.5, "!tap 69,511"),                                                   # Equip
        (52.0, "shot", "15_step6_potion"),
        (52.5, "!tap 568,167"), (53.0, "!tap 1006,686"),                         # close, HP
        (54.5, "shot", "16_step7_bestiary"),
        (55.0, "!tap 1100,30"),
        (56.0, "shot", "17_step7_menu_bestiary"),
        (56.5, "!tap 632,573"),                                                  # Bestiary
        (58.5, "shot", "18_done_bestiary_open"),
        (59.0, "!bestiary"),
        (60.0, "shot", "19_done_you_are_ready"),
        (60.5, "!tap 1100,30"), (61.5, "!tap 632,615"),                          # Help & Codex
        (63.0, "shot", "20_codex_controls"),
        (63.5, "!tap 437,172"), (64.5, "shot", "21_codex_spells"),
        (65.0, "!tap 563,172"), (66.0, "shot", "22_codex_elements"),
        (66.5, "!tap 710,172"), (67.5, "shot", "23_codex_tutorial"),
    ], "quit": 68.5,
}

# ---- PC HUD, 1920x1080 (1x UI, 2x map): new warrior, keyboard + mouse ------------------
PC = {
    "size": (1920, 1080), "hud": "pc", "account": "tamsin_pc",
    "steps": [
        (3.2, "shot", "01_create_empty"),
        (3.5, "!tap 1225,233"), (4.0, "!type Tamsin"), (4.8, "!tap 899,358"),   # name, Warrior
        (5.5, "shot", "02_create_ready"),
        (6.0, "!tap 1225,842"), (7.5, "!tap 527,232"),                           # Create, enter
        (10.0, "shot", "03_step1_move_wasd"),
        (10.5, "!key down D"), (11.6, "!key up D"),
        (13.0, "shot", "04_step2_talk_to_wren"),
        (13.5, "!tile npc:guide"),                                               # click Wren
        (16.0, "shot", "05_step3_wren_dialog"),
        (16.5, "!npc"), (17.0, "!tile 40,19"),
        (20.0, "shot", "06_step3_compass_to_yard"),
        (24.0, "!tile 58,23"), (30.0, "!tile 59,28"),
        (33.0, "!key Space"),                                                    # attack hotkey
        (34.5, "shot", "07_step3_fight"),
        (40.0, "shot", "08_step4_loot"),
        (40.5, "!key F"),                                                        # quick loot
        (42.0, "shot", "09_step5_cap_in_backpack"),
        (42.5, "!tap 1648,579"),                                                 # the cap
        (43.5, "shot", "10_step5_equip_button"),
        (44.0, "!tap 1638,712"),                                                 # Equip
        (45.5, "shot", "11_step6_potion_hotkey"),
        (46.0, "!key F1"),                                                       # health potion
        (47.5, "shot", "12_step7_beasts_button"),
        (48.0, "!tap 1736,162"),                                                 # Beasts
        (50.0, "shot", "13_done_bestiary_open"),
        (50.5, "!tap 1890,162"),                                                 # Help
        (52.0, "shot", "14_codex_controls"),
    ], "quit": 53.0,
}

# ---- tips: dev-mode admin account, a second client sends the party invite ------------
# Admin commands only create the moments (XP, a rune, danger); the tips come from the
# normal client reacting to what the server sends. "!gotit" = the tip's Got it button.
TIPS = {
    "size": (1280, 720), "hud": "mobile", "account": "dev", "name": "Tipsy", "voc": "mage",
    "steps": [
        (4.0, "!tap 305,153"), (4.5, "!tap 305,153"),                            # Skip, Sure?
        (5.5, "/xp 250"),
        (7.0, "shot", "01_tip_level_up"),
        (7.5, "!gotit"),
        (8.5, "/give rune_ember_burst 1"),
        (10.0, "shot", "02_tip_rune"),
        (10.5, "!gotit"),
        (14.5, "shot", "03_tip_party_invite"),
        (15.0, "!gotit"), (15.3, "!party"),
        # damage rolls are random: a few shots, at least one catches the low-health tip
        (15.8, "/tp greenwood 20 31"), (16.8, "/spawn orc 6"),
        (19.0, "shot", "04_tip_low_health_a"), (20.0, "shot", "04_tip_low_health_b"),
        (21.0, "shot", "04_tip_low_health_c"), (22.0, "shot", "04_tip_low_health_d"),
        (23.0, "shot", "04_tip_low_health_e"),
        (28.0, "shot", "05_tip_death"),
    ], "quit": 29.0,
    "helper": {"account": "admin", "name": "Helper", "voc": "cleric", "say": [(13.0, "/partytest Tipsy")], "quit": 16.0},
}

SCENARIOS = {"mobile": MOBILE, "pc": PC, "tips": TIPS}


def write_prefs(hud):
    os.makedirs(USER_DIR, exist_ok=True)
    with open(os.path.join(USER_DIR, "ui_prefs.cfg"), "w") as f:
        f.write('[ui]\nhud="%s"\nnever_ask=true\n' % hud)


def client_cmd(sc, auto, say, shots, size):
    w, h = size
    return ["xvfb-run", "-a", "-s", "-screen 0 %dx%dx24" % (w, h), GODOT, "--path", ROOT, "--resolution", "%dx%d" % (w, h),
            "--", "--client", "--port=%d" % PORT, "--register", "--auto=" + auto,
            "--say=" + "|".join("%s@%.2f" % (ln, t) for t, ln in say), "--shot=" + ",".join(shots)]


def run(name, sc):
    tmp = os.path.join(TMP, name)
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    srv = subprocess.Popen([GODOT, "--headless", "--path", ROOT, "--", "--server", "--port=%d" % PORT,
                            "--data-dir=" + os.path.join(tmp, "srv"), "--no-backup", "--quiet"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(5)
    write_prefs(sc["hud"])
    say = [(s[0], s[1]) for s in sc["steps"] if s[1] != "shot"]
    shots = ["%s/%s.png@%.2f" % (tmp, s[2], s[0]) for s in sc["steps"] if s[1] == "shot"] + ["quit@%.2f" % sc["quit"]]
    # without a character name the client stops on the character screen: the run creates it
    auto = "%s:pw123456" % sc["account"]
    if "name" in sc:
        auto += ":%s:%s" % (sc["name"], sc["voc"])
    procs = [subprocess.Popen(client_cmd(sc, auto, say, shots, sc["size"]), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)]
    hp = sc.get("helper")
    if hp:
        time.sleep(1.0)
        procs.append(subprocess.Popen(client_cmd(hp, "%s:pw123456:%s:%s" % (hp["account"], hp["name"], hp["voc"]), hp["say"],
                                                 ["quit@%.2f" % hp["quit"]], (640, 360)), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
    try:
        for p in procs:
            p.wait(timeout=sc["quit"] + 90)
    finally:
        srv.terminate()
        srv.wait()
    os.makedirs(OUT, exist_ok=True)
    n = 0
    for s in sc["steps"]:
        if s[1] == "shot":
            src = "%s/%s.png" % (tmp, s[2])
            if os.path.exists(src):
                shutil.copy(src, os.path.join(OUT, "%s_%s.png" % (name, s[2])))
                n += 1
            else:
                print("  missing %s" % s[2])
    print("%s: %d screenshots -> %s" % (name, n, os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
    for nm in (sys.argv[1:] or list(SCENARIOS)):
        run(nm, SCENARIOS[nm])
