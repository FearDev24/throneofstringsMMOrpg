class_name ItemTooltip
## The item card shown when hovering an item: the icon at 2x on a glow of its rarity, the
## name in the rarity colour, what it is, its numbers, requirements and value.

const TYPE_NAME := {"weapon": "Weapon", "armor": "Armor", "shield": "Shield", "ammo": "Ammunition",
	"potion": "Potion", "training": "Training gear", "loot": "Creature product", "quest": "Quest item",
	"rune": "Rune", "money": "Money"}
const SLOT_NAME := {"head": "Helmet", "body": "Body armor", "legs": "Legs", "feet": "Boots",
	"neck": "Amulet", "ring": "Ring", "shield": "Shield"}
const C_SET := Color(0.55, 0.9, 0.75)

## The player's worn equipment (slot -> stack), kept by GameClient. Only used to show which
## set pieces and bonuses are active; the server decides the real bonus.
static var worn: Dictionary = {}

static func build(d: Defs.ItemDefinition, st: Dictionary) -> Control:
	var tier := 0
	if d:
		tier = maxi(0, ItemSlot.RARITY.find(d.rarity))
	var rc: Color = ItemSlot.RARITY_COL[tier]
	var panel := PanelContainer.new()
	var sb := UiKit.box(Color(0.05, 0.04, 0.07, 0.96), rc if tier >= 1 else UiKit.C_BORDER, 1, 2, 4)
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	panel.add_child(hb)
	var ic := IconGlow.new()
	ic.tex = AssetRegistry.texture("items", d.icon_for(int(st.get("count", 1))) if d and d.icon != "" else str(st.get("id", "")))
	ic.col = rc
	ic.tier = tier
	hb.add_child(ic)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	hb.add_child(vb)
	if d == null:
		vb.add_child(UiKit.label(str(st.get("id", "")), 9))
		return panel
	var nm := d.name
	if int(st.get("count", 1)) > 1:
		nm = "%d %s%s" % [int(st["count"]), nm, "s" if Coins.is_coin(d.id) else ""]    # "15 Gold Marks"
	vb.add_child(UiKit.label(nm, 9, rc if tier >= 1 else UiKit.C_TEXT))
	var kind: String = TYPE_NAME.get(d.type, d.type.capitalize())
	if d.armor and SLOT_NAME.has(d.armor.slot):
		kind = SLOT_NAME[d.armor.slot]
	if d.weapon:
		kind = {"sword": "Sword", "axe": "Axe", "club": "Club", "distance": "Bow", "wand": "Wand"}.get(d.weapon.category, "Weapon")
		if d.weapon.two_handed:
			kind += ", two-handed"
	vb.add_child(UiKit.label("%s  ·  %s" % [d.rarity.capitalize(), kind], 7, Color(rc, 0.85) if tier >= 1 else UiKit.C_MUTED))
	for line in stat_lines(d, st):
		vb.add_child(UiKit.label(line, 7, UiKit.C_TEXT))
	if Coins.is_coin(d.id):
		vb.add_child(UiKit.label("Worth %s gold" % UiKit.fmt_num(int(Coins.VALUE[d.id]) * int(st.get("count", 1))), 7, UiKit.C_ACCENT))
	_add_tier(vb, d, st)
	if d.set_id != "":
		_add_set(vb, d)
	if d.description != "":
		var dl := UiKit.label(d.description, 7, UiKit.C_MUTED)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size.x = 150
		vb.add_child(dl)
	var req: Array = []
	if d.level_req > 0:
		req.append("Level %d" % d.level_req)
	if not d.vocations.is_empty():
		req.append(", ".join(d.vocations.map(func(v): return str(v).capitalize())))
	if not req.is_empty():
		vb.add_child(UiKit.label("Requires " + "  ·  ".join(req), 7, Color(1.0, 0.75, 0.55)))
	if d.value > 0:
		vb.add_child(UiKit.label("Sells for %s gold" % UiKit.fmt_num(d.value), 7, UiKit.C_ACCENT))
	return panel

## Item tier (Weaver's Anvil, D-056): the tier and its effect, or how high it can go.
static func _add_tier(vb: VBoxContainer, d: Defs.ItemDefinition, st: Dictionary) -> void:
	var cfg := GameData.get_instance().forge_cfg
	var top := ForgeRules.max_tier(d, cfg)
	if top <= 0:
		return
	var t := int(st.get("tier", 0))
	var eff := ForgeRules.effect_for(d, cfg)
	if t > 0:
		vb.add_child(UiKit.label("Tier %d / %d" % [t, top], 8, ItemSlot.C_TIER))
		var el := UiKit.label(ForgeRules.effect_text(cfg, eff, t), 7, ItemSlot.C_TIER.lightened(0.3))
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.custom_minimum_size.x = 150
		vb.add_child(el)
	else:
		vb.add_child(UiKit.label("Tier 0 / %d  ·  %s at the Weaver's Anvil" % [top, str(cfg.get("effects", {}).get(eff, {}).get("name", eff))], 7, Color(ItemSlot.C_TIER, 0.7)))

## Set block: the set name with how many pieces are worn, each piece (worn ones lit) and
## each bonus tier (reached ones lit).
static func _add_set(vb: VBoxContainer, d: Defs.ItemDefinition) -> void:
	var gd := GameData.get_instance()
	var set_def: Defs.ItemSetDefinition = gd.item_sets.get(d.set_id)
	if set_def == null:
		return
	var n := ItemSets.pieces_worn(set_def, worn)
	vb.add_child(UiKit.label("%s set  (%d/%d)" % [set_def.name, n, set_def.items.size()], 7, C_SET))
	for iid in set_def.items:
		var pd := gd.item(str(iid))
		var on := _is_worn(str(iid))
		vb.add_child(UiKit.label("  " + (pd.name if pd else str(iid)), 7, C_SET if on else UiKit.C_MUTED))
	for b in set_def.bonuses:
		var parts: Array = []
		var stats: Dictionary = b.get("stats", {})
		for k in stats:
			parts.append(ItemSets.describe(str(k), float(stats[k])))
		var reached := n >= int(b.get("pieces", 99))
		vb.add_child(UiKit.label("(%d) %s" % [int(b.get("pieces", 0)), ", ".join(parts)], 7, UiKit.C_GOOD if reached else UiKit.C_MUTED))

static func _is_worn(iid: String) -> bool:
	for st in worn.values():
		if st is Dictionary and str(st.get("id", "")) == iid:
			return true
	return false

static func stat_lines(d: Defs.ItemDefinition, st: Dictionary) -> Array:
	var out: Array = []
	if d.weapon:
		if d.weapon.category == "wand":
			out.append("%s damage %d-%d  ·  %d mana per shot" % [d.weapon.element.capitalize(), int(d.weapon.damage[0]), int(d.weapon.damage[1]), d.weapon.mana_cost])
		else:
			out.append("Attack %d" % d.weapon.attack + ("  ·  Defense %d" % d.weapon.defense if d.weapon.defense > 0 else ""))
		if d.weapon.range_tiles > 1:
			out.append("Range %d" % d.weapon.range_tiles)
	if d.armor:
		if d.armor.slot == "shield":
			out.append("Defense %d" % d.armor.defense)
		else:
			out.append("Armor %d" % d.armor.armor)
	if not d.ammo.is_empty():
		out.append("Attack +%d" % int(d.ammo.get("attack", 0)))
	if not d.consumable.is_empty():
		if d.consumable.has("heal_hp"):
			out.append("Heals %d-%d HP" % [int(d.consumable["heal_hp"][0]), int(d.consumable["heal_hp"][1])])
		if d.consumable.has("heal_mana"):
			out.append("Restores %d-%d mana" % [int(d.consumable["heal_mana"][0]), int(d.consumable["heal_mana"][1])])
	if d.rune != "":
		var sp: Defs.SpellDefinition = GameData.get_instance().spells.get(d.rune)
		if sp:
			out.append("%s rune  ·  magic level %d" % [sp.element.capitalize(), sp.ml_req])
	if st.has("charges"):
		out.append("%d charges" % int(st["charges"]))
	return out

## The tooltip icon: 2x, on a soft glow of the rarity colour.
class IconGlow extends Control:
	var tex: Texture2D
	var col := Color.WHITE
	var tier := 0
	func _init() -> void:
		custom_minimum_size = Vector2(36, 36)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UiKit.C_SLOT)
		if tier >= 1:
			for k in 4:
				draw_circle(r.get_center(), 18.0 * (1.0 - k * 0.2), Color(col, 0.07 + 0.03 * tier))
		draw_rect(r.grow(-0.5), Color(col, 0.6) if tier >= 1 else UiKit.C_SLOT_LIGHT, false, 1.0)
		if tex:
			draw_texture_rect(tex, Rect2(Vector2(2, 2), Vector2(32, 32)), false)
