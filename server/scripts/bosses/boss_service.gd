class_name BossService
extends RefCounted
## Boss rooms and the Bosstiary (docs/BOSSES.md, resources/data/bosses.json).
## - A lever with 5 slots in front of it is the ONLY way into a boss room. Whoever stands on
##   slot 1 (next to the lever) pulls it; every player standing on a slot goes in together,
##   the room is cleared and the boss spawns.
## - Each player who goes in waits cooldown_hours before pulling that boss's lever again.
## - One group at a time; after room_minutes the group is taken back out.
## - Bosstiary: bosses a player has met and killed; kills of a boss raise the loot chance on
##   that boss by stages.
## Everything is checked here, on the server; the client only says "pull this lever".

var gs: GameServer
var cfg := {}
var by_id := {}                    # boss id -> config entry
var _rooms := {}                   # room map id -> {boss, until (ms)}
var _pending := {}                 # room map id -> {boss, group ids, at (ms)}: pulled, going in
## Who really took part in the current fight of a room (D-084): damaged a monster there, or
## healed / supported another player there. Standing in the room is not enough.
var _fighters := {}                # room map id -> {player id: true}
var _heals := {}                   # room map id -> {player id: healing done in this fight} (battle pass, D-094)
const ENTER_DELAY_MS := 700        # the lever is seen moving before the group goes in

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	cfg = gs.data.bosses_cfg
	for b in cfg.get("bosses", []):
		by_id[str(b["id"])] = b

func cooldown_s() -> int:
	return int(float(cfg.get("cooldown_hours", 20)) * 3600.0)

## The boss whose lever this object is ({} when it is not a boss lever).
func lever_boss(o: WorldEntities.WorldObject) -> Dictionary:
	if o == null or o.type != "boss_lever":
		return {}
	for b in by_id.values():
		if str(b["lever_map"]) == o.map_id and GridUtil.arr_to_v2i(b["lever"]) == o.pos:
			return b
	return {}

func _slot_tiles(b: Dictionary) -> Array:
	var out: Array = []
	for s in b.get("slots", []):
		out.append(GridUtil.arr_to_v2i(s))
	return out

## Seconds left before this player may pull this boss's lever again (0 = ready).
func cooldown_left(p: ServerPlayer, boss_id: String) -> int:
	return maxi(0, int(p.boss_cooldowns.get(boss_id, 0)) - gs.unix_time())

func pull(p: ServerPlayer, obj_id: int) -> void:
	var o := gs.world.get_object(obj_id)
	var b := lever_boss(o)
	if b.is_empty() or o.map_id != p.map_id:
		gs.notice(p, "That is not a lever.", "error"); return
	if not p.is_alive():
		return
	var slots := _slot_tiles(b)
	if p.pos != slots[0]:
		gs.notice(p, "Stand on the first plate, next to the lever, to pull it.", "error"); return
	var room := str(b["room_map"])
	var rm := gs.world.get_map(room)
	if rm == null:
		return
	if not rm.players.is_empty() or _pending.has(room):
		gs.notice(p, "Someone is already fighting in there. Wait for them to come out.", "error"); return
	var lm := gs.world.get_map(o.map_id)
	var group: Array = []
	for t in slots:
		for c in lm.creatures_at(t):
			if c is ServerPlayer and c.is_alive():
				group.append(c)
	var boss_name: String = gs.data.monsters[str(b["id"])].name
	for g in group:
		var left := cooldown_left(g, str(b["id"]))
		if left > 0:
			var msg := "%s must wait %s before facing %s again." % [g.name, _hm(left), boss_name]
			for g2 in group:
				gs.notice(g2, msg, "error")
			return
	_pending[room] = {"boss": str(b["id"]), "group": group.map(func(x): return x.id), "at": gs.now_ms + ENTER_DELAY_MS, "puller": p.name}
	gs.fx(o.map_id, "lever", p.id, o.id)

## After the lever animation: the group (still on the plates) goes in and the boss spawns.
func _enter(room: String, pend: Dictionary) -> void:
	var b: Dictionary = by_id[str(pend["boss"])]
	var slots := _slot_tiles(b)
	var group: Array = []
	for pid in pend["group"]:
		var g := gs.world.get_player(pid)
		if g and g.is_alive() and g.map_id == str(b["lever_map"]) and slots.has(g.pos):
			group.append(g)
	if group.is_empty() or not gs.world.get_map(room).players.is_empty():
		return
	var boss_name: String = gs.data.monsters[str(b["id"])].name
	_clear_room(room)
	var entry := GridUtil.arr_to_v2i(b["entry"])
	var until := gs.unix_time() + int(cooldown_s() * gs.events.boss_cooldown_mult(str(b["id"])))   # shorter during an event (D-130)
	for g in group:
		g.boss_cooldowns[str(b["id"])] = until
		seen(g, str(b["id"]))
		gs.world.change_map(g, room, entry)
		gs.notice(g, "You enter the lair of %s. You have %d minutes." % [boss_name, int(cfg.get("room_minutes", 30))], "info")
	var boss := gs.spawns.spawn_free(str(b["id"]), room, GridUtil.arr_to_v2i(b["boss_pos"]))
	if boss:
		gs.boss_mech.reset(boss)                    # phases and skills (D-087)
		gs.boss_mech.scale_for_group(boss, group.size())
		# Closed room: it follows whoever fights it; with nobody to fight it walks back to its
		# spot and heals (MonsterAI RETURN), and idles there.
		boss.leash_override = 0
		boss.home_radius = 2
		var rm := gs.world.get_map(room)
		boss.aggro_override = maxi(rm.w, rm.h)      # the group is noticed as soon as it walks in (D-070)
	_rooms[room] = {"boss": str(b["id"]), "until": gs.now_ms + int(cfg.get("room_minutes", 30)) * 60000}
	_fighters[room] = {}
	_heals[room] = {}
	gs.log.info("boss", "%s pulled the %s lever: %s go in" % [pend["puller"], b["id"], ", ".join(group.map(func(x): return x.name))])
	if boss == null:
		gs.log.warn("boss", "could not spawn %s in %s" % [b["id"], room])

## A fresh fight: leftover monsters and corpses of the previous group go away.
func _clear_room(room: String) -> void:
	var rm := gs.world.get_map(room)
	for c in rm.creatures.values():
		if c is ServerMonster:
			gs.boss_mech.on_death(c)          # a boss's pending marks are cleared on the clients
			gs.spawns.on_monster_died(c)
			gs.world.remove_creature(c)
	for co in rm.corpses.values():
		gs.world.remove_corpse(co)

## Time is up: whoever is still inside is taken back to the lever.
func tick() -> void:
	for room in _pending.keys():
		if gs.now_ms >= int(_pending[room]["at"]):
			var pend: Dictionary = _pending[room]
			_pending.erase(room)
			_enter(room, pend)
	for room in _rooms.keys():
		var r: Dictionary = _rooms[room]
		if gs.now_ms < int(r["until"]):
			continue
		var b: Dictionary = by_id.get(str(r["boss"]), {})
		var rm := gs.world.get_map(room)
		for pl in rm.players.values():
			gs.world.change_map(pl, str(b["lever_map"]), GridUtil.arr_to_v2i(b["exit"]))
			gs.notice(pl, "Your time in the lair is over.", "info")
		for c in rm.creatures.values():
			if c is ServerMonster and gs.boss_mech.has(c):
				gs.boss_mech.reset(c)               # marks and reinforcements go with the group
		_rooms.erase(room)
		_fighters.erase(room)
		_heals.erase(room)

## Participation in a boss fight (D-084): `p` damaged a monster of map `map_id`, or healed /
## buffed `helped`, both inside the same boss room. `healed`: the hit points restored (D-094).
func note_fight(p: ServerPlayer, helped: ServerPlayer = null, map_id := "", healed := 0) -> void:
	var room := map_id if map_id != "" else p.map_id
	if not _fighters.has(room) or p.map_id != room:
		return
	if helped != null and helped.map_id != room:
		return
	_fighters[room][p.id] = true
	if healed > 0:
		_heals[room][p.id] = int(_heals[room].get(p.id, 0)) + healed

## A valid victory (D-084): in the room when the boss falls, alive, and took part (damage,
## healing or support during this fight). Those players earn the boss's `victory_flag`.
func victors(m: ServerMonster) -> Array:
	var out: Array = []
	var took_part: Dictionary = _fighters.get(m.map_id, {})
	var rm := gs.world.get_map(m.map_id)
	if rm == null:
		return out
	for pl in rm.players.values():
		if pl.is_alive() and (took_part.has(pl.id) or m.damage_by_player.has(pl.id)):
			out.append(pl)
	return out

# ---- Bosstiary -------------------------------------------------------------------------
func seen(p: ServerPlayer, boss_id: String) -> void:
	var e: Dictionary = p.bosstiary.get(boss_id, {"kills": 0})
	e["seen"] = true
	p.bosstiary[boss_id] = e

func on_kill(m: ServerMonster) -> void:
	if not m.def.is_boss:
		return
	var names: Array = []
	for pid in m.damage_by_player:
		var who := gs.world.get_player(pid)
		if who != null:
			names.append(who.name)
	gs.announce.on_boss_killed(m.def.name, m.def.id, names)
	var winners := victors(m)
	gs.battle_pass.on_boss_kill(m, winners, _heals.get(m.map_id, {}))     # D-094
	var flag := str(by_id.get(m.def.id, {}).get("victory_flag", ""))
	if flag != "":
		for v in winners:
			if gs.dungeons.grant(v, flag):
				gs.notice(v, str(by_id[m.def.id].get("victory_text", "A new way opens for you.")), "info")
	# the Bosstiary counts everyone with kill credit (who hit it, and party healers who kept them
	# alive) and every valid victor of a boss room, each once (Codex review 2026-10-23, item 5)
	var credited: Array = gs.combat.kill_credit(m)
	for v in winners:
		if not credited.has(v):
			credited.append(v)
	for p in credited:
		var e: Dictionary = p.bosstiary.get(m.def.id, {"kills": 0})
		e["seen"] = true
		e["kills"] = int(e.get("kills", 0)) + 1
		p.bosstiary[m.def.id] = e
		gs.events.record_boss(p, m.def.id)              # the event scoreboard
		var before := bonus_for_kills(int(e["kills"]) - 1)
		var now := bonus_for_kills(int(e["kills"]))
		if now > before:
			gs.notice(p, "Bosstiary: %s - loot chance +%d%%." % [m.def.name, now], "info")

## Loot bonus (percent) for a number of kills of one boss.
func bonus_for_kills(kills: int) -> int:
	var best := 0
	for st in cfg.get("stages", []):
		if kills >= int(st[0]):
			best = int(st[1])
	return best

## Multiplier for the item chances of a boss corpse, from its owner's Bosstiary.
func loot_mult(owner: ServerPlayer, boss_id: String) -> float:
	if owner == null:
		return 1.0
	return 1.0 + bonus_for_kills(int(owner.bosstiary.get(boss_id, {}).get("kills", 0))) / 100.0

func send(p: ServerPlayer) -> void:
	var entries: Array = []
	var stages: Array = cfg.get("stages", [])
	for bid in by_id:
		var e: Dictionary = p.bosstiary.get(bid, {})
		var kills := int(e.get("kills", 0))
		var nxt := {}
		for st in stages:
			if kills < int(st[0]):
				nxt = {"kills": int(st[0]), "bonus": int(st[1])}
				break
		var md: Defs.MonsterDefinition = gs.data.monsters.get(bid)
		entries.append({"id": bid, "seen": bool(e.get("seen", false)), "kills": kills, "bonus": bonus_for_kills(kills),
			"next": nxt, "cooldown": cooldown_left(p, bid), "map": gs.data.maps[str(by_id[bid]["lever_map"])].name,
			"hp": md.hp if md else 0, "closed": bool(by_id[bid].get("closed", false))})
	gs.send(p, {"t": Proto.S_BOSSTIARY, "entries": entries, "stages": stages})

static func _hm(sec: int) -> String:
	return "%d h %02d min" % [sec / 3600, (sec % 3600) / 60] if sec >= 3600 else "%d min" % maxi(1, sec / 60)
