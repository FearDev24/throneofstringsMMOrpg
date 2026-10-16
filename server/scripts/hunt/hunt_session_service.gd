class_name HuntSessionService
extends RefCounted
## Hunt Analyzer (personal) and Party Hunt Analyzer. Personal stats are updated
## inline by the services that produce the events; party stats via party_record().

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func party_record(p: ServerPlayer, field: String, amount: int, key := "") -> void:
	var pt := gs.party.party_of(p)
	if pt == null:
		return
	var hs: HuntStats = pt.stats.get(PartyService.key(p))
	if hs == null:
		return
	match field:
		"xp": hs.xp += amount
		"damage_dealt": hs.damage_dealt += amount
		"damage_taken": hs.damage_taken += amount
		"healing": hs.healing += amount
		"death": hs.deaths += amount
		"gold": hs.gold_looted += amount
		"kill": hs.kills[key] = int(hs.kills.get(key, 0)) + amount
		"loot":
			hs.loot[key] = int(hs.loot.get(key, 0)) + amount
			var d := gs.data.item(key)
			hs.loot_value += (d.value if d else 0) * amount
		"supply":
			hs.supplies[key] = int(hs.supplies.get(key, 0)) + amount
			var d2 := gs.data.item(key)
			hs.supply_cost += (d2.price if d2 else 0) * amount

func personal(p: ServerPlayer) -> Dictionary:
	var d := p.hunt.to_dict(gs.now_ms)
	d["loot_value_market"] = market_value(p.hunt.loot)
	return d

## The loot at the market's 30-day average price where it traded, else at the NPC value (lot L7).
func market_value(loot: Dictionary) -> int:
	var total := 0
	for id in loot:
		var it := gs.data.item(str(id))
		var avg := int(gs.market.stats(str(id), 0).get("avg", 0)) if gs.market else 0
		total += (avg if avg > 0 else (it.value if it else 0)) * int(loot[id])
	return total

func party_report(pt: PartyService.Party) -> Dictionary:
	var members: Array = []
	var total := HuntStats.new()
	total.reset(pt.hunt_started)
	for n in pt.members:
		var hs: HuntStats = pt.stats.get(n)
		if hs == null:
			continue
		members.append({"name": pt.display.get(n, n), "stats": hs.to_dict(gs.now_ms)})
		total.xp += hs.xp
		total.damage_dealt += hs.damage_dealt
		total.damage_taken += hs.damage_taken
		total.healing += hs.healing
		total.deaths += hs.deaths
		total.gold_looted += hs.gold_looted
		total.loot_value += hs.loot_value
		total.supply_cost += hs.supply_cost
		for k in hs.kills: total.kills[k] = int(total.kills.get(k, 0)) + int(hs.kills[k])
		for k in hs.loot: total.loot[k] = int(total.loot.get(k, 0)) + int(hs.loot[k])
		for k in hs.supplies: total.supplies[k] = int(total.supplies.get(k, 0)) + int(hs.supplies[k])
	return {"members": members, "total": total.to_dict(gs.now_ms)}

func send_analyzer(p: ServerPlayer, party: bool) -> void:
	var msg := {"t": Proto.S_ANALYZER, "personal": personal(p)}
	var pt := gs.party.party_of(p)
	if party and pt:
		msg["party"] = party_report(pt)
	gs.send(p, msg)

func reset(p: ServerPlayer, party: bool) -> void:
	if party:
		var pt := gs.party.party_of(p)
		if pt == null or pt.leader != PartyService.key(p):
			gs.notice(p, "Only the party leader can reset the party analyzer.", "error"); return
		pt.hunt_started = gs.now_ms
		for n in pt.stats:
			pt.stats[n].reset(gs.now_ms)
		gs.party.channel_system(pt, "Party Hunt Analyzer was reset.")
	else:
		p.hunt.reset(gs.now_ms)
	send_analyzer(p, party)
