class_name GuildService
extends RefCounted
## Guilds (docs/GUILDS.md, D-066). One server-wide document (data/guilds/guilds.json).
## - Create (a name, level and gold cost), invite (leader or vice; the invited character
##   accepts or declines), leave, kick, promote/demote (member <-> vice), pass leadership,
##   disband, message of the day, and a guild chat channel.
## - Ranks: leader (one), vice, member. A vice invites and kicks members; the leader does all.
## - The guild name shows above the character's name and on look.
## Everything is checked here; the client only sends the request.

var gs: GameServer
var doc := {}
var member_of := {}                  # lowercase character name -> guild id

const CREATE_GOLD := 5000
const CREATE_LEVEL := 8
const MAX_MEMBERS := 100
const RANKS := ["member", "vice", "leader"]

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	reload()

func reload() -> void:
	var d = gs.persistence.backend.load_doc("guilds", "guilds")
	doc = d if d is Dictionary else {}
	if not doc.get("guilds") is Dictionary:
		doc["guilds"] = {}
	doc["next_id"] = int(doc.get("next_id", 1))
	member_of.clear()
	for gid in doc["guilds"]:
		for k in doc["guilds"][gid].get("members", {}):
			member_of[str(k)] = str(gid)

func save() -> void:
	if not gs.persistence.backend.save_doc("guilds", "guilds", doc):
		gs.log.error("guild", "could not save the guilds")

func guild_of(name: String) -> Dictionary:
	var gid: String = member_of.get(name.to_lower(), "")
	return doc["guilds"].get(gid, {}) if gid != "" else {}

func rank_of(g: Dictionary, name: String) -> String:
	return str(g.get("members", {}).get(name.to_lower(), {}).get("rank", ""))

## Shown above the name (net state "gld") and on look.
func refresh_name(p: ServerPlayer) -> void:
	var n := str(guild_of(p.name).get("name", ""))
	if n != p.guild_name:
		p.guild_name = n
		gs.world.mark_dirty(p)

static func valid_name(n: String) -> bool:
	if n.length() < 3 or n.length() > 24 or n != n.strip_edges() or n.contains("  "):
		return false
	for ch in n:
		if not ((ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or ch == " " or ch == "'"):
			return false
	return true

func _name_taken(n: String) -> bool:
	for g in doc["guilds"].values():
		if str(g["name"]).to_lower() == n.to_lower():
			return true
	return false

func _members_online(g: Dictionary) -> Array:
	var out: Array = []
	for k in g.get("members", {}):
		var p := gs.world.find_player_by_name(str(k))
		if p:
			out.append(p)
	return out

func _tell(g: Dictionary, text: String) -> void:
	for p in _members_online(g):
		gs.send(p, {"t": Proto.S_MSG, "ch": "guild", "from": "", "text": text})
		send(p)

# ---- requests -----------------------------------------------------------------------------
func handle(p: ServerPlayer, m: Dictionary) -> void:
	var op := Proto.get_str(m, "op", 12)
	var target := Proto.get_str(m, "target", 32).strip_edges()
	match op:
		"get": send(p)
		"create": create(p, Proto.get_str(m, "name", 32).strip_edges())
		"invite": invite(p, target)
		"accept": answer(p, Proto.get_str(m, "gid", 12), true)
		"decline": answer(p, Proto.get_str(m, "gid", 12), false)
		"leave": leave(p)
		"kick": kick(p, target)
		"promote": set_rank(p, target, "vice")
		"demote": set_rank(p, target, "member")
		"pass": pass_lead(p, target)
		"disband": disband(p)
		"motd": motd(p, ChatService.sanitize(Proto.get_str(m, "text", 120)))
		_: gs.anticheat(p, "guild op")

func create(p: ServerPlayer, name: String) -> void:
	if not guild_of(p.name).is_empty():
		gs.notice(p, "You are already in a guild.", "error"); return
	if p.level < CREATE_LEVEL:
		gs.notice(p, "You need level %d to found a guild." % CREATE_LEVEL, "error"); return
	if not valid_name(name):
		gs.notice(p, "Guild names have 3-24 letters (spaces and ' allowed).", "error"); return
	if _name_taken(name):
		gs.notice(p, "That guild name is taken.", "error"); return
	var why := gs.inventory.pay(p, CREATE_GOLD)
	if why != "":
		gs.notice(p, "Founding a guild costs %d gold. %s" % [CREATE_GOLD, why], "error"); return
	var gid := str(int(doc["next_id"]))
	doc["next_id"] = int(doc["next_id"]) + 1
	doc["guilds"][gid] = {"id": gid, "name": name, "motd": "", "created": gs.unix_time(),
		"members": {p.name.to_lower(): {"name": p.name, "rank": "leader", "joined": gs.unix_time()}}, "invites": {}}
	member_of[p.name.to_lower()] = gid
	save()
	refresh_name(p)
	gs.notice(p, "You founded the guild %s." % name, "info")
	gs.log.info("guild", "%s founded %s (#%s)" % [p.name, name, gid])
	send(p)

func invite(p: ServerPlayer, target: String) -> void:
	var g := guild_of(p.name)
	if g.is_empty() or rank_of(g, p.name) == "member":
		gs.notice(p, "Only the leader and vices invite.", "error"); return
	var rec = gs.persistence.load_character(target)
	var other := gs.world.find_player_by_name(target)
	if other == null and not rec is Dictionary:
		gs.notice(p, "There is no character called %s." % target, "error"); return
	var tname: String = other.name if other else str(rec["name"])
	if not guild_of(tname).is_empty():
		gs.notice(p, "%s is already in a guild." % tname, "error"); return
	if g["members"].size() >= MAX_MEMBERS:
		gs.notice(p, "The guild is full.", "error"); return
	g["invites"][tname.to_lower()] = {"name": tname, "by": p.name, "at": gs.unix_time()}
	save()
	gs.notice(p, "%s was invited." % tname, "info")
	if other:
		gs.notice(other, "%s invited you to the guild %s (Guild window)." % [p.name, g["name"]], "info")
		send(other)
	send(p)

## Accept or decline an invitation (gid = the inviting guild).
func answer(p: ServerPlayer, gid: String, yes: bool) -> void:
	var g: Dictionary = doc["guilds"].get(gid, {})
	if g.is_empty() or not g["invites"].has(p.name.to_lower()):
		gs.notice(p, "That invitation is gone.", "error"); send(p); return
	g["invites"].erase(p.name.to_lower())
	if yes:
		if not guild_of(p.name).is_empty():
			gs.notice(p, "Leave your guild first.", "error"); save(); send(p); return
		g["members"][p.name.to_lower()] = {"name": p.name, "rank": "member", "joined": gs.unix_time()}
		member_of[p.name.to_lower()] = gid
		refresh_name(p)
		_tell(g, "%s joined the guild." % p.name)
	save()
	send(p)

func leave(p: ServerPlayer) -> void:
	var g := guild_of(p.name)
	if g.is_empty():
		return
	if rank_of(g, p.name) == "leader":
		if g["members"].size() > 1:
			gs.notice(p, "Pass the leadership before leaving (or disband the guild).", "error"); return
		disband(p)
		return
	_remove(g, p.name)
	_tell(g, "%s left the guild." % p.name)
	save()
	send(p)

func kick(p: ServerPlayer, target: String) -> void:
	var g := guild_of(p.name)
	var mine := rank_of(g, p.name)
	var theirs := rank_of(g, target)
	if g.is_empty() or theirs == "" or target.to_lower() == p.name.to_lower():
		gs.notice(p, "%s is not in your guild." % target, "error"); return
	if not (mine == "leader" or (mine == "vice" and theirs == "member")):
		gs.notice(p, "You cannot remove %s." % target, "error"); return
	var tname := str(g["members"][target.to_lower()]["name"])
	_remove(g, tname)
	_tell(g, "%s was removed from the guild by %s." % [tname, p.name])
	var other := gs.world.find_player_by_name(tname)
	if other:
		gs.notice(other, "You were removed from the guild %s." % g["name"], "error")
		send(other)
	save()

func set_rank(p: ServerPlayer, target: String, rank: String) -> void:
	var g := guild_of(p.name)
	if g.is_empty() or rank_of(g, p.name) != "leader":
		gs.notice(p, "Only the leader changes ranks.", "error"); return
	var theirs := rank_of(g, target)
	if theirs == "" or theirs == "leader":
		gs.notice(p, "%s is not a member you can change." % target, "error"); return
	g["members"][target.to_lower()]["rank"] = rank
	_tell(g, "%s is now %s." % [g["members"][target.to_lower()]["name"], "a vice" if rank == "vice" else "a member"])
	save()

func pass_lead(p: ServerPlayer, target: String) -> void:
	var g := guild_of(p.name)
	if g.is_empty() or rank_of(g, p.name) != "leader" or rank_of(g, target) == "" or target.to_lower() == p.name.to_lower():
		gs.notice(p, "Choose a member of your guild.", "error"); return
	g["members"][target.to_lower()]["rank"] = "leader"
	g["members"][p.name.to_lower()]["rank"] = "vice"
	_tell(g, "%s now leads the guild." % g["members"][target.to_lower()]["name"])
	save()

func disband(p: ServerPlayer) -> void:
	var g := guild_of(p.name)
	if g.is_empty() or rank_of(g, p.name) != "leader":
		gs.notice(p, "Only the leader disbands the guild.", "error"); return
	var online := _members_online(g)
	for k in g["members"].keys():
		member_of.erase(str(k))
	doc["guilds"].erase(str(g["id"]))
	save()
	gs.log.info("guild", "%s disbanded %s" % [p.name, g["name"]])
	for o in online:
		refresh_name(o)
		gs.notice(o, "The guild %s was disbanded." % g["name"], "info")
		send(o)

func motd(p: ServerPlayer, text: String) -> void:
	var g := guild_of(p.name)
	if g.is_empty() or rank_of(g, p.name) == "member":
		gs.notice(p, "Only the leader and vices write the message of the day.", "error"); return
	g["motd"] = text
	save()
	_tell(g, "Message of the day: %s" % text)

func _remove(g: Dictionary, name: String) -> void:
	g["members"].erase(name.to_lower())
	member_of.erase(name.to_lower())
	var o := gs.world.find_player_by_name(name)
	if o:
		refresh_name(o)

# ---- chat and login -------------------------------------------------------------------------
func channel_say(p: ServerPlayer, text: String) -> void:
	var g := guild_of(p.name)
	if g.is_empty():
		gs.notice(p, "You are not in a guild.", "error"); return
	for o in _members_online(g):
		gs.send(o, {"t": Proto.S_MSG, "ch": "guild", "from": p.name, "text": text})

func on_login(p: ServerPlayer) -> void:
	refresh_name(p)
	var g := guild_of(p.name)
	if not g.is_empty() and str(g.get("motd", "")) != "":
		gs.send(p, {"t": Proto.S_MSG, "ch": "guild", "from": "", "text": "[%s] %s" % [g["name"], g["motd"]]})

# ---- state ----------------------------------------------------------------------------------
func send(p: ServerPlayer) -> void:
	var g := guild_of(p.name)
	var invites: Array = []
	for gid in doc["guilds"]:
		var og: Dictionary = doc["guilds"][gid]
		if og["invites"].has(p.name.to_lower()):
			invites.append({"gid": str(gid), "name": og["name"], "by": og["invites"][p.name.to_lower()]["by"]})
	var msg := {"t": Proto.S_GUILD, "invites": invites, "cost": CREATE_GOLD, "level": CREATE_LEVEL}
	if not g.is_empty():
		var members: Array = []
		for k in g["members"]:
			var e: Dictionary = g["members"][k]
			members.append({"name": e["name"], "rank": e["rank"], "online": gs.world.find_player_by_name(str(k)) != null})
		members.sort_custom(func(a, b):
			var ra := RANKS.find(str(a["rank"]))
			var rb := RANKS.find(str(b["rank"]))
			return ra > rb or (ra == rb and str(a["name"]) < str(b["name"])))
		var inv: Array = []
		for k in g["invites"]:
			inv.append(g["invites"][k]["name"])
		msg["guild"] = {"id": g["id"], "name": g["name"], "motd": g.get("motd", ""), "rank": rank_of(g, p.name),
			"members": members, "invited": inv}
	gs.send(p, msg)
