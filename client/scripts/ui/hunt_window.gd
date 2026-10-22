class_name HuntWindow
extends GameWindow
## Hunters' Lodge (docs/HUNTING.md, D-058): hunting tasks, the hunter rank (title), the
## rank shop, the perks and the lodge shortcuts (D-062: travel, quick report, elite hunts).
## Opened from a Huntmaster (take, buy and travel need her close) or from the menu (to
## follow progress anywhere; a Trophy Warden also reports from there).

var npc_id := 0
var tab := "tasks"                   # tasks | weekly | travel | shop | ranks

func _init(p_gc: Node, p_npc := 0) -> void:
	npc_id = p_npc
	super(p_gc, "Hunters' Lodge", Vector2(300, 290) if UiKit.text_boost == 0 else Vector2(400, 400), "hunt")
	send({"t": Proto.C_HUNT_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w in ["hunt", "weekly"]:
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var h: Dictionary = state().hunt
	if h.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var title := str(h.get("title", ""))
	var nx: Dictionary = h.get("next", {})
	# each piece translated before it is joined (UI audit 2026-10-21)
	var head := Lang.tf("%s  ·  %d lodge points", [title if title != "" else Lang.t("No rank yet"), int(h.get("points", 0))])
	if not nx.is_empty():
		head += "  ·  " + Lang.tf("%s at %d points", [str(nx["name"]), int(nx["points"])])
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
	for t in [["tasks", "Tasks"], ["weekly", "Weekly"], ["travel", "Travel"], ["shop", "Shop"], ["ranks", "Ranks & perks"]]:
		var id: String = t[0]
		tabs.append(UiKit.tab(t[1], tab == id, func(): tab = id; refresh()))
	flow(tabs)
	if npc_id == 0:
		text("Taking tasks, buying and travel happen next to a Huntmaster (Hollowmere, by the east garden).", 7, UiKit.C_MUTED)
	match tab:
		"tasks": _tasks(h)
		"weekly": _weekly()
		"travel": _travel(h)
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
		if done and (npc_id != 0 or _has(h, "quick_report")):        # quick report: from anywhere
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
		var lvl := Lang.tf("level %d+", int(lv[0])) if int(lv[1]) <= 0 else Lang.tf("level %d-%d", [int(lv[0]), int(lv[1])])
		var elite := bool(t.get("elite", false))
		var reward := Lang.tf("%d pt, %s xp, %s gold", [int(t["points"]), UiKit.fmt_num(int(t["xp"])), UiKit.fmt_num(int(t["gold"]))])
		if not t.get("items", []).is_empty():
			reward += ", " + ", ".join(t["items"])
		var info2 := UiKit.vbox([UiKit.label("%s%s  ·  %s  ·  %s%s" % [(Lang.t("ELITE") + "  ") if elite else "", t["name"], Lang.tf("%d kills", int(t["kills"])), lvl, ("  ·  " + Lang.tf("done %dx", int(t["done"]))) if int(t["done"]) > 0 else ""], 8,
				(C_ELITE if elite else UiKit.C_TEXT) if bool(t["level_ok"]) else UiKit.C_MUTED),
			UiKit.label("%s  ·  %s" % [", ".join(t["monsters"]), reward], 7, UiKit.C_MUTED)])
		if elite and not _has(h, "elite"):
			info2.add_child(UiKit.label("Elite hunts open at %s." % _rank_name(h, "elite"), 7, UiKit.C_BAD))
		_wrap(info2)
		var acts2: Array = [info2]
		if npc_id != 0 and bool(t["level_ok"]):
			acts2.append(UiKit.button("Take", func(): send({"t": Proto.C_HUNT_TAKE, "npc": npc_id, "task": tid}), 40, 15))
		row(acts2)

const C_ELITE := Color(1.0, 0.62, 0.3)

# ---- weekly board (D-067): no experience; points, threads and coins, then the chest ---------
func _weekly() -> void:
	var w: Dictionary = state().weekly
	if w.is_empty():
		send({"t": Proto.C_WEEKLY_GET})
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var left := int(w.get("ends_in", 0))
	text("A new board every Monday. This one ends in %dd %02dh." % [left / 86400, (left % 86400) / 3600], 7, UiKit.C_MUTED)
	var r: Dictionary = w.get("reward", {})
	text("Each task: +%d lodge point, +%d soul threads, +%s gold. No experience." % [int(r.get("points", 1)), int(r.get("threads", 15)), UiKit.fmt_num(int(r.get("gold", 0)))], 7, UiKit.C_TEXT)
	var tasks: Array = w.get("tasks", [])
	var all_done := true
	for i in tasks.size():
		var t: Dictionary = tasks[i]
		var done := bool(t["done"])
		all_done = all_done and done
		var kill := str(t["kind"]) == "kill"
		var st := {"id": str(t["target"]), "count": 1}
		var pic: Control = ItemSlot.new(st, "weekly") if not kill else UiKit.icon(UiKit.frame_tex("monsters", GameData.get_instance().monsters[str(t["target"])].sprite), 22)
		var bar := UiKit.bar(UiKit.C_GOOD if done else Color(0.9, 0.7, 0.3), 110, 4)
		bar.value = 100.0 * int(t["progress"]) / maxf(1.0, int(t["count"]))
		var info := UiKit.vbox([UiKit.label("%s %d %s" % ["Kill" if kill else "Deliver", int(t["count"]), t["name"]], 8, UiKit.C_GOOD if done else UiKit.C_TEXT),
			UiKit.hbox([bar, UiKit.label("%d / %d%s" % [int(t["progress"]), int(t["count"]), "  done" if done else ""], 7, UiKit.C_MUTED)])])
		_wrap(info)
		var acts: Array = [pic, info]
		if not kill and not done and npc_id != 0:
			var idx := i
			acts.append(UiKit.button("Deliver", func(): send({"t": Proto.C_WEEKLY_DELIVER, "npc": npc_id, "idx": idx}), 50, 15))
		row(acts)
	var names: PackedStringArray = []
	for it in w.get("chest_items", []):
		names.append("%d %s" % [int(it.get("count", 1)), GameWindow.item_name(str(it["id"]))])
	text("Weekly chest (all tasks done): +%d lodge points, %s." % [int(w.get("chest_points", 3)), ", ".join(names)], 8, Color(1.0, 0.82, 0.35))
	if bool(w.get("chest", false)):
		text("This week's chest is open. A new board comes on Monday.", 7, UiKit.C_GOOD)
	elif all_done and npc_id != 0:
		row([UiKit.button("Open the weekly chest", func(): send({"t": Proto.C_WEEKLY_CLAIM, "npc": npc_id}), 140, 18)])
	elif all_done:
		text("Open it at the Huntmaster.", 7, UiKit.C_MUTED)

## Does the player's rank open this perk? (perk_ranks from the server)
func _has(h: Dictionary, perk: String) -> bool:
	return int(h.get("rank", 0)) >= int(h.get("perk_ranks", {}).get(perk, 99))

func _rank_name(h: Dictionary, perk: String) -> String:
	var need := int(h.get("perk_ranks", {}).get(perk, 99))
	var ranks: Array = h.get("ranks", [])
	return str(ranks[need - 1]["name"]) if need >= 1 and need <= ranks.size() else "?"

# ---- travel: trail shortcut (Tracker) and lever shortcut (Beastbreaker) --------------------
func _travel(h: Dictionary) -> void:
	var fees: Array = h.get("fees", [100, 300])
	if npc_id == 0:
		text("Travel leaves from the lodge: talk to the Huntmaster.", 7, UiKit.C_MUTED)
	text("Trails  ·  %d gold" % int(fees[0]), 8, UiKit.C_ACCENT)
	if not _has(h, "trail"):
		text("The lodge guides take a %s or higher to the hunting grounds they have reached." % _rank_name(h, "trail"), 7, UiKit.C_BAD)
	else:
		for tr in h.get("trails", []):
			var dest := str(tr["id"])
			var reached := bool(tr["reached"])
			var l := UiKit.label(str(tr["name"]), 8, UiKit.C_TEXT if reached else UiKit.C_MUTED)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var acts: Array = [l]
			if not reached:
				acts.append(UiKit.label("not reached yet", 7, UiKit.C_MUTED))
			elif npc_id != 0:
				acts.append(UiKit.button("Travel", func(): send({"t": Proto.C_HUNT_TRAVEL, "npc": npc_id, "kind": "trail", "dest": dest}), 48, 15))
			row(acts)
	text("Boss levers  ·  %d gold" % int(fees[1]), 8, UiKit.C_ACCENT)
	if not _has(h, "lever"):
		text("A %s or higher is taken to the levers of the bosses already faced." % _rank_name(h, "lever"), 7, UiKit.C_BAD)
	else:
		for lv in h.get("levers", []):
			var bid := str(lv["id"])
			var pulled := bool(lv["pulled"])
			var l2 := UiKit.label("%s  (%s)" % [lv["name"], lv["map"]], 8, UiKit.C_TEXT if pulled else UiKit.C_MUTED)
			l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var acts2: Array = [l2]
			if not pulled:
				acts2.append(UiKit.label("not pulled yet", 7, UiKit.C_MUTED))
			elif npc_id != 0:
				acts2.append(UiKit.button("Travel", func(): send({"t": Proto.C_HUNT_TRAVEL, "npc": npc_id, "kind": "lever", "dest": bid}), 48, 15))
			row(acts2)
	text("Not during a fight. The fee is paid with the coins you carry (then your bank).", 7, UiKit.C_MUTED)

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
	# spending lodge points: the rank keeps every point earned, only what is left to spend drops
	text(Lang.t("Lodge points to spend: %d (your rank counts all %d earned)" % [int(h.get("spendable", 0)), int(h.get("points", 0))]), 8, UiKit.C_ACCENT)
	for o in h.get("point_shop", []):
		var oid := str(o["id"])
		var cost := int(o["points"])
		var icon := ItemSlot.big({"id": str(o.get("item", "leather_backpack")), "count": 1}, "shop")
		var line := "%s  ·  %s" % [Lang.t(str(o["name"])), Lang.t("%d points" % cost)]
		var sub := Lang.t(str(o.get("text", "")))
		var maxed := false
		if oid == "slots":
			var have := int(h.get("extra_slots", 0))
			sub += "  " + Lang.t("Now +%d of +%d." % [have, int(h.get("max_extra", 20))])
			maxed = have >= int(h.get("max_extra", 20))
		var info := UiKit.vbox([UiKit.label(line, 8), UiKit.label(sub, 7, UiKit.C_MUTED)])
		info.get_child(0).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		info.get_child(1).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_wrap(info)
		var acts2: Array = [icon, info]
		if npc_id != 0 and not maxed and int(h.get("spendable", 0)) >= cost:
			acts2.append(UiKit.button("Trade", func(): send({"t": Proto.C_HUNT_BUY, "npc": npc_id, "item": oid}), 40, 15))
		row(acts2)
	if npc_id == 0:
		text("Talk to a Huntmaster to buy.", 7, UiKit.C_MUTED)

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
