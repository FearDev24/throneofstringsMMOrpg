class_name AdminService
extends RefCounted
## Development/admin commands, typed in chat as "/command args".
## Only available when server dev_mode is on AND the account is in admin_accounts.
## Arguments are parsed as plain data — never evaluated as code.

var gs: GameServer

const HELP := "/spawn <monster> [n] | /tp <map> [x y] | /tpto <player> | /give <item> [n] | /gold <n> | /xp <n> | /level <n> | /skill <skill> <lvl> | /heal | /mana | /resetanalyzer | /offline <minutes> | /respawn | /stamina <min> | /net | /spawninfo | /freeze | /who | /partytest <player> | /bestiary <monster|all> | /charmpts <n> | /charmluck | /quest <id> [done|reset]"

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func handle(p: ServerPlayer, line: String) -> void:
	if not (gs.cfg.dev_mode and p.is_admin):
		gs.notice(p, "Unknown command.", "error")
		gs.anticheat(p, "non-admin command attempt: %s" % line.substr(0, 40))
		return
	var parts := line.substr(1).split(" ", false)
	if parts.is_empty():
		return
	var cmd := parts[0].to_lower()
	var a := parts.slice(1)
	gs.log.info("admin", "%s: %s" % [p.name, line])
	var out := _run(p, cmd, a)
	if out != "":
		gs.system_msg(p, out)

func _i(a: PackedStringArray, i: int, default := 0) -> int:
	return int(a[i]) if a.size() > i and a[i].is_valid_int() else default

func _run(p: ServerPlayer, cmd: String, a: PackedStringArray) -> String:
	match cmd:
		"help":
			return HELP
		"spawn":
			if a.is_empty() or not gs.data.monsters.has(a[0]):
				return "Monsters: " + ", ".join(PackedStringArray(gs.data.monsters.keys()))
			var n := clampi(_i(a, 1, 1), 1, 20)
			for i in n:
				gs.spawns.spawn_free(a[0], p.map_id, p.pos + Vector2i(2, 0))
			return "Spawned %d %s." % [n, a[0]]
		"tp":
			if a.is_empty() or not gs.world.maps.has(a[0]):
				return "Maps: " + ", ".join(PackedStringArray(gs.world.maps.keys()))
			var m := gs.world.get_map(a[0])
			var pos := m.def.spawn_point if a.size() < 3 else Vector2i(_i(a, 1), _i(a, 2))
			gs.world.change_map(p, a[0], pos)
			return "Teleported to %s %s." % [a[0], p.pos]
		"tpto":
			var t := gs.world.find_player_by_name(" ".join(a))
			if t == null:
				return "Player not found."
			gs.world.change_map(p, t.map_id, t.pos)
			return "Teleported to %s." % t.name
		"quest":
			# Dev shortcut for testing and screenshots: marks a quest done (chain steps unlock) or clears it.
			if a.is_empty() or not gs.data.quests.has(a[0]):
				return "Quests: " + ", ".join(PackedStringArray(gs.data.quests.keys()))
			if a.size() > 1 and a[1] == "reset":
				p.quests.erase(a[0])
			else:
				p.quests[a[0]] = {"state": "done", "progress": {}, "done_at": gs.unix_time(), "times": 1}
			gs.quests.send_log(p)
			return "Quest %s: %s." % [a[0], gs.quests.state_of(p, a[0])]
		"give":
			if a.is_empty() or gs.data.item(a[0]) == null:
				return "Unknown item."
			var left := gs.inventory.add_item(p, a[0], clampi(_i(a, 1, 1), 1, 1000))
			return "Given. (%d did not fit)" % left
		"gold":
			p.gold += clampi(_i(a, 0, 1000), 0, 10000000)
			p.dirty_inv = true; p.dirty_self = true
			return "Gold: %d" % p.gold
		"xp":
			gs.experience.gain_xp(p, clampi(_i(a, 0, 100), 0, 100000000))
			return "XP: %d" % p.xp
		"level":
			gs.experience.set_level(p, _i(a, 0, p.level))
			return "Level %d." % p.level
		"skill":
			if a.size() < 2 or not p.skills.has(a[0]):
				return "Skills: " + ", ".join(PackedStringArray(p.skills.keys()))
			gs.skills.set_level(p, a[0], clampi(_i(a, 1), 0, 200))
			return "%s set to %d." % [a[0], p.skill_level(a[0])]
		"heal":
			p.hp = p.max_hp; p.dirty_self = true; gs.world.mark_dirty(p)
			return "Healed."
		"mana":
			p.mana = p.max_mana; p.dirty_self = true
			return "Mana refilled."
		"resetanalyzer":
			gs.hunt.reset(p, false)
			return "Hunt analyzer reset."
		"offline":
			p.dev_offline_bonus_minutes = clampi(_i(a, 0, 60), 0, 100000)
			return "Next login will simulate +%d offline minutes (offline training/stamina)." % p.dev_offline_bonus_minutes
		"respawn":
			for sp in gs.spawns.points.values():
				for slot in sp.slots:
					if slot.monster_id == 0:
						slot.respawn_at = 0
			gs.spawns.force_check()
			return "Respawn timers cleared."
		"spawninfo":
			var lines: PackedStringArray = []
			for sp in gs.spawns.points.values():
				if sp.map_id != p.map_id or GridUtil.dist(sp.def.center, p.pos) > 40:
					continue
				var st: PackedStringArray = []
				for slot in sp.slots:
					st.append("alive" if slot.monster_id != 0 else ("blocked" if slot.blocked else "wait %ds" % maxi(0, (slot.respawn_at - gs.now_ms) / 1000)))
				lines.append("%s %s: %s" % [sp.def.id, sp.def.center, ", ".join(st)])
			return "
".join(lines) if not lines.is_empty() else "No spawns nearby."
		"freeze":
			gs.monster_ai.enabled = not gs.monster_ai.enabled
			return "Monster AI %s." % ("enabled" if gs.monster_ai.enabled else "frozen")
		"stamina":
			p.stamina_minutes = clampf(float(_i(a, 0, 2520)), 0.0, float(gs.data.stamina.max_stamina_minutes))
			p.dirty_self = true
			return "Stamina %d min." % int(p.stamina_minutes)
		"net":
			var n_mon := 0
			for e in gs.world.entities.values():
				if e is ServerMonster: n_mon += 1
			return "sessions=%d players=%d monsters=%d corpses=%d tick=%dus ticks=%d" % [gs.sessions.size(), gs.world.players.size(), n_mon, gs.world.corpses.size(), gs.last_tick_cost_us, gs.tick_count]
		"who":
			var names: PackedStringArray = []
			for pl in gs.world.players.values():
				names.append("%s(%d,%s)" % [pl.name, pl.level, pl.map_id])
			return "Online: " + ", ".join(names)
		"bestiary", "charmpts", "charmluck":
			return gs.charms.admin(p, cmd, a)
		"partytest":
			var t2 := gs.world.find_player_by_name(" ".join(a))
			if t2 == null:
				return "Player not found."
			gs.party.invite(p, t2.id)
			gs.party.accept(t2, p.id)
			return "Party formed with %s." % t2.name
	return "Unknown command. " + HELP
