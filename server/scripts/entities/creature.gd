class_name Creature
extends RefCounted
## Base for every server-side creature (players, monsters, NPCs).
## Positions are authoritative tile coordinates.

enum Kind { PLAYER, MONSTER, NPC }

var id := 0
var kind := Kind.MONSTER
var name := ""
var sprite := ""
var size_px := 16
var map_id := ""
var pos := Vector2i.ZERO
var hp := 1
var max_hp := 1
var mana := 0
var max_mana := 0
var next_move_at := 0
var last_step_ms := 250
var facing_left := false
var dead := false
var net_dirty := true
var path: Array[Vector2i] = []
var path_goal := Vector2i(-1, -1)
var path_at := 0

func is_alive() -> bool:
	return not dead and hp > 0

func is_player() -> bool:
	return kind == Kind.PLAYER

func is_monster() -> bool:
	return kind == Kind.MONSTER

func hp_percent() -> int:
	if max_hp <= 0:
		return 0
	return clampi(int(ceil(100.0 * hp / max_hp)), 0, 100)

func kind_code() -> String:
	match kind:
		Kind.PLAYER: return "p"
		Kind.NPC: return "n"
	return "m"

## Replicated state (what other clients may see). Never includes private data.
func net_state() -> Dictionary:
	return {
		"id": id, "k": kind_code(), "n": name, "s": sprite, "sz": size_px,
		"x": pos.x, "y": pos.y, "hp": hp_percent(), "fl": facing_left, "st": last_step_ms,
	}
