#!/usr/bin/env python3
"""Markdown table of load-test results: tools/perf_table.py before [after] (docs/performance/<tag>_<N>.json)."""
import json, os, sys

ROWS = [
    ("server tick avg (ms)", "server_tick_avg_us", 0.001),
    ("server tick p95 (ms)", "server_tick_p95_us", 0.001),
    ("server tick max (ms)", "server_tick_max_us", 0.001),
    ("server out, real ENet wire (KB/s)", "server_wire_out_kbps", 1),
    ("per client in, payload (KB/s)", "per_client_in_kbps", 1),
    ("entities known per client", "entities_known_avg", 1),
    ("RTT median / p95 (ms)", ("rtt_median_ms", "rtt_p95_ms"), 1),
    ("client FPS avg / min", ("client_fps_avg", "client_fps_min"), 1),
    ("client worst frame (ms)", "client_frame_max_ms", 1),
    ("client entity views", "client_views_avg", 1),
    ("client FX nodes", "client_fx_nodes_avg", 1),
]

def load(tag, n):
    p = os.path.join(os.path.dirname(__file__), "..", "docs", "performance", "%s_%s.json" % (tag, n))
    return json.load(open(p)) if os.path.exists(p) else None

def cell(d, key, scale):
    if d is None:
        return "–"
    if isinstance(key, tuple):
        return " / ".join(cell(d, k, scale) for k in key)
    v = d.get(key)
    if v is None:
        return "–"
    v = v * scale
    return ("%.1f" % v) if abs(v) < 100 else ("%d" % round(v))

tags = sys.argv[1:] or ["before"]
sizes = (10, 50, 100, "crowd100")
head = "| metric | " + " | ".join("%s %s" % (t, n) for n in sizes for t in tags) + " |"
print(head)
print("|" + "---|" * (1 + len(sizes) * len(tags)))
for label, key, scale in ROWS:
    print("| %s | " % label + " | ".join(cell(load(t, n), key, scale) for n in sizes for t in tags) + " |")
