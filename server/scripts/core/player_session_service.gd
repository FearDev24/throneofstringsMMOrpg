class_name PlayerSessionService
extends RefCounted
## Handshake, entering/leaving the world, battle-lock logout rules, basic reconnection
## (re-attaching to a character still lingering in the world) and autosave.

var gs: GameServer
var _next_autosave := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func handle_hello(s: GameServer.Session, m: Dictionary) -> void:
	var v := Proto.get_int(m, "v", -1)
	if v < Proto.MIN_VERSION or v > Proto.VERSION:
		gs.send_session(s.id, {"t": Proto.S_ERROR, "code": "version", "text": "Client version mismatch (server %d, client %d)." % [Proto.VERSION, v]})
		return
	# client release: too old -> refused with the download link (older clients just show the text)
	var need := maxi(gs.cfg.min_client_build, Fe4rConst.CLIENT_BUILD if gs.cfg.require_latest_client else 0)
	if Proto.get_int(m, "cb", 1) < need:
		gs.send_session(s.id, {"t": Proto.S_ERROR, "code": "update",
			"text": "This version of %s is too old. Download the new one at %s" % [Fe4rConst.GAME_NAME, Fe4rConst.DOWNLOAD_URL]})
		return
	s.greeted = true
	s.proto = v
	# "tick": the simulation step, so clients can time interpolation and prediction to it
	# "build": the newest client release, so older clients can offer the download
	gs.send_session(s.id, {"t": Proto.S_HELLO_OK, "server": gs.cfg.server_name, "motd": gs.events.motd(), "v": v, "dev": gs.cfg.dev_mode,
		"tick": gs.cfg.tick_ms, "build": Fe4rConst.CLIENT_BUILD})

func handle_enter(s: GameServer.Session, m: Dictionary) -> void:
	var name := Proto.get_str(m, "name", 32).strip_edges()
	var owned := false
	for n in s.account_doc.get("characters", []):
		if str(n).to_lower() == name.to_lower():
			owned = true
			name = str(n)
	if not owned:
		gs.anticheat(s, "enter_world with character not owned: %s" % name)
		gs.send_session(s.id, {"t": Proto.S_ERROR, "code": "bad_character", "text": "Character not found."})
		return
	# Reconnection: character still in the world (battle-lock linger) -> re-attach.
	var existing := gs.world.find_player_by_name(name)
	if existing:
		if existing.has_session() and existing.session_id != s.id:
			gs.kick(existing.session_id, "character entered from another connection")
		existing.session_id = s.id
		existing.linger_until = 0
		s.player = existing
		gs.log.info("auth", "%s re-attached (reconnect) session=%d" % [name, s.id])
		_send_enter(existing, {})
		gs.party.on_player_online(existing)
		return
	var rec = gs.persistence.load_character(name)
	if not (rec is Dictionary):
		gs.send_session(s.id, {"t": Proto.S_ERROR, "code": "server", "text": "Character data unavailable."})
		gs.log.error("persist", "cannot load character %s" % name)
		return
	var p := ServerPlayer.from_record(rec)
	p.voc = gs.data.vocations.get(p.vocation_id)
	if p.voc == null:
		gs.send_session(s.id, {"t": Proto.S_ERROR, "code": "server", "text": "Invalid vocation."})
		return
	p.sprite = p.voc.sprite if p.voc.sprite != "" else p.vocation_id
	if p.xp_table != gs.data.combat.xp_curve:
		# saved on another experience table (D-073): the experience stays, the level follows it
		p.level = gs.data.level_for_xp(p.xp)
		p.xp_table = gs.data.combat.xp_curve
	# a record whose experience is below its level (edited data) starts at the level's floor
	p.xp = maxi(p.xp, gs.data.xp_for_level(p.level))
	gs.outfits.apply(p, false)                   # the outfit worn (docs/OUTFITS.md)
	gs.pets.on_login(p)                          # miniatures earned, the pet checked (D-094)
	gs.dungeons.migrate(p)                       # earlier boss victories open their shortcuts (D-084)
	p.id = gs.world.new_id()
	p.session_id = s.id
	# the cosmetic worn, checked (D-092); after session_id: Store cosmetics are the account's (D-103)
	gs.cosmetics.apply(p, false)
	p.is_admin = false
	if s.gm_ok:        # GM powers unlocked on this connection (docs/SECURITY.md)
		p.gm = GmSecurity.default_powers()
		p.is_admin = true
		p.gm["owner"] = s.account == gs.security.owner()
	elif gs.security.apply_grant(p):       # time-limited GM given by the owner
		gs.security.audit(p.account, s.address, "login with granted GM: %s" % p.name)
	p.online_since_ms = gs.now_ms
	p.last_saved_at = gs.now_ms
	gs.skills.ensure_skills(p)
	gs.experience.recalc_vitals(p)
	p.hp = clampi(p.hp, 1, p.max_hp)
	p.mana = clampi(p.mana, 0, p.max_mana)
	p.hunt.reset(gs.now_ms)
	# Offline progress is computed mathematically from elapsed wall-clock time.
	var now_u := gs.unix_time()
	var offline_min := maxi(0, (now_u - p.last_logout_at) / 60) + p.dev_offline_bonus_minutes
	var stamina_report := gs.stamina.apply_offline(p, offline_min)
	var training_report := gs.offline_training.apply_on_login(p)
	s.player = p
	gs.world.add_player(p)
	var resumed := gs.resume.restore(p)      # back from a dropped connection: hunt, cooldowns, buffs
	gs.log.info("auth", "%s entered world (%s %s) session=%d%s" % [p.name, p.map_id, p.pos, s.id, " (resumed)" if resumed else ""])
	gs.metrics.entered(p, p.last_logout_at <= 0)
	gs.shop.on_enter(p)
	gs.friends.on_presence(p, true)        # friends who list you see you come online
	var report := {}
	if not training_report.is_empty(): report["training"] = training_report
	if stamina_report > 0.0: report["stamina_gained"] = int(stamina_report)
	gs.mail.apply(p)                         # rewards claimed from the Mail by the account (D-116)
	gs.cosmetics.send(p)                     # before the world: the client knows the catalogue (lab or not)
	gs.pets.send(p)
	_send_enter(p, report)
	if resumed:
		gs.resume.restore_target(p)
	gs.party.on_player_online(p)
	gs.quests.on_map_enter(p, p.map_id)
	gs.hunting.on_map_enter(p, p.map_id)
	if p.legacy_gold > 0:                    # save from before coins (D-060): gold becomes coins
		var lg := p.legacy_gold
		p.legacy_gold = 0
		if gs.inventory.add_money(p, lg) > 0:
			gs.inventory.money_to_depot(p, lg)
		gs.log.info("auth", "%s: %d gold turned into coins" % [p.name, lg])
	gs.market.on_login(p)                    # market deliveries kept while offline
	gs.mail.on_login(p)                      # rewards waiting in the Mail (D-116)
	gs.hunting.refresh_title(p)
	gs.guilds.on_login(p)
	if bool(gs.daily.status(p)["can_claim"]):     # today's chest waits: the client shows it
		gs.daily.send(p)
	save_player(p)

## Server start: every saved character on another experience table gets the level its
## experience reaches on the current one (D-073), so the ranking and the friends list are right
## before anyone logs in. Logging in does the same for a record this missed. Returns how many.
func migrate_saved_levels() -> int:
	var table := gs.data.combat.xp_curve
	var n := 0
	for k in gs.persistence.character_keys():
		var r = gs.persistence.backend.load_doc("characters", k)
		if not (r is Dictionary) or str(r.get("xp_table", "")) == table:
			continue
		var before := int(r.get("level", 1))
		var lv := gs.data.level_for_xp(int(r.get("xp", 0)))
		r["level"] = lv
		r["xp"] = maxi(int(r.get("xp", 0)), gs.data.xp_for_level(lv))
		r["xp_table"] = table
		if gs.persistence.backend.save_doc("characters", k, r):
			n += 1
			if before != lv:
				gs.log.info("persist", "experience table %s: %s level %d -> %d" % [table, str(r.get("name", k)), before, lv])
	return n

func _send_enter(p: ServerPlayer, report: Dictionary) -> void:
	var self_state := gs.self_payload(p)
	gs.interest.set_self_base(p, self_state)
	gs.send(p, {"t": Proto.S_ENTER_OK, "player_id": p.id, "map": p.map_id, "x": p.pos.x, "y": p.pos.y,
		"self": self_state, "entities": gs.interest.snapshot(p), "arrival": p.arrival})
	p.arrival = false                 # shown once (saved when entering ends)
	gs.send(p, gs.inv_payload(p))
	gs.quests.send_log(p)
	gs.party.send_party_state_to(p)
	gs.tutorial.send_state(p)
	gs.dungeons.send_state(p)
	gs.system_msg(p, gs.events.motd())        # an event's own while it runs (D-137)
	gs.events.on_enter(p)             # a world event running (D-130)
	if gs.restart.active():
		gs.restart.send(p)            # a restart is counting down: show it to who just arrived
	gs.tickets.tell_resolved(p)       # tickets resolved while the player was away
	if not report.is_empty():
		gs.send(p, {"t": Proto.S_OFFLINE_REPORT, "report": report})
	if not p.training.is_empty():
		gs.training.send_state(p)

func request_logout(p: ServerPlayer) -> void:
	if p.is_battle_locked(gs.now_ms):
		gs.notice(p, "You may not logout during or immediately after a fight.", "error")
		return
	logout(p, "logout")

## Removes the character from the world, saves it and returns the session to the
## character list.
func logout(p: ServerPlayer, reason: String) -> void:
	var sid := p.session_id
	_leave_world(p, reason)
	var s: GameServer.Session = gs.sessions.get(sid)
	if s:
		s.player = null
		gs.send_session(sid, {"t": Proto.S_LOGGED_OUT, "reason": reason, "characters": gs.auth.character_list(s.account_doc),
			"spools": int(s.account_doc.get("spools", 0))})      # the name change on the list (D-113)

func _leave_world(p: ServerPlayer, reason: String) -> void:
	if reason in ["connection lost", "linger expired"]:
		gs.resume.keep(p)                     # a network drop: resume on the next enter
	gs.training.cancel(p, "logout")
	gs.trade.cancel_for(p, "The trade was cancelled: %s left." % p.name)
	gs.world.set_follow(p, 0)
	p.target_id = 0
	gs.offline_training.on_logout(p)
	p.last_logout_at = gs.unix_time()
	gs.party.on_player_offline(p)
	save_player(p)
	gs.world.remove_player(p)
	p.session_id = -1
	gs.log.info("auth", "%s left world (%s)" % [p.name, reason])
	gs.metrics.left(p, reason)
	gs.botwatch.forget(p)
	gs.shop.forget(p)
	gs.friends.on_presence(p, false)

## Connection dropped. Characters in battle stay in the world until the battle lock
## expires (cannot escape a fight by disconnecting); otherwise they leave immediately.
func on_connection_lost(p: ServerPlayer) -> void:
	p.session_id = -1
	p.move_dir = 0
	if p.is_battle_locked(gs.now_ms):
		p.linger_until = p.battle_lock_until
		gs.log.info("auth", "%s disconnected while in battle; lingering" % p.name)
		gs.party.on_player_offline(p)
	else:
		_leave_world(p, "connection lost")

func tick() -> void:
	for p in gs.world.players.values():
		if not p.has_session() and p.linger_until > 0 and gs.now_ms >= maxi(p.linger_until, p.battle_lock_until):
			_leave_world(p, "linger expired")
	if gs.now_ms >= _next_autosave:
		if _next_autosave > 0:
			save_all(false)
			gs.resume.expire()
		_next_autosave = gs.now_ms + gs.cfg.autosave_interval_ms

func save_player(p: ServerPlayer) -> bool:
	var ok := gs.persistence.save_character(p.name, p.to_record())
	p.last_saved_at = gs.now_ms
	return ok

func save_all(final: bool) -> void:
	var n := 0
	for p in gs.world.players.values():
		if final:
			gs.offline_training.on_logout(p)
			p.last_logout_at = gs.unix_time()
		if save_player(p):
			n += 1
	if n > 0:
		gs.log.info("persist", "saved %d characters%s" % [n, " (shutdown)" if final else ""])
