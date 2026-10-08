"""Adds a batch of translations to resources/i18n/pt_BR.json (docs/LANGUAGES.md).

    PYTHONUTF8=1 python tools/i18n/merge.py batch.json

batch.json = {"strings": {"English": "Português", ...}, "ignore": ["internal key", ...]}
"ignore" lists texts the extractor picked up that players never see (keys, ids); they go to
tools/i18n/ignore.json so the extractor stops reporting them.
"""
import json, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CAT = os.path.join(ROOT, "resources", "i18n", "pt_BR.json")
IGN = os.path.join(os.path.dirname(__file__), "ignore.json")
SPEC = re.compile(r"%(\d+\$)?[-+0]*\d*(\.\d+)?([sdfcxXo%])")


def specs(s):
    return [m.group(3) for m in SPEC.finditer(s) if m.group(3) != "%"]


def check(en, pt):
    """The Portuguese text must use the same values: same count and kinds, unless positional."""
    a, b = specs(en), specs(pt)
    if any(m.group(1) for m in SPEC.finditer(pt)):
        n = len(a)
        return all(1 <= int(m.group(1)[:-1]) <= n for m in SPEC.finditer(pt) if m.group(1))
    return a == b


def main():
    batch = json.load(open(sys.argv[1], encoding="utf-8"))
    cat = json.load(open(CAT, encoding="utf-8")) if os.path.exists(CAT) else {
        "_notes": "Português do Brasil (docs/LANGUAGES.md). Chave = texto em inglês como está no código ou nos dados; "
                  "valor = tradução. Textos com %s/%d são moldes: o jogo encaixa os valores. %2$s escolhe o valor pela posição.",
        "strings": {}}
    bad = []
    for en, pt in batch.get("strings", {}).items():
        if not check(en, pt):
            bad.append((en, pt))
            continue
        cat["strings"][en] = pt
    cat["strings"] = dict(sorted(cat["strings"].items(), key=lambda kv: kv[0].lower()))
    os.makedirs(os.path.dirname(CAT), exist_ok=True)
    json.dump(cat, open(CAT, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=1)
    ign = json.load(open(IGN, encoding="utf-8")) if os.path.exists(IGN) else []
    ign = sorted(set(ign) | set(batch.get("ignore", [])))
    json.dump(ign, open(IGN, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=1)
    print(f"{len(batch.get('strings', {})) - len(bad)} traduções, {len(batch.get('ignore', []))} ignorados")
    for en, pt in bad:
        print("VALORES DIFERENTES:", repr(en), "->", repr(pt))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
