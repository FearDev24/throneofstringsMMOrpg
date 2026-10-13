class_name LootFilterWindow
extends GameWindow
## The loot list (D-074), like the classic quick-loot lists: choose what Take all and Quick
## loot pick up. "Loot everything", "Skip the listed items" or "Loot only the listed items".
## Money is always looted, and taking one stack by hand ignores the list. Items are added
## from the inventory (select an item > "Never loot this") or from the item list here.

var search: LineEdit
var _query := ""

func _init(p_gc: Node) -> void:
	super(p_gc, "Loot list", Vector2(260, 300) if UiKit.text_boost == 0 else Vector2(360, 420), "lootfilter")
	send({"t": Proto.C_LOOT_FILTER, "op": "get"})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "loot_filter":
		refresh()

func refresh() -> void:
	var old_scroll := scroll.scroll_vertical
	UiKit.clear(body)
	var lf: Dictionary = state().loot_filter
	var mode := str(lf.get("mode", "off"))
	var items: Array = lf.get("items", [])
	text("What Take all and Quick loot pick up. Money is always looted.", 7, UiKit.C_MUTED)
	var modes: Array = []
	for m in [["off", "Everything"], ["skip", "Skip listed"], ["only", "Only listed"]]:
		var id: String = m[0]
		var b := UiKit.button(m[1], func(): send({"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": id}), 74, 16)
		if id == mode:
			b.add_theme_color_override("font_color", UiKit.C_ACCENT)
			b.disabled = true
		modes.append(b)
	flow(modes)
	var hint := {"off": "The list is kept but not used.", "skip": "Listed items stay in the corpse.",
		"only": "Only listed items are picked up."}
	text(hint.get(mode, ""), 7, UiKit.C_GOOD if mode != "off" else UiKit.C_MUTED)
	text(Lang.t("Listed: %d of %d" % [items.size(), int(lf.get("max", 100))]), 8, UiKit.C_ACCENT)
	if items.is_empty():
		text("Nothing listed yet.", 7, UiKit.C_MUTED)
	for id in items:
		var iid := str(id)
		var l := UiKit.label(GameWindow.item_name(iid), 8)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var x := UiKit.button("×", func(): send({"t": Proto.C_LOOT_FILTER, "op": "remove", "item": iid}), 18, 16)
		x.tooltip_text = Lang.t("Remove")
		row([ItemSlot.new({"id": iid, "count": 1}), l, x])
	if not items.is_empty():
		row([UiKit.button("Clear list", func(): send({"t": Proto.C_LOOT_FILTER, "op": "clear"}), 64, 16)])
	# adding: every item creatures drop, filtered by name
	text("Add an item", 8, UiKit.C_ACCENT)
	search = LineEdit.new()
	search.placeholder_text = Lang.t("Search by name")
	search.text = _query
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(t): _query = t; refresh.call_deferred())
	body.add_child(search)
	var shown := 0
	for iid in _droppable():
		if items.has(iid):
			continue
		var nm := GameWindow.item_name(iid)
		if _query.strip_edges() != "" and not nm.to_lower().contains(_query.strip_edges().to_lower()):
			continue
		var l2 := UiKit.label(nm, 8)
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var add := UiKit.button("Add", func(): send({"t": Proto.C_LOOT_FILTER, "op": "add", "item": iid}), 36, 16)
		row([ItemSlot.new({"id": iid, "count": 1}), l2, add])
		shown += 1
		if shown >= 30:
			text("Type to find more.", 7, UiKit.C_MUTED)
			break
	if _query != "":
		search.grab_focus.call_deferred()
		search.caret_column = _query.length()
	scroll.set_deferred("scroll_vertical", old_scroll)

## Every item a creature can drop (from the loot tables), money left out, by name.
static func _droppable() -> Array:
	var gd := GameData.get_instance()
	var seen := {}
	for lt in gd.loot_tables.values():
		for e in lt.entries:
			var iid := str(e.get("item", ""))
			if iid != "" and not Coins.is_coin(iid) and gd.item(iid) != null:
				seen[iid] = true
	var out: Array = seen.keys()
	out.sort_custom(func(a, b): return GameWindow.item_name(a) < GameWindow.item_name(b))
	return out
