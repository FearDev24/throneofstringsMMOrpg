#!/usr/bin/env bash
# Second half of `sudo strings-update` (docs/RESTART.md), run from the freshly pulled code, so
# the update steps change with the repository. /usr/local/sbin/strings-update (cloud-init.yaml)
# only pulls the deployed branch and then runs this file.
#
#   sudo strings-update               players online: 3-minute announced restart, then update
#   sudo strings-update --minutes=5   a longer countdown
#   sudo strings-update --now         no countdown (nobody online, or an emergency)
#
# With players online the running server is asked to count down (a request file in the data
# folder): every player sees the Weaver's notice and the timer, may log out, and at zero the
# server saves everyone, sends them off and stops by itself. Then the new version starts.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo strings-update"; exit 1; }
DIR=/opt/strings
DATA=/var/lib/strings
NOW=0
MINUTES=3
for a in "$@"; do
  case "$a" in
    --now) NOW=1 ;;
    --minutes=*) MINUTES="${a#*=}" ;;
  esac
done
[[ "$MINUTES" =~ ^[0-9]+$ ]] && [ "$MINUTES" -ge 1 ] && [ "$MINUTES" -le 30 ] || { echo "--minutes must be 1 to 30"; exit 1; }

chown -R strings:strings "$DIR"
sudo -u strings /opt/godot/godot --headless --path "$DIR" --import >/var/log/strings-import.log 2>&1 || true
install -d -o strings -g strings -m 750 /var/lib/strings_backups

if [ "$NOW" = 0 ] && systemctl is-active --quiet strings-server; then
  ONLINE=$(curl -fsS --max-time 5 http://127.0.0.1:8787/api/status 2>/dev/null \
    | python3 -c 'import sys, json; print(int(json.load(sys.stdin).get("online", 0)))' 2>/dev/null || echo 0)
  if [ "$ONLINE" -gt 0 ]; then
    SECS=$((MINUTES * 60))
    echo "$ONLINE player(s) online: announcing the restart, ${MINUTES}-minute countdown..."
    install -d -o strings -g strings -m 750 "$DATA/control"
    printf '{"seconds": %d, "reason": "update"}\n' "$SECS" > "$DATA/control/restart.json"
    chown strings:strings "$DATA/control/restart.json"
    # the server stops by itself at zero (systemd may start it again at once: Restart=always),
    # so wait until the process we asked is gone
    PID=$(systemctl show -p MainPID --value strings-server)
    for _ in $(seq 1 $((SECS + 60))); do
      NOW_PID=$(systemctl show -p MainPID --value strings-server)
      { [ "$NOW_PID" = 0 ] || [ "$NOW_PID" != "$PID" ]; } && break
      sleep 1
    done
    if [ "$(systemctl show -p MainPID --value strings-server)" = "$PID" ]; then
      echo "The server did not stop by itself (a version without announced restarts?): restarting it now."
    else
      echo "Everyone saved; the server stopped by itself."
    fi
  fi
fi

install -m 644 "$DIR/deploy/strings-server.service" /etc/systemd/system/strings-server.service
# watchdog: alerts when the server is down or a backup fails (docs/MONITORING.md)
install -m 755 "$DIR/deploy/strings-watchdog.sh" /usr/local/sbin/strings-watchdog
install -m 755 "$DIR/deploy/strings-restore.sh" /usr/local/sbin/strings-restore
install -m 644 "$DIR/deploy/strings-watchdog.service" /etc/systemd/system/strings-watchdog.service
install -m 644 "$DIR/deploy/strings-watchdog.timer" /etc/systemd/system/strings-watchdog.timer
# off-VM backup copies once a day (docs/BACKUPS.md "Off-VM copies")
install -m 755 "$DIR/deploy/strings-offsite.sh" /usr/local/sbin/strings-offsite
install -m 755 "$DIR/deploy/strings-reset.sh" /usr/local/sbin/strings-reset   # the launch reset (D-116), run by hand
install -m 644 "$DIR/deploy/strings-offsite.service" /etc/systemd/system/strings-offsite.service
install -m 644 "$DIR/deploy/strings-offsite.timer" /etc/systemd/system/strings-offsite.timer
systemctl daemon-reload
systemctl enable --now strings-watchdog.timer >/dev/null 2>&1 || true
systemctl enable --now strings-offsite.timer >/dev/null 2>&1 || true
systemctl restart strings-server
systemctl reload caddy || true
echo "Updated to $(git -C "$DIR" log -1 --format='%h %s')"
