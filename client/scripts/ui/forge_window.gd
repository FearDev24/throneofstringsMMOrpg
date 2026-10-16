class_name ForgeWindow
extends GameWindow
## Weaver's Anvil (docs/FORGE.md, D-056): fusion, transfer and conversion of item tiers.
## Lists only what can be done with the backpack right now; the server checks it all again
## and decides the result (the chance roll included).
## Layout: items at 2x (hover for their card), one framed row per choice: the item(s), a
## column with the name (rarity colour), the tier step and the cost, and the action button
## aligned on the right.

var tab := "fusion"
var src_index := -1                  # transfer: the chosen source item (backpack index)
var heart_success := false
var heart_protect := false

const C_PANEL := Color(0.1, 0.08, 0.12, 0.85)

func _init(p_gc: Node) -> void:
	super(p_gc, "Weaver's Anvil", Vector2(330, 340) if UiKit.text_boost == 0 else Vector2(430, 460), "forge")
	refresh()

## "self" arrives every few seconds (regeneration): rebuild only when what this window shows of
## it changed, or the item card under the mouse closes mid-read (as in the Inventory).
var _self_shown := []

func _self_sig() -> Array:
	var me: Dictionary = state().me
	return [me.get("threads"), me.get("thread_cap"), me.get("gold"), me.get("bank")]

func on_state_changed(w: String) -> void:
	if w == "self" and _self_sig() == _self_shown:
		return
	if w in ["forge", "inv", "self"]:
		refresh()

func _cfg() -> Dictionary:
	return GameData.get_instance().forge_cfg

func refresh() -> void:
	UiKit.clear(body)
	_self_shown = _self_sig()
	var fs: Dictionary = state().forge
	var cfg := _cfg()
	var knot := str(cfg.get("items", {}).get("knot", "thread_knot"))
	var heart := str(cfg.get("items", {}).get("heart", "loom_heart"))
	# the purse of soul threads comes with the character state, so kills update it at once
	var me: Dictionary = state().me
	var threads := int(me.get("threads", fs.get("threads", 0)))
	var tcap := int(me.get("thread_cap", fs.get("cap", 100)))
	# what the player has to spend, as a strip of counters
	row([_counter("", "Soul threads", "%d / %d" % [threads, tcap], ItemSlot.C_TIER),
		_counter(knot, "Knots", str(state().item_count(knot)), UiKit.C_TEXT),
		_counter(heart, "Hearts", str(state().item_count(heart)), UiKit.C_TEXT),
		_counter("gold_mark", "Gold + bank", UiKit.fmt_num(int(me.get("gold", 0)) + int(me.get("bank", 0))), UiKit.C_ACCENT)])
	var res: Dictionary = fs.get("result", {})
	if not res.is_empty():
		_result_line(res)
	var tabs: Array = []
	for t in [["fusion", "Fusion"], ["transfer", "Transfer"], ["convert", "Threads"]]:
		var id: String = t[0]
		var b := UiKit.button(t[1], func(): tab = id; refresh(), 0, 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if tab == id:
			b.add_theme_color_override("font_color", UiKit.C_ACCENT)
			b.text = "> " + t[1] + " <"
		tabs.append(b)
	flow(tabs)
	match tab:
		"fusion": _fusion(cfg)
		"transfer": _transfer(cfg)
		"convert": _convert(cfg)

## A counter: optional item icon, a small caption and the value under it.
func _counter(icon_id: String, caption: String, value: String, col: Color) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	if icon_id != "":
		h.add_child(UiKit.icon(AssetRegistry.texture("items", icon_id), 16))
	var v := UiKit.vbox([UiKit.label(caption, 6, UiKit.C_MUTED), UiKit.label(value, 8, col)])
	v.add_theme_constant_override("separation", -2)
	h.add_child(v)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h

func _result_line(res: Dictionary) -> void:
	var nm := GameWindow.item_name(str(res.get("item", "")))
	match str(res.get("kind", "")):
		"fusion":
			if bool(res.get("ok", false)):
				text("Fusion succeeded: %s is now tier %d." % [nm, int(res.get("tier", 0))], 8, UiKit.C_GOOD)
			else:
				text({"kept": "Fusion failed. The loom heart kept your second %s whole.",
					"destroyed": "Fusion failed. Your second %s was destroyed.",
					"tier": "Fusion failed. Your second %s lost a tier."}.get(str(res.get("lost", "")), "Fusion failed.") % nm, 8, UiKit.C_BAD)
		"transfer":
			text("Transfer done: %s is now tier %d." % [nm, int(res.get("tier", 0))], 8, UiKit.C_GOOD)

## One framed choice: [items] [name / tier step / cost] [button].
func _card(slots: Array, lines: Array, button: Control) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(C_PANEL, UiKit.C_BORDER, 1, 3, 3))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	for s in slots:
		h.add_child(s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l in lines:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 110
		v.add_child(l)
	h.add_child(v)
	if button:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(button)
	panel.add_child(h)
	body.add_child(panel)

func _name_label(d: Defs.ItemDefinition) -> Label:
	var col: Color = ItemSlot.RARITY_COL[maxi(0, ItemSlot.RARITY.find(d.rarity))] if d.rarity != "common" else UiKit.C_TEXT
	return UiKit.label(d.name, 8, col)

func _tier_label(from: int, to: int) -> Label:
	return UiKit.label("Tier %d  >  Tier %d" % [from, to], 8, ItemSlot.C_TIER)

# ---- fusion: every pair of equal items (same tier) that can still go up ------------------
func _fusion(cfg: Dictionary) -> void:
	var f: Dictionary = cfg.get("fusion", {})
	text("Two equal items at the same tier: the first goes one tier up (%d%%). On a failure the second loses a tier (at tier 0 it is destroyed)." % int(f.get("success", 50)), 7, UiKit.C_MUTED)
	# loom hearts to spend: toggles ("[x]" lit when on)
	var hearts := state().item_count(str(cfg.get("items", {}).get("heart", "loom_heart")))
	var toggles: Array = []
	for opt in [["success", "+%d%% success" % int(f.get("heart_success_bonus", 15))],
			["protect", "%d%% keep 2nd item" % int(f.get("heart_protect_chance", 50))]]:
		var which: String = opt[0]
		var on := heart_success if which == "success" else heart_protect
		var b := UiKit.button(("[x] " if on else "[  ] ") + "Heart: " + opt[1], func():
			if which == "success": heart_success = not heart_success
			else: heart_protect = not heart_protect
			refresh(), 0, 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not on and hearts < int(heart_success) + int(heart_protect) + 1
		if on:
			b.add_theme_color_override("font_color", ItemSlot.C_TIER)
		toggles.append(b)
	row(toggles)
	var items: Array = state().inv.get("items", [])
	var seen := {}
	var any := false
	for i in items.size():
		var st: Dictionary = items[i]
		var d := GameData.get_instance().item(str(st["id"]))
		var t := int(st.get("tier", 0))
		var key := "%s/%d" % [st["id"], t]
		if d == null or seen.has(key) or t >= ForgeRules.max_tier(d, cfg):
			continue
		var j := -1
		for k in range(i + 1, items.size()):
			if str(items[k]["id"]) == str(st["id"]) and int(items[k].get("tier", 0)) == t:
				j = k
				break
		if j < 0:
			continue
		seen[key] = true
		any = true
		var chance := int(f.get("success", 50)) + (int(f.get("heart_success_bonus", 15)) if heart_success else 0)
		var a := i
		var b := j
		var btn := UiKit.button("Fuse\n%d%%" % chance, func(): send({"t": Proto.C_FORGE_FUSE, "a": a, "b": b, "hs": heart_success, "hp": heart_protect}), 46, 30)
		_card([ItemSlot.big(st, "forge", i), ItemSlot.big(items[j], "forge", j)],
			[_name_label(d), _tier_label(t, t + 1),
			UiKit.label("%d threads  ·  %s gold" % [int(f.get("threads", 100)), UiKit.fmt_num(ForgeRules.fusion_gold(d, t, cfg))], 7, UiKit.C_MUTED)], btn)
	if not any:
		text("You carry no pair of equal items that can go up a tier. Weapons, helmets, armors, legs and boots can hold a tier; the rarer the item, the higher it can go.", 7, UiKit.C_MUTED)

# ---- transfer: pick a source (tier 2+), then a tier-0 item of the same slot and class ------
func _transfer(cfg: Dictionary) -> void:
	text("Moves the tier of an item (tier 2 or more) onto a tier-0 item of the same kind and class, one tier lower. The first item is used up. Always works.", 7, UiKit.C_MUTED)
	var items: Array = state().inv.get("items", [])
	var gd := GameData.get_instance()
	if src_index >= items.size() or (src_index >= 0 and int(items[src_index].get("tier", 0)) < 2):
		src_index = -1
	text("1. Item that gives its tier", 8, UiKit.C_ACCENT)
	var any := false
	for i in items.size():
		if int(items[i].get("tier", 0)) < 2:
			continue
		any = true
		var idx := i
		var d := gd.item(str(items[i]["id"]))
		var btn := UiKit.button("Chosen" if idx == src_index else "Choose", func(): src_index = idx; refresh(), 50, 18)
		if idx == src_index:
			btn.add_theme_color_override("font_color", ItemSlot.C_TIER)
		_card([ItemSlot.big(items[i], "forge", i)], [_name_label(d), UiKit.label("Tier %d" % int(items[i]["tier"]), 8, ItemSlot.C_TIER)], btn)
	if not any:
		text("You carry no item of tier 2 or higher.", 7, UiKit.C_MUTED)
		return
	if src_index < 0:
		return
	var sd := gd.item(str(items[src_index]["id"]))
	var new_tier := int(items[src_index]["tier"]) - 1
	text("2. Item that receives it (tier %d)" % new_tier, 8, UiKit.C_ACCENT)
	var targets := 0
	for j in items.size():
		var dd := gd.item(str(items[j]["id"]))
		if dd == null or j == src_index or int(items[j].get("tier", 0)) != 0 or ForgeRules.effect_for(dd, cfg) == "":
			continue
		if dd.equip_slot() != sd.equip_slot() or ForgeRules.item_class(dd, cfg) != ForgeRules.item_class(sd, cfg):
			continue
		targets += 1
		var dst := j
		var nt := mini(new_tier, ForgeRules.max_tier(dd, cfg))
		var hearts := ForgeRules.transfer_hearts(dd, cfg)
		var src := src_index
		_card([ItemSlot.big(items[j], "forge", j)], [_name_label(dd), _tier_label(0, nt),
			UiKit.label("%d threads  ·  %d heart%s  ·  %s gold" % [int(cfg.get("transfer", {}).get("threads", 100)), hearts,
				"" if hearts == 1 else "s", UiKit.fmt_num(ForgeRules.transfer_gold(dd, nt, cfg))], 7, UiKit.C_MUTED)],
			UiKit.button("Transfer", func(): send({"t": Proto.C_FORGE_TRANSFER, "src": src, "dst": dst}), 56, 18))
	if targets == 0:
		text("No tier-0 item of the same kind and class in your backpack.", 7, UiKit.C_MUTED)

# ---- threads: knots, hearts and the cap ---------------------------------------------------
func _convert(cfg: Dictionary) -> void:
	var c: Dictionary = cfg.get("convert", {})
	var fs: Dictionary = state().forge
	text("Hunting creatures gives soul threads (stronger creatures give more, furious ones a lot). They are kept up to your cap.", 7, UiKit.C_MUTED)
	var knot := str(cfg.get("items", {}).get("knot", "thread_knot"))
	var heart := str(cfg.get("items", {}).get("heart", "loom_heart"))
	var r1: Array = c.get("threads_to_knots", [60, 3])
	var r2: Array = c.get("knots_to_heart", [50, 1])
	var cap := int(state().me.get("thread_cap", fs.get("cap", 100)))
	var cap_cost := cap - int(c.get("raise_cap_base", 75))
	_card([ItemSlot.big({"id": knot, "count": int(r1[1])}, "forge")],
		[UiKit.label("Thread Knots", 8), UiKit.label("%d soul threads  >  %d knots" % [int(r1[0]), int(r1[1])], 7, UiKit.C_MUTED)],
		UiKit.button("Make", func(): send({"t": Proto.C_FORGE_CONVERT, "kind": "knots"}), 44, 18))
	_card([ItemSlot.big({"id": heart, "count": int(r2[1])}, "forge")],
		[_name_label(GameData.get_instance().item(heart)), UiKit.label("%d thread knots  >  %d loom heart" % [int(r2[0]), int(r2[1])], 7, UiKit.C_MUTED)],
		UiKit.button("Make", func(): send({"t": Proto.C_FORGE_CONVERT, "kind": "heart"}), 44, 18))
	var top := cap >= int(fs.get("max_cap", 225))
	_card([], [UiKit.label("Thread cap", 8, ItemSlot.C_TIER),
		UiKit.label("Cap at its highest (%d)" % cap if top else "%d soul threads  >  cap %d" % [cap_cost, cap + 1], 7, UiKit.C_MUTED)],
		null if top else UiKit.button("Raise", func(): send({"t": Proto.C_FORGE_CONVERT, "kind": "cap"}), 44, 18))
	text("Thread knots and loom hearts are items: they can be traded on the market.", 7, UiKit.C_MUTED)
