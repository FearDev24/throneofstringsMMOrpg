class_name MailWindow
extends GameWindow
## The account's Mail (Correio, D-116): rewards kept for the account, claimed once. After the
## launch reset it holds the beta battle pass rewards each character earned: a reward chosen in
## the beta comes as it was; one not chosen yet offers its choices. Claiming gives it to every
## character of the account, bound (nothing to trade). The server decides everything.

const C_GOLD := Color(1.0, 0.82, 0.35)

var _pick := {}                       # message id -> the choice selected (not sent until Claim)

func _init(p_gc: Node) -> void:
	super(p_gc, "Mail", Vector2(340, 360) if UiKit.text_boost == 0 else Vector2(460, 470), "mail")
	auto_height = true                   # an empty Mail is one line, not a full-height panel (mobile audit 2026-11-09)
	send({"t": Proto.C_MAIL_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "mail":
		refresh()

func refresh() -> void:
	UiKit.clear(body)
	var d: Dictionary = state().mail
	if d.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var msgs: Array = d.get("messages", [])
	if msgs.is_empty():
		text("Your Mail is empty. Rewards kept for your account arrive here.", 7, UiKit.C_MUTED)
		return
	text("Rewards kept for your account. Each one is claimed once and goes to every character of the account.", 7, UiKit.C_MUTED)
	for m in msgs:
		body.add_child(_message_box(m))

## A choice's picture and name: the pet itself, or the cosmetic's token icon.
static func choice_info(c: Dictionary) -> Array:
	var target := str(c.get("target", ""))
	match str(c.get("kind", "")):
		"pet":
			if PetCatalog.exists(target):
				var pd := PetCatalog.get_def(target)
				return [UiKit.frame_tex(str(pd["cat"]), str(pd["sprite"])), Lang.t(str(pd.get("name", target)))]
		"cosmetic":
			if CosmeticCatalog.exists(target):
				var icon: Texture2D = null
				for it in GameData.get_instance().items.values():
					if it.type == "cosmetic_token" and it.cosmetic == target:
						icon = AssetRegistry.texture("items", it.icon)
				return [icon, Lang.t(str(CosmeticCatalog.get_def(target).get("name", target)))]
	return [null, target]

func _message_box(m: Dictionary) -> Control:
	var id := str(m.get("id", ""))
	var claimed := int(m.get("claimed_at", 0)) > 0
	var fixed := str(m.get("fixed", ""))
	var chosen := str(m.get("choice", "")) if claimed else (fixed if fixed != "" else str(_pick.get(id, "")))
	var panel := PanelContainer.new()
	panel.name = "Mail_" + id.replace(":", "_")
	var col := UiKit.C_GOOD if claimed else C_GOLD
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.1, 0.08, 0.12, 0.9), col, 1 if claimed else 2, 3, 3))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)
	v.add_child(UiKit.label(Lang.t(str(m.get("title", ""))), 8, col))
	v.add_child(UiKit.label(Lang.t(str(m.get("body", ""))), 7, UiKit.C_TEXT))
	if str(m.get("character", "")) != "":
		v.add_child(UiKit.label(Lang.tf("Earned by %s during the beta.", [str(m["character"])]), 6, UiKit.C_MUTED))
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 3)
	g.add_theme_constant_override("v_separation", 3)
	v.add_child(g)
	for c in m.get("choices", []):
		var cid := str(c.get("id", ""))
		var info := choice_info(c)
		var b := Button.new()
		b.name = "MailPick_%s" % cid
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(40, 40)
		b.icon = info[0]
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = str(info[1])
		var on := chosen == cid
		b.add_theme_stylebox_override("normal", UiKit.box(Color(0.1, 0.08, 0.12, 0.9), C_GOLD if on else UiKit.C_BORDER, 2 if on else 1, 3, 2))
		if (claimed or fixed != "") and not on:
			b.modulate = Color(1, 1, 1, 0.35)
		if not claimed and fixed == "":
			b.pressed.connect(func(): _pick[id] = cid; refresh())
		else:
			b.disabled = not on
		g.add_child(b)
	var chosen_name := ""
	for c in m.get("choices", []):
		if str(c.get("id", "")) == chosen:
			chosen_name = str(choice_info(c)[1])
	if claimed:
		v.add_child(UiKit.label(Lang.tf("✓ Claimed by %s: %s", [str(m.get("claimed_by", "")), chosen_name]), 7, UiKit.C_GOOD))
		return panel
	var label := Lang.t("Pick one above") if chosen == "" else Lang.tf("Claim: %s", [chosen_name])
	var cb := UiKit.button(label, func(): send({"t": Proto.C_MAIL_CLAIM, "id": id, "choice": chosen}), 140, 18)
	cb.name = "MailClaim"
	cb.disabled = chosen == ""
	v.add_child(cb)
	v.add_child(UiKit.label("Claimed once, for every character of your account. It cannot be traded." if fixed != "" else
		"The choice is final. Claimed once, for every character of your account. It cannot be traded.", 6, UiKit.C_MUTED))
	return panel
