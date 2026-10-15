"""Collects the English texts players can see, for the pt-BR catalog (docs/LANGUAGES.md).

    PYTHONUTF8=1 python tools/i18n/extract.py            # report: how many are translated
    PYTHONUTF8=1 python tools/i18n/extract.py --missing  # writes tools/i18n/missing.json

Sources:
  - client/scripts/**.gd: every display text (labels, buttons, tooltips, windows);
  - server/scripts/**.gd: texts sent to players (notices, system lines, errors, NPC talk);
  - resources/data/*.json: descriptions, dialogue, quest/achievement/task texts.
Official names (items, creatures, spells, maps, NPCs) are not collected: they stay in English.
"""
import json, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CAT = os.path.join(ROOT, "resources", "i18n", "pt_BR.json")
LIT = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
SKIP_FILES = ("proto.gd", "perf_probe.gd", "gm_keystore.gd", "admin_window.gd", "gm_auth_window.gd", "game_data.gd",
              "item_sets.gd", "charm_defs.gd", "admin_service.gd", "gm_security.gd", "server_log.gd")
NOT_TEXT = re.compile(r"^(res|user)://|\.(png|gd|cfg|json|tscn|tres|wav|ogg|mp3|webp)$|^#[0-9a-fA-F]{3,8}$|^[A-Za-z_]+/[A-Za-z_/]+$")
IDENT = re.compile(r"^[a-z0-9_:.\-/|]+$")
UI_HINT = re.compile(r"\.text\b|label\(|button\(|text\(|tooltip|placeholder|title|notice\(|row\(|header\(|caption|hint|\btab\b|_line\(|add_item\(|msg|toast|popup|confirm")
SERVER_HINT = re.compile(r"notice\(|system_msg\(|\"text\"\s*:|\"msg\"\s*:|\"reason\"\s*:|_err\(|_fail\(|fail\(|\breturn \"|error\(|tell\(|say\(|\"title\"\s*:|\"note\"\s*:")
NO_LINE = re.compile(r"print\(|push_warning|push_error|\.log\.|gs\.log|anticheat\(|assert|_log\(|OS\.|get_node|has_node|connect\(|emit|ProjectSettings|InputMap|Input\.|load\(|preload\(|set_meta|get_meta|\bmatch\b|group|theme_|add_theme")


def unescape(s):
    return s.replace('\\"', '"').replace("\\n", "\n").replace("\\t", "\t").replace("\\\\", "\\")


def is_text(s, line, server):
    if len(s) < 2 or not re.search(r"[A-Za-z]{2}", s):
        return False
    if NOT_TEXT.search(s):
        return False
    after = line[line.find('"' + s + '"') + len(s) + 2:].lstrip() if ('"' + s + '"') in line else ""
    if after.startswith(":") and not after.startswith("::"):
        return False                       # a dictionary key
    if " " not in s and re.search(r"[|:=]|[a-z][A-Z]", s):
        return False                       # keys ("step:%d"), node and theme names ("TooltipPanel")
    if re.search(r"%-?[1-9]\d*[sd]\s{2,}", s) or re.search(r"(needs|unknown|bad|missing|duplicate|invalid).*%s|%s:.*(needs|unknown|bad|missing)", s) and folder_is_data(line):
        return False                       # debug tables and data validation messages
    if IDENT.match(s):                     # one lower-case word / id: only in a clear display spot
        return bool(UI_HINT.search(line)) and not server and " " not in s and "_" not in s and "/" not in s
    return True


def folder_is_data(line):
    return True


def from_code(folder, server=False):
    out = {}
    for dp, _, files in os.walk(os.path.join(ROOT, folder)):
        for fn in files:
            if not fn.endswith(".gd") or fn in SKIP_FILES:
                continue
            path = os.path.join(dp, fn)
            for n, line in enumerate(open(path, encoding="utf-8"), 1):
                code = line.split("#")[0] if line.count('"') % 2 == 0 and "#" in line and '"#' not in line else line
                if line.lstrip().startswith("#") or line.lstrip().startswith("##") or NO_LINE.search(code):
                    continue
                if server and not SERVER_HINT.search(code) and not re.search(r'"[^"]*[a-z] [a-z][^"]*[.!?]"', code):
                    continue                       # server: texts sent to players, or anything that reads as a sentence
                for m in LIT.finditer(code):
                    s = unescape(m.group(1))
                    if is_text(s, code, server):
                        out.setdefault(s, f"{os.path.relpath(path, ROOT)}:{n}")
    return out


TEXT_KEYS = {"description", "greeting", "text", "title", "note", "hint", "label", "tip", "desc", "message", "msg",
             "body", "motd", "farewell", "done_text", "progress_text", "complete_text", "accept_text", "reward_text", "subtitle",
             "victory_text"}
NAME_FILES = {"quests.json", "achievements.json", "hunting.json", "skills.json", "charms.json", "daily.json", "forge.json",
              "onboarding.json", "vocations.json"}


def from_data():
    out = {}
    ddir = os.path.join(ROOT, "resources", "data")
    for fn in sorted(os.listdir(ddir)):
        if not fn.endswith(".json") or fn in ("tiles.json", "sprites.json", "audio.json", "areas.json"):
            continue
        data = json.load(open(os.path.join(ddir, fn), encoding="utf-8"))

        def walk(v, key="", parent=None):
            if isinstance(v, dict):
                for k, x in v.items():
                    if k.startswith("_"):
                        continue
                    if k == "topics" and isinstance(x, dict):       # NPC topics: label and answer
                        for tk, tv in x.items():
                            out.setdefault(tk, f"data/{fn}:topic")
                            if isinstance(tv, str):
                                out.setdefault(tv, f"data/{fn}:topic")
                            elif isinstance(tv, list):          # progressive hints (D-084)
                                for h in tv:
                                    out.setdefault(str(h), f"data/{fn}:hint")
                        continue
                    walk(x, k, v)
            elif isinstance(v, list):
                for x in v:
                    walk(x, key, parent)
            elif isinstance(v, str) and re.search(r"[A-Za-z]{2}", v):
                if fn == "onboarding.json" and not key.startswith("anchor") and key not in ("id", "spells", "map", "guide_npc",
                        "practice_monster", "practice_item", "monster", "item", "npc", "kind", "check", "window") and (" " in v or v[:1].isupper()):
                    out.setdefault(v, f"data/{fn}:{key}")       # the guided start: every text in it is shown
                elif key in TEXT_KEYS or (key == "name" and fn in NAME_FILES and fn != "vocations.json"):
                    out.setdefault(v, f"data/{fn}:{key}")
        walk(data)
    # dungeon objects in the maps (DungeonService, D-084): what signs say and what objects answer
    mdir = os.path.join(ROOT, "resources", "maps")
    for fn in sorted(os.listdir(mdir)):
        if not fn.endswith(".json"):
            continue
        for o in json.load(open(os.path.join(mdir, fn), encoding="utf-8")).get("objects", []):
            for k in MAP_OBJECT_TEXT:
                if isinstance(o.get(k), str) and o[k] != "":
                    out.setdefault(o[k], f"maps/{fn}:{k}")
            for v in (o.get("labels") or {}).values():
                out.setdefault(str(v), f"maps/{fn}:labels")
            for v in o.get("levels") or []:                       # the water gauge's readings
                out.setdefault(str(v), f"maps/{fn}:levels")
    return out


MAP_OBJECT_TEXT = ("title", "text", "denied", "done_text", "lit_text", "ok_text", "wrong_text", "solved_text",
                   # the Sanctum's objects (D-089): gathering, workstations, sluices, the Heart
                   "empty_text", "hint_text", "need_text", "order_text")


def collect():
    out = {}
    for part in (from_code("client/scripts"), from_code("shared"), from_code("server/scripts", server=True), from_data()):
        for k, v in part.items():
            out.setdefault(k, v)
    return out


def main():
    strings = collect()
    cat = json.load(open(CAT, encoding="utf-8")).get("strings", {}) if os.path.exists(CAT) else {}
    ign_path = os.path.join(os.path.dirname(__file__), "ignore.json")
    ignore = set(json.load(open(ign_path, encoding="utf-8"))) if os.path.exists(ign_path) else set()
    strings = {k: v for k, v in strings.items() if k not in ignore}
    missing = {k: v for k, v in strings.items() if k not in cat}
    print(f"{len(strings)} textos; {len(strings) - len(missing)} traduzidos; {len(missing)} faltando")
    if "--missing" in sys.argv:
        json.dump(missing, open(os.path.join(os.path.dirname(__file__), "missing.json"), "w", encoding="utf-8"),
                  ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
