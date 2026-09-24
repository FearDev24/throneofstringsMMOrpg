class_name ServerMonster
extends Creature
## Runtime monster. Behaviour lives in MonsterAIService; this is state only.

enum State { IDLE, ACQUIRE_TARGET, CHASE, ATTACK, RETURN, DEAD, RESPAWN_WAIT }

var def: Defs.MonsterDefinition
var spawn_id := ""
var spawn_pos := Vector2i.ZERO
var state := State.IDLE
var target_id := 0
var next_attack_at := 0
var next_think_at := 0
var next_wander_at := 0
var ability_ready_at := {}          # ability index -> ms
var damage_by_player := {}          # player id -> damage dealt (for XP/loot ownership)
var last_damage_at := {}            # player id -> ms

func _init(d: Defs.MonsterDefinition = null) -> void:
	kind = Kind.MONSTER
	if d:
		def = d
		name = d.name
		sprite = d.sprite
		size_px = d.size
		max_hp = d.hp
		hp = d.hp

func state_name() -> String:
	return State.keys()[state]

func net_state() -> Dictionary:
	var s := super.net_state()
	s["boss"] = def.is_boss if def else false
	return s
