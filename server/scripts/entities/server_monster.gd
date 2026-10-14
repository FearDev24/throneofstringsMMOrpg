class_name ServerMonster
extends Creature
## Runtime monster. Behaviour lives in MonsterAIService; this is state only.

enum State { IDLE, ACQUIRE_TARGET, CHASE, ATTACK, RETURN, DEAD, RESPAWN_WAIT }

var def: Defs.MonsterDefinition
var spawn_id := ""
var spawn_pos := Vector2i.ZERO
var leash_override := -1            # 0: a lever boss follows its target anywhere in its closed room
var home_radius := -1               # > 0: idle wandering stays this close to the spot (lever bosses: 2)
var aggro_override := -1            # > 0: notices players this far away (lever bosses: their whole room)
var state := State.IDLE
var target_id := 0
var next_attack_at := 0
var next_think_at := 0
var next_wander_at := 0
var ability_ready_at := {}          # ability index -> ms
var damage_by_player := {}          # player id -> damage dealt (for XP/loot ownership)
var slow_until := 0                 # Binding Rune: moves slower until this time
var ignore_field_damage := false    # hit while it could not reach its target: walks over fields
var field_condition := {}           # running burn / electrify / poison from a rune field
var no_path := false                # its last chase found no path (classic "random stepping")
var slow_factor := 1.0
var last_damage_at := {}            # player id -> ms
var furious := false                # Furious creature (ForgeService.make_furious): red name, stronger, drops forge material
var fury_until := 0
## Pursuit profile (D-084): the monster's own, completed by its spawn's and its map's.
## {} = the classic chase (gives up as soon as the target is aggro_radius*2+2 away).
var chase := {}
var last_contact_ms := 0            # last time its target was within lose_distance
var catching_up := false            # chasing a target more than 2 tiles away (catch_up stride)
## Boss mechanics (D-087, BossMechanics): phase, cooldowns, the skill being wound up, the
## reinforcements it called. {} for every other monster.
var mech := {}
var attack_speed_mult := 1.0        # < 1: attacks more often (a boss's last phase)
var enraged := false                # last phase: drawn with a red aura
var summoned_by := 0                # a boss's reinforcement: no XP, no loot, no bestiary
var dmg_mult := 1.0                 # a war cry: hits harder until dmg_mult_until (set, never stacked)
var dmg_mult_until := 0
var dash := false                   # its last move was a charge: the client glides it there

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
	if slow_until > 0:
		s["sl"] = true
	s["fury"] = furious              # always sent: a partial update must also clear it when it calms down
	if enraged:
		s["enr"] = true
	if dash:
		s["dash"] = true
	return s
