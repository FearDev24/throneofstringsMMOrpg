class_name BotWatch
extends RefCounted
## Bot detection hints (docs/ANTICHEAT.md). The server already decides every step and limits
## message rates, so speed hacks cannot work; this flags *automated play* for a GM to review:
##  - "regular timing": the last ACTIONS actions came at almost exactly the same interval
##    (people always vary; macros and bots do not);
##  - "long session": in the world for more than LONG_SESSION_MIN minutes and still acting.
## Nobody is punished automatically. Flags go to the anticheat log, the play statistics and
## <data dir>/security/suspects.json; the GM command /suspects lists them.

const WATCHED := ["cast", "target", "use_item", "use_rune", "quick_loot", "corpse_take", "walk_to", "corpse_open"]
const ACTIONS := 40                      # actions looked at together
const MAX_MEAN_MS := 4000.0              # only fast, steady play counts
const MAX_SPREAD := 0.06                 # interval std deviation / mean below this = machine-like
const LONG_SESSION_MIN := 360.0          # 6 hours
const REFLAG_MS := 30 * 60000            # the same reason is flagged again at most every 30 min

var gs: GameServer
var _times := {}                         # player id -> Array[int] of action times (now_ms)
var _last_flag := {}                     # "id:reason" -> now_ms

func _init(p_gs: GameServer) -> void:
	gs = p_gs

## Called for every routed intent of a player in the world.
func on_intent(p: ServerPlayer, t: String) -> void:
	if not t in WATCHED:
		return
	var a: Array = _times.get(p.id, [])
	a.append(gs.now_ms)
	if a.size() > ACTIONS:
		a.pop_front()
	_times[p.id] = a
	if a.size() == ACTIONS:
		_check_timing(p, a)
	if gs.metrics.session_minutes(p) > LONG_SESSION_MIN:
		flag(p, "long session", "%d min in the world without a break" % int(gs.metrics.session_minutes(p)))

func _check_timing(p: ServerPlayer, a: Array) -> void:
	var gaps: Array = []
	for i in range(1, a.size()):
		gaps.append(float(a[i] - a[i - 1]))
	var mean := 0.0
	for g in gaps: mean += g
	mean /= gaps.size()
	if mean <= 0.0 or mean > MAX_MEAN_MS:
		return
	var v := 0.0
	for g in gaps: v += (g - mean) * (g - mean)
	var spread := sqrt(v / gaps.size()) / mean
	if spread < MAX_SPREAD:
		flag(p, "regular timing", "%d actions every %d ms (spread %.3f)" % [ACTIONS, int(mean), spread])

func forget(p: ServerPlayer) -> void:
	_times.erase(p.id)

func flag(p: ServerPlayer, reason: String, detail: String) -> void:
	var key := "%s:%s" % [p.name, reason]
	if gs.now_ms - int(_last_flag.get(key, -REFLAG_MS * 2)) < REFLAG_MS:
		return
	_last_flag[key] = gs.now_ms
	gs.anticheat(p, "possible bot (%s): %s" % [reason, detail])
	gs.metrics.event("suspect", p, {"why": reason})
	var doc = gs.persistence.backend.load_doc("security", "suspects")
	if not (doc is Dictionary):
		doc = {}
	var e: Dictionary = doc.get(p.name, {"count": 0, "reasons": []})
	e["count"] = int(e.get("count", 0)) + 1
	e["last"] = gs.unix_time()
	e["account"] = p.account
	var r: Array = e.get("reasons", [])
	r.append("%s: %s" % [Time.get_datetime_string_from_unix_time(gs.unix_time()), detail])
	e["reasons"] = r.slice(-10)
	doc[p.name] = e
	gs.persistence.backend.save_doc("security", "suspects", doc)

## For the GM command /suspects: newest first, at most 10.
func summary() -> String:
	var doc = gs.persistence.backend.load_doc("security", "suspects")
	if not (doc is Dictionary) or doc.is_empty():
		return "No suspects."
	var names: Array = doc.keys()
	names.sort_custom(func(x, y): return int(doc[x].get("last", 0)) > int(doc[y].get("last", 0)))
	var out: PackedStringArray = []
	for n in names.slice(0, 10):
		var r: Array = doc[n].get("reasons", [])
		out.append("%s x%d: %s" % [n, int(doc[n]["count"]), r[-1] if not r.is_empty() else ""])
	return " | ".join(out)
