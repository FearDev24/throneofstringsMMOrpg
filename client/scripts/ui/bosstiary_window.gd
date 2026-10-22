class_name BosstiaryWindow
extends GameWindow
## Bosstiary (docs/BOSSES.md): every boss with the player's own record. Bosses never met
## stay unknown ("???" and only the region). Kills raise the loot chance on that boss by
## stages; the lever cooldown (20 h after going in) is shown and counts down.

var _acc := 0.0

func _init(p_gc: Node) -> void:
	super(p_gc, "Bosstiary", Vector2(200, 250) if UiKit.text_boost == 0 else Vector2(300, 360), "bosstiary")
	send({"t": Proto.C_BOSSTIARY_GET})
	refresh()

func _process(delta: float) -> void:
	_acc += delta
	if _acc > 30.0:                      # the cooldowns tick down
		_acc = 0.0
		send({"t": Proto.C_BOSSTIARY_GET})

func on_state_changed(w: String) -> void:
	if w == "bosstiary":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var b: Dictionary = state().bosstiary
	var entries: Array = b.get("entries", [])
	if entries.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var stages: Array = b.get("stages", [])
	var top := 0
	for s in stages:
		top = maxi(top, int(s[1]))
	var intro := text(Lang.tf("Loot chance on a boss grows with your victories over it, up to +%d%%.", top), 7, UiKit.C_MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.x = 150
	var gd := GameData.get_instance()
	for e in entries:
		var md = gd.monsters.get(str(e["id"]))
		var seen := bool(e.get("seen", false))
		var ic := UiKit.icon(UiKit.frame_tex("monsters", md.sprite if md and md.sprite != "" else str(e["id"])), 28)
		ic.modulate = Color.WHITE if seen else Color(0, 0, 0, 0.85)      # unknown: a dark silhouette
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UiKit.label(md.name if seen and md else "???", 9, Color(1.0, 0.55, 0.35) if seen else UiKit.C_MUTED))
		if bool(e.get("closed", false)):
			# a boss whose dungeon has not opened yet: no lever to promise (UI audit 2026-10-21)
			info.add_child(UiKit.label("Coming soon", 8, UiKit.C_ACCENT))
			info.add_child(UiKit.label("This boss's dungeon has not opened yet.", 7, UiKit.C_MUTED))
			for l in info.get_children():
				if l is Label:
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					l.custom_minimum_size.x = 120
			body.add_child(UiKit.hbox([ic, info]))
			continue
		if not seen:
			info.add_child(UiKit.label("A lever in %s leads to it." % str(e.get("map", "?")), 7, UiKit.C_MUTED))
		else:
			var kills := int(e.get("kills", 0))
			var line := Lang.tf("Defeated %d time · loot +%d%%" if kills == 1 else "Defeated %d times · loot +%d%%", [kills, int(e.get("bonus", 0))])
			info.add_child(UiKit.label(line, 7, UiKit.C_TEXT))
			var nx: Dictionary = e.get("next", {})
			if not nx.is_empty():
				var need := int(nx["kills"]) - kills
				info.add_child(UiKit.label(Lang.tf("Next: %d more victory for +%d%%" if need == 1 else "Next: %d more victories for +%d%%", [need, int(nx["bonus"])]), 7, UiKit.C_MUTED))
			info.add_child(UiKit.label("Found in %s" % str(e.get("map", "?")), 7, UiKit.C_MUTED))
		var cd := int(e.get("cooldown", 0))
		var cdl := UiKit.label("Lever: ready" if cd <= 0 else "Lever in %s" % _hm(cd), 7, UiKit.C_GOOD if cd <= 0 else UiKit.C_BAD)
		cdl.tooltip_text = "Time before you can pull this boss's lever again"
		info.add_child(cdl)
		for l in info.get_children():
			if l is Label:
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size.x = 120
		row([ic, info])

static func _hm(sec: int) -> String:
	return "%d h %02d min" % [sec / 3600, (sec % 3600) / 60] if sec >= 3600 else "%d min" % maxi(1, sec / 60)
