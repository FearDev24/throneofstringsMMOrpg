#!/usr/bin/env bash
# Off-VM backup copies (docs/BACKUPS.md "Off-VM copies", D-115), run once a day by
# strings-offsite.timer. Takes the newest hourly backup, packs and encrypts it with a key only the
# owner keeps, uploads it to Oracle Object Storage (its S3-compatible API) and keeps the newest
# KEEP archives here, where the owner's PC downloads them (tools/pull_offsite_backup.ps1).
#
#   sudo strings-offsite                 today's copy (what the timer runs)
#   sudo strings-offsite --init-key      creates the encryption key ONCE and shows it ONCE: save it
#                                        in your password manager (without it no copy can be read)
#   sudo strings-offsite --test          uploads a small test object (checks offsite.env)
#   sudo strings-offsite --decrypt <file.tar.gz.enc> <folder> [key file]
#                                        unpacks an archive (then: sudo strings-restore <folder>/<backup>)
#
# Settings (/etc/strings/offsite.env, root only, written by the owner):
#   STRINGS_OFFSITE_ENDPOINT=https://<namespace>.compat.objectstorage.<region>.oraclecloud.com
#   STRINGS_OFFSITE_REGION=<region, e.g. sa-saopaulo-1>
#   STRINGS_OFFSITE_BUCKET=<bucket name>
#   STRINGS_OFFSITE_KEY_ID=<customer secret key: access key>
#   STRINGS_OFFSITE_SECRET=<customer secret key: secret>
# Without them the archive is still made here (the PC copy works); only the upload waits.
set -euo pipefail
KEY=/etc/strings/backup.key
ENV=/etc/strings/offsite.env
SRC=/var/lib/strings_backups/hourly
OUT=/var/lib/strings_offsite
GRP=ubuntu                       # the owner's SSH user: its PC downloads the archives
if [ -n "${STRINGS_OFFSITE_TEST_ROOT:-}" ]; then
  # tests: everything under a scratch folder, no root needed (tools/test_offsite.sh)
  R="$STRINGS_OFFSITE_TEST_ROOT"; KEY="$R/backup.key"; ENV="$R/offsite.env"; SRC="$R/hourly"; OUT="$R/out"; GRP=""
else
  [ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo strings-offsite"; exit 1; }
fi
KEEP=14
STATUS="$OUT/last.json"

kpath() {  # the key file as openssl sees it (Git Bash on Windows, in tests, needs C:/...)
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi
}
enc() {   # $1 = key file; stdin -> stdout
  openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass "file:$(kpath "$1")"
}
dec() {
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$(kpath "$1")"
}
status() {   # $1 = ok|error, $2 = message, then file / sha / bytes / uploaded
  python3 - "$@" > "$STATUS.tmp" <<'PY'
import json, sys, time
a = sys.argv[1:] + [""] * 6
print(json.dumps({"state": a[0], "message": a[1], "file": a[2], "sha256": a[3],
                  "bytes": int(a[4] or 0), "uploaded": a[5] == "yes", "at": int(time.time())}))
PY
  mv -f "$STATUS.tmp" "$STATUS"
  share "$STATUS"
}
share() {   # readable by the owner's SSH user, nobody else
  [ -z "$GRP" ] && return 0       # tests
  chgrp "$GRP" "$1"
  chmod 640 "$1"
}
upload() {   # $1 = local file, $2 = object name; the secret never goes on a command line
  ( . "$ENV"
    [ -n "${STRINGS_OFFSITE_ENDPOINT:-}" ] && [ -n "${STRINGS_OFFSITE_BUCKET:-}" ] && [ -n "${STRINGS_OFFSITE_KEY_ID:-}" ] \
      && [ -n "${STRINGS_OFFSITE_SECRET:-}" ] && [ -n "${STRINGS_OFFSITE_REGION:-}" ] || exit 3
    printf 'user = "%s:%s"\n' "$STRINGS_OFFSITE_KEY_ID" "$STRINGS_OFFSITE_SECRET" \
      | curl -sS --fail-with-body --max-time 300 --retry 3 -K - --aws-sigv4 "aws:amz:${STRINGS_OFFSITE_REGION}:s3" \
          -T "$1" "${STRINGS_OFFSITE_ENDPOINT%/}/${STRINGS_OFFSITE_BUCKET}/$2" > "$1.resp" 2>&1
    rc=$?
    # Oracle's reason (e.g. RetentionRuleViolation: the bucket's retention rule refuses to overwrite)
    [ $rc = 0 ] || grep -oE '<(Code|Message)>[^<]*' "$1.resp" | sed 's/<[A-Za-z]*>/  /' >&2
    rm -f "$1.resp"; exit $rc )
}

case "${1:-}" in
  --init-key)
    [ -e "$KEY" ] && { echo "$KEY already exists: the old copies need it. Nothing changed."; exit 1; }
    mkdir -p "$(dirname "$KEY")"
    [ -z "$GRP" ] || chmod 700 "$(dirname "$KEY")"
    umask 077
    openssl rand -base64 48 | tr -d '\n' > "$KEY"
    [ -z "$GRP" ] || chmod 600 "$KEY"
    echo
    echo "Encryption key of the off-VM backups (shown only now):"
    echo
    cat "$KEY"; echo
    echo
    echo "Save it in your password manager NOW. Without it no copy can be opened, and if the VM"
    echo "is lost this is the only place it exists. Do not paste it in chats or tickets."
    exit 0 ;;
  --test)
    [ -f "$ENV" ] || { echo "No $ENV yet (see docs/BACKUPS.md)."; exit 1; }
    # a new name each time: the bucket's retention rule refuses to overwrite an object
    T=$(mktemp); TN="strings-offsite-test-$(date -u +%Y%m%dT%H%M%SZ).txt"; echo "strings offsite test $(date -u +%FT%TZ)" > "$T"
    if upload "$T" "$TN"; then echo "Upload OK: $TN is in the bucket."; rc=0
    else echo "Upload FAILED: check the values in $ENV (endpoint, region, bucket, key)."; rc=1; fi
    rm -f "$T"; exit $rc ;;
  --decrypt)
    FILE="${2:?file}"; DEST="${3:?folder}"; K="${4:-$KEY}"
    mkdir -p "$DEST"
    dec "$K" < "$FILE" | tar -xzf - -C "$DEST"
    echo "Unpacked in $DEST: $(ls "$DEST")"
    exit 0 ;;
  "") ;;
  *) echo "Unknown option $1"; exit 1 ;;
esac

if [ -n "$GRP" ]; then install -d -o root -g "$GRP" -m 750 "$OUT"; else mkdir -p "$OUT"; fi
if [ ! -f "$KEY" ]; then
  status error "no encryption key yet: run sudo strings-offsite --init-key"
  echo "No encryption key yet: run sudo strings-offsite --init-key"; exit 1
fi
NEWEST=$(ls -1 "$SRC" 2>/dev/null | grep -E '^[0-9]{4}-' | sort | tail -1 || true)
if [ -z "$NEWEST" ]; then
  status error "no hourly backup to copy in $SRC"; echo "No hourly backup in $SRC"; exit 1
fi
NAME="strings-$NEWEST.tar.gz.enc"
TMP="$OUT/.$NAME.tmp"
tar -C "$SRC" -czf - "$NEWEST" | enc "$KEY" > "$TMP"
# the archive must open with the key before it counts as a copy
if ! dec "$KEY" < "$TMP" | tar -tzf - >/dev/null; then
  rm -f "$TMP"; status error "the new archive did not open again: not kept"; exit 1
fi
mv -f "$TMP" "$OUT/$NAME"
share "$OUT/$NAME"
SHA=$(sha256sum "$OUT/$NAME" | cut -d' ' -f1)
BYTES=$(wc -c < "$OUT/$NAME" | tr -d ' ')
ls -1t "$OUT"/strings-*.tar.gz.enc 2>/dev/null | tail -n +$((KEEP + 1)) | xargs -r rm -f
if [ ! -f "$ENV" ]; then
  status ok "made here; no $ENV yet, so not uploaded" "$NAME" "$SHA" "$BYTES" no
  echo "Made $NAME ($BYTES bytes). Not uploaded: no $ENV yet."; exit 0
fi
if [ -f "$STATUS" ] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get("file")==sys.argv[2] and d.get("uploaded") else 1)' "$STATUS" "$NAME"; then
  # the same hourly backup was already uploaded (a second run in the same hour): the bucket's
  # retention rule would refuse to overwrite it, and it is already there
  status ok "already uploaded" "$NAME" "$SHA" "$BYTES" yes
  echo "$NAME was already uploaded."; exit 0
fi
if upload "$OUT/$NAME" "$NAME"; then
  status ok "uploaded" "$NAME" "$SHA" "$BYTES" yes
  echo "Made and uploaded $NAME ($BYTES bytes)."
else
  status error "made here but the upload FAILED" "$NAME" "$SHA" "$BYTES" no
  echo "Made $NAME but the upload FAILED."; exit 1
fi
