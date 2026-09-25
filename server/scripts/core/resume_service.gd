class_name ResumeService
extends RefCounted
## Reconnect keeps the session state (docs/PERFORMANCE.md, D-043).
##
## When a character leaves the world because its connection dropped (not a logout), its
## runtime state that is never saved (Hunt Analyzer, spell cooldowns, buffs, heals over
## time, target, heal target) is kept for `resume_window_ms`. Entering the world again
## within that window, from any new connection of the same account, restores it: the hunt
## goes on and a reconnect is no way to reset cooldowns. Everything is validated again on
## restore (expired timers are dropped, the target must still be a valid target).

var gs: GameServer
var _kept := {}                  # lowercase character name -> Dictionary

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func keep(p: ServerPlayer) -> void:
	_kept[p.name.to_lower()] = {
		"until": gs.now_ms + gs.cfg.resume_window_ms, "hunt": p.hunt, "cooldowns": p.cooldowns.duplicate(),
		"buffs": p.buffs.duplicate(true), "hots": p.hots.duplicate(true), "target": p.target_id,
		"friendly": p.friendly_target_id,
	}

func has(name: String) -> bool:
	var k = _kept.get(name.to_lower())
	return k != null and gs.now_ms < int(k["until"])

## Restores what was kept for this character (before the enter payload is built). The
## target comes back in restore_target, after the client has its world snapshot.
func restore(p: ServerPlayer) -> bool:
	var k = _kept.get(p.name.to_lower())
	if k == null:
		return false
	if gs.now_ms >= int(k["until"]):
		_kept.erase(p.name.to_lower())
		return false
	p.hunt = k["hunt"]
	for key in k["cooldowns"]:
		if int(k["cooldowns"][key]) > gs.now_ms:
			p.cooldowns[key] = int(k["cooldowns"][key])
	for stat in k["buffs"]:
		if int(k["buffs"][stat].get("until", 0)) > gs.now_ms:
			p.buffs[stat] = k["buffs"][stat]
	for h in k["hots"]:
		if int(h.get("until", 0)) > gs.now_ms:
			p.hots.append(h)
	p.dirty_self = true
	return true

func restore_target(p: ServerPlayer) -> void:
	var k = _kept.get(p.name.to_lower())
	if k == null:
		return
	_kept.erase(p.name.to_lower())
	var tid := int(k["target"])
	if tid != 0 and gs.targets.validate(p, gs.world.get_creature(tid)) == "":
		gs.targets.set_target(p, tid)
	var f := gs.world.get_player(int(k["friendly"]))
	if f != null and f != p and f.map_id == p.map_id:
		p.friendly_target_id = f.id

## Drops what nobody came back for (called now and then).
func expire() -> void:
	for name in _kept.keys():
		if gs.now_ms >= int(_kept[name]["until"]):
			_kept.erase(name)
