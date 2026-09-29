class_name TrainingService
extends RefCounted
## Training Dummy: the player uses a training item (with charges) on a dummy and
## enters TRAINING. Each tick consumes 1 charge and grants tries. Moving, casting,
## attacking, being attacked, map change or logout cancels it. Server owns time,
## charges and progress; the client only renders the state.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func start(p: ServerPlayer, obj_id: int, inv_index: int) -> void:
	var o := gs.world.get_object(obj_id)
	if o == null or o.type != "training_dummy" or o.map_id != p.map_id:
		gs.notice(p, "That is not a training dummy.", "error"); return
	if inv_index < 0 or inv_index >= p.inventory.size():
		gs.anticheat(p, "train_start invalid index"); return
	var st: Dictionary = p.inventory[inv_index]
	var d := gs.data.item(str(st["id"]))
	if d == null or d.training == null:
		gs.notice(p, "You need a training item.", "error"); return
	if not d.allowed_for(p.vocation_id):
		gs.notice(p, "Your vocation cannot train with the %s." % d.name, "error"); return
	if int(st.get("charges", 0)) <= 0:
		gs.notice(p, "This training item has no charges left.", "error"); return
	if GridUtil.dist(o.pos, p.pos) > d.training.range_tiles:
		gs.notice(p, "Get closer to the dummy.", "error"); return
	if p.is_battle_locked(gs.now_ms) and not gs.world.get_map(p.map_id).is_pz(p.pos):
		gs.notice(p, "You cannot train while in battle.", "error"); return
	gs.targets.clear(p, "training")
	gs.world.set_follow(p, 0)
	p.move_dir = 0
	p.training = {"item_id": d.id, "skill": d.training.training_skill, "obj_id": obj_id,
		"interval": d.training.tick_interval_ms, "power": d.training.training_power,
		"next_tick_at": gs.now_ms + d.training.tick_interval_ms, "range": d.training.range_tiles}
	gs.log.debug("training", "%s started training %s" % [p.name, d.training.training_skill])
	send_state(p)

func _stack(p: ServerPlayer) -> Dictionary:
	var iid: String = p.training.get("item_id", "")
	for st in p.inventory:
		if st["id"] == iid and int(st.get("charges", 0)) > 0:
			return st
	return {}

func send_state(p: ServerPlayer) -> void:
	if p.training.is_empty():
		gs.send(p, {"t": Proto.S_TRAINING, "active": false})
		return
	var st := _stack(p)
	gs.send(p, {"t": Proto.S_TRAINING, "active": true, "skill": p.training["skill"], "item": p.training["item_id"],
		"charges": int(st.get("charges", 0)), "obj": p.training["obj_id"], "interval": p.training["interval"],
		"pct": gs.skills.percent(p, p.training["skill"]), "level": p.skill_level(p.training["skill"])})

func cancel(p: ServerPlayer, reason: String) -> void:
	if p.training.is_empty():
		return
	p.training = {}
	gs.send(p, {"t": Proto.S_TRAINING, "active": false, "reason": reason})

func tick() -> void:
	var now := gs.now_ms
	var cfg := gs.data.training
	for p in gs.world.players.values():
		if p.training.is_empty() or now < int(p.training["next_tick_at"]):
			continue
		var o := gs.world.get_object(int(p.training["obj_id"]))
		if o == null or o.map_id != p.map_id or GridUtil.dist(o.pos, p.pos) > int(p.training["range"]):
			cancel(p, "too far")
			continue
		var st := _stack(p)
		if st.is_empty():
			cancel(p, "no charges")
			continue
		st["charges"] = int(st["charges"]) - 1
		var skill: String = p.training["skill"]
		var power := float(p.training["power"])
		if skill == "magic":
			gs.skills.add_mana_spent(p, cfg.dummy_magic_mana_per_tick * power)
		else:
			gs.skills.add_tries(p, skill, cfg.dummy_tries_per_tick * power)
		gs.fx(p.map_id, "train", p.id, o.id)
		p.dirty_inv = true
		p.training["next_tick_at"] = int(p.training["next_tick_at"]) + int(p.training["interval"])
		if int(st["charges"]) <= 0:
			p.inventory.erase(st)
			send_state(p)
			cancel(p, "out of charges")
			gs.notice(p, "Your training item is used up.")
		else:
			send_state(p)
