class_name BattlePassService
extends RefCounted
## Battle pass (D-094, resources/data/battle_pass.json): one free track for every character,
## made of missions, for the whole beta (~2 months).
##   - "flag" missions: the character holds a dungeon's victory flag (earned any time);
##   - "boss" missions: victories over a boss during the season, counted only for a valid
##     victor (BossService.victors) who did at least `min_share` of the damage, or healed at
##     least `min_share` of the boss's health during the fight (no free rides).
## A reward is claimed once its missions are done, with a choice (one of six pets, angel or
## demon wings). It is given as a token item: sold on the market and traded until used
## (PetService.use_token, CosmeticService.use_token), then bound to the character.
##
## Save field "bpass" = {season, boss: {boss id: victories}, claimed: {reward id: choice}}.
## A new season id starts the track over.

var gs: GameServer
var cfg := {}

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	cfg = gs.data.pass_cfg

func season() -> String:
	return str(cfg.get("season", ""))

func min_share() -> float:
	return float(cfg.get("min_share", 0.05))

## The season's last day (UTC, inclusive) as unix time of its end; 0 = no end.
func ends_at() -> int:
	var d := str(cfg.get("ends", ""))
	if d == "":
		return 0
	return int(Time.get_unix_time_from_datetime_string(d + "T23:59:59"))

func is_open() -> bool:
	return season() != "" and not retired() and (ends_at() == 0 or gs.unix_time() <= ends_at())

## The launch reset (BetaReset, D-116) moved this season's rewards to the Mail: nothing counts or
## can be claimed here any more, so a character made after the reset cannot earn them again.
func retired() -> bool:
	return season() != "" and gs.persistence.backend.exists(BetaReset.COL, PersistenceService.key(season()))

## The character's pass, started over when the season changed.
func state(p: ServerPlayer) -> Dictionary:
	if str(p.bpass.get("season", "")) != season():
		p.bpass = {"season": season(), "boss": {}, "claimed": {}}
	return p.bpass

## "per_account" (battle_pass.json): each reward is claimed once per ACCOUNT, by one of its
## characters (the beta pass, owner 2026-11-05); a paid pass can leave it off (once per
## character). The account document keeps who claimed: "pass_claims" {season: {reward: name}}.
func per_account() -> bool:
	return bool(cfg.get("per_account", false))

func _account_doc(p: ServerPlayer) -> Dictionary:
	var s: GameServer.Session = gs.sessions.get(p.session_id)
	return s.account_doc if s else {}

## The character of this account that already claimed `rid` this season ("" = none).
func account_claim(p: ServerPlayer, rid: String) -> String:
	if not per_account():
		return ""
	var pc = _account_doc(p).get("pass_claims", {})
	if not pc is Dictionary or not pc.get(season()) is Dictionary:
		return ""
	return str(pc[season()].get(rid, ""))

func mission(id: String) -> Dictionary:
	for m in cfg.get("missions", []):
		if str(m.get("id", "")) == id:
			return m
	return {}

## Progress of one mission: [done, target].
func progress(p: ServerPlayer, m: Dictionary) -> Array:
	match str(m.get("kind", "")):
		"flag":
			return [1 if p.flags.has(str(m.get("flag", ""))) else 0, 1]
		"boss":
			return [mini(int(state(p)["boss"].get(str(m.get("boss", "")), 0)), int(m.get("count", 1))), int(m.get("count", 1))]
	return [0, 1]

func done(p: ServerPlayer, id: String) -> bool:
	var pr := progress(p, mission(id))
	return int(pr[0]) >= int(pr[1])

## Did `p` really take part in killing `m`? Damage share, or healing against the boss's health.
func contributed(m: ServerMonster, p: ServerPlayer, healed: int) -> bool:
	var total := 0
	for pid in m.damage_by_player:
		total += int(m.damage_by_player[pid])
	if total > 0 and float(m.damage_by_player.get(p.id, 0)) / total >= min_share():
		return true
	return healed >= int(ceil(min_share() * m.max_hp))

## BossService.on_kill: `victors` beat boss `m` (each with what they healed in the fight).
func on_boss_kill(m: ServerMonster, victors: Array, heals: Dictionary) -> void:
	if not is_open():
		return
	var tracked := false
	for ms in cfg.get("missions", []):
		if str(ms.get("kind", "")) == "boss" and str(ms.get("boss", "")) == m.def.id:
			tracked = true
	if not tracked:
		return
	for v in victors:
		var p: ServerPlayer = v
		if not contributed(m, p, int(heals.get(p.id, 0))):
			gs.notice(p, "Battle pass: this victory does not count, you did too little of the fight (5% of the damage or healing).", "info")
			continue
		var bp := state(p)
		var before := int(bp["boss"].get(m.def.id, 0))
		bp["boss"][m.def.id] = before + 1
		for ms in cfg.get("missions", []):
			if str(ms.get("boss", "")) == m.def.id:
				var n := int(ms.get("count", 1))
				if before + 1 == n:
					gs.notice(p, "Battle pass mission complete: %s (%d/%d)!" % [str(ms.get("name", "")), n, n], "good")
					gs.metrics.event("pass_mission", p, {"mission": str(ms["id"])})
				elif before + 1 < n:
					gs.notice(p, "Battle pass: %s %d/%d." % [str(ms.get("name", "")), before + 1, n], "info")
		send(p)

## C_PASS_CLAIM {reward, choice}: a reward whose missions are done, not yet claimed.
func claim(p: ServerPlayer, msg: Dictionary) -> void:
	var rid := Proto.get_str(msg, "reward", 24)
	var choice := Proto.get_str(msg, "choice", 48)
	var rw := {}
	for r in cfg.get("rewards", []):
		if str(r.get("id", "")) == rid:
			rw = r
	if rw.is_empty():
		gs.anticheat(p, "pass reward unknown: %s" % rid)
		return
	var item := ""
	for c in rw.get("choices", []):
		if str(c.get("id", "")) == choice:
			item = str(c.get("item", ""))
	if item == "" or gs.data.item(item) == null:
		gs.anticheat(p, "pass choice unknown: %s/%s" % [rid, choice])
		return
	if retired():
		gs.notice(p, "The beta season is over: its rewards went to the Mail of the accounts that earned them.", "error")
		send(p)
		return
	var bp := state(p)
	if bp["claimed"].has(rid):
		gs.notice(p, "You already claimed that reward.", "error")
		send(p)
		return
	var other := account_claim(p, rid)
	if other != "" and other.to_lower() != p.name.to_lower():
		gs.notice(p, "This reward is once per account: another character of yours already claimed it.", "error")
		send(p)
		return
	for need in rw.get("needs", []):
		if not done(p, str(need)):
			gs.notice(p, "Finish the missions of this reward first.", "error")
			send(p)
			return
	var left := gs.inventory.add_item(p, item, 1)
	if left > 0:
		gs.inventory.add_to_list(p.storage, 1 << 30, item, left)
		gs.notice(p, "Your backpack is full: the reward went to your depot.", "info")
	bp["claimed"][rid] = choice
	if per_account():
		var s: GameServer.Session = gs.sessions.get(p.session_id)
		if s:
			var pc = s.account_doc.get("pass_claims", {})
			if not pc is Dictionary:
				pc = {}
			if not pc.get(season()) is Dictionary:
				pc[season()] = {}
			pc[season()][rid] = p.name
			s.account_doc["pass_claims"] = pc
			gs.persistence.save_account(s.account, s.account_doc)
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Battle pass reward: %s. Use it from your backpack, or sell or trade it." % gs.data.item(item).name, "good")
	gs.metrics.event("pass_claim", p, {"reward": rid, "choice": choice})
	gs.player_sessions.save_player(p)
	send(p)

## S_PASS: the season, each mission's progress and each reward's state.
func send(p: ServerPlayer) -> void:
	var bp := state(p)
	var missions: Array = []
	for m in cfg.get("missions", []):
		var pr := progress(p, m)
		missions.append({"id": str(m["id"]), "name": str(m.get("name", "")), "kind": str(m.get("kind", "")), "boss": str(m.get("boss", "")),
			"done": int(pr[0]), "of": int(pr[1])})
	var rewards: Array = []
	for r in cfg.get("rewards", []):
		var ready := true
		for need in r.get("needs", []):
			ready = ready and done(p, str(need))
		rewards.append({"id": str(r["id"]), "name": str(r.get("name", "")), "needs": r.get("needs", []), "choices": r.get("choices", []),
			"ready": ready, "claimed": str(bp["claimed"].get(str(r["id"]), "")), "account_claimed": account_claim(p, str(r["id"]))})
	gs.send(p, {"t": Proto.S_PASS, "season": season(), "name": str(cfg.get("name", "")), "ends": str(cfg.get("ends", "")),
		"open": is_open(), "retired": retired(), "per_account": per_account(), "now": gs.unix_time(), "ends_at": ends_at(), "min_share": min_share(),
		"missions": missions, "rewards": rewards})
