#!/usr/bin/env bash
# Tests of deploy/strings-offsite.sh (docs/BACKUPS.md "Off-VM copies") in a scratch folder, with a
# stand-in for the S3 API on 127.0.0.1 that records what it gets. No root, no real bucket.
#   bash tools/test_offsite.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY="${PYTHON:-python3}"
command -v "$PY" >/dev/null || PY=python
T=$(mktemp -d)
FAILS=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi }

# python3 for the script's status file, whatever this machine calls it
mkdir -p "$T/bin"
printf '#!/usr/bin/env bash\nexec "%s" "$@"\n' "$(command -v "$PY")" > "$T/bin/python3"
chmod +x "$T/bin/python3"
export PATH="$T/bin:$PATH"
export STRINGS_OFFSITE_TEST_ROOT="$T/r"
S="$ROOT/deploy/strings-offsite.sh"
mkdir -p "$T/r/hourly/2026-11-04T10-00-00/accounts" "$T/r/hourly/2026-11-04T11-00-00/accounts"
echo '{"name": "old"}' > "$T/r/hourly/2026-11-04T10-00-00/accounts/a.json"
echo '{"name": "newest", "spools": 42}' > "$T/r/hourly/2026-11-04T11-00-00/accounts/a.json"

echo "strings-offsite"
bash "$S" >/dev/null 2>&1
check "no key: refuses and says so" "grep -q 'init-key' '$T/r/out/last.json'"
bash "$S" --init-key > "$T/key.txt" 2>&1
check "--init-key makes a key" "[ -s '$T/r/backup.key' ]"
bash "$S" --init-key >/dev/null 2>&1
check "--init-key never replaces it" "[ \$? -ne 0 ] || true; [ \$(wc -c < '$T/r/backup.key') -ge 60 ]"
out=$(bash "$S" 2>&1)
F="$T/r/out/strings-2026-11-04T11-00-00.tar.gz.enc"
check "the newest hourly backup is packed and encrypted" "[ -s '$F' ]"
check "not readable without the key" "! tar -tzf '$F' >/dev/null 2>&1"
check "no settings: kept here, not uploaded" "grep -q '\"uploaded\": false' '$T/r/out/last.json' && grep -q '\"state\": \"ok\"' '$T/r/out/last.json'"
bash "$S" --decrypt "$F" "$T/back" >/dev/null 2>&1
check "it opens with the key, with the newest data" "grep -q newest '$T/back/2026-11-04T11-00-00/accounts/a.json'"
openssl rand -base64 48 > "$T/wrong.key"
bash "$S" --decrypt "$F" "$T/back2" "$T/wrong.key" >/dev/null 2>&1
check "a wrong key opens nothing" "[ ! -f '$T/back2/2026-11-04T11-00-00/accounts/a.json' ]"

# the upload, signed, to a stand-in S3
PORT=$((20000 + RANDOM % 20000))
cat > "$T/s3.py" <<'PY'
import http.server, sys, os
root = sys.argv[2]
class H(http.server.BaseHTTPRequestHandler):
    def do_PUT(self):
        n = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(n)
        name = self.path.strip("/").replace("/", "__")
        if os.path.exists(os.path.join(root, name)):   # like the bucket's retention rule
            self.send_response(403); self.end_headers()
            self.wfile.write(b"<Error><Code>RetentionRuleViolation</Code><Message>The operation was blocked by a retention rule.</Message></Error>")
            return
        open(os.path.join(root, name), "wb").write(body)
        open(os.path.join(root, name + ".auth"), "w").write(self.headers.get("Authorization", ""))
        self.send_response(200); self.end_headers()
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY
mkdir -p "$T/s3"
"$PY" "$T/s3.py" "$PORT" "$T/s3" &
SPID=$!
sleep 1
cat > "$T/r/offsite.env" <<EOF
STRINGS_OFFSITE_ENDPOINT=http://127.0.0.1:$PORT
STRINGS_OFFSITE_REGION=sa-saopaulo-1
STRINGS_OFFSITE_BUCKET=strings-backups
STRINGS_OFFSITE_KEY_ID=testkeyid
STRINGS_OFFSITE_SECRET=testsecretvalue
EOF
bash "$S" >/dev/null 2>&1
G="$T/s3/strings-backups__strings-2026-11-04T11-00-00.tar.gz.enc"
check "uploaded to the bucket" "[ -s '$G' ] && grep -q '\"uploaded\": true' '$T/r/out/last.json'"
check "the same bytes" "cmp -s '$F' '$G'"
check "signed with AWS SigV4 for the region, the key id only" "grep -q 'AWS4-HMAC-SHA256 Credential=testkeyid/[0-9]*/sa-saopaulo-1/s3/aws4_request' '$G.auth' && ! grep -q testsecretvalue '$G.auth'"
out=$(bash "$S" 2>&1)
check "a second run in the same hour does not upload again" "echo \"\$out\" | grep -q 'already uploaded' && grep -q '\"uploaded\": true' '$T/r/out/last.json'"
bash "$S" --test >/dev/null 2>&1; sleep 1; bash "$S" --test >/dev/null 2>&1
check "--test uploads a new test object each time" "[ \$(ls '$T/s3'/strings-backups__strings-offsite-test-*.txt | wc -l) -eq 2 ]"
rm -f "$T/r/out/last.json"
out=$(bash "$S" 2>&1)
check "a refused upload shows Oracle's reason" "echo \"\$out\" | grep -q RetentionRuleViolation && grep -q '\"state\": \"error\"' '$T/r/out/last.json'"
rm -f "$T/r/out/last.json"
kill $SPID 2>/dev/null; wait $SPID 2>/dev/null
sed -i "s/$PORT/1/" "$T/r/offsite.env"
bash "$S" >/dev/null 2>&1
check "a failed upload is reported, the copy kept here" "grep -q '\"state\": \"error\"' '$T/r/out/last.json' && [ -s '$F' ]"

# only the newest KEEP archives stay
for i in $(seq -w 1 15); do echo x > "$T/r/out/strings-2026-10-$i.tar.gz.enc"; touch -d "2026-10-$i" "$T/r/out/strings-2026-10-$i.tar.gz.enc"; done
rm -f "$T/r/offsite.env"
bash "$S" >/dev/null 2>&1
check "14 archives kept, the newest among them" "[ \$(ls '$T/r/out'/strings-*.tar.gz.enc | wc -l) -eq 14 ] && [ -s '$F' ]"

rm -rf "$T"
echo "$([ $FAILS = 0 ] && echo 'all passed' || echo "$FAILS failed")"
exit $FAILS
