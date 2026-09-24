class_name PartyService
extends RefCounted
## Parties: invite/accept/decline/leave/kick/pass leadership/disband, party channel,
## party list and offline-member handling. Membership is keyed by lowercase character
## name so it survives reconnects (entity ids change on every login).

class Party extends RefCounted:
	var id := 0
	var leader := ""                 # lowercase name
	var members: Array[String] = []  # lowercase names, join order (deterministic succession)
	var display := {}                # lowercase -> display name
	var invites := {}                # lowercase invitee -> expire ms
	var shared_enabled := false
	var shared_state := "OFF"        # OFF | ENABLED_INACTIVE | ENABLED_ACTIVE
	var shared_reasons: Array = []   # [{name, reason}]
	var hunt_started := 0
	var stats := {}                  # lowercase -> HuntStats (party hunt analyzer)
	var offline_since := {}          # lowercase -> ms

var gs: GameServer
var parties := {}                   # id -> Party
var party_by_member := {}           # lowercase name -> party id
var _next_id := 1
var _next_eval := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

static func key(p: ServerPlayer) -> String:
	return p.name.to_lower()

func party_of(p: ServerPlayer) -> Party:
	if p == null:
		return null
	var pid = party_by_member.get(key(p))
	return parties.get(pid) if pid != null else null

func same_party(a: ServerPlayer, b: ServerPlayer) -> bool:
	var pa := party_of(a)
	return pa != null and pa == party_of(b)

func is_leader(p: ServerPlayer) -> bool:
	var pt := party_of(p)
	return pt != null and pt.leader == key(p)

func member_player(pt: Party, lname: String) -> ServerPlayer:
	var p := gs.world.find_player_by_name(lname)
	return p if p != null and party_by_member.get(lname) == pt.id else null

func online_members(p: ServerPlayer) -> Array:
	var pt := party_of(p)
	var out: Array = []
	if pt == null:
		return out
	for n in pt.members:
		var mp := member_player(pt, n)
		if mp:
			out.append(mp)
	return out

# ---- actions ------------------------------------------------------------------------
func invite(p: ServerPlayer, target_id: int) -> void:
	var t := gs.world.get_player(target_id)
	if t == null or t == p:
		gs.notice(p, "Invalid player.", "error"); return
	if party_of(t) != null:
		gs.notice(p, "%s is already in a party." % t.name, "error"); return
	var pt := party_of(p)
	if pt != null and pt.leader != key(p):
		gs.notice(p, "Only the party leader can invite.", "error"); return
	if pt == null:
		pt = _create(p)
	if pt.members.size() >= gs.data.party.max_members:
		gs.notice(p, "Your party is full.", "error"); return
	pt.invites[key(t)] = gs.now_ms + gs.data.party.invite_timeout_ms
	gs.send(t, {"t": Proto.S_PARTY_INVITE, "from": p.id, "name": p.name})
	gs.notice(p, "You invited %s to your party." % t.name)
	gs.system_msg(t, "%s invited you to a party." % p.name)
	_broadcast_state(pt)

func _create(leader: ServerPlayer) -> Party:
	var pt := Party.new()
	pt.id = _next_id
	_next_id += 1
	pt.leader = key(leader)
	pt.hunt_started = gs.now_ms
	parties[pt.id] = pt
	_add_member(pt, leader)
	gs.log.info("party", "party %d created by %s" % [pt.id, leader.name])
	return pt

func _add_member(pt: Party, p: ServerPlayer) -> void:
	var k := key(p)
	pt.members.append(k)
	pt.display[k] = p.name
	party_by_member[k] = pt.id
	var hs := HuntStats.new()
	hs.reset(pt.hunt_started)
	pt.stats[k] = hs
	p.party_id = pt.id
	p.dirty_self = true
	gs.world.mark_dirty(p)

func accept(p: ServerPlayer, inviter_id: int) -> void:
	var inviter := gs.world.get_player(inviter_id)
	var pt := party_of(inviter)
	if pt == null or not pt.invites.has(key(p)) or gs.now_ms > int(pt.invites[key(p)]):
		gs.notice(p, "That invitation is no longer valid.", "error"); return
	if party_of(p) != null:
		gs.notice(p, "You are already in a party.", "error"); return
	if pt.members.size() >= gs.data.party.max_members:
		gs.notice(p, "That party is full.", "error"); return
	pt.invites.erase(key(p))
	_add_member(pt, p)
	channel_system(pt, "%s joined the party." % p.name)
	gs.log.info("party", "%s joined party %d" % [p.name, pt.id])
	_broadcast_state(pt)

func decline(p: ServerPlayer, inviter_id: int) -> void:
	var inviter := gs.world.get_player(inviter_id)
	var pt := party_of(inviter)
	if pt and pt.invites.erase(key(p)):
		gs.notice(inviter, "%s declined your invitation." % p.name)
		if pt.members.size() < 2 and pt.invites.is_empty():
			_disband(pt, "")
		else:
			_broadcast_state(pt)

func leave(p: ServerPlayer) -> void:
	var pt := party_of(p)
	if pt == null:
		return
	_remove(pt, key(p), "%s left the party." % p.name)

func kick(p: ServerPlayer, target_id: int) -> void:
	var pt := party_of(p)
	var t := gs.world.get_player(target_id)
	if pt == null or pt.leader != key(p):
		gs.notice(p, "Only the party leader can do that.", "error"); return
	if t == null or party_of(t) != pt or t == p:
		gs.notice(p, "Invalid member.", "error"); return
	gs.notice(t, "You were removed from the party.")
	_remove(pt, key(t), "%s was removed from the party." % t.name)

func pass_leadership(p: ServerPlayer, target_id: int) -> void:
	var pt := party_of(p)
	var t := gs.world.get_player(target_id)
	if pt == null or pt.leader != key(p):
		gs.notice(p, "Only the party leader can do that.", "error"); return
	if t == null or party_of(t) != pt or t == p:
		gs.notice(p, "Invalid member.", "error"); return
	pt.leader = key(t)
	channel_system(pt, "%s is now the party leader." % t.name)
	_broadcast_state(pt)

func disband(p: ServerPlayer) -> void:
	var pt := party_of(p)
	if pt == null:
		return
	if pt.leader != key(p):
		gs.notice(p, "Only the party leader can disband the party.", "error"); return
	_disband(pt, "The party was disbanded.")

func _remove(pt: Party, lname: String, text: String) -> void:
	var p := member_player(pt, lname)
	pt.members.erase(lname)
	pt.stats.erase(lname)
	pt.offline_since.erase(lname)
	party_by_member.erase(lname)
	if p:
		p.party_id = 0
		p.dirty_self = true
		gs.world.mark_dirty(p)
		if p.follow_id != 0:
			gs.world.set_follow(p, 0)
		gs.send(p, {"t": Proto.S_PARTY, "party": null})
	# followers of the removed member stop following
	for n in pt.members:
		var mp := member_player(pt, n)
		if mp and p and mp.follow_id == p.id:
			gs.world.set_follow(mp, 0)
	if pt.members.size() < 2:
		_disband(pt, text)
		return
	if pt.leader == lname:
		pt.leader = pt.members[0]
		text += " %s is now the party leader." % pt.display.get(pt.leader, pt.leader)
	channel_system(pt, text)
	_broadcast_state(pt)

func _disband(pt: Party, text: String) -> void:
	for n in pt.members.duplicate():
		var p := member_player(pt, n)
		party_by_member.erase(n)
		if p:
			p.party_id = 0
			p.dirty_self = true
			gs.world.mark_dirty(p)
			if p.follow_id != 0:
				gs.world.set_follow(p, 0)
			gs.send(p, {"t": Proto.S_PARTY, "party": null})
			if text != "":
				gs.send(p, {"t": Proto.S_MSG, "ch": "party", "from": "", "text": text})
	pt.members.clear()
	parties.erase(pt.id)
	gs.log.info("party", "party %d disbanded" % pt.id)

# ---- channel ------------------------------------------------------------------------
func channel_say(p: ServerPlayer, text: String) -> void:
	var pt := party_of(p)
	if pt == null:
		gs.notice(p, "You are not in a party.", "error"); return
	for mp in online_members(p):
		gs.send(mp, {"t": Proto.S_MSG, "ch": "party", "from": p.name, "text": text})

func channel_system(pt: Party, text: String) -> void:
	if pt == null:
		return
	for n in pt.members:
		var mp := member_player(pt, n)
		if mp:
			gs.send(mp, {"t": Proto.S_MSG, "ch": "party", "from": "", "text": text})

# ---- state / list -------------------------------------------------------------------
func state_dict(pt: Party) -> Dictionary:
	var members: Array = []
	for n in pt.members:
		var mp := member_player(pt, n)
		members.append({"name": pt.display.get(n, n), "id": mp.id if mp else 0, "online": mp != null and mp.has_session(),
			"leader": n == pt.leader, "voc": mp.vocation_id if mp else "", "level": mp.level if mp else 0})
	var invited: Array = []
	for n in pt.invites:
		invited.append(n)
	return {"id": pt.id, "leader": pt.display.get(pt.leader, pt.leader), "members": members, "invited": invited,
		"shared_enabled": pt.shared_enabled, "shared_state": pt.shared_state, "shared_reasons": pt.shared_reasons}

func send_party_state_to(p: ServerPlayer) -> void:
	var pt := party_of(p)
	gs.send(p, {"t": Proto.S_PARTY, "party": state_dict(pt) if pt else null})

func _broadcast_state(pt: Party) -> void:
	var st := state_dict(pt)
	for n in pt.members:
		var mp := member_player(pt, n)
		if mp:
			gs.send(mp, {"t": Proto.S_PARTY, "party": st})

func _send_lists(pt: Party) -> void:
	var reasons := {}
	for r in pt.shared_reasons:
		reasons[str(r["name"]).to_lower()] = r["reason"]
	for n in pt.members:
		var viewer := member_player(pt, n)
		if viewer == null or not viewer.has_session():
			continue
		var list: Array = []
		for m in pt.members:
			var mp := member_player(pt, m)
			var e := {"name": pt.display.get(m, m), "leader": m == pt.leader, "online": mp != null and mp.has_session(),
				"eligible": not reasons.has(m), "reason": reasons.get(m, "")}
			if mp:
				e.merge({"id": mp.id, "voc": mp.vocation_id, "level": mp.level, "hp": mp.hp_percent(),
					"mp": int(100.0 * mp.mana / maxi(1, mp.max_mana)), "map": mp.map_id,
					"dist": GridUtil.dist(mp.pos, viewer.pos) if mp.map_id == viewer.map_id else -1})
			list.append(e)
		gs.send(viewer, {"t": Proto.S_PARTY_LIST, "members": list, "shared_state": pt.shared_state})

# ---- lifecycle --------------------------------------------------------------------
func on_player_online(p: ServerPlayer) -> void:
	var pt := party_of(p)
	if pt == null:
		p.party_id = 0
		return
	p.party_id = pt.id
	pt.offline_since.erase(key(p))
	channel_system(pt, "%s is online." % p.name)
	_broadcast_state(pt)

func on_player_offline(p: ServerPlayer) -> void:
	var pt := party_of(p)
	if pt == null:
		return
	pt.offline_since[key(p)] = gs.now_ms
	channel_system(pt, "%s went offline." % p.name)

func tick() -> void:
	if gs.now_ms < _next_eval:
		return
	_next_eval = gs.now_ms + gs.data.party.evaluate_interval_ms
	for pt in parties.values():
		for n in pt.invites.keys():
			if gs.now_ms > int(pt.invites[n]):
				pt.invites.erase(n)
		if pt.members.size() < 2 and pt.invites.is_empty():
			_disband(pt, "")
			continue
		for n in pt.members.duplicate():
			var mp := member_player(pt, n)
			var since := int(pt.offline_since.get(n, -1))
			if mp == null and since < 0:
				pt.offline_since[n] = gs.now_ms
			elif since >= 0 and (mp == null or not mp.has_session()) and gs.now_ms - since > gs.data.party.offline_member_timeout_ms:
				_remove(pt, n, "%s was removed (offline)." % pt.display.get(n, n))
		if parties.has(pt.id):
			gs.shared_xp.update(pt)
			_send_lists(pt)
