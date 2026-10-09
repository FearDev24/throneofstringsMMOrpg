#!/usr/bin/env bash
# Server watchdog (docs/MONITORING.md), run every 5 minutes by strings-watchdog.timer. It warns
# the developer when the game server is down or not answering, a backup failed, a script
# error shows up in the log, or the disk is almost full. Each kind of alert is sent at most
# once an hour.
#
# Where alerts go (/etc/strings/alert.env, root only; both optional):
#   STRINGS_ALERT_WEBHOOK=https://discord.com/api/webhooks/...   (a Discord channel)
#   STRINGS_ALERT_EMAIL=you@example.com                           (via Brevo, /etc/strings/mail.env)
# Without them, alerts are only written to /var/log/strings-alerts.log.
#
#   sudo strings-watchdog          one check (what the timer runs)
#   sudo strings-watchdog --test   sends a test alert to every configured place
set -uo pipefail
STATE=/var/lib/strings-watchdog
LOG=/var/log/strings-alerts.log
mkdir -p "$STATE"
[ -f /etc/strings/alert.env ] && . /etc/strings/alert.env
[ -f /etc/strings/mail.env ] && . /etc/strings/mail.env
WEBHOOK="${STRINGS_ALERT_WEBHOOK:-}"
EMAIL="${STRINGS_ALERT_EMAIL:-}"
SENDER=$(python3 -c 'import json; c=json.load(open("/opt/strings/resources/data/server_config.json")); print(c.get("mail_from",""))' 2>/dev/null || echo "")

send() {   # $1 = key (rate limit), $2 = message
  local key="$1" msg="$2" now last
  now=$(date +%s)
  last=$(cat "$STATE/$key" 2>/dev/null || echo 0)
  [ $((now - last)) -lt 3600 ] && return 0
  echo "$now" > "$STATE/$key"
  echo "$(date -u '+%F %T') UTC  $msg" >> "$LOG"
  local body
  body=$(MSG="Strings: $msg" python3 -c 'import json, os; print(json.dumps({"content": os.environ["MSG"][:1900]}))')
  if [ -n "$WEBHOOK" ]; then
    curl -fsS --max-time 10 -H "Content-Type: application/json" -d "$body" "$WEBHOOK" >/dev/null \
      || echo "$(date -u '+%F %T') UTC  (Discord alert failed)" >> "$LOG"
  fi
  if [ -n "$EMAIL" ] && [ -n "${STRINGS_MAIL_API_KEY:-}" ] && [ -n "$SENDER" ]; then
    body=$(MSG="$msg" TO="$EMAIL" FROM="$SENDER" python3 -c 'import json, os; print(json.dumps({"sender": {"email": os.environ["FROM"], "name": "Strings"}, "to": [{"email": os.environ["TO"]}], "subject": "Strings: alerta do servidor", "textContent": os.environ["MSG"]}))')
    curl -fsS --max-time 15 -H "api-key: $STRINGS_MAIL_API_KEY" -H "Content-Type: application/json" \
      -d "$body" https://api.brevo.com/v3/smtp/email >/dev/null \
      || echo "$(date -u '+%F %T') UTC  (e-mail alert failed)" >> "$LOG"
  fi
}

if [ "${1:-}" = "--test" ]; then
  rm -f "$STATE/test"
  send test "Teste do alerta: o monitoramento do servidor está funcionando."
  echo "Test alert sent (see $LOG)."
  exit 0
fi

# 1. the service and the website API
if ! systemctl is-active --quiet strings-server; then
  # the daily server save stops it for a few seconds: only alert if it stays down
  sleep 60
  systemctl is-active --quiet strings-server || send down "O servidor do jogo está DESLIGADO (strings-server inativo)."
elif ! curl -fsS --max-time 10 http://127.0.0.1:8787/api/status >/dev/null; then
  sleep 30
  curl -fsS --max-time 10 http://127.0.0.1:8787/api/status >/dev/null \
    || send noanswer "O servidor está ligado mas não responde (API /api/status sem resposta)."
fi

# 2. new problems in the server log since the last check
SINCE=$(cat "$STATE/since" 2>/dev/null || date -u -d '-5 min' '+%F %T')
date -u '+%F %T' > "$STATE/since"
LOGS=$(journalctl -u strings-server --since "$SINCE UTC" --no-pager -o cat 2>/dev/null || true)
if echo "$LOGS" | grep -q "BACKUP FAILED"; then
  send backup "Um backup FALHOU: $(echo "$LOGS" | grep -m1 'BACKUP FAILED')"
fi
if echo "$LOGS" | grep -q "SCRIPT ERROR"; then
  send script "Erro de código no servidor: $(echo "$LOGS" | grep -m1 -A1 'SCRIPT ERROR' | tr '\n' ' ')"
fi

# 3. disk space
USED=$(df --output=pcent / | tail -1 | tr -dc '0-9')
[ "${USED:-0}" -ge 90 ] && send disk "Disco quase cheio: ${USED}% usado."
exit 0
