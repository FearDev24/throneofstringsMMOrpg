#!/usr/bin/env bash
# Runs tools/load_test.gd for 10, 50 and 100 bots with a real rendering client (xvfb) and
# writes docs/performance/<tag>_<N>.json. Usage: tools/load_test.sh before|after [secs]
set -euo pipefail
cd "$(dirname "$0")/.."
TAG="${1:-run}"
SECS="${2:-30}"
GODOT="${FE4R_GODOT:-godot}"
mkdir -p docs/performance
for N in 10 50 100; do
	xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --headless --path . --script res://tools/load_test.gd -- \
		--bots="$N" --secs="$SECS" --port=$((18200 + N)) --client --out="docs/performance/${TAG}_${N}.json" \
		| grep -v "^$" | grep -v "ALSA\|libpulse\|audio" || true
done
