#!/usr/bin/env bash
# The launch reset of the beta (D-116, docs/launch/RESET_PLAN.md). Run it with the server
# stopped. It never deletes without archiving first.
#
#   sudo strings-reset --dry-run    what it would do: rewards found, Spools kept and removed
#                                   (changes nothing)
#   sudo strings-reset --apply      1. archives the whole data folder to
#                                      /var/lib/strings_archive/beta-<time>.tar.gz (checked)
#                                   2. asks you to type RESET
#                                   3. the reset (server/scripts/admin/beta_reset.gd): the beta
#                                      pass rewards go to each account's Mail and are checked
#                                      before anything is wiped; paid Spools stay, free ones go;
#                                      characters, market, guilds, tickets are wiped
#                                   4. the beta metrics and client errors are cleared (they
#                                      stay in the archive)
#                                   5. checks security/ and purchases/ did not change
#
# Undo (with the server stopped):
#   sudo mv /var/lib/strings /var/lib/strings.after-reset
#   sudo tar -C /var/lib -xzf /var/lib/strings_archive/beta-<time>.tar.gz
set -uo pipefail
DATA=/var/lib/strings
ARCH=/var/lib/strings_archive
GODOT=/opt/godot/godot
APP=/opt/strings
AS=(sudo -u strings)
if [ -n "${STRINGS_RESET_TEST_ROOT:-}" ]; then
  # tests (tools/test_reset.sh): a scratch data folder, this machine's Godot, no root
  R="$STRINGS_RESET_TEST_ROOT"; DATA="$R/data"; ARCH="$R/archive"; GODOT="$STRINGS_RESET_GODOT"; APP="$STRINGS_RESET_APP"; AS=()
else
  [ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo strings-reset --dry-run"; exit 1; }
fi
case "${1:-}" in
  --dry-run) MODE=dry ;;
  --apply) MODE=apply ;;
  *) echo "Usage: sudo strings-reset --dry-run | --apply"; exit 1 ;;
esac
if [ ${#AS[@]} -gt 0 ] && systemctl is-active --quiet strings-server; then
  echo "The server is running. Stop it first: sudo systemctl stop strings-server"; exit 1
fi

reset() {   # $1 = dry|apply; prints the report, returns the reset's exit code
  local out rc
  out=$("${AS[@]}" "$GODOT" --headless --path "$APP" -- --data-dir="$DATA" --no-backup --quiet --beta-reset="$1" 2>&1)
  rc=$?
  local rep
  rep=$(printf '%s\n' "$out" | sed -n 's/^BETA_RESET_REPORT //p' | tail -1)
  if [ -z "$rep" ]; then
    echo "No report from the reset (exit $rc). Output:"; printf '%s\n' "$out" | tail -20; return 2
  fi
  printf '%s\n' "$rep" | "${PY:-python3}" -m json.tool
  return $rc
}
fingerprint() {   # what must never change
  ( cd "$DATA" && find security purchases -type f 2>/dev/null | sort | xargs -r sha256sum )
}

if [ "$MODE" = dry ]; then
  reset dry; exit $?
fi

echo "== 1. what the reset will do"
reset dry || { echo "The dry run failed: nothing changed."; exit 1; }
echo
echo "== 2. archive"
if [ ${#AS[@]} -gt 0 ]; then install -d -o root -g root -m 700 "$ARCH"; else mkdir -p "$ARCH"; fi
TS=$(date -u +%Y%m%dT%H%M%SZ)
TAR="$ARCH/beta-$TS.tar.gz"
tar -C "$(dirname "$DATA")" -czf "$TAR" "$(basename "$DATA")" || { echo "Archive FAILED: nothing changed."; rm -f "$TAR"; exit 1; }
chmod 600 "$TAR"
tar -tzf "$TAR" >/dev/null || { echo "The archive does not open: nothing changed."; exit 1; }
echo "Archived: $TAR ($(du -h "$TAR" | cut -f1))"
echo
read -r -p "Type RESET to wipe the beta characters now: " ANS
[ "$ANS" = RESET ] || { echo "Not confirmed: nothing changed (the archive stays)."; exit 1; }
BEFORE=$(fingerprint)
echo
echo "== 3. reset"
if ! reset apply; then
  echo "The reset STOPPED (see the error above). Fix it and run it again, or undo with the archive:"
  echo "  sudo mv $DATA $DATA.after-reset && sudo tar -C /var/lib -xzf $TAR"
  exit 1
fi
echo
echo "== 4. beta statistics"
find "$DATA/metrics" -type f -delete 2>/dev/null || true
[ -f "$DATA/client_errors.jsonl" ] && : > "$DATA/client_errors.jsonl"
echo "Cleared (kept in the archive)."
echo
echo "== 5. check"
if [ "$(fingerprint)" != "$BEFORE" ]; then
  echo "WARNING: security/ or purchases/ changed. Do not start the server; undo with the archive:"
  echo "  sudo mv $DATA $DATA.after-reset && sudo tar -C /var/lib -xzf $TAR"
  exit 1
fi
echo "security/ and purchases/ unchanged."
echo
echo "Done. Next: deploy the launch client, then sudo systemctl start strings-server, then in"
echo "game as the GM: /purchases and /launchbonus grant. Archive: $TAR"
