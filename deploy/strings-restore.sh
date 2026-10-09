#!/usr/bin/env bash
# Puts a backup back (docs/BACKUPS.md). The current data is never deleted: it is moved aside to
# <data>.before-restore-<time>, so a restore can itself be undone.
#
#   sudo strings-restore --list                     the backups, newest first
#   sudo strings-restore /var/lib/strings_backups/2026-10-09T06-00-05
#   sudo strings-restore /var/lib/strings_backups/hourly/2026-10-09T13-00-00
#
# For drills, DATA=<folder> and SERVICE= (empty: no systemctl) point it at a copy.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo strings-restore"; exit 1; }
DATA="${DATA:-/var/lib/strings}"
SERVICE="${SERVICE-strings-server}"
BACKUPS="${BACKUPS:-${DATA}_backups}"

if [ "${1:-}" = "--list" ] || [ -z "${1:-}" ]; then
  echo "Backups (newest first):"
  { ls -1d "$BACKUPS"/[0-9]* "$BACKUPS"/hourly/[0-9]* 2>/dev/null || true; } \
    | while read -r d; do printf '%s  %s\n' "$(basename "$d")" "$d"; done | sort -r | cut -d' ' -f3-
  [ -z "${1:-}" ] && echo "Usage: sudo strings-restore <backup folder>"
  exit 0
fi

SRC="${1%/}"
[ -d "$SRC/accounts" ] || { echo "Not a backup folder (no accounts/ inside): $SRC"; exit 1; }
STAMP=$(date -u +%Y-%m-%dT%H-%M-%S)
ASIDE="$DATA.before-restore-$STAMP"

echo "Restoring $SRC"
if [ -n "$SERVICE" ]; then
  echo "- stopping $SERVICE (players are saved on the way out by the 60 s autosave)"
  systemctl stop "$SERVICE"
fi
if [ -d "$DATA" ]; then
  mv "$DATA" "$ASIDE"
  echo "- the current data was moved to $ASIDE (nothing deleted)"
fi
cp -a "$SRC" "$DATA"
# keep what a backup does not carry over: the restart request folder is runtime only
rm -rf "$DATA/control"
id strings >/dev/null 2>&1 && chown -R strings:strings "$DATA"
echo "- restored: $(find "$DATA/accounts" -name '*.json' ! -name '*.bak' | wc -l) accounts, $(find "$DATA/characters" -name '*.json' ! -name '*.bak' 2>/dev/null | wc -l) characters"
if [ -n "$SERVICE" ]; then
  systemctl start "$SERVICE"
  echo "- $SERVICE started"
fi
echo "Done. To undo: sudo strings-restore $ASIDE"
