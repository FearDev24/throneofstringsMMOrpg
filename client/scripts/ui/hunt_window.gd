class_name HuntWindow
extends GameWindow
## Hunters' Lodge (docs/HUNTING.md, D-058): hunting tasks, the hunter rank (title), the
## rank shop and the perks. Opened from a Huntmaster (take, report and buy need him close)
## or from the menu (to follow progress anywhere).

var npc_id := 0
var tab := "tasks"                   # tasks | shop | ranks

func _init(p_gc: Node, p_npc := 0) -> void:
	npc_id = p_npc
	super(p_gc, "Hunters' Lodge", Vector2(300, 290) if UiKit.text_boost == 0 else Vector2(400, 400), "hunt")
	send({"t": Proto.C_HUNT_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "hunt":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var h: Dictionary = state().hunt
	if h.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var title := str(h.get("title", ""))
	var nx: Dictionary = h.get("next", {})
	var head := "%s  ·  %d lodge points" % [title if title != "" else "No rank yet", int(h.get("points", 0))]
	if not nx.is_empty():
		head += "  ·  %s at %d" % [str(nx["name"]), int(nx["points"])]
	text(head, 9, Color(0.55, 0.85, 0.45))
	if not nx.is_empty():
		var prev := 0
		var ranks: Array = h.get("ranks", [])
		var r := int(h.get("rank", 0))
		if r >= 1:
			prev = int(ranks[r - 1]["points"])
		var bar := UiKit.bar(Color(0.55, 0.85, 0.45), 200, 5)
		bar.value = 100.0 * (int(h.get("points", 0)) - prev) / maxf(1.0, int(nx["points"]) - prev)
		body.add_child(bar)
	var tabs: Array = []
	for t in [["tasks", "Tasks"], ["shop", "Rank shop"], ["ranks", "Ranks & perks"]]:
		var id: String = t[0]
		tabs.append(UiKit.button(("> " if tab == id else "") + t[1], func(): tab = id; refresh(), 0, 15))
	row(tabs)
	if npc_id == 0:
		text("Taking, reporting and buying are done next to a Huntmaster (Hollowmere, by the east garden).", 7, UiKit.C_MUTED)
	match tab:
		"tasks": _tasks(h)
		"shop": _shop(h)
		"ranks": _ranks(h)

## Text column of a row: wraps instead of running under the buttons.
func _wrap(vb: VBoxContainer) -> VBoxContainer:
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l in vb.get_children():
		if l is Label:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = custom_minimum_size.x - 90
	return vb

func _tasks(h: Dictionary) -> void:
	var tasks: Array = h.get("tasks", [])
	var active := tasks.filter(func(t): return bool(t["active"]))
	text("Your tasks (%d / %d)" % [active.size(), int(h.get("max_active", 3))], 8, UiKit.C_ACCENT)
	if active.is_empty():
		text("None. Pick one below.", 7, UiKit.C_MUTED)
	for t in active:
		var tid := str(t["id"])
		var done := int(t["progress"]) >= int(t["kills"])
		var bar := UiKit.bar(UiKit.C_GOOD if done else Color(0.9, 0.7, 0.3), 90, 5)
		bar.value = 100.0 * int(t["progress"]) / maxf(1.0, int(t["kills"]))
		var info := UiKit.vbox([UiKit.label("%s  %d / %d" % [t["name"], int(t["progress"]), int(t["kills"])], 8, UiKit.C_GOOD if done else UiKit.C_TEXT),
			UiKit.label(", ".join(t["monsters"]), 7, UiKit.C_MUTED), bar])
		_wrap(info)
		var acts: Array = [info]
		if done and npc_id != 0:
			acts.append(UiKit.button("Report", func(): send({"t": Proto.C_HUNT_REPORT, "npc": npc_id, "task": tid}), 46, 15))
		acts.append(UiKit.button("Drop", func(): send({"t": Proto.C_HUNT_CANCEL, "task": tid}), 34, 15))
		row(acts)
	# tasks for the player's level first, the others below
	var free := tasks.filter(func(t): return not bool(t["active"]))
	var mine := free.filter(func(t): return bool(t["level_ok"]))
	var other := free.filter(func(t): return not bool(t["level_ok"]))
	for t in mine + other:
		if t == (mine[0] if not mine.is_empty() else null):
			text("Tasks for your level", 8, UiKit.C_ACCENT)
		if t == (other[0] if not other.is_empty() else null):
			text("Other levels", 8, UiKit.C_MUTED)
		var tid := str(t["id"])
		var lv: Array = t["level"]
		var lvl := "level %d+" % int(lv[0]) if int(lv[1]) <= 0 else "level %d-%d" % [int(lv[0]), int(lv[1])]
		var info2 := UiKit.vbox([UiKit.label("%s  ·  %d kills  ·  %s%s" % [t["name"], int(t["kills"]), lvl, ("  ·  done %dx" % int(t["done"])) if int(t["done"]) > 0 else ""], 8,
				UiKit.C_TEXT if bool(t["level_ok"]) else UiKit.C_MUTED),
			UiKit.label("%s  ·  %d pt, %s xp, %s gold" % [", ".join(t["monsters"]), int(t["points"]), UiKit.fmt_num(int(t["xp"])), UiKit.fmt_num(int(t["gold"]))], 7, UiKit.C_MUTED)])
		_wrap(info2)
		var acts2: Array = [info2]
		if npc_id != 0 and bool(t["level_ok"]):
			acts2.append(UiKit.button("Take", func(): send({"t": Proto.C_HUNT_TAKE, "npc": npc_id, "task": tid}), 40, 15))
		row(acts2)

func _shop(h: Dictionary) -> void:
	var gd := GameData.get_instance()
	var r := int(h.get("rank", 0))
	var ranks: Array = h.get("ranks", [])
	text("Gold %s (+%s bank). Lodge gear is sold only to hunters of its rank." % [UiKit.fmt_num(int(h.get("gold", 0))), UiKit.fmt_num(int(state().me.get("bank", 0)))], 7, UiKit.C_MUTED)
	for e in h.get("shop", []):
		var iid := str(e["item"])
		var need := int(e["rank"])
		var d := gd.item(iid)
		var slot := ItemSlot.big({"id": iid, "count": 1}, "shop")
		var info := UiKit.vbox([UiKit.label("%s  ·  %s gold" % [d.name if d else iid, UiKit.fmt_num(int(e["price"]))], 8),
			UiKit.label("Rank %s%s" % [str(ranks[need - 1]["name"]) if need >= 1 and need <= ranks.size() else "?", "" if r >= need else "  (locked)"], 7, UiKit.C_GOOD if r >= need else UiKit.C_BAD)])
		_wrap(info)
		var acts: Array = [slot, info]
		if npc_id != 0 and r >= need:
			acts.append(UiKit.button("Buy", func(): send({"t": Proto.C_HUNT_BUY, "npc": npc_id, "item": iid}), 36, 15))
		row(acts)

func _ranks(h: Dictionary) -> void:
	var r := int(h.get("rank", 0))
	var ranks: Array = h.get("ranks", [])
	for i in ranks.size():
		var got := r >= i + 1
		text("%s %s  ·  %d points" % ["[x]" if got else "[  ]", ranks[i]["name"], int(ranks[i]["points"])], 8, Color(0.55, 0.85, 0.45) if got else UiKit.C_MUTED)
		for pk in h.get("perks", []):
			if int(pk["rank"]) != i + 1:
				continue
			var soon := bool(pk.get("soon", false))
			var l := text("    %s%s: %s" % [pk["name"], "  (coming soon)" if soon else "", pk["text"]], 7, UiKit.C_MUTED if soon or not got else UiKit.C_TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
