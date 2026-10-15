class_name CosmeticCycle
extends RefCounted
## The rule for spirit manifestations (behaviour "periodic_out_of_combat", D-092):
##   one manifestation every `interval` seconds, ONLY while the character is out of combat.
## - Out of combat, the count runs; when it reaches the interval the manifestation plays once
##   (its whole animation), then the count starts again from zero.
## - Entering combat cuts a manifestation that is playing at once and stops the count; nothing
##   is queued, so leaving combat never fires a backlog: the count simply restarts.
## - "Combat" is the server's battle lock (the net field "bt"), the same state the rest of the
##   game uses for damage dealt and taken; a selected target alone does not count.
## Pure logic (no nodes), so it can be tested on its own.

var interval := 10.0
var duration := 1.0
var wait := 10.0               # seconds left before the next manifestation
var t := -1.0                  # seconds into the one playing, -1 = none
const RETRY := 0.5             # the screen is full (simultaneous limit): try again shortly

func _init(p_interval := 10.0, p_duration := 1.0, first_extra := 0.0) -> void:
	interval = p_interval
	duration = maxf(0.05, p_duration)
	wait = interval + maxf(0.0, first_extra)

func playing() -> bool:
	return t >= 0.0

## Advances the clock; returns how far into the manifestation it is, or -1 when none shows.
## may_start = false when the simultaneous limit is full: the start is put off, not lost or
## doubled.
func step(dt: float, in_combat: bool, may_start := true) -> float:
	if in_combat:
		t = -1.0
		wait = interval
		return -1.0
	if t >= 0.0:
		t += dt
		if t >= duration:
			t = -1.0
			wait = interval
			return -1.0
		return t
	wait -= dt
	if wait <= 0.0:
		if not may_start:
			wait = RETRY
			return -1.0
		t = 0.0
		return 0.0
	return -1.0
