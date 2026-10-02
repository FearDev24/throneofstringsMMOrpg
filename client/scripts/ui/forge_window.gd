class_name ForgeWindow
extends GameWindow
## Weaver's Anvil (docs/FORGE.md, D-056): fusion, transfer and conversion of item tiers.
## Lists only what can be done with the backpack right now; the server checks it all again
## and decides the result (the chance roll included).

var tab := "fusion"
var src_index := -1                  # transfer: the chosen source item (backpack index)
var heart_success := false
var heart_protect := false

func _init(p_gc: Node) -> void:
	super(p_gc, "Weaver's Anvil", Vector2(250, 270) if UiKit.text_boost == 0 else Vector2(340, 380), "forge")
	refresh()

func on_state_changed(w: String) -> void:
	if w in ["forge", "inv", "self"]:
		refresh()

func _cfg() -> Dictionary:
	return GameData.get_instance().forge_cfg

func refresh() -> void:
	UiKit.clear(body)
	var fs: Dictionary = state().forge
	var cfg := _cfg()
	var knot := str(cfg.get("items", {}).get("knot", "thread_knot"))
	var heart := str(cfg.get("items", {}).get("heart", "loom_heart"))
	var gold := int(state().me.get("gold", 0))
	# the purse of soul threads comes with the character state, so kills update it at once
	var me: Dictionary = state().me
	var threads := int(me.get("threads", fs.get("threads", 0)))
	var tcap := int(me.get("thread_cap", fs.get("cap", 100)))
	row([UiKit.label("Soul threads %d / %d" % [threads, tcap], 8, ItemSlot.C_TIER),
		UiKit.icon(AssetRegistry.texture("items", knot), 12), UiKit.label(str(state().item_count(knot)), 7),
		UiKit.icon(AssetRegistry.texture("items", heart), 12), UiKit.label(str(state().item_count(heart)), 7),
		UiKit.label("%s gold" % UiKit.fmt_num(gold), 7, UiKit.C_ACCENT)])
	var res: Dictionary = fs.get("result", {})
	if not res.is_empty():
		_result_line(res)
	var tabs: Array = []
	for t in [["fusion", "Fusion"], ["transfer", "Transfer"], ["convert", "Threads"]]:
		var id: String = t[0]
		var b := UiKit.button(("> " if tab == id else "") + t[1], func(): tab = id; refresh(), 64, 15)
		tabs.append(b)
	row(tabs)
	match tab:
		"fusion": _fusion(cfg)
		"transfer": _transfer(cfg)
		"convert": _convert(cfg)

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

func _slot(st: Dictionary, i: int) -> ItemSlot:
	var s := ItemSlot.new(st, "forge", i)
	s.custom_minimum_size = Vector2(22, 22)
	return s

# ---- fusion: every pair of equal items (same tier) that can still go up ------------------
func _fusion(cfg: Dictionary) -> void:
	var f: Dictionary = cfg.get("fusion", {})
	text("Two copies of the same item at the same tier: the first goes one tier up (%d%%). If it fails, the second loses a tier (at tier 0 it is destroyed)." % int(f.get("success", 50)), 7, UiKit.C_MUTED)
	# loom hearts to spend: toggles ("[x]" lit when on)
	var hearts := state().item_count(str(cfg.get("items", {}).get("heart", "loom_heart")))
	for opt in [["success", "+%d%% success" % int(f.get("heart_success_bonus", 15))],
			["protect", "%d%% to keep the second item" % int(f.get("heart_protect_chance", 50))]]:
		var which: String = opt[0]
		var on := heart_success if which == "success" else heart_protect
		var b := UiKit.button(("[x] " if on else "[  ] ") + "Loom heart: " + opt[1], func():
			if which == "success": heart_success = not heart_success
			else: heart_protect = not heart_protect
			refresh(), 200, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not on and hearts < int(heart_success) + int(heart_protect) + 1
		if on:
			b.add_theme_color_override("font_color", ItemSlot.C_TIER)
		body.add_child(b)
	var items: Array = state().inv.get("items", [])
	var seen := {}
	var any := false
	for i in items.size():
		var st: Dictionary = items[i]
		var d := GameData.get_instance().item(str(st["id"]))
		var t := int(st.get("tier", 0))
		var key := "%s/%d" % [st["id"], t]
		if seen.has(key) or t >= ForgeRules.max_tier(d, cfg):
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
		var info := UiKit.vbox([UiKit.label("%s  T%d > T%d" % [d.name, t, t + 1], 8),
			UiKit.label("%d threads  ·  %s gold" % [int(f.get("threads", 100)), UiKit.fmt_num(ForgeRules.fusion_gold(d, t, cfg))], 7, UiKit.C_MUTED)])
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([_slot(st, i), _slot(items[j], j), info,
			UiKit.button("Fuse %d%%" % chance, func(): send({"t": Proto.C_FORGE_FUSE, "a": a, "b": b, "hs": heart_success, "hp": heart_protect}), 52, 16)])
	if not any:
		text("You carry no pair of equal items that can go up a tier. Weapons, helmets, armors, legs and boots can hold a tier; the rarer the item, the higher it can go.", 7, UiKit.C_MUTED)

# ---- transfer: pick a source (tier 2+), then a tier-0 item of the same slot and class ------
func _transfer(cfg: Dictionary) -> void:
	text("Moves the tier of an item (tier 2 or more) onto a tier-0 item of the same kind and class, one tier lower. The first item is used up. Always works.", 7, UiKit.C_MUTED)
	var items: Array = state().inv.get("items", [])
	var gd := GameData.get_instance()
	if src_index >= items.size() or (src_index >= 0 and int(items[src_index].get("tier", 0)) < 2):
		src_index = -1
	var any := false
	for i in items.size():
		if int(items[i].get("tier", 0)) < 2:
			continue
		any = true
		var idx := i
		var d := gd.item(str(items[i]["id"]))
		var info := UiKit.label("%s  T%d" % [d.name, int(items[i]["tier"])], 8, ItemSlot.C_TIER if idx == src_index else UiKit.C_TEXT)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([_slot(items[i], i), info, UiKit.button("Chosen" if idx == src_index else "Choose", func(): src_index = idx; refresh(), 48, 15)])
	if not any:
		text("You carry no item of tier 2 or higher.", 7, UiKit.C_MUTED)
		return
	if src_index < 0:
		return
	var sd := gd.item(str(items[src_index]["id"]))
	var new_tier := int(items[src_index]["tier"]) - 1
	text("Gives tier %d to:" % new_tier, 8, UiKit.C_ACCENT)
	var targets := 0
	for j in items.size():
		var dd := gd.item(str(items[j]["id"]))
		if j == src_index or int(items[j].get("tier", 0)) != 0 or ForgeRules.effect_for(dd, cfg) == "":
			continue
		if dd.equip_slot() != sd.equip_slot() or ForgeRules.item_class(dd, cfg) != ForgeRules.item_class(sd, cfg):
			continue
		targets += 1
		var dst := j
		var nt := mini(new_tier, ForgeRules.max_tier(dd, cfg))
		var info2 := UiKit.vbox([UiKit.label(dd.name, 8),
			UiKit.label("%d threads  ·  %d heart%s  ·  %s gold" % [int(cfg.get("transfer", {}).get("threads", 100)), ForgeRules.transfer_hearts(dd, cfg),
				"" if ForgeRules.transfer_hearts(dd, cfg) == 1 else "s", UiKit.fmt_num(ForgeRules.transfer_gold(dd, nt, cfg))], 7, UiKit.C_MUTED)])
		info2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var src := src_index
		row([_slot(items[j], j), info2, UiKit.button("Transfer", func(): send({"t": Proto.C_FORGE_TRANSFER, "src": src, "dst": dst}), 52, 16)])
	if targets == 0:
		text("No tier-0 item of the same kind and class in your backpack.", 7, UiKit.C_MUTED)

# ---- threads: knots, hearts and the cap ---------------------------------------------------
func _convert(cfg: Dictionary) -> void:
	var c: Dictionary = cfg.get("convert", {})
	var fs: Dictionary = state().forge
	text("Hunting creatures gives soul threads (stronger creatures give more). They are kept up to your cap.", 7, UiKit.C_MUTED)
	var r1: Array = c.get("threads_to_knots", [60, 3])
	var r2: Array = c.get("knots_to_heart", [50, 1])
	var cap := int(state().me.get("thread_cap", fs.get("cap", 100)))
	var cap_cost := cap - int(c.get("raise_cap_base", 75))
	for e in [["%d threads > %d thread knots" % [int(r1[0]), int(r1[1])], "knots"],
			["%d thread knots > %d loom heart" % [int(r2[0]), int(r2[1])], "heart"],
			["%d threads > thread cap %d" % [cap_cost, cap + 1] if cap < int(fs.get("max_cap", 225)) else "Thread cap at its highest", "cap"]]:
		var kind: String = e[1]
		var l := UiKit.label(e[0], 8)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([l, UiKit.button("Make", func(): send({"t": Proto.C_FORGE_CONVERT, "kind": kind}), 44, 15)])
	text("Thread knots and loom hearts are items: they can be traded with other players.", 7, UiKit.C_MUTED)
