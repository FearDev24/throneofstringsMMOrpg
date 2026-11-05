class_name PassWindow
extends GameWindow
## Battle pass (D-094): the season's missions with their progress, then the rewards. A reward
## whose missions are done offers its choices (one of six pets, angel or demon wings): pick one,
## then Claim. Rewards come as tokens that can be sold and traded until used. The server
## decides everything.

const C_GOLD := Color(1.0, 0.82, 0.35)

var _pick := {}                       # reward id -> the choice selected (not sent until Claim)

func _init(p_gc: Node) -> void:
	super(p_gc, "Battle Pass", Vector2(340, 360) if UiKit.text_boost == 0 else Vector2(460, 470), "pass")
	send({"t": Proto.C_PASS_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "pass":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var d: Dictionary = state().battle_pass
	if d.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	text(Lang.t(str(d.get("name", ""))), 9, C_GOLD)
	if bool(d.get("retired", false)):          # the launch reset (D-116) moved the rewards to the Mail
		text("The beta season is over: its rewards went to the Mail of the accounts that earned them.", 7, UiKit.C_MUTED)
		return
	var left := int(d.get("ends_at", 0)) - int(d.get("now", 0))
	if not bool(d.get("open", true)):
		text("The season is over: missions no longer count. Rewards already earned can still be claimed.", 7, UiKit.C_MUTED)
	elif int(d.get("ends_at", 0)) > 0:
		var ends := str(d.get("ends", ""))
		var day := _date(ends) if ends != "" else _date(Time.get_date_string_from_unix_time(int(d["ends_at"])))
		text(Lang.tf("Free for everyone. Ends %s (%d days left).", [day, ceili(left / 86400.0)]), 7, UiKit.C_MUTED)
	_premium_row(d)
	text("Missions", 8, UiKit.C_ACCENT)
	for m in d.get("missions", []):
		body.add_child(_mission_row(m))
	if d.get("missions", []).any(func(m): return str(m.get("kind", "")) == "boss"):
		text("A boss victory counts when you did at least %d%% of the damage, or healed at least %d%% of the boss's health." % [
			roundi(float(d.get("min_share", 0.05)) * 100), roundi(float(d.get("min_share", 0.05)) * 100)], 6, UiKit.C_MUTED)
	text("Rewards", 8, UiKit.C_ACCENT)
	for r in d.get("rewards", []):
		body.add_child(_reward_box(r, d.get("missions", [])))

## The premium track (D-118): bought per character with Spools, on the PC client (Store rules).
func _premium_row(d: Dictionary) -> void:
	var price := int(d.get("premium_price", 0))
	if price <= 0:
		return
	if bool(d.get("has_premium", false)):
		text("★ Premium track unlocked on this character.", 7, C_GOLD)
	elif not bool(d.get("open", true)):
		return
	elif CashShopWindow.store_here():
		var b := UiKit.button(Lang.tf("★ Unlock the premium track: %d Spools", [price]), func(): send({"t": Proto.C_PASS_BUY}), 180, 18)
		b.name = "PassBuyPremium"
		b.icon = CashShopWindow.SPOOL_TEX
		b.expand_icon = false
		TicketWindow.highlight(b)
		body.add_child(b)
		var have := int(state().cash.get("spools", state().account_spools)) if not state().cash.is_empty() else int(state().account_spools)
		text(Lang.tf("For this character. You have %d Spools.", [have]), 6, UiKit.C_MUTED)
	else:
		text("The premium track is unlocked on the PC client.", 7, UiKit.C_MUTED)

static func _date(iso: String) -> String:
	var p := iso.split("-")
	return "%s/%s" % [p[2], p[1]] if p.size() == 3 else iso

func _mission_row(m: Dictionary) -> Control:
	var ok := int(m.get("done", 0)) >= int(m.get("of", 1))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	var name := UiKit.label(("✓ " if ok else "") + Lang.t(str(m.get("name", ""))), 7, UiKit.C_GOOD if ok else UiKit.C_TEXT)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name)
	if int(m.get("of", 1)) > 1:
		var bar := UiKit.bar(UiKit.C_GOOD if ok else C_GOLD, 90, 6)
		bar.max_value = int(m["of"])
		bar.value = int(m.get("done", 0))
		h.add_child(bar)
	h.add_child(UiKit.label("%d/%d" % [int(m.get("done", 0)), int(m.get("of", 1))], 7, UiKit.C_GOOD if ok else UiKit.C_MUTED))
	return h

## A choice's picture and name: the pet itself, or the wings' token.
func _choice_info(item_id: String) -> Array:
	var idef := GameData.get_instance().item(item_id)
	if idef == null:
		return [null, item_id]
	if idef.type == "pet_token" and PetCatalog.exists(idef.pet):
		var pd := PetCatalog.get_def(idef.pet)
		return [UiKit.frame_tex(str(pd["cat"]), str(pd["sprite"])), Lang.t(str(pd.get("name", idef.pet)))]
	if idef.type == "cosmetic_token" and CosmeticCatalog.exists(idef.cosmetic):
		return [AssetRegistry.texture("items", idef.icon), Lang.t(str(CosmeticCatalog.get_def(idef.cosmetic).get("name", idef.cosmetic)))]
	return [AssetRegistry.texture("items", idef.icon), idef.name]

## A choice's name with its count ("Strong Health Potion ×10", D-118).
func _cname(c: Dictionary) -> String:
	var n := str(_choice_info(str(c.get("item", "")))[1])
	return n + (" ×%d" % int(c["count"]) if int(c.get("count", 1)) > 1 else "")

func _reward_box(r: Dictionary, missions: Array) -> Control:
	var rid := str(r.get("id", ""))
	var claimed := str(r.get("claimed", ""))
	var ready := bool(r.get("ready", false))
	var premium := bool(r.get("premium", false))
	var locked := premium and not bool(state().battle_pass.get("has_premium", false))   # D-118
	if locked:
		ready = false
	var by_other := str(r.get("account_claimed", ""))   # once per account (D-116): another character took it
	if claimed == "" and by_other != "":
		ready = false
	var panel := PanelContainer.new()
	var col := UiKit.C_GOOD if claimed != "" else (C_GOLD if ready else UiKit.C_BORDER)
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.1, 0.08, 0.12, 0.9), col, 2 if ready and claimed == "" else 1, 3, 3))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)
	v.add_child(UiKit.label(("★ " + Lang.t("Premium") + ": " if premium else "") + Lang.t(str(r.get("name", ""))), 8, col if (ready or claimed != "") else (C_GOLD if premium else UiKit.C_TEXT)))
	var needs: PackedStringArray = []
	for n in r.get("needs", []):
		for m in missions:
			if str(m.get("id", "")) == str(n):
				needs.append(Lang.t(str(m.get("name", n))))
	v.add_child(UiKit.label(Lang.tf("Needs: %s", ", ".join(needs)), 6, UiKit.C_MUTED))
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 3)
	g.add_theme_constant_override("v_separation", 3)
	v.add_child(g)
	for c in r.get("choices", []):
		var cid := str(c.get("id", ""))
		var info := _choice_info(str(c.get("item", "")))
		var b := Button.new()
		b.name = "PassPick_%s_%s" % [rid, cid]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(40, 40)
		b.icon = info[0]
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = _cname(c)
		var chosen := (claimed == cid) or (claimed == "" and str(_pick.get(rid, "")) == cid)
		b.add_theme_stylebox_override("normal", UiKit.box(Color(0.1, 0.08, 0.12, 0.9), C_GOLD if chosen else UiKit.C_BORDER, 2 if chosen else 1, 3, 2))
		if claimed != "" and claimed != cid:
			b.modulate = Color(1, 1, 1, 0.35)
		elif claimed == "" and not ready:
			b.modulate = Color(1, 1, 1, 0.6)
		if ready and claimed == "":
			b.pressed.connect(func(): _pick[rid] = cid; refresh())
		else:
			b.disabled = claimed != ""
		g.add_child(b)
	if claimed != "":
		var got := ""
		for c in r.get("choices", []):
			if str(c.get("id", "")) == claimed:
				got = _cname(c)
		v.add_child(UiKit.label(Lang.tf("✓ Claimed: %s", got), 7, UiKit.C_GOOD))
	elif ready:
		var pick := str(_pick.get(rid, ""))
		var label := Lang.t("Pick one above")
		if pick != "":
			for c in r.get("choices", []):
				if str(c.get("id", "")) == pick:
					label = Lang.tf("Claim: %s", _cname(c))
		var cb := UiKit.button(label, func(): send({"t": Proto.C_PASS_CLAIM, "reward": rid, "choice": str(_pick.get(rid, ""))}), 120, 18)
		cb.name = "PassClaim_" + rid
		cb.disabled = pick == ""
		v.add_child(cb)
		var bound: bool = r.get("choices", []).any(func(c): return bool(c.get("bind", false)))
		v.add_child(UiKit.label("Unlocked on this character, bound." if bound else "The choice is final.", 6, UiKit.C_MUTED))
	elif locked:
		v.add_child(UiKit.label("Premium track only: unlock it above.", 7, UiKit.C_MUTED))
	elif by_other != "":
		v.add_child(UiKit.label(Lang.tf("Once per account: already claimed by %s.", [by_other]), 7, UiKit.C_MUTED))
	else:
		v.add_child(UiKit.label("Finish its missions to choose.", 6, UiKit.C_MUTED))
	return panel
