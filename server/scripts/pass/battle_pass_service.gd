class_name BattlePassService
extends RefCounted
## Battle pass (D-094, resources/data/battle_pass.json): one free track for every character.
## Pass XP comes from ordinary play (kills by bestiary class with a daily cap, boss kills,
## quests, hunting tasks, the daily chest); every `xp_per_level` XP is a level, and each
## level's reward is claimed by hand. Pet tokens are the cosmetic rewards: real items, so
## they can be sold on the market and traded until used (PetService.use_token).
##
## Save field "bpass" = {season, xp, claimed: [levels], day, kx (kill XP earned that day)}.
## A new season id starts the track over.

var gs: GameServer
var cfg := {}

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	cfg = gs.data.pass_cfg

func season() -> String:
	return str(cfg.get("season", ""))

func per_level() -> int:
	return maxi(1, int(cfg.get("xp_per_level", 100)))

func max_level() -> int:
	return (cfg.get("levels", []) as Array).size()

func level_of(xp: int) -> int:
	return mini(max_level(), xp / per_level())

## The character's pass, started over when the season changed.
func state(p: ServerPlayer) -> Dictionary:
	if str(p.bpass.get("season", "")) != season():
		p.bpass = {"season": season(), "xp": 0, "claimed": []}
	return p.bpass

func _today() -> String:
	return Time.get_date_string_from_unix_time(gs.unix_time())

func add_xp(p: ServerPlayer, amount: int, why: String) -> void:
	if amount <= 0 or season() == "" or max_level() == 0:
		return
	var bp := state(p)
	var cap := max_level() * per_level()
	var before := int(bp["xp"])
	if before >= cap:
		return
	var after := mini(cap, before + amount)
	bp["xp"] = after
	var l0 := level_of(before)
	var l1 := level_of(after)
	if l1 > l0:
		gs.notice(p, "Battle pass level %d! Open Menu > Battle Pass to claim your reward." % l1, "good")
		gs.metrics.event("pass_level", p, {"pl": l1, "why": why})
		send(p)

## CombatService: `p` helped kill `m` (bosses count through their bestiary class "boss").
func on_kill(p: ServerPlayer, m: Defs.MonsterDefinition) -> void:
	var by_class: Dictionary = cfg.get("xp", {}).get("kill", {})
	var c := m.bestiary_class if m.bestiary_class != "" else ("boss" if m.is_boss else "easy")
	var amount := int(by_class.get(c, 0))
	if amount <= 0:
		return
	if c != "boss":                              # ordinary kills have a daily cap; bosses do not
		var bp := state(p)
		if str(bp.get("day", "")) != _today():
			bp["day"] = _today()
			bp["kx"] = 0
		var room := int(cfg.get("xp", {}).get("kill_daily_cap", 300)) - int(bp.get("kx", 0))
		amount = mini(amount, room)
		if amount <= 0:
			return
		bp["kx"] = int(bp.get("kx", 0)) + amount
	add_xp(p, amount, "boss" if c == "boss" else "kill")

func on_event(p: ServerPlayer, kind: String) -> void:                 # quest | hunting | daily
	add_xp(p, int(cfg.get("xp", {}).get(kind, 0)), kind)

## C_PASS_CLAIM {level}: the reward of a level reached and not yet claimed.
func claim(p: ServerPlayer, msg: Dictionary) -> void:
	var lv := Proto.get_int(msg, "level", 0)
	var bp := state(p)
	if lv < 1 or lv > max_level():
		gs.anticheat(p, "pass level out of range %d" % lv)
		return
	if lv > level_of(int(bp["xp"])):
		gs.notice(p, "You have not reached that level of the pass yet.", "error")
		send(p)
		return
	if (bp["claimed"] as Array).has(lv):
		gs.notice(p, "You already claimed that reward.", "error")
		send(p)
		return
	var rewards: Array = cfg["levels"][lv - 1].get("rewards", [])
	var got: PackedStringArray = []
	for r in rewards:
		match str(r.get("kind", "")):
			"gold":
				gs.inventory.give_money(p, int(r["amount"]))
				got.append("%d gold" % int(r["amount"]))
			"item":
				var id := str(r["id"])
				if gs.data.item(id) == null:
					continue
				var left := gs.inventory.add_item(p, id, int(r.get("count", 1)))
				if left > 0:
					gs.inventory.add_to_list(p.storage, 1 << 30, id, left)
					gs.notice(p, "Your backpack is full: the reward went to your depot.", "info")
				got.append("%d %s" % [int(r.get("count", 1)), gs.data.item(id).name])
	(bp["claimed"] as Array).append(lv)
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Battle pass level %d: %s." % [lv, ", ".join(got)], "good")
	gs.metrics.event("pass_claim", p, {"pl": lv})
	gs.player_sessions.save_player(p)
	send(p)

## S_PASS: the season (levels and rewards) and this character's progress on it.
func send(p: ServerPlayer) -> void:
	var bp := state(p)
	gs.send(p, {"t": Proto.S_PASS, "season": season(), "name": str(cfg.get("name", "")), "ends": str(cfg.get("ends", "")),
		"xp": int(bp["xp"]), "per_level": per_level(), "levels": cfg.get("levels", []),
		"claimed": (bp["claimed"] as Array).duplicate(), "kx": int(bp.get("kx", 0)) if str(bp.get("day", "")) == _today() else 0,
		"kx_cap": int(cfg.get("xp", {}).get("kill_daily_cap", 300))})
