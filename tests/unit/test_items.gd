extends TestCase
## Items (D-044): every item has an icon, a known rarity/fx and a source; gear stays on the
## balance curves; each vocation has gear every <= 25 levels up to the top; rare+ only drop;
## the loot economy stays in proportion to XP; set bonuses apply and unapply on the server.

var tw: TestWorld

const SLOT_W := {"weapon": 1.0, "shield": 0.6, "body": 0.7, "head": 0.4, "legs": 0.45, "feet": 0.35, "neck": 1.0, "ring": 1.0}
const RARITY_MULT := {"common": 1.0, "uncommon": 1.0, "rare": 1.5, "epic": 2.2, "legendary": 3.5}
const ELEMENTS := ["physical", "fire", "ice", "energy", "earth", "holy", "death"]

func before_each() -> void:
	tw = TestWorld.make()

func _data() -> GameData:
	return tw.gs.data

## Balance curves, as [low, high] at a given level (docs/ITEMS.md). Existing gear set them:
## e.g. level 8 swords/axes/clubs are 18-20 attack, the level 8 wand hits 12-22.
static func curve(kind: String, lvl: float) -> Vector2:
	match kind:
		"melee": return Vector2(6.0 + 0.35 * lvl, 17.0 + 0.45 * lvl)
		"distance": return Vector2(1.0 + 0.1 * lvl, 7.0 + 0.35 * lvl)
		"ammo": return Vector2(6.0 + 0.12 * lvl, 10.0 + 0.2 * lvl)
		"wand": return Vector2(8.0 + 0.8 * lvl, 16.0 + 1.4 * lvl)
		"wand_mana": return Vector2(1.0 + lvl / 15.0, 3.0 + lvl / 5.0)
		"shield": return Vector2(6.0 + 0.2 * lvl, 12.0 + 0.4 * lvl)
		"body": return Vector2(1.0, 6.0 + 0.12 * lvl)
		"head", "legs": return Vector2(1.0, 3.0 + 0.08 * lvl)
		"feet": return Vector2(1.0, 2.0 + 0.07 * lvl)
		"neck", "ring": return Vector2(1.0, 2.0 + 0.05 * lvl)
	return Vector2(-INF, INF)

func _in(v: float, c: Vector2, what: String) -> void:
	assert_true(v >= c.x - 0.001 and v <= c.y + 0.001, "%s = %s outside [%.1f, %.1f]" % [what, v, c.x, c.y])

func _sold() -> Dictionary:
	var out := {}
	for n in _data().npcs.values():
		for it in n.sells:
			out[str(it)] = n.id
	return out

func _dropped() -> Dictionary:
	var out := {}
	for lt in _data().loot_tables.values():
		for e in lt.entries:
			out[str(e["item"])] = true
	return out

func _is_gear(d: Defs.ItemDefinition) -> bool:
	return d.weapon != null or d.armor != null

func test_every_item_has_an_icon() -> void:
	for d in _data().items.values():
		assert_true(ResourceLoader.exists("res://assets/items/%s.png" % d.icon), "%s has an icon" % d.id)
		if not d.id.begins_with("rune_") and d.id != "blank_rune":
			assert_true(FileAccess.file_exists("res://art_src/items/%s.sprite.json" % d.icon), "%s has editable art" % d.id)

func test_icons_are_16px_palette_only() -> void:
	var pal := {}
	var pj = JSON.parse_string(FileAccess.get_file_as_string("res://art_src/palette.json"))
	for k in pj["colors"]:
		pal[Color(str(pj["colors"][k])).to_html(false)] = true
	for d in _data().items.values():
		if d.level_req < 15 or (not _is_gear(d) and d.type != "ammo"):
			continue   # the new regional gear (D-044); older icons are checked by their own branches
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/items/%s.png" % d.icon))
		assert_eq(img.get_size(), Vector2i(16, 16), "%s is 16x16" % d.id)
		var outline := Color(str(pj["colors"]["outline"])).to_html(false)
		var bad_edge := 0
		for y in 16:
			for x in 16:
				var c := img.get_pixel(x, y)
				if c.a == 0.0:
					continue
				assert_eq(c.a, 1.0, "%s: no half-transparent pixels" % d.id)
				assert_true(pal.has(c.to_html(false)), "%s: colour %s is in the palette" % [d.id, c.to_html(false)])
				if (x == 0 or y == 0 or x == 15 or y == 15) and c.to_html(false) != outline:
					bad_edge += 1
		assert_eq(bad_edge, 0, "%s: only the outline touches the icon's edge" % d.id)

func test_rarity_and_fx_are_valid() -> void:
	var fxs := ["", "embers", "frost", "spark", "venom", "nature", "holy", "arcane", "bubbles"]
	for d in _data().items.values():
		assert_true(ItemSlot.RARITY.has(d.rarity), "%s rarity %s" % [d.id, d.rarity])
		assert_true(fxs.has(d.fx), "%s fx %s" % [d.id, d.fx])
	var n_new := 0
	for d in _data().items.values():
		if _is_gear(d) and d.level_req >= 15:
			n_new += 1
			assert_ne(d.rarity, "common", "%s: new gear is at least uncommon" % d.id)
	assert_ge(n_new, 50, "the regional gear is in")

func _quest_rewards() -> Dictionary:
	var out := {}
	for q in _data().quests.values():
		for r in q.rewards.get("items", []):
			out[str(r["id"])] = true
	return out

func test_every_item_has_a_source() -> void:
	var src := {}
	for it in _sold():
		src[it] = true
	for it in _dropped():
		src[it] = true
	for q in _data().quests.values():
		for r in q.rewards.get("items", []):
			src[str(r["id"])] = true
		for r in q.start_items:          # handed over when the quest is accepted (letters, rubbings)
			src[str(r["id"])] = true
	for v in _data().vocations.values():
		for slot in v.start_equipment:
			src[str(v.start_equipment[slot])] = true
		for it in v.start_items:
			src[str(it["id"])] = true
	for sp in _data().spells.values():
		if not sp.conjure.is_empty():
			src[str(sp.conjure.get("item", ""))] = true
	for k in _data().forge_cfg.get("items", {}).values():   # made at the Weaver's Anvil (D-056)
		src[str(k)] = true
	for iid in _lodge_shop():                                 # Hunters' Lodge rank shop (D-058)
		src[iid] = true
	for iid in Coins.IDS:                                     # money: loot, rewards and the banker (D-060)
		src[iid] = true
	var cash = DefUtil.load_json(GameData.DATA_DIR + "cash_shop.json")   # the Store (docs/STORE.md)
	for iid in (cash.get("training_items", {}) as Dictionary).values():
		src[str(iid)] = true
	for mp in _data().maps.values():                          # gathered and brewed in a dungeon (D-089)
		for o in mp.objects:
			if str(o.get("type", "")) == "gather":
				src[str(o.get("item", ""))] = true
			elif str(o.get("type", "")) == "brew":
				src[str(o.get("gives", {}).get("id", ""))] = true
	for rw in _data().pass_cfg.get("rewards", []) + _data().pass_next_cfg.get("rewards", []):   # battle pass rewards (D-094, D-118)
		for c in rw.get("choices", []):
			src[str(c.get("item", ""))] = true
	for d in _data().items.values():
		assert_true(src.has(d.id), "%s can be obtained (shop, loot, quest, start kit, conjure, anvil, gathering, brewing or battle pass)" % d.id)

## Rank-gated gear of the Hunters' Lodge (hunting.json): rare and up, sold only to ranked hunters.
func _lodge_shop() -> Array:
	var out: Array = []
	var d = DefUtil.load_json(GameData.DATA_DIR + "hunting.json")
	for e in (d.get("shop", []) if d is Dictionary else []):
		out.append(str(e["item"]))
	for e in (d.get("point_shop", []) if d is Dictionary else []):   # bought with lodge points (D-074)
		if e.has("item"):
			out.append(str(e["item"]))
	return out

func test_shops_sell_only_common_and_uncommon() -> void:
	var sold := _sold()
	for iid in sold:
		var d := _data().item(iid)
		# D-114: the woven training weapons (rare) are sold for much gold, like Tibia's exercise
		# weapons; they are not combat gear
		var ok := d.rarity == "common" or d.rarity == "uncommon" or d.type == "training"
		assert_true(ok, "%s (%s) sold by %s" % [iid, d.rarity, sold[iid]])
		assert_gt(d.price, d.value, "%s: buying costs more than selling pays" % iid)
	var dropped := _dropped()
	for d in _data().items.values():
		if _is_gear(d) and RARITY_MULT[d.rarity] > 1.0:
			assert_true(dropped.has(d.id) or _quest_rewards().has(d.id) or _lodge_shop().has(d.id), "%s (%s) drops somewhere, is a quest reward or lodge gear" % [d.id, d.rarity])
			assert_eq(d.price, 0, "%s is never sold, so it has no shop price" % d.id)

func test_gear_stays_on_the_balance_curves() -> void:
	for d in _data().items.values():
		var lvl := float(d.level_req)
		if d.weapon:
			var w: Defs.WeaponDefinition = d.weapon
			match w.category:
				"sword", "axe", "club":
					_in(w.attack, curve("melee", lvl), d.id + " attack")
				"distance":
					_in(w.attack, curve("distance", lvl), d.id + " attack")
					assert_ne(w.ammo_type, "", d.id + " uses ammo")
				"wand":
					assert_true(ELEMENTS.has(w.element), "%s element %s" % [d.id, w.element])
					_in(float(w.damage[1]), curve("wand", lvl), d.id + " max damage")
					assert_true(float(w.damage[0]) >= 0.4 * float(w.damage[1]) and w.damage[0] <= w.damage[1], d.id + " min damage")
					_in(w.mana_cost, curve("wand_mana", lvl), d.id + " mana cost")
		elif d.armor:
			var c := curve(d.armor.slot, lvl)
			var v := float(d.armor.defense if d.armor.slot == "shield" else d.armor.armor)
			if lvl >= 15 and d.armor.slot != "shield":
				c.x = maxf(c.x, 0.45 * c.y)   # new gear is never a dead pick
			_in(v, c, d.id + " " + d.armor.slot)
		elif d.type == "ammo":
			_in(float(d.ammo.get("attack", 0)), curve("ammo", lvl), d.id + " attack")

## Bows plus their arrows land near melee attack of the same level.
func test_bow_and_arrow_match_melee() -> void:
	for d in _data().items.values():
		if d.weapon and d.weapon.category == "distance" and d.level_req >= 15:
			var best_ammo := 0
			for a in _data().items.values():
				if a.type == "ammo" and a.level_req <= d.level_req:
					best_ammo = maxi(best_ammo, int(a.ammo.get("attack", 0)))
			_in(d.weapon.attack + best_ammo, curve("melee", d.level_req), d.id + " + best arrow")

func test_values_follow_level_and_rarity() -> void:
	for d in _data().items.values():
		if not _is_gear(d):
			continue
		if d.value == 0 and d.price == 0:
			continue                     # untradeable starter gear (the tutorial's Recruit Cap)
		var slot: String = "weapon" if d.weapon else d.armor.slot
		var expect: float = (40.0 + 28.0 * d.level_req) * float(SLOT_W[slot]) * float(RARITY_MULT[d.rarity])
		_in(d.value, Vector2(0.1 * expect, 2.0 * expect), d.id + " value")

## Every vocation finds gear for every weapon family and slot it uses at most 25 levels apart,
## with the top tier within 25 levels of 100 (arrows: 35).
func test_every_vocation_has_gear_across_levels() -> void:
	for v in _data().vocations.values():
		var groups := {}
		for d in _data().items.values():
			if not d.allowed_for(v.id) or d.type == "training":
				continue
			var key := ""
			if d.weapon and v.weapon_categories.has(d.weapon.category):
				key = "weapon:" + d.weapon.category
			elif d.armor and (d.armor.slot != "shield" or v.can_use_shield):
				key = d.armor.slot
			elif d.type == "ammo" and v.weapon_categories.has("distance"):
				key = "ammo"
			if key != "":
				if not groups.has(key):
					groups[key] = []
				groups[key].append(d.level_req)
		var need := ["head", "body", "legs", "feet", "neck", "ring"]
		for c in v.weapon_categories:
			need.append("weapon:" + c)
		if v.can_use_shield:
			need.append("shield")
		if v.weapon_categories.has("distance"):
			need.append("ammo")
		for key in need:
			assert_true(groups.has(key), "%s has %s gear" % [v.id, key])
			if not groups.has(key):
				continue
			var lv: Array = groups[key]
			lv.sort()
			for i in range(1, lv.size()):
				assert_true(int(lv[i]) - int(lv[i - 1]) <= 25, "%s %s: gap %d -> %d" % [v.id, key, lv[i - 1], lv[i]])
			assert_ge(int(lv[-1]), 65 if key == "ammo" else 75, "%s %s reaches the top levels" % [v.id, key])

func test_drop_chances_by_rarity() -> void:
	for m in _data().monsters.values():
		var lt: Defs.LootTableDefinition = _data().loot_tables[m.loot_table]
		for e in lt.entries:
			var d := _data().item(str(e["item"]))
			if not _is_gear(d):
				continue
			var ch := float(e["chance"])
			match d.rarity:
				"legendary":
					assert_true(m.is_boss, "%s: legendaries drop only from bosses (%s)" % [d.id, m.id])
					assert_true(ch <= 0.02, "%s: legendary chance %s from %s is rare" % [d.id, ch, m.id])
				"epic":
					assert_true(m.is_boss or ch <= 0.002, "%s: epic chance %s from %s" % [d.id, ch, m.id])
				"rare":
					assert_true(m.is_boss or ch <= 0.01, "%s: rare chance %s from %s" % [d.id, ch, m.id])

## Expected loot per kill in gold, per XP point, stays in the band the roster already had.
func test_loot_economy_stays_in_proportion() -> void:
	for m in _data().monsters.values():
		var lt: Defs.LootTableDefinition = _data().loot_tables[m.loot_table]
		var ev := lt.gold_chance * (float(lt.gold[0]) + float(lt.gold[1])) / 2.0
		for e in lt.entries:
			ev += float(e["chance"]) * (float(e["min"]) + float(e["max"])) / 2.0 * _data().item(str(e["item"])).value
		assert_true(ev / m.xp <= (1.25 if m.is_boss else 0.8), "%s: %.2f gold per XP" % [m.id, ev / m.xp])

func test_regional_themes_have_drops() -> void:
	# every hunting biome's strongest creature and every boss has something rare+ to chase
	for mid in ["glacier_brute", "scorchback", "bog_lurker", "hollow_wraith", "stonejaw", "orc_chief", "mire_matriarch", "hoarfrost_wyrm",
			"spindle_hound", "loomstalker", "threadbound_sentinel", "frayed_revenant", "unspooler"]:
		var best := 0
		for e in _data().loot_tables[_data().monsters[mid].loot_table].entries:
			var d := _data().item(str(e["item"]))
			if _is_gear(d):
				best = maxi(best, ItemSlot.RARITY.find(d.rarity))
		assert_ge(best, 4 if _data().monsters[mid].is_boss else 2, "%s drops chase gear" % mid)

# ---- item sets ---------------------------------------------------------------------------
func _give_equip(p: ServerPlayer, iid: String) -> void:
	tw.gs.inventory.add_item(p, iid, 1)
	for i in p.inventory.size():
		if p.inventory[i]["id"] == iid:
			tw.send(p, {"t": Proto.C_EQUIP, "inv": i})
			return

func test_item_sets_are_valid() -> void:
	assert_eq(ItemSets.validate(_data()), [] as Array[String])
	assert_eq(_data().item_sets.size(), 4)
	assert_eq(_data().item("glacier_plate").set_id, "", "not every item is in a set")
	assert_eq(_data().item("frostforged_helm").set_id, "rimeguard")

func test_set_validation_catches_bad_data() -> void:
	var bad := Defs.ItemSetDefinition.from_dict({"id": "bad", "name": "Bad", "items": ["sandveil_hood", "frostforged_helm", "nope"],
		"bonuses": [{"pieces": 2, "stats": {"fly": 1}}, {"pieces": 5, "stats": {"armor": 1}}]})
	_data().item_sets["bad"] = bad
	var errs := ItemSets.validate(_data())
	_data().item_sets.erase("bad")
	var text := "\n".join(errs)
	assert_true(text.contains("unknown item nope"), "unknown item")
	assert_true(text.contains("needs its own equipment slot"), "two helmets")
	assert_true(text.contains("already in set"), "item in two sets")
	assert_true(text.contains("unknown stat fly"), "unknown stat")
	assert_true(text.contains("out of order or range"), "5 pieces of a 3-item set")

func test_rimeguard_set_applies_and_unapplies() -> void:
	var p := tw.spawn_player("Frostguard", "warrior", "town", Vector2i(-1, -1), 60)
	var base_armor := tw.gs.combat.total_armor(p)
	var base_sh := tw.gs.combat.effective_skill(p, "shielding")
	_give_equip(p, "frostforged_helm")
	assert_eq(tw.gs.combat.total_armor(p), base_armor + 6, "one piece: only the helmet's own armor")
	_give_equip(p, "rimetread_boots")
	var a2 := tw.gs.combat.total_armor(p)
	assert_eq(a2, base_armor + 6 + 4 + 2, "two pieces: +2 armor set bonus")
	assert_eq(tw.gs.combat.effective_skill(p, "shielding"), base_sh, "the 3-piece bonus is not reached yet")
	_give_equip(p, "rimeguard_shield")
	assert_eq(tw.gs.combat.effective_skill(p, "shielding"), base_sh + 3, "three pieces: +3 shielding")
	assert_eq(tw.gs.combat.total_armor(p), a2, "the 2-piece bonus stays")
	tw.send(p, {"t": Proto.C_UNEQUIP, "slot": "feet"})
	assert_eq(tw.gs.combat.effective_skill(p, "shielding"), base_sh, "taking a piece off drops the 3-piece bonus")
	assert_eq(tw.gs.combat.total_armor(p), base_armor + 6 + 2, "helmet + shield still make 2 pieces")
	tw.send(p, {"t": Proto.C_UNEQUIP, "slot": "head"})
	assert_eq(tw.gs.combat.total_armor(p), base_armor, "one piece left: no bonus")

func test_set_items_in_the_backpack_give_nothing() -> void:
	var p := tw.spawn_player("Carrier", "archer", "town", Vector2i(-1, -1), 40)
	var step := tw.gs.combat.player_step_ms(p)
	for iid in ["sandveil_hood", "dunewalker_mail", "sandstrider_boots"]:
		tw.gs.inventory.add_item(p, iid, 1)
	assert_eq(tw.gs.combat.player_step_ms(p), step, "carried, not worn")
	for iid in ["sandveil_hood", "dunewalker_mail", "sandstrider_boots"]:
		for i in p.inventory.size():
			if p.inventory[i]["id"] == iid:
				tw.send(p, {"t": Proto.C_EQUIP, "inv": i})
				break
	assert_lt(tw.gs.combat.player_step_ms(p), step, "worn: the 2-piece speed bonus is on")
	assert_near(tw.gs.combat.stat_bonus(p, "distance_damage_pct"), 0.05, 0.0001, "3-piece distance bonus")

func test_set_pieces_below_level_are_refused_and_give_nothing() -> void:
	var p := tw.spawn_player("Lowbie", "mage", "town", Vector2i(-1, -1), 20)
	for iid in ["mirewoven_robe", "bog_opal_ring", "mireheart_amulet"]:
		_give_equip(p, iid)
	assert_ne(str(p.equipment.get("body", {}).get("id", "")), "mirewoven_robe", "level 30 robe refused at level 20")
	assert_false(p.equipment.has("ring"), "level 30 ring refused at level 20")
	assert_eq(tw.gs.combat.stat_bonus(p, "mana_regen"), 0.0, "no set pieces worn, no bonus")

func test_mirewoven_set_regenerates_mana() -> void:
	var p := tw.spawn_player("Weaver", "mage", "town", Vector2i(-1, -1), 80)
	var ml := tw.gs.combat.effective_skill(p, "magic")
	for iid in ["mirewoven_robe", "bog_opal_ring"]:
		_give_equip(p, iid)
	p.mana = 0
	p.next_regen_at = 0
	tw.advance(50)
	assert_eq(p.mana, p.voc.mana_regen + 2, "2 pieces: +2 mana per regeneration tick")
	assert_eq(tw.gs.combat.effective_skill(p, "magic"), ml, "magic bonus needs 3 pieces")
	_give_equip(p, "mireheart_amulet")
	assert_eq(tw.gs.combat.effective_skill(p, "magic"), ml + 2, "3 pieces: +2 magic level")

func test_item_card_lists_set_pieces_and_tiers() -> void:
	ItemTooltip.worn = {"head": {"id": "frostforged_helm", "count": 1}, "feet": {"id": "rimetread_boots", "count": 1}}
	var card := ItemTooltip.build(_data().item("rimeguard_shield"), {"id": "rimeguard_shield", "count": 1})
	var lines: Array = []
	_collect_labels(card, lines)
	ItemTooltip.worn = {}
	var text := "\n".join(lines)
	assert_true(text.contains("Rimeguard set  (2/3)"), "set name and pieces worn")
	assert_true(text.contains("Frostforged Helm"), "lists the pieces")
	assert_true(text.contains("(2) +2 armor"), "2-piece tier")
	assert_true(text.contains("(3) +3 shielding"), "3-piece tier")
	card.free()

func test_inventory_armor_counts_set_bonus() -> void:
	var eq := {"head": {"id": "frostforged_helm", "count": 1}, "feet": {"id": "rimetread_boots", "count": 1}}
	assert_eq(Windows.InventoryWindow._armor_def(eq), Vector2i(6 + 4 + 2, 0), "the panel shows what the server counts")

func _collect_labels(n: Node, out: Array) -> void:
	if n is Label:
		out.append(n.text)
	for c in n.get_children():
		_collect_labels(c, out)
