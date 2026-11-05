#!/usr/bin/env bash
# Tests of deploy/strings-reset.sh (the launch reset, D-116) in a scratch folder with this
# machine's Godot: dry run, archive, the RESET confirmation, the reset itself, the checks.
#   GODOT=<godot console exe> bash tools/test_reset.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY="${PYTHON:-python3}"
command -v "$PY" >/dev/null || PY=python
export PY
T=$(mktemp -d)
FAILS=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi }

export STRINGS_RESET_TEST_ROOT="$T"
export STRINGS_RESET_GODOT="${GODOT:?set GODOT to the Godot console executable}"
export STRINGS_RESET_APP="$ROOT"
D="$T/data"
PD=$(cygpath -m "$D" 2>/dev/null || echo "$D")   # the same folder as Python sees it (Git Bash on Windows)
mkdir -p "$D"/{accounts,characters,purchases,security,metrics,market}
"$PY" - "$PD" <<'PY'
import json, sys, os
d = sys.argv[1]
def w(p, o): json.dump(o, open(os.path.join(d, p), "w", encoding="utf-8"))
w("accounts/ana.json", {"name": "ana", "created_at": 1790000000, "password": "x", "email": "ana@example.com",
    "email_verified": True, "spools": 800, "characters": ["Ana Bela"]})
w("accounts/bia.json", {"name": "bia", "created_at": 1790000001, "password": "x", "spools": 200, "characters": ["Bia Lua"]})
w("purchases/ana.json", {"account": "ana", "orders": {"o1": {"spools": 500, "status": "paid", "test": False}}})
w("security/owner.json", {"account": "leo"})
w("characters/ana_bela.json", {"name": "Ana Bela", "account": "ana", "level": 60,
    "flags": {"orc_fortress.shortcut": 1, "matriarch_sanctum.shortcut": 1},
    "bpass": {"season": "beta1", "boss": {"orc_chief": 15, "mire_matriarch": 15}, "claimed": {"pet": "beta_dusk_moth"}}})
w("characters/bia_lua.json", {"name": "Bia Lua", "account": "bia", "level": 12, "flags": {}, "bpass": {}})
open(os.path.join(d, "metrics", "2026-11-01.jsonl"), "w").write('{"e": "login"}\n')
open(os.path.join(d, "client_errors.jsonl"), "w").write('{"x": 1}\n')
PY
S="$ROOT/deploy/strings-reset.sh"

echo "strings-reset"
out=$(bash "$S" --dry-run 2>&1)
check "dry run: the rewards and Spools" "echo \"\$out\" | grep -q '\"rewards\": 2' && echo \"\$out\" | grep -q '\"spools_removed\": 500'"
check "dry run: nothing changed" "[ -f '$D/characters/ana_bela.json' ] && [ ! -d '$D/account_mail' ] && [ ! -d '$T/archive' ]"
out=$(echo "no" | bash "$S" --apply 2>&1)
check "not confirmed: nothing wiped, the archive made" "echo \"\$out\" | grep -q 'Not confirmed' && [ -f '$D/characters/ana_bela.json' ] && ls '$T/archive'/beta-*.tar.gz >/dev/null 2>&1"
sleep 1
out=$(echo "RESET" | bash "$S" --apply 2>&1)
check "the reset ran" "echo \"\$out\" | grep -q 'Done. Next'"
check "characters wiped" "[ -z \"\$(ls '$D/characters'/*.json 2>/dev/null)\" ]"
check "the pet and the wings in ana's Mail" "grep -q 'beta1:ana_bela:pet' '$D/account_mail/ana.json' && grep -q 'beta1:ana_bela:wings' '$D/account_mail/ana.json'"
check "paid Spools stay, free ones go" "\"\$PY\" -c \"import json;a=json.load(open(r'$PD/accounts/ana.json'));b=json.load(open(r'$PD/accounts/bia.json'));exit(0 if a['spools']==500 and b['spools']==0 and 'characters' not in a else 1)\""
check "metrics and client errors cleared" "[ -z \"\$(ls '$D/metrics' 2>/dev/null)\" ] && [ ! -s '$D/client_errors.jsonl' ]"
check "security and purchases unchanged" "echo \"\$out\" | grep -q 'unchanged' && [ -f '$D/security/owner.json' ] && [ -f '$D/purchases/ana.json' ]"
A=$(ls -t "$T/archive"/beta-*.tar.gz | head -1)
check "the archive holds the beta as it was" "tar -xzf '$A' -O data/characters/ana_bela.json | grep -q beta_dusk_moth"
out=$(echo "RESET" | bash "$S" --apply 2>&1)
check "a second run writes no copies" "echo \"\$out\" | grep -q 'Done. Next' && [ \$(grep -o 'beta1:ana_bela:' '$D/account_mail/ana.json' | wc -l) -eq 2 ]"

rm -rf "$T"
echo "$([ $FAILS = 0 ] && echo 'all passed' || echo "$FAILS failed")"
exit $FAILS
