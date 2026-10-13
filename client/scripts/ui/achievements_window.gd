class_name AchievementsWindow
extends GameWindow
## Achievements (docs/ACHIEVEMENTS.md, D-065): total points, then every achievement with its
## progress bar; reached ones in gold with their date. The server decides what is reached.

const C_DONE := Color(1.0, 0.82, 0.35)

var show := "all"                    # all | open | done

func _init(p_gc: Node) -> void:
	super(p_gc, "Achievements", Vector2(300, 320) if UiKit.text_boost == 0 else Vector2(400, 440), "achievements")
	send({"t": Proto.C_ACH_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "ach":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var a: Dictionary = state().ach
	if a.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var items: Array = a.get("list", [])
	var done := items.filter(func(e): return bool(e["done"]))
	text("%d points  ·  %d / %d reached" % [int(a.get("points", 0)), done.size(), items.size()], 9, C_DONE)
	var bar := UiKit.bar(C_DONE, 220, 5)
	bar.value = 100.0 * done.size() / maxf(1.0, items.size())
	body.add_child(bar)
	var tabs: Array = []
	for t in [["all", "All"], ["open", "To do"], ["done", "Reached"]]:
		var id: String = t[0]
		tabs.append(UiKit.button(("> " if show == id else "") + t[1], func(): show = id; refresh(), 0, 15))
	flow(tabs)
	for e in items:
		var reached := bool(e["done"])
		if (show == "open" and reached) or (show == "done" and not reached):
			continue
		var name := UiKit.label("%s  ·  %d pt" % [e["name"], int(e["points"])], 8, C_DONE if reached else UiKit.C_TEXT)
		var v := UiKit.vbox([name, UiKit.label(str(e["text"]), 7, UiKit.C_MUTED)])
		if reached:
			var dt := Time.get_datetime_dict_from_unix_time(int(e["at"]))
			v.add_child(UiKit.label("Reached %02d/%02d/%d" % [int(dt["day"]), int(dt["month"]), int(dt["year"])], 7, UiKit.C_GOOD))
		else:
			var goal := maxi(1, int(e["goal"]))
			var pb := UiKit.bar(Color(0.55, 0.75, 1.0), 160, 4)
			pb.value = 100.0 * int(e["progress"]) / goal
			v.add_child(UiKit.hbox([pb, UiKit.label("%s / %s" % [UiKit.fmt_num(int(e["progress"])), UiKit.fmt_num(goal)], 7, UiKit.C_MUTED)]))
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mark := UiKit.label("★" if reached else "☆", 12, C_DONE if reached else UiKit.C_MUTED)
		mark.custom_minimum_size.x = 16
		row([mark, v])
