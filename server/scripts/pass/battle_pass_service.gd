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
## Save field "bpass" = {season, boss: {boss id: victories}, claimed: {reward id: choice},
## base: {kills, quests, level, bosses} (D-118), premium: bool (D-118)}.
## A new season id starts the track over.
##
## Seasons (D-118): the beta season (battle_pass.json) until the launch reset closes it, then the
## next one (battle_pass_next.json) starts by itself and lasts its `days`. Its missions count from
## a baseline taken when the character first opens it ("kills", "quests", "levels", "bosses"), so
## every level progresses. Rewards marked "premium" need the premium track, bought per character
## for premium.price Spools; a "bind" choice unlocks its cosmetic on the character (no token).

const SEASONS_COL := "pass_seasons"   # {season: {started_at}}

var gs: GameServer
var cfg: Dictionary:                  # the season running now
	get: return _active
var _active := {}
var _beta_closed := false

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	refresh()

## Which season runs: the beta one until the launch reset closed it, then the next one (its start
## is recorded the first time it runs). Called at start and by BetaReset.
func refresh() -> void:
	var beta: Dictionary = gs.data.pass_cfg
	_beta_closed = str(beta.get("season", "")) != "" and gs.persistence.backend.exists(BetaReset.COL, PersistenceService.key(str(beta["season"])))
	var nxt: Dictionary = gs.data.pass_next_cfg
	_active = nxt if _beta_closed and not nxt.is_empty() else beta
	if _active == nxt and not nxt.is_empty() and started_at() == 0:
		gs.persistence.backend.save_doc(SEASONS_COL, PersistenceService.key(season()), {"season": season(), "started_at": gs.unix_time()})
		gs.log.info("pass", "season %s started" % season())

## When the running season started (unix time), for seasons that last `days`; 0 = not recorded.
func started_at() -> int:
	var d = gs.persistence.backend.load_doc(SEASONS_COL, PersistenceService.key(season()))
	return int(d.get("started_at", 0)) if d is Dictionary else 0

func season() -> String:
	return str(cfg.get("season", ""))

func min_share() -> float:
	return float(cfg.get("min_share", 0.05))

## The season's last day (UTC, inclusive) as unix time of its end; 0 = no end.
func ends_at() -> int:
	if int(cfg.get("days", 0)) > 0:
		var st := started_at()
		return st + int(cfg["days"]) * 86400 if st > 0 else 0
	var d := str(cfg.get("ends", ""))
	if d == "":
		return 0
	return int(Time.get_unix_time_from_datetime_string(d + "T23:59:59"))

func is_open() -> bool:
	return season() != "" and not retired() and (ends_at() == 0 or gs.unix_time() <= ends_at())

## The launch reset (BetaReset, D-116) moved this season's rewards to the Mail: nothing counts or
## can be claimed here any more, so a character made after the reset cannot earn them again.
func retired() -> bool:
	return _active == gs.data.pass_cfg and _beta_closed

## The character's pass, started over when the season changed.
func state(p: ServerPlayer) -> Dictionary:
	if str(p.bpass.get("season", "")) != season():
		p.bpass = {"season": season(), "boss": {}, "claimed": {}, "base": counts(p), "premium": false}
	return p.bpass

## What the season-long missions count, right now (D-118).
func counts(p: ServerPlayer) -> Dictionary:
	var kills := 0
	for k in p.bestiary.values():
		kills += int(k)
	var quests := 0
	for e in p.quests.values():
		if e is Dictionary and str(e.get("state", "")) == "done":
			quests += 1
	var bosses := 0
	for e in p.bosstiary.values():
		if e is Dictionary:
			bosses += int(e.get("kills", 0))
	return {"kills": kills, "quests": quests, "levels": p.level, "bosses": bosses}

func premium_price() -> int:
	return int(cfg.get("premium", {}).get("price", 0)) if cfg.get("premium") is Dictionary else 0

func has_premium(p: ServerPlayer) -> bool:
	return bool(state(p).get("premium", false))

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
		"kills", "quests", "levels", "bosses":
			var k := str(m["kind"])
			var base = state(p).get("base", {})
			var n := int(counts(p)[k]) - (int(base.get(k, 0)) if base is Dictionary else 0)
			return [clampi(n, 0, int(m.get("count", 1))), int(m.get("count", 1))]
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
	var pick := {}
	for c in rw.get("choices", []):
		if str(c.get("id", "")) == choice:
			item = str(c.get("item", ""))
			pick = c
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
	if bool(rw.get("premium", false)) and not has_premium(p):
		gs.notice(p, "This reward is on the premium track: unlock it first.", "error")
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
	var idef := gs.data.item(item)
	var bind := bool(pick.get("bind", false)) and idef.type == "cosmetic_token" and CosmeticCatalog.exists(idef.cosmetic)
	if bind:                                    # unlocked on the character, bound: no token to trade
		gs.cosmetics.unlock(p, idef.cosmetic, false)
	else:
		var left := gs.inventory.add_item(p, item, maxi(1, int(pick.get("count", 1))))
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
	if bind:
		gs.notice(p, "Battle pass reward: %s, yours now. Open Menu > Outfit > Cosmetics to wear it." % str(CosmeticCatalog.get_def(idef.cosmetic).get("name", "")), "good")
	elif idef.type in ["pet_token", "cosmetic_token"]:
		gs.notice(p, "Battle pass reward: %s. Use it from your backpack, or sell or trade it." % idef.name, "good")
	else:
		gs.notice(p, "Battle pass reward: %s." % idef.name, "good")
	gs.metrics.event("pass_claim", p, {"reward": rid, "choice": choice})
	gs.player_sessions.save_player(p)
	send(p)

## C_PASS_BUY: the premium track of the running season, for this character, with Spools.
func buy_premium(p: ServerPlayer) -> void:
	var price := premium_price()
	if price <= 0 or retired() or not is_open():
		gs.notice(p, "This season has no premium track to buy.", "error")
		send(p)
		return
	if has_premium(p):
		gs.notice(p, "You already have the premium track.", "error")
		send(p)
		return
	if gs.shop.spools(p) < price:
		gs.notice(p, "Not enough Spools.", "error")
		send(p)
		return
	gs.shop.add_spools(p, -price, "pass premium " + season())
	state(p)["premium"] = true
	p.dirty_self = true
	gs.player_sessions.save_player(p)
	gs.notice(p, "Premium track unlocked for this character. Its rewards are claimed when their missions are done.", "good")
	gs.metrics.event("pass_premium", p, {"season": season(), "price": price})
	gs.shop.send(p)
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
			"ready": ready, "claimed": str(bp["claimed"].get(str(r["id"]), "")), "account_claimed": account_claim(p, str(r["id"])),
			"premium": bool(r.get("premium", false))})
	gs.send(p, {"t": Proto.S_PASS, "season": season(), "name": str(cfg.get("name", "")), "ends": str(cfg.get("ends", "")),
		"open": is_open(), "retired": retired(), "per_account": per_account(),
		"premium_price": premium_price(), "has_premium": has_premium(p), "now": gs.unix_time(), "ends_at": ends_at(), "min_share": min_share(),
		"missions": missions, "rewards": rewards})
