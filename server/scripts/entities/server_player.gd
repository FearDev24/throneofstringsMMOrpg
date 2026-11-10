class_name ServerPlayer
extends Creature
## Authoritative player state. Persistent fields are mapped in to_record()/from_record().

# ---- persistent ---------------------------------------------------------------
var account := ""
var vocation_id := ""
var voc: Defs.VocationDefinition
var level := 1
var xp := 0
var skills := {}                    # skill id -> {"level": int, "tries": float}
var inventory: Array = []           # [{id, count, charges?, tier?}]
var equipment := {}                 # slot -> {id, count, charges?}
var bag := {}                       # the backpack worn (D-074): {} or {id, items: [stacks]}
var extra_slots := 0                # inventory slots bought with lodge points (D-074)
var loot_filter := {"mode": "off", "items": []}   # off | skip | only (D-074)
## Money is coins in the backpack (D-060): this reads their value. Setting it replaces the
## coins with the fewest coins worth the value (tests, GM); in play use InventoryService
## pay / add_money, which respect the backpack's room.
var gold: int:
	get:
		return Coins.total(inventory)
	set(v):
		Coins.set_total(inventory, maxi(0, v))
		dirty_inv = true
		dirty_self = true
var bank := 0                       # bank balance in gold (banker, D-061): spent when the coins carried run short
var legacy_gold := 0                # gold of a save from before coins; turned into coins at login
var storage: Array = []
var quests := {}                    # quest id -> {"state": "active"|"done", "progress": {}}
var stamina_minutes := 2520.0
var offline_training := {"skill": "", "started_at": 0, "minutes_available": 720.0, "counter_updated_at": 0}
var last_logout_at := 0
var premium := false                # runtime: Premium Time active (CashShopService, docs/STORE.md)
var created_at := 0
var deaths := 0
var fight_mode := "chase"
var dev_offline_bonus_minutes := 0  # admin-only: simulates extra offline time on next login
var tutorial := {}                  # {step, skipped, tips} (TutorialService, docs/ONBOARDING.md)
## Lasting progress flags (D-084, DungeonService): "orc_fortress.altar" -> unix time it was
## earned. Dungeon puzzles, seals and shortcuts; never reset by the server.
var flags := {}
var xp_table := ""                  # the experience table the level was computed on (D-073)
var arrival := false                # never entered the world yet: the client plays the arrival through the Portal

# ---- runtime (never persisted) -----------------------------------------------
var is_admin := false
## GM powers (admin accounts only, dev servers only; AdminService toggles them):
## god = takes no damage, HP and mana never run out, spells cost nothing;
## all = every vocation's spells and runes, no level / magic level / vocation limits;
## nocd = no cooldowns or exhaust; ghost = monsters ignore you; speed = step speed multiplier.
var gm := {}
var session_id := -1
var move_dir := 0
var target_id := 0
var friendly_target_id := 0
var follow_id := 0
var follow_fail_since := 0
var next_attack_at := 0
## Why the auto-attack is stalled ("ammo" / "mana"), so the warning is said once, not every
## second (Codex review 2026-10-23, item 3). Cleared by the next attack that lands, or a new target.
var attack_block := ""
var attack_block_target := 0
var battle_lock_until := 0
var bestiary := {}                  # monster id -> kills (BestiaryService)
var charm_points := 0
var bosstiary := {}                 # boss id -> {seen, kills} (BossService)
var boss_cooldowns := {}            # boss id -> unix time when its lever may be pulled again
var event_stats := {}               # event id -> {xp, kills, boss, first_boss} on its maps (the site's event scoreboard)
var hunting := {}                   # {points, active {task: kills}, done {task: times}} (HuntService)
var daily := {}                     # {last_day, streak} daily chest (DailyService)
var stats := {}                     # counters for achievements: max_tier, market_sold, furious_kills, daily_best...
var achievements := {}              # achievement id -> unix time it was reached (AchievementService)
var weekly := {}                    # {week, level, tasks [{kind, target, count, progress, done}], chest} (WeeklyService)
var outfits := {}                   # outfit id -> addons owned (bit 1, bit 2); base outfits are always owned (OutfitService)
var outfit_look := {}               # {o: outfit id, a: addons worn, c: [primary, secondary] colour index}
## Cosmetic effects (CosmeticService, D-092): their own fields, never the outfit / addon ones.
var cosmetics := {}                 # cosmetic id -> unix time it was unlocked
var cosmetic := ""                  # the one equipped ("" = none)
var cosmetic_change_at := 0         # runtime throttle
## Pets (PetService, D-094): a slot of their own, beside the cosmetic effect.
var pets := {}                      # pet id -> unix time it was unlocked (always bound to the character)
var pet := ""                       # the pet following the character ("" = none)
var pet_change_at := 0              # runtime throttle
var bpass := {}                     # battle pass {season, boss: {id: wins}, claimed: {reward: choice}} (BattlePassService)
var forge := {}                     # {threads, cap} soul threads for the Weaver's Anvil (ForgeService)
var charms_unlocked: Array = []     # charm ids bought with charm points (CharmService)
var charms := {}                    # charm id -> monster id it is bound to
var charm_ready := {}               # charm id -> ms when it may proc again (runtime)
var charm_action_at := 0            # last unlock/assign/remove intent (runtime throttle)
var cooldowns := {}                 # key -> ready_at ms
## Attack combo (runtime): a DIFFERENT attack spell within COMBO_WINDOW_MS of the last one
## adds a link (+5% damage each, up to x4); repeating a spell or waiting resets it.
var combo_n := 0
var combo_spell := ""
var combo_until := 0
var buffs := {}                     # stat -> {"amount", "until"}
var party_id := 0
var last_party_contribution_at := -10000000
## Last time this player healed a party member in combat (kill credit for healers, Codex review
## 2026-10-23 item 5).
var last_support_at := -10000000
var training := {}                  # {"item_id", "skill", "obj_id", "next_tick_at", "interval"}
var hunt: HuntStats = HuntStats.new()
var manual_until := 0
var look_dir := Vector2i(1, 0)      # straight direction the character faces (waves/beams)
var hots: Array = []                # heal-over-time effects [{per_tick_min, per_tick_max, next_at, until, interval}]
var poison := {}                    # a running poison (D-089): {ticks: [..], interval, next_at, src}; never stacks
var cond := 0                        # conditions shown on the body (D-131): 1 poisoned, 2 slowed
var walk_goal := Vector2i(-1, -1)
var walk_range := 0
var walk_fail_since := 0
var linger_until := 0
var dirty_self := true
var dirty_inv := true
var next_regen_at := 0
var stamina_acc_ms := 0
var open_corpse_id := 0
var storage_obj_id := 0
var forge_obj_id := 0
var title := ""                     # hunter rank name shown to others (HuntService.refresh_title)
var guild_name := ""                # guild shown above the name (GuildService.refresh_name)
var quicken_next_at := 0            # next Quicken roll (helmet tier effect)
var online_since_ms := 0
var last_saved_at := 0
var skills_summary := {}            # SkillProgressionService.summary cache (never mutated once built)
var skills_summary_of := {}         # copy of `skills` it was built from

func _init() -> void:
	kind = Kind.PLAYER

func has_session() -> bool:
	return session_id >= 0

func is_battle_locked(now_ms: int) -> bool:
	return now_ms < battle_lock_until

func skill_level(id: String) -> int:
	return int(skills.get(id, {}).get("level", 0))

func buff_amount(stat: String, now_ms: int) -> float:
	var b = buffs.get(stat)
	if b == null or now_ms >= int(b["until"]):
		return 0.0
	return float(b["amount"])

func equipped_def(slot: String, data: GameData) -> Defs.ItemDefinition:
	var st = equipment.get(slot)
	if st == null:
		return null
	return data.item(str(st["id"]))

func net_state() -> Dictionary:
	var s := super.net_state()
	s["lvl"] = level
	s["voc"] = vocation_id
	s["pt"] = party_id
	if title != "":
		s["ttl"] = title
	s["gld"] = guild_name                # always sent: leaving a guild must clear it
	s["of"] = str(outfit_look.get("o", ""))           # outfit worn and its colours (docs/OUTFITS.md)
	s["oc"] = (outfit_look.get("c", [0, 0]) as Array).duplicate()
	s["prm"] = premium                   # the gold star by the name
	s["cfx"] = cosmetic                  # cosmetic effect equipped, always sent: unequipping must clear it (D-092)
	s["pet"] = pet                       # pet following the character, always sent (D-094)
	s["bt"] = battle_lock_until > 0      # in combat (the battle lock): spirit manifestations pause
	s["cnd"] = cond                      # poisoned / slowed, drawn on the body (D-131); always sent: it must clear
	return s

## Private state sent only to the owning client.
func self_state(data: GameData, now_ms: int) -> Dictionary:
	var sk := {}
	for sid in skills:
		sk[sid] = {"level": int(skills[sid]["level"]), "pct": 0}
	return {
		"id": id, "name": name, "voc": vocation_id, "spr": sprite, "level": level, "xp": xp,
		"xp_cur": data.xp_for_level(level), "xp_next": data.xp_for_level(level + 1),
		"hp": hp, "max_hp": max_hp, "mana": mana, "max_mana": max_mana,
		"stamina": int(stamina_minutes), "gold": gold, "fight_mode": fight_mode,
		"battle": is_battle_locked(now_ms), "party_id": party_id,
		"offline_min": int(offline_training.get("minutes_available", 0)),
		"bank": bank,                                # bank balance (gold), shown by the banker, shops and the backpack
		"threads": int(forge.get("threads", 0)),     # soul threads, always current (kills add them)
		"thread_cap": maxi(int(data.forge_cfg.get("threads", {}).get("start_cap", 200)), int(forge.get("cap", 0))),
		"map": map_id, "x": pos.x, "y": pos.y, "admin": is_admin, "gm": gm.duplicate(), "look": [look_dir.x, look_dir.y],   # a copy: the partial-update diff must see toggles
	}

func to_record() -> Dictionary:
	return {
		"name": name, "account": account, "vocation": vocation_id, "level": level, "xp": xp,
		"hp": hp, "mana": mana, "skills": skills.duplicate(true),
		"inventory": inventory.duplicate(true), "equipment": equipment.duplicate(true),
		"bag": bag.duplicate(true), "extra_slots": extra_slots, "loot_filter": loot_filter.duplicate(true),
		"storage": storage.duplicate(true), "bank": bank, "quests": quests.duplicate(true),
		"bestiary": bestiary.duplicate(true), "charm_points": charm_points,
		"bosstiary": bosstiary.duplicate(true), "boss_cooldowns": boss_cooldowns.duplicate(),
		"events": event_stats.duplicate(true),
		"forge": forge.duplicate(), "hunting": hunting.duplicate(true),
		"daily": daily.duplicate(), "stats": stats.duplicate(), "achievements": achievements.duplicate(),
		"weekly": weekly.duplicate(true),
		"outfits": outfits.duplicate(), "outfit_look": outfit_look.duplicate(true),
		"cosmetics": cosmetics.duplicate(), "cosmetic": cosmetic,
		"pets": pets.duplicate(), "pet": pet, "bpass": bpass.duplicate(true),
		"charms_unlocked": charms_unlocked.duplicate(), "charms": charms.duplicate(),
		"map": map_id, "x": pos.x, "y": pos.y, "stamina_minutes": stamina_minutes,
		"offline_training": offline_training.duplicate(true), "last_logout_at": last_logout_at,
		"created_at": created_at, "deaths": deaths, "fight_mode": fight_mode,
		"dev_offline_bonus_minutes": dev_offline_bonus_minutes, "facing_left": facing_left,
		"tutorial": tutorial.duplicate(true), "arrival": arrival, "xp_table": xp_table, "version": 1,
		"flags": flags.duplicate(),
	}

static func from_record(r: Dictionary) -> ServerPlayer:
	var p := ServerPlayer.new()
	p.name = str(r.get("name", ""))
	p.account = str(r.get("account", ""))
	p.vocation_id = str(r.get("vocation", "warrior"))
	p.level = int(r.get("level", 1))
	p.xp = int(r.get("xp", 0))
	p.hp = int(r.get("hp", 1))
	p.mana = int(r.get("mana", 0))
	p.skills = _int_skills(r.get("skills", {}))
	p.inventory = _int_stacks(r.get("inventory", []))
	var bg = r.get("bag", {})
	if bg is Dictionary and str(bg.get("id", "")) != "":
		p.bag = {"id": str(bg["id"]), "items": _int_stacks(bg.get("items", []))}
	p.extra_slots = maxi(0, int(r.get("extra_slots", 0)))
	var lf = r.get("loot_filter", {})
	if lf is Dictionary:
		var mode := str(lf.get("mode", "off"))
		var ids: Array = []
		for x in (lf.get("items", []) if lf.get("items") is Array else []):
			ids.append(str(x))
		p.loot_filter = {"mode": mode if mode in ["off", "skip", "only"] else "off", "items": ids}
	p.equipment = {}
	var eq = r.get("equipment", {})
	if eq is Dictionary:
		for slot in eq:
			if eq[slot] is Dictionary:
				p.equipment[str(slot)] = _int_stack(eq[slot])
	p.legacy_gold = maxi(0, int(r.get("gold", 0)))
	p.bank = maxi(0, int(r.get("bank", 0)))     # older saves kept gold on the character
	p.storage = _int_stacks(r.get("storage", []))
	p.quests = r.get("quests", {}) if r.get("quests") is Dictionary else {}
	p.bestiary = {}
	var bst = r.get("bestiary", {})
	if bst is Dictionary:
		for k in bst:
			p.bestiary[str(k)] = int(bst[k])
	p.charm_points = int(r.get("charm_points", 0))
	# Bosstiary and boss lever cooldowns (absent in older saves)
	var bt = r.get("bosstiary", {})
	if bt is Dictionary:
		for k in bt:
			if bt[k] is Dictionary:
				p.bosstiary[str(k)] = {"seen": bool(bt[k].get("seen", false)), "kills": int(bt[k].get("kills", 0))}
	var evs = r.get("events", {})                    # the event scoreboard (absent in older saves)
	if evs is Dictionary:
		for k in evs:
			if evs[k] is Dictionary:
				p.event_stats[str(k)] = {"xp": maxi(0, int(evs[k].get("xp", 0))), "kills": maxi(0, int(evs[k].get("kills", 0))),
					"boss": maxi(0, int(evs[k].get("boss", 0))), "first_boss": maxi(0, int(evs[k].get("first_boss", 0)))}
	var bcd = r.get("boss_cooldowns", {})
	if bcd is Dictionary:
		for k in bcd:
			p.boss_cooldowns[str(k)] = int(bcd[k])
	var ol = r.get("outfit_look", {})                # the look worn (OutfitService checks it at login)
	if ol is Dictionary:
		var pc = ol.get("c", [0, 0])
		p.outfit_look = {"o": str(ol.get("o", "")), "a": clampi(int(ol.get("a", 0)), 0, 3),
			"c": [int(pc[0]) if pc is Array and pc.size() > 0 else 0, int(pc[1]) if pc is Array and pc.size() > 1 else 0]}
	# cosmetic effects (absent in older saves: none owned, none worn; CosmeticService checks the
	# id at login, so a cosmetic no longer known falls back to none)
	var cw = r.get("cosmetic", "")
	p.cosmetic = str(cw) if cw is String and CosmeticCatalog.valid_id(cw) else ""
	var pw = r.get("pet", "")                        # PetService checks the id at login
	p.pet = str(pw) if pw is String else ""
	var bp = r.get("bpass", {})                      # battle pass (absent in older saves: nothing earned)
	if bp is Dictionary:
		var wins := {}
		var cl := {}
		if bp.get("boss") is Dictionary:
			for k in bp["boss"]:
				wins[str(k)] = maxi(0, int(bp["boss"][k]))
		if bp.get("claimed") is Dictionary:
			for k in bp["claimed"]:
				cl[str(k)] = str(bp["claimed"][k])
		p.bpass = {"season": str(bp.get("season", "")), "boss": wins, "claimed": cl}
		if bp.get("base") is Dictionary:             # season-long missions count from here (D-118)
			var base := {}
			for k in bp["base"]:
				base[str(k)] = int(bp["base"][k])
			p.bpass["base"] = base
		if bp.has("premium"):                        # the premium track, bought (D-118)
			p.bpass["premium"] = bool(bp["premium"])
	for k in ["daily", "stats", "achievements", "outfits", "cosmetics", "pets"]:      # plain {string: int} maps (absent in older saves)
		var src = r.get(k, {})
		var dst := {}
		if src is Dictionary:
			for key in src:
				dst[str(key)] = int(src[key])
		p.set(k, dst)
	var wk = r.get("weekly", {})                     # weekly board, rebuilt clean from the save
	if wk is Dictionary and wk.get("tasks") is Array:
		var tasks: Array = []
		for t in wk["tasks"]:
			if t is Dictionary and str(t.get("kind", "")) in ["kill", "deliver"]:
				tasks.append({"kind": str(t["kind"]), "target": str(t.get("target", "")), "count": maxi(1, int(t.get("count", 1))),
					"progress": maxi(0, int(t.get("progress", 0))), "done": bool(t.get("done", false))})
		p.weekly = {"week": int(wk.get("week", -1)), "level": int(wk.get("level", 1)), "tasks": tasks, "chest": bool(wk.get("chest", false))}
	var hu = r.get("hunting", {})
	if hu is Dictionary:
		p.hunting["points"] = maxi(0, int(hu.get("points", 0)))
		for k in ["active", "done"]:
			var src = hu.get(k, {})
			var dst := {}
			if src is Dictionary:
				for t in src:
					dst[str(t)] = maxi(0, int(src[t]))
			p.hunting[k] = dst
		var vis = hu.get("visited", [])           # hunting grounds reached (trail shortcut)
		if vis is Array:
			p.hunting["visited"] = vis.filter(func(x): return x is String)
	var fg = r.get("forge", {})
	if fg is Dictionary:
		for k in ["threads", "cap"]:
			if fg.has(k):
				p.forge[k] = maxi(0, int(fg[k]))
	# charms (D-045): absent in older saves; unknown ids are ignored by CharmService
	var cu = r.get("charms_unlocked", [])
	if cu is Array:
		for c in cu:
			if c is String and not p.charms_unlocked.has(c):
				p.charms_unlocked.append(c)
	var ca = r.get("charms", {})
	if ca is Dictionary:
		for c in ca:
			if ca[c] is String and p.charms_unlocked.has(str(c)):
				p.charms[str(c)] = ca[c]
	p.map_id = str(r.get("map", "town"))
	p.pos = Vector2i(int(r.get("x", 0)), int(r.get("y", 0)))
	p.stamina_minutes = float(r.get("stamina_minutes", 2520.0))
	var ot = r.get("offline_training", {})
	if ot is Dictionary:
		p.offline_training = {"skill": str(ot.get("skill", "")), "started_at": int(ot.get("started_at", 0)),
			"minutes_available": float(ot.get("minutes_available", 720.0)), "counter_updated_at": int(ot.get("counter_updated_at", 0))}
	p.last_logout_at = int(r.get("last_logout_at", 0))
	p.created_at = int(r.get("created_at", 0))
	p.deaths = int(r.get("deaths", 0))
	p.fight_mode = str(r.get("fight_mode", "chase"))
	p.dev_offline_bonus_minutes = int(r.get("dev_offline_bonus_minutes", 0))
	p.facing_left = bool(r.get("facing_left", false))
	p.tutorial = TutorialService.normalized(r.get("tutorial"))
	var fl = r.get("flags", {})                  # absent in saves from before D-084
	if fl is Dictionary:
		for k in fl:
			if k is String and k.length() <= 64:
				p.flags[k] = int(fl[k]) if (fl[k] is int or fl[k] is float) else 1
	p.arrival = bool(r.get("arrival", false))
	p.xp_table = str(r.get("xp_table", ""))
	return p

static func _int_stack(s: Dictionary) -> Dictionary:
	var o := {"id": str(s.get("id", "")), "count": int(s.get("count", 1))}
	if s.has("charges"):
		o["charges"] = int(s["charges"])
	if int(s.get("tier", 0)) > 0:
		o["tier"] = clampi(int(s["tier"]), 1, 10)
	return o

static func _int_stacks(a) -> Array:
	var out: Array = []
	if a is Array:
		for s in a:
			if s is Dictionary and str(s.get("id", "")) != "":
				out.append(_int_stack(s))
	return out

static func _int_skills(d) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for k in d:
			var v = d[k]
			if v is Dictionary:
				out[str(k)] = {"level": int(v.get("level", 0)), "tries": float(v.get("tries", 0.0))}
	return out

## True when this admin has GM power `flag` switched on (always false for players).
func gm_on(flag: String) -> bool:
	return is_admin and bool(gm.get(flag, false))
