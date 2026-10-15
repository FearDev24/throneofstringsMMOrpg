class_name DungeonFx
extends RefCounted
## What players see when a dungeon object is used (Art Pass 3.1, D-090). The server already sent
## "altar", "mechanism" (with ok), "door" and "portal" effects (DungeonService); the client drew
## nothing for them. Built only from the world's existing effect helpers (sprite effects, banded
## rings and lights), like BossFx.
## Per-character puzzles (D-084): only the character who used the object sees whether it was
## right; everyone else sees a neutral puff, so nobody learns another character's progress.

const OK := Color(0.98, 0.85, 0.35)
const RITUAL := Color(1.0, 0.5, 0.22)
const WRONG := Color(0.85, 0.3, 0.3)
const NEUTRAL := Color(0.8, 0.78, 0.72)

static func play(wv: WorldView, t: String, msg: Dictionary, src: EntityView, dst: EntityView) -> void:
	if dst == null:
		return
	var mine: bool = src != null and src.id == wv.state.player_id
	var at := dst.visual_center()
	var base := dst.position + Vector2(0, -4)
	match t:
		"altar":
			if not mine:
				_neutral(wv, base)
				return
			# the offering takes: a flame column, a ring of runes, a warm flash
			wv._anim(at + Vector2(0, -2), "fx_war_cry", 0.55, 0.0, 1.2, Color(1.0, 0.7, 0.35))
			wv._ring(base, 2, RITUAL)
			for i in 6:
				var a := TAU * i / 6.0
				wv._anim(base + Vector2(cos(a), sin(a) * 0.5) * 14.0, "fx_summon", 0.5, 0.05 * i, 0.7, OK)
			wv._fx_light(at, RITUAL, 4.0, 1.2, 0.7)
		"mechanism":
			if not mine:
				_neutral(wv, base)
				return
			if bool(msg.get("ok", true)):
				# the part answers: a rune ring closes on it and a few sparks rise
				wv._ring(base, 1, OK)
				wv._anim(at, "fx_summon", 0.45, 0.0, 0.9, OK)
				wv._fx_light(at, OK, 2.5, 0.9, 0.45)
			else:
				# a wrong step (3.1.1: was a 1 px twitch, easy to miss): the part shakes hard, flushes
				# red, a red ring breaks round it and a dull red glow fades (nothing is hurt)
				wv._anim(base, "fx_ground_crack", 0.45, 0.0, 1.0, WRONG)
				wv._ring(base, 1, WRONG)
				wv._fx_light(at, WRONG, 2.0, 0.7, 0.4)
				var x0 := dst.position.x
				var sh := dst.create_tween()
				for dx in [2.0, -2.0, 2.0, -1.0, 0.0]:
					sh.tween_property(dst, "position:x", x0 + dx, 0.05)
				var fl := dst.create_tween()
				fl.tween_property(dst, "modulate", Color(1.0, 0.55, 0.5), 0.06)
				fl.tween_property(dst, "modulate", Color.WHITE, 0.35)
		"door":
			wv._anim(base, "fx_charge_dust", 0.4, 0.0, 0.9, NEUTRAL)
		"portal":
			wv._anim(at, "fx_summon", 0.5, 0.0, 1.1, Color(0.9, 0.6, 1.0))
			wv._fx_light(at, Color(0.85, 0.55, 1.0), 2.5, 0.8, 0.45)

static func _neutral(wv: WorldView, p: Vector2) -> void:
	wv._anim(p, "fx_charge_dust", 0.35, 0.0, 0.7, NEUTRAL)
