class_name AdminService
extends RefCounted
## Development/admin commands, typed in chat as "/command args".
## Only for a character whose GM powers were unlocked (GmSecurity: authorized computer +
## phone code, or a throw-away test server). Every command is written to the GM audit log.
## Arguments are parsed as plain data — never evaluated as code.

var gs: GameServer

const HELP := "/spawn <monster> [n] | /tp <map> [x y] | /tpto <player> | /give <item> [n] | /gold <n> | /xp <n> | /level <n> | /skill <skill> <lvl> | /heal | /mana | /resetanalyzer | /offline <minutes> | /respawn | /stamina <min> | /net | /spawninfo | /freeze | /who | /partytest <player> | /bestiary <monster|all> | /charmpts <n> | /charmluck | /quest <id> [done|reset] | /passboss <boss> <n> | /passdone | /errors"

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func handle(p: ServerPlayer, line: String) -> void:
	if not p.is_admin:
		gs.notice(p, "Unknown command.", "error")
		gs.anticheat(p, "non-admin command attempt: %s" % line.substr(0, 40))
		return
	var parts := line.substr(1).split(" ", false)
	if parts.is_empty():
		return
	var cmd := parts[0].to_lower()
	var a := parts.slice(1)
	var sess: GameServer.Session = gs.sessions.get(p.session_id)
	gs.security.audit("%s/%s" % [p.account, p.name], sess.address if sess else "", line.left(120))
	var out := _run(p, cmd, a)
	if out != "":
		gs.system_msg(p, out)

func _i(a: PackedStringArray, i: int, default := 0) -> int:
	return int(a[i]) if a.size() > i and a[i].is_valid_int() else default

func _run(p: ServerPlayer, cmd: String, a: PackedStringArray) -> String:
	match cmd:
		"help":
			return HELP + " | GM: /god /allspells /nocd /ghost [on|off] | /speed <x> | /goto <x y|player> | /a <n> | /t | /c <player> | /kill [r] | /clean | /bc <text> | /kick <player> | /ban <player> <hours|perm> [reason] | /unban <player> | /mute <player> <minutes|perm> [reason] | /unmute <player> | /save | /pos | /full | /restart <min>|cancel | /suspects | /discord <text> | /spools <n> | /premium <h> | /buyunlock <account> | /restorechar <name> | /purchases | /launchbonus [grant] | /event [id on|off|auto]"
		# ---- GM powers (classic GM/God account behaviour, for testing) ------------------
		"god", "allspells", "nocd", "ghost":
			var flag: String = {"god": "god", "allspells": "all", "nocd": "nocd", "ghost": "ghost"}[cmd]
			var on := not bool(p.gm.get(flag, false))
			if a.size() > 0:
				on = a[0].to_lower() in ["on", "1", "true", "sim"]
			p.gm[flag] = on
			if flag == "god" and on:
				p.hp = p.max_hp; p.mana = p.max_mana
			if flag == "nocd" and on:
				p.cooldowns.clear()
			p.dirty_self = true
			gs.world.mark_dirty(p)
			return "%s: %s" % [cmd, "ON" if on else "OFF"]
		"speed":
			var x := clampf(float(a[0]) if a.size() > 0 and a[0].is_valid_float() else 1.0, 0.25, 4.0)
			p.gm["speed"] = x
			p.dirty_self = true
			return "Speed x%.2f (step %d ms)." % [x, gs.combat.player_step_ms(p)]
		"goto":
			if a.size() >= 2 and a[0].is_valid_int():
				var mid := p.map_id if a.size() < 3 else a[2]
				if not gs.world.maps.has(mid):
					return "Unknown map."
				var q := Vector2i(_i(a, 0), _i(a, 1))
				gs.world.change_map(p, mid, q)
				return "Moved to %s %s." % [mid, p.pos]
			var who := gs.world.find_player_by_name(" ".join(a))
			if who == null:
				return "Usage: /goto x y [map]  or  /goto <player>"
			gs.world.change_map(p, who.map_id, who.pos)
			return "Moved to %s." % who.name
		"a":
			var n := clampi(_i(a, 0, 1), -50, 50)
			var m := gs.world.get_map(p.map_id)
			var dest := p.pos
			for i in absi(n):          # jump over walls, stop at the map edge
				var nx := dest + p.look_dir * signi(n)
				if nx.x < 0 or nx.y < 0 or nx.x >= m.def.width or nx.y >= m.def.height:
					break
				dest = nx
			gs.world.change_map(p, p.map_id, dest)
			return "Jumped to %s." % p.pos
		"t":
			var town := gs.world.get_map("town")
			gs.world.change_map(p, "town", town.def.spawn_point)
			return "Back to the temple."
		"c":
			var who2 := gs.world.find_player_by_name(" ".join(a))
			if who2 == null:
				return "Player not found."
			gs.world.change_map(who2, p.map_id, p.pos)
			gs.system_msg(who2, "You were summoned by %s." % p.name)
			return "Brought %s." % who2.name
		"kill":
			var r := clampi(_i(a, 0, 0), 0, 15)
			var killed := 0
			var mm := gs.world.get_map(p.map_id)
			for c in mm.creatures.values():
				if c is ServerMonster and c.is_alive() and (c.id == p.target_id if r == 0 else GridUtil.dist(c.pos, p.pos) <= r):
					gs.combat.damage_monster(p, c, c.hp, "physical")
					killed += 1
			return "Killed %d." % killed if killed > 0 else "No target (use /kill <radius> for an area)."
		"clean":
			var mc := gs.world.get_map(p.map_id)
			var nc := 0
			for c in mc.corpses.values():
				gs.world.remove_corpse(c)
				nc += 1
			return "Removed %d corpses." % nc
		"bc":
			var text := " ".join(a).strip_edges().left(200)
			if text == "":
				return "Usage: /bc <text>"
			for pl in gs.world.players.values():
				gs.notice(pl, "%s: %s" % [p.name, text], "info")
				gs.system_msg(pl, "[Broadcast] %s: %s" % [p.name, text])
			return ""
		"ban", "mute":
			# /ban <player> <hours|perm> [reason]   /mute <player> <minutes|perm> [reason]
			var pr := ModerationService.parse(a)
			if pr.is_empty():
				return "Usage: /%s <player> <%s|perm> [reason]" % [cmd, "hours" if cmd == "ban" else "minutes"]
			var mins: int = int(pr["amount"]) * (60 if cmd == "ban" else 1)
			return gs.moderation.apply(p, cmd, str(pr["name"]), mins, str(pr["reason"]))
		"unban", "unmute":
			if a.is_empty():
				return "Usage: /%s <player>" % cmd
			return gs.moderation.lift(p, cmd.substr(2), " ".join(a))
		"kick":
			var who3 := gs.world.find_player_by_name(" ".join(a))
			if who3 == null or who3 == p:
				return "Player not found."
			gs.kick(who3.session_id, "Kicked by a game master.")
			return "Kicked %s." % who3.name
		"save":
			gs.player_sessions.save_all(false)
			return "All players saved."
		"pos":
			return "%s %d %d" % [p.map_id, p.pos.x, p.pos.y]
		"spools":
			# GM test grant: /spools <n> [player]   (docs/STORE.md)
			var who3 := p if a.size() < 2 else gs.world.find_player_by_name(" ".join(a.slice(1)))
			if who3 == null or a.is_empty() or not a[0].is_valid_int():
				return "Usage: /spools <n> [player]"
			gs.shop.add_spools(who3, int(a[0]), "GM " + p.name)
			gs.shop.send(who3)
			return "%s now has %d spools." % [who3.name, gs.shop.spools(who3)]
		"purchases":
			# beta Spools purchases and the launch bonus they give (docs/WEBSITE.md, D-109)
			return gs.web_payments.purchases_summary() if gs.web_payments else "The website API is off on this server."
		"launchbonus":
			# at the official launch only: /launchbonus grant (once per account)
			if gs.web_payments == null:
				return "The website API is off on this server."
			if a.size() > 0 and a[0] == "grant":
				return gs.web_payments.grant_launch_bonus()
			return gs.web_payments.purchases_summary() + " Type /launchbonus grant at the official launch."
		"restorechar":
			# a character deleted by its player in the last 30 days (D-112)
			if a.is_empty():
				return "Usage: /restorechar <name>"
			return gs.deletion.restore(" ".join(a).capitalize())
		"buyunlock":
			# lets an account locked after refunds buy Spools again (docs/WEBSITE.md "Refunds")
			if a.is_empty():
				return "Usage: /buyunlock <account>"
			return SpoolPayments.unlock(gs, a[0].to_lower().left(32))
		"premium":
			var who4 := p if a.size() < 2 else gs.world.find_player_by_name(" ".join(a.slice(1)))
			if who4 == null or a.is_empty() or not a[0].is_valid_int():
				return "Usage: /premium <hours> [player]"
			gs.shop.add_premium(who4, int(a[0]))
			gs.shop.send(who4)
			return "%s: premium until %s." % [who4.name, Time.get_datetime_string_from_unix_time(gs.shop.premium_until(who4))]
		"discord":
			# a post in the players' Discord channel (docs/DISCORD.md)
			var msg := ChatService.sanitize(" ".join(a))
			if msg == "":
				return "Usage: /discord <text>"
			gs.announce.post(":scroll: **%s:** %s" % [p.name, msg])
			return "Posted to Discord." if gs.announce.webhook != "" else "No Discord webhook set: logged only."
		"suspects":
			return gs.botwatch.summary()          # possible bots (docs/ANTICHEAT.md)
		"restart":
			# announced restart (docs/RESTART.md): /restart <minutes> | /restart cancel
			if a.size() > 0 and a[0].to_lower() == "cancel":
				gs.restart.cancel()
				return "Restart cancelled."
			var mins := clampf(float(a[0]) if a.size() > 0 and a[0].is_valid_float() else 3.0, 0.25, 60.0)
			gs.restart.start(int(mins * 60), "update")
			return "Restart in %d s announced to everyone." % int(mins * 60)
		"bosscd":
			p.boss_cooldowns.clear()
			return "Boss lever cooldowns cleared."
		"bossskill", "bosshp":
			# boss mechanics testing (D-087): the nearest boss with mechanics on this map
			var boss: ServerMonster = null
			for c in gs.world.get_map(p.map_id).creatures.values():
				if c is ServerMonster and c.is_alive() and gs.boss_mech.has(c) and (boss == null or GridUtil.dist(c.pos, p.pos) < GridUtil.dist(boss.pos, p.pos)):
					boss = c
			if boss == null:
				return "No boss with mechanics here."
			if boss.mech.is_empty():
				gs.boss_mech.reset(boss)
			if cmd == "bosshp":
				boss.hp = clampi(int(boss.max_hp * clampf(float(_i(a, 0, 100)) / 100.0, 0.01, 1.0)), 1, boss.max_hp)
				gs.world.mark_dirty(boss)
				return "%s at %d%% health." % [boss.def.name, _i(a, 0, 100)]
			var sid := str(a[0]) if not a.is_empty() else ""
			if not gs.boss_mech.cfg_of(boss).get("skills", {}).has(sid):
				return "Skills: " + ", ".join(gs.boss_mech.cfg_of(boss).get("skills", {}).keys())
			boss.target_id = p.id
			boss.state = ServerMonster.State.CHASE
			gs.boss_mech._cancel(boss)          # a mark already running is cleared on the clients too
			gs.boss_mech._start(boss, gs.world.get_map(p.map_id), sid, p)
			if boss.mech.get("cast", {}).is_empty() and str(gs.boss_mech.cfg_of(boss)["skills"][sid].get("type", "")) != "shout":
				return "%s cannot use %s now (no one where it would land, or no way out of it)." % [boss.def.name, sid]
			return "%s uses %s." % [boss.def.name, sid]
		"full":
			p.hp = p.max_hp; p.mana = p.max_mana; p.cooldowns.clear()
			p.dirty_self = true; gs.world.mark_dirty(p)
			return "Full HP and mana, cooldowns reset."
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
			var d := gs.data.item(a[0])
			var tier := mini(_i(a, 2, 0), ForgeRules.max_tier(d, gs.data.forge_cfg))     # optional tier (Weaver's Anvil)
			var left := gs.inventory.add_item(p, a[0], clampi(_i(a, 1, 1), 1, 1000), -1, maxi(0, tier))
			return "Given. (%d did not fit)" % left
		"passdone":
			# test servers: every battle pass mission done (both dungeons, every boss count; D-094)
			for ms in gs.data.pass_cfg.get("missions", []):
				if str(ms.get("kind", "")) == "flag":
					gs.dungeons.grant(p, str(ms.get("flag", "")))
				elif str(ms.get("kind", "")) == "boss":
					gs.battle_pass.state(p)["boss"][str(ms.get("boss", ""))] = int(ms.get("count", 1))
			gs.battle_pass.send(p)
			return "Pass: every mission done."
		"passboss":
			# test servers: battle pass boss victories (D-094)
			if a.is_empty() or not gs.data.monsters.has(a[0]):
				return "Usage: /passboss <boss> <n>"
			gs.battle_pass.state(p)["boss"][a[0]] = clampi(_i(a, 1, 1), 0, 1000)
			gs.battle_pass.send(p)
			return "Pass: %s %d." % [a[0], int(gs.battle_pass.state(p)["boss"][a[0]])]
		"event":
			return gs.events.command(Array(a))         # timed world events (D-130)
		"dailyreset":
			# test servers: today's chest can be opened again, keeping the streak
			p.daily["last_day"] = gs.daily.today() - 1
			gs.daily.send(p)
			return "Daily chest ready (streak %d)." % int(p.daily.get("streak", 0))
		"outfit":
			var want := a[0] if a.size() > 0 else ""
			var ids: Array = gs.outfits.order if want == "all" else [want]
			if want == "" or ids.any(func(x): return not gs.outfits.by_id.has(x)):
				return "Outfits: all, " + ", ".join(PackedStringArray(gs.outfits.order))
			for oid in ids:
				if not bool(gs.outfits.by_id[oid].get("base", false)):
					p.outfits[oid] = int(p.outfits.get(oid, 0))   # the outfit (no addons since D-091)
			gs.outfits.send(p)
			gs.player_sessions.save_player(p)
			return "Outfit unlocked: %s." % ", ".join(PackedStringArray(ids))
		"cosmetic":
			# test servers: unlock a cosmetic effect (D-092). Only known ids: the approved ones,
			# or the lab prototypes when this server runs --cosmetics-lab
			var want := a[0] if a.size() > 0 else ""
			var known: Array = CosmeticCatalog.all().map(func(d): return str(d["id"]))
			var ids: Array = known if want == "all" else [want]
			if want == "" or ids.is_empty() or ids.any(func(x): return not known.has(x)):
				return "Cosmetics%s: %s" % [" (lab)" if CosmeticCatalog.lab else "", ", ".join(PackedStringArray(known)) if not known.is_empty() else "none available"]
			for cid in ids:
				gs.cosmetics.unlock(p, cid, false)
			return "Cosmetic unlocked: %s." % ", ".join(PackedStringArray(ids))
		"weeklyreset":
			p.weekly = {}                            # test servers: a fresh weekly board
			gs.weekly.send(p)
			return "Weekly board renewed."
		"huntpts":
			p.hunting["points"] = clampi(_i(a, 0, 0), 0, 100000)
			gs.hunting.refresh_title(p)
			gs.hunting.send(p)
			return "Lodge points: %d (%s)" % [int(p.hunting["points"]), p.title if p.title != "" else "no rank"]
		"fury":
			var fm := gs.world.get_creature(p.target_id)
			if not (fm is ServerMonster):
				return "Target a creature first."
			gs.forge.make_furious(fm)
			return "%s is furious." % fm.name
		"threads":
			p.forge["threads"] = clampi(_i(a, 0, 100), 0, gs.forge.thread_cap(p))
			p.dirty_self = true
			return "Soul threads: %d" % int(p.forge["threads"])
		"gold":
			gs.inventory.give_money(p, clampi(_i(a, 0, 1000), 0, 10000000))   # coins in the backpack (or depot)
			return "Money: %d gold" % p.gold
		"xp":
			gs.experience.gain_xp(p, maxi(0, _i(a, 0, 100)))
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
		"errors":
			return gs.client_errors.summary()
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
			var out: String = gs.charms.admin(p, cmd, a)
			if cmd == "bestiary":
				gs.pets.on_login(p)                  # miniatures of the creatures now complete (D-094)
				gs.pets.send(p)
			return out
		"partytest":
			var t2 := gs.world.find_player_by_name(" ".join(a))
			if t2 == null:
				return "Player not found."
			gs.party.invite(p, t2.id)
			gs.party.accept(t2, p.id)
			return "Party formed with %s." % t2.name
	return "Unknown command. " + HELP
