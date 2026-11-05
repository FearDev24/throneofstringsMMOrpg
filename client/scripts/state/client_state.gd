class_name ClientState
extends RefCounted
## Client-side mirror of what the server told us. Purely presentational: nothing here
## is authoritative. UI listens to `changed(what)` and the entity signals.

signal changed(what: String)
signal gm_msg(msg: Dictionary)          # S_GM_CHALLENGE / S_GM_RESULT (GmAuthWindow)
signal entity_added(e: Dictionary)
signal entity_updated(e: Dictionary, old: Dictionary)
signal entity_removed(id: int)
signal fx(msg: Dictionary)
signal chat(line: Dictionary)
signal notice(text: String, kind: String)
signal party_invite(from_id: int, name: String)
signal offline_report(report: Dictionary)
signal died(msg: Dictionary)
signal logged_out(msg: Dictionary)
signal map_entered(map_id: String)
signal error(code: String, text: String)
signal login_ok(msg: Dictionary)
signal characters_changed

const CHAT_MAX := 80

var server_info := {}
var proto := 1                     # protocol version in use (hello_ok.v); 2 = partial updates
var tick_ms := 50                  # server simulation step (hello_ok.tick)
var account := ""
var is_admin := false
var gm_capable := false              # a GM account: powers still need the device + phone unlock
var gm_revealed := false             # the GM button shows only after the owner's secret chat command
var characters: Array = []
var account_spools := 0               # the account's Spools on the character list (D-113)
var rename_price := 0
var renamed_character := {}           # {from, to} after a name change
var deleted_character := ""          # the last S_CHAR_LIST came after deleting this one (D-112)
var vocations: Array = []
var arrival := false              # this character never entered the world before (Chapter I)
var in_game := false
var player_id := 0
var map_id := ""
var me := {}                       # self payload
var inv := {"items": [], "eq": {}, "gold": 0, "slots": 30}
var entities := {}                 # id -> net state dict
var seen_at := {}                  # id -> ms first seen (Battle List ordering)
var target_id := 0
var follow_id := 0
var friendly_target_id := 0
var party = null
var party_list: Array = []
var pending_invites := {}          # inviter id -> name
var quests: Array = []
var bosstiary: Dictionary = {}       # {entries: [{id, seen, kills, bonus, next, cooldown, map}], stages}
var bestiary: Dictionary = {}        # {entries: [...], charm_points, charms: {unlocked, assigned, remove_cost}}
var analyzer := {}
var training := {}
var storage := {}
var weekly := {}                     # weekly board of the lodge (S_WEEKLY)
var outfits := {}                    # outfits owned and the look worn (S_OUTFITS, docs/OUTFITS.md)
var cosmetics := {}                  # cosmetic effects owned and the one worn (S_COSMETICS, D-092)
var pets := {}                       # pets owned and the one following (S_PETS, D-094)
var battle_pass := {}
var lfg := {}                        # the group board (S_LFG, D-117)
var mail := {}                       # the account's Mail (S_MAIL_BOX, D-116)
var quest_next := {}                 # "what now?": quests to take, a hunting task, the next quest level (S_QUESTS)                # the season and this character's progress (S_PASS, D-094)
var guild := {}                      # guild state (S_GUILD)
var daily := {}                      # daily chest (S_DAILY)
var restart := {}                    # announced restart (S_RESTART, docs/RESTART.md): {left, reason}
var cash := {}                       # Store, premium and sponsor rewards (S_CASH, docs/STORE.md)
var loot_filter := {"mode": "off", "items": [], "max": 100}   # S_LOOT_FILTER (D-074)
var friends := {}                    # the friends list (S_FRIENDS, docs/FRIENDS.md)
var trade := {}                      # the safe trade in progress (S_TRADE, lot L6); {} when none
var ad := {}                         # a sponsor break that just started (S_AD)
var ticket := {}                     # own tickets and limits (S_TICKET, docs/TICKETS.md)
var ach := {}                        # achievements (S_ACH)
var hunt := {}                       # Hunters' Lodge state (S_HUNT)
var market := {}                     # player market summary (S_MARKET)
var market_item := {}                # one item open in the market (S_MARKET_ITEM)
var forge := {}                      # Weaver's Anvil: {threads, cap, max_cap, result} (S_FORGE)
var corpse := {}
var npc := {}
var chat_log: Array = []
var last_report := {}
var tutorial := {}                 # {step, index, count, done, skipped, tips} (docs/ONBOARDING.md)
var dungeon_lit := {}               # object id -> true: dungeon objects open for this character (S_DUNGEON)
var reading := {}                   # the last sign / book read (S_READ): {title, text}

func me_entity() -> Dictionary:
	return entities.get(player_id, {})

func my_tile() -> Vector2i:
	var e := me_entity()
	return Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))

func apply(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		Proto.S_HELLO_OK:
			server_info = msg
			proto = int(msg.get("v", 1))
			tick_ms = clampi(int(msg.get("tick", 50)), 10, 1000)
			changed.emit("server")
		Proto.S_ERROR:
			error.emit(str(msg.get("code", "")), str(msg.get("text", "")))
		Proto.S_LOGIN_OK:
			account = str(msg.get("account", ""))
			characters = msg.get("characters", [])
			vocations = msg.get("vocations", [])
			is_admin = bool(msg.get("admin", false))
			gm_capable = bool(msg.get("gm", false)) or is_admin
			account_spools = int(msg.get("spools", 0))
			rename_price = int(msg.get("rename_price", 0))
			gm_revealed = false
			login_ok.emit(msg)
		Proto.S_CHAR_LIST:
			characters = msg.get("characters", [])
			deleted_character = str(msg.get("deleted", ""))
			renamed_character = msg.get("renamed", {})
			if msg.has("spools"):
				account_spools = int(msg["spools"])
			characters_changed.emit()
		Proto.S_ENTER_OK:
			in_game = true
			player_id = int(msg["player_id"])
			arrival = bool(msg.get("arrival", false))     # first entry: the crossing through the Portal
			me = msg.get("self", {})
			_reset_world()
			_enter_map(str(msg["map"]), msg.get("entities", []))
			changed.emit("self")
		Proto.S_MAP_ENTER:
			_reset_world()
			_enter_map(str(msg["map"]), msg.get("entities", []))
		Proto.S_ENT_UPD:
			for e in msg.get("list", []):
				_upsert(e)
		Proto.S_ENT_RM:
			for id in msg.get("ids", []):
				var iid := int(id)
				if entities.erase(iid):
					seen_at.erase(iid)
					entity_removed.emit(iid)
		Proto.S_SELF:
			if bool(msg.get("p", false)):
				# v2 partial self: only the changed fields
				var merged := me.duplicate()
				merged.merge(msg.get("self", {}), true)
				me = merged
			else:
				me = msg.get("self", {})
			if me.has("admin"):
				is_admin = bool(me["admin"])
			changed.emit("self")
		Proto.S_GM_CHALLENGE, Proto.S_GM_RESULT, Proto.S_GM_OWNER:
			gm_msg.emit(msg)
		Proto.S_INV:
			inv = msg
			changed.emit("inv")
		Proto.S_FX:
			fx.emit(msg)
		Proto.S_MSG:
			_add_chat({"ch": str(msg.get("ch", "system")), "from": str(msg.get("from", "")), "text": str(msg.get("text", ""))})
		Proto.S_NOTICE:
			notice.emit(str(msg.get("text", "")), str(msg.get("kind", "info")))
			if str(msg.get("kind", "")) != "error":
				_add_chat({"ch": "system", "from": "", "text": str(msg.get("text", ""))})
		Proto.S_TARGET:
			target_id = int(msg.get("id", 0))
			changed.emit("target")
		Proto.S_FOLLOW:
			follow_id = int(msg.get("id", 0))
			changed.emit("follow")
		Proto.S_CORPSE:
			corpse = msg if int(msg.get("id", 0)) != 0 else {}
			changed.emit("corpse")
		Proto.S_NPC:
			npc = {} if msg.get("close", false) else msg
			changed.emit("npc")
		Proto.S_READ:
			reading = {"title": str(msg.get("title", "")), "text": str(msg.get("text", ""))}
			changed.emit("read")
		Proto.S_DUNGEON:
			dungeon_lit = {}
			for i in msg.get("lit", []):
				dungeon_lit[int(i)] = true
			changed.emit("dungeon")
		Proto.S_BOSSTIARY:
			bosstiary = {"entries": msg.get("entries", []), "stages": msg.get("stages", [])}
			changed.emit("bosstiary")
		Proto.S_BESTIARY:
			bestiary = {"entries": msg.get("entries", []), "charm_points": int(msg.get("charm_points", 0)),
				"charms": msg.get("charms", {}) if msg.get("charms") is Dictionary else {}}
			changed.emit("bestiary")
		Proto.S_QUESTS:
			quests = msg.get("quests", [])
			quest_next = msg.get("next", {}) if msg.get("next") is Dictionary else {}
			changed.emit("quests")
		Proto.S_WEEKLY:
			weekly = msg
			changed.emit("weekly")
		Proto.S_OUTFITS:
			outfits = msg
			changed.emit("outfits")
		Proto.S_COSMETICS:
			# lab: a test server lists the design prototypes too (never on a real server)
			CosmeticCatalog.set_lab(bool(msg.get("lab", false)))
			cosmetics = msg
			changed.emit("cosmetics")
		Proto.S_PETS:
			pets = msg
			changed.emit("pets")
		Proto.S_PASS:
			battle_pass = msg
			changed.emit("pass")
		Proto.S_LFG:
			lfg = msg
			changed.emit("lfg")
		Proto.S_LFG_ASK:
			# someone asks to join: shown at once on the board (the server sends the full list on the next refresh)
			if not lfg.is_empty():
				var a: Array = lfg.get("asks", [])
				if not a.any(func(x): return str(x.get("name", "")) == str(msg.get("name", ""))):
					a.append({"name": str(msg.get("name", "")), "level": int(msg.get("level", 0)), "voc": str(msg.get("voc", ""))})
					lfg["asks"] = a
			changed.emit("lfg")
		Proto.S_MAIL_BOX:
			mail = msg
			changed.emit("mail")
		Proto.S_GUILD:
			guild = msg
			changed.emit("guild")
		Proto.S_DAILY:
			daily = msg
			changed.emit("daily")
		Proto.S_RESTART:
			restart = msg
			changed.emit("restart")
		Proto.S_CASH:
			cash = msg
			changed.emit("cash")
		Proto.S_FRIENDS:
			friends = msg
			changed.emit("friends")
		Proto.S_TRADE:
			trade = msg if str(msg.get("state", "")) in ["invite", "waiting", "open"] else {}
			if str(msg.get("reason", "")) != "":
				notice.emit(str(msg["reason"]), "info" if str(msg.get("state", "")) == "done" else "error")
			changed.emit("trade")
		Proto.S_LOOT_FILTER:
			loot_filter = msg
			changed.emit("loot_filter")
		Proto.S_AD:
			ad = msg
			changed.emit("ad")
		Proto.S_TICKET:
			ticket = msg
			changed.emit("ticket")
		Proto.S_ACH:
			ach = msg
			changed.emit("ach")
		Proto.S_HUNT:
			hunt = msg
			changed.emit("hunt")
		Proto.S_MARKET:
			market = msg
			changed.emit("market")
		Proto.S_MARKET_ITEM:
			market_item = msg
			changed.emit("market_item")
		Proto.S_FORGE:
			forge = msg
			changed.emit("forge")
		Proto.S_STORAGE:
			storage = msg
			changed.emit("storage")
		Proto.S_TRAINING:
			training = msg if msg.get("active", false) else {}
			changed.emit("training")
			if not msg.get("active", false) and msg.has("reason"):
				_add_chat({"ch": "system", "from": "", "text": "Training stopped (%s)." % msg["reason"]})
		Proto.S_PARTY:
			party = msg.get("party")
			if party == null:
				party_list = []
			changed.emit("party")
		Proto.S_PARTY_LIST:
			party_list = msg.get("members", [])
			changed.emit("party_list")
		Proto.S_PARTY_INVITE:
			pending_invites[int(msg["from"])] = str(msg.get("name", "?"))
			party_invite.emit(int(msg["from"]), str(msg.get("name", "?")))
		Proto.S_ANALYZER:
			analyzer = msg
			changed.emit("analyzer")
		Proto.S_OFFLINE_REPORT:
			last_report = msg.get("report", {})
			offline_report.emit(last_report)
		Proto.S_LOGGED_OUT:
			in_game = false
			characters = msg.get("characters", characters)
			account_spools = int(msg.get("spools", account_spools))
			_reset_world()
			logged_out.emit(msg)
		Proto.S_DEATH:
			died.emit(msg)
		Proto.S_TUTORIAL:
			tutorial = msg
			changed.emit("tutorial")

func _reset_world() -> void:
	for id in entities.keys():
		entity_removed.emit(int(id))
	entities.clear()
	seen_at.clear()
	target_id = 0
	corpse = {}
	npc = {}
	training = {}

func _enter_map(mid: String, list: Array) -> void:
	map_id = mid
	map_entered.emit(mid)
	for e in list:
		_upsert(e)
	changed.emit("map")

func _upsert(e: Dictionary) -> void:
	var id := int(e["id"])
	if entities.has(id):
		var old: Dictionary = entities[id]
		if proto >= 2:
			# v2: only the changed fields (null = field removed); a new dict keeps `old` intact
			var merged := old.duplicate()
			for k in e:
				if e[k] == null:
					merged.erase(k)
				else:
					merged[k] = e[k]
			e = merged
		entities[id] = e
		entity_updated.emit(e, old)
	else:
		if not e.has("k") or not e.has("x") or not e.has("y"):
			return                  # a partial update for something we never saw: ignore
		entities[id] = e
		seen_at[id] = Time.get_ticks_msec()
		entity_added.emit(e)

func _add_chat(line: Dictionary) -> void:
	chat_log.append(line)
	if chat_log.size() > CHAT_MAX:
		chat_log.pop_front()
	chat.emit(line)

func item_count(item_id: String) -> int:
	var n := 0
	for st in inv.get("items", []):
		if st["id"] == item_id:
			n += int(st["count"])
	return n

## GM power `flag` switched on for this admin (sent by the server in the self state).
func gm_on(flag: String) -> bool:
	var g = me.get("gm", {})
	return g is Dictionary and bool(g.get(flag, false))

## Spells this character can use: its vocation's, or every vocation's for a GM with "all".
func my_spells() -> Array:
	var gd := GameData.get_instance()
	var voc: Defs.VocationDefinition = gd.vocations.get(str(me.get("voc", "")))
	var out: Array = voc.spells.duplicate() if voc else []
	if gm_on("all"):
		for v in gd.vocations.values():
			for sid in v.spells:
				if not out.has(sid):
					out.append(sid)
	return out
