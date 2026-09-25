class_name MovePredictor
extends RefCounted
## Optional local movement prediction for the own character (docs/PERFORMANCE.md, D-043).
##
## While a direction is held, the own sprite steps at once, on the same tick-quantised
## cadence the server uses, instead of waiting a round trip for the server's position. The
## server stays authoritative: it receives the same `move` intent as before and validates
## every step. Reconciliation: each server position either confirms predicted steps (they
## are dropped from `pending`) or, when the server went elsewhere, replaces the prediction
## (the sprite glides to the server's tile). Never more than MAX_AHEAD unconfirmed steps,
## and a step the server has not confirmed in time is rolled back.
## Pure logic (no nodes), so tests can drive it with a fake clock.

const MAX_AHEAD := 2
const CONFIRM_SLACK_MS := 400

var enabled := true
var tick_ms := 50
var diagonal_mult := 1.4
var rtt_ms := 100
var dir := 0                         # held direction (Fe4rConst.Dir), 0 = none
var server_tile := Vector2i.ZERO
var head := Vector2i.ZERO            # tile shown on screen
var pending: Array = []              # [[tile, deadline ms]] predicted, not yet confirmed
var base_ms := 0                     # orthogonal step time seen from the server (0 = unknown)
var next_step_at := 0
var mispredictions := 0
var confirmed := 0
## After a rollback nothing is predicted until the server moves us again or the direction
## changes (a rooted or blocked character would otherwise jitter back and forth).
var suspended := false

func reset(tile: Vector2i) -> void:
	server_tile = tile
	head = tile
	pending.clear()
	next_step_at = 0
	suspended = false

func set_dir(d: int) -> void:
	if d != dir:
		suspended = false
	dir = d

## Step time the server uses for direction `d`, rounded up to whole ticks (the server
## only steps on a tick).
func step_ms(d: int) -> int:
	var ms := float(base_ms)
	if Fe4rConst.is_diagonal(d):
		ms = roundf(ms * diagonal_mult)
	return int(ceilf(ms / tick_ms) * tick_ms)

## Server position of the own character. Returns the tile to show.
func on_server(tile: Vector2i, st: int) -> Vector2i:
	var moved := tile - server_tile
	if st > 0 and moved != Vector2i.ZERO and GridUtil.dist(tile, server_tile) == 1:
		base_ms = int(roundf(st / diagonal_mult)) if moved.x != 0 and moved.y != 0 else st
	if tile != server_tile:
		suspended = false
	server_tile = tile
	var i := -1
	for k in pending.size():
		if pending[k][0] == tile:
			i = k
			break
	if i >= 0:
		confirmed += i + 1
		pending = pending.slice(i + 1)
	elif not pending.is_empty():
		mispredictions += 1          # the server went somewhere else: follow it
		pending.clear()
		head = tile
		suspended = true
	else:
		head = tile
	return head

## Called every frame. Returns the new predicted tile when a step is taken (Vector2i(-1, -1)
## otherwise), or the server tile after a rollback. `can_enter(tile) -> bool` is the client's
## view of the map (walkable, no blocking creature, no portal).
func update(now_ms: int, can_enter: Callable) -> Vector2i:
	if not pending.is_empty() and now_ms > int(pending[0][1]):
		mispredictions += 1          # never confirmed (e.g. blocked by something we do not see)
		pending.clear()
		head = server_tile
		suspended = true
		return head
	if not enabled or suspended or dir == 0 or base_ms <= 0 or pending.size() >= MAX_AHEAD or now_ms < next_step_at:
		return Vector2i(-1, -1)
	var to := head + Fe4rConst.dir_vec(dir)
	if not can_enter.call(to):
		return Vector2i(-1, -1)
	var ms := step_ms(dir)
	next_step_at = now_ms + ms
	pending.append([to, now_ms + rtt_ms + ms + CONFIRM_SLACK_MS])
	head = to
	return to
