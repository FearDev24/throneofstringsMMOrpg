class_name OutfitService
extends RefCounted
## Outfits (docs/OUTFITS.md, D-071), Tibia-style: a look any vocation can wear, with two addons
## and two colours to pick. Base outfits belong to everyone; the others and every addon are
## quest rewards (quests.json rewards "outfit" / "addon"). Only the look changes: no stats.
## The server checks every change (owned outfit, owned addons, a known colour).

var gs: GameServer
var by_id := {}                     # outfit id -> definition (outfits.json)
var order: Array = []

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	for o in gs.data.outfits_cfg.get("outfits", []):
		by_id[str(o["id"])] = o
		order.append(str(o["id"]))

func colors_count() -> int:
	return (gs.data.outfits_cfg.get("colors", []) as Array).size()

func owns(p: ServerPlayer, oid: String) -> bool:
	return by_id.has(oid) and (bool(by_id[oid].get("base", false)) or p.outfits.has(oid))

## Addons owned for an outfit: bit 1 = first, bit 2 = second.
func addons_of(p: ServerPlayer, oid: String) -> int:
	return int(p.outfits.get(oid, 0)) & 3

## The look worn, made valid (an outfit not owned or an addon lost falls back safely).
func current(p: ServerPlayer) -> Dictionary:
	var lk := p.outfit_look
	var oid := str(lk.get("o", ""))
	if not owns(p, oid):
		oid = p.vocation_id if by_id.has(p.vocation_id) else (order[0] if not order.is_empty() else "")
	var c: Array = lk.get("c", [0, 0])
	var n := colors_count()
	return {"o": oid, "a": int(lk.get("a", 0)) & addons_of(p, oid),
		"c": [clampi(int(c[0]) if c.size() > 0 else 0, 0, n), clampi(int(c[1]) if c.size() > 1 else 0, 0, n)]}

## Puts the look on the character: the sheet everyone sees, and its colours.
func apply(p: ServerPlayer, dirty := true) -> void:
	var lk := current(p)
	p.outfit_look = lk
	var o: Dictionary = by_id.get(str(lk["o"]), {})
	if o.is_empty():
		return
	var a := int(lk["a"])
	p.sprite = str(o.get("sprite", lk["o"])) + ("_a%d" % a if a > 0 else "")
	if dirty:
		gs.world.mark_dirty(p)
		p.dirty_self = true                  # the HUD portrait shows the outfit too

## C_OUTFIT_SET {o, a, c: [primary, secondary]}.
func set_look(p: ServerPlayer, msg: Dictionary) -> void:
	var oid := str(msg.get("o", ""))
	var a := int(msg.get("a", 0))
	var c = msg.get("c", [0, 0])
	if not owns(p, oid):
		gs.notice(p, "You do not have that outfit.", "error"); return
	if a < 0 or a > 3 or (a & ~addons_of(p, oid)) != 0:
		gs.anticheat(p, "outfit addon not owned"); return
	if not (c is Array) or c.size() != 2 or int(c[0]) < 0 or int(c[1]) < 0 or int(c[0]) > colors_count() or int(c[1]) > colors_count():
		gs.anticheat(p, "outfit colour"); return
	p.outfit_look = {"o": oid, "a": a, "c": [int(c[0]), int(c[1])]}
	apply(p)
	gs.player_sessions.save_player(p)
	send(p)

## A quest gives an outfit (addons = 0) or one of its addons (1 or 2).
func unlock(p: ServerPlayer, oid: String, addon := 0) -> void:
	var o: Dictionary = by_id.get(oid, {})
	if o.is_empty():
		return
	if addon <= 0:
		if not p.outfits.has(oid):
			p.outfits[oid] = 0
		gs.notice(p, "New outfit: %s! Open Menu > Outfit to wear it." % str(o["name"]), "info")
	else:
		p.outfits[oid] = addons_of(p, oid) | (1 << (addon - 1))
		var names: Array = o.get("addons", [])
		gs.notice(p, "New addon for the %s outfit: %s!" % [str(o["name"]), str(names[addon - 1].get("name", "")) if addon <= names.size() else ""], "info")
	gs.fx(p.map_id, "outfit", p.id, p.id)
	gs.player_sessions.save_player(p)
	send(p)

## S_OUTFITS: what this character owns and wears (the client has the outfit list itself).
func send(p: ServerPlayer) -> void:
	var owned := {}
	for oid in order:
		if owns(p, oid):
			owned[oid] = addons_of(p, oid)
	gs.send(p, {"t": Proto.S_OUTFITS, "owned": owned, "look": current(p)})
