class_name CashShopWindow
extends GameWindow
## Store, Premium Time and free rewards (docs/STORE.md). The server decides everything; this
## window shows the Spools, the premium time left, the products and the sponsor rewards.

const GOLD := Color(0.98, 0.8, 0.35)
var tab := "store"
var skill := ""

func _init(p_gc: Node) -> void:
	super(p_gc, "Store", Vector2(320, 300) if UiKit.text_boost == 0 else Vector2(430, 400), "cash")
	auto_height = true                   # as tall as its content, no empty panel (UI audit 2026-10-21)
	send({"t": Proto.C_CASH_GET})
	refresh()

func on_state_changed(w: String) -> void:
	if w == "cash":
		refresh()

static func time_left(sec: int) -> String:
	if sec <= 0:
		return ""
	var d := sec / 86400
	var h := (sec % 86400) / 3600
	return ("%dd %dh" % [d, h]) if d > 0 else ("%dh %dm" % [h, (sec % 3600) / 60])

func refresh() -> void:
	call_deferred("fit_to_content")      # a new tab or new data: fit again
	UiKit.clear(body)
	var c: Dictionary = state().cash
	if c.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	var left := int(c.get("premium_until", 0)) - int(c.get("now", 0))
	var head := HBoxContainer.new()
	var sp := UiKit.label(Lang.t("Spools: %d" % int(c.get("spools", 0))), 10, GOLD)
	sp.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var pr := UiKit.label(Lang.t("Premium: %s" % time_left(left)) if left > 0 else Lang.t("No Premium"), 8, UiKit.C_GOOD if left > 0 else UiKit.C_MUTED)
	pr.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	head.add_child(pr)
	body.add_child(head)
	var tabs: Array = []
	for e in [["store", "Store"], ["premium", "Premium"], ["free", "Free rewards"]]:
		var id: String = e[0]
		var b := UiKit.button(e[1], func(): tab = id; refresh(), 90, 18)
		b.toggle_mode = true
		b.set_pressed_no_signal(tab == id)
		tabs.append(b)
	flow(tabs)
	var skills: Array = c.get("skills", [])
	if skill == "" or not skill in skills:
		skill = str(skills[0]) if not skills.is_empty() else ""
	match tab:
		"store": _store(c)
		"premium": _premium(c, left)
		"free": _free(c)

func _skill_picker(skills: Array) -> void:
	if skills.size() <= 1:
		return
	var h := HBoxContainer.new()
	h.add_child(UiKit.label("Skill:", 8, UiKit.C_MUTED))
	for s in skills:
		var id: String = s
		var b := UiKit.button(id.capitalize(), func(): skill = id; refresh(), 0, 16)
		b.toggle_mode = true
		b.set_pressed_no_signal(skill == id)
		h.add_child(b)
	body.add_child(h)

func _card(title: String, line: String, action: Button, note: Control = null) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0.1, 0.08, 0.13, 0.9), UiKit.C_BORDER, 1, 3, 4))
	var h := HBoxContainer.new()
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.label(title, 9, GOLD))
	if line != "":
		var l := UiKit.label(line, 7, UiKit.C_MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = custom_minimum_size.x - 140
		v.add_child(l)
	if note:
		v.add_child(note)
	h.add_child(v)
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(action)
	p.add_child(h)
	body.add_child(p)

func _store(c: Dictionary) -> void:
	text("Comfort and time-savers only: nothing here makes you stronger than other players.", 7, UiKit.C_MUTED)
	_skill_picker(c.get("skills", []))
	for prod in c.get("products", []):
		var pid := str(prod["id"])
		var price := int(prod.get("price", 0))
		var b := UiKit.button(Lang.t("%d Spools" % price), func(): send({"t": Proto.C_CASH_BUY, "product": pid, "skill": skill}), 90, 20)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var short := price - int(c.get("spools", 0))
		var note: Control = null
		if short > 0:
			# not enough Spools: the price stays readable (not a grey "broken" button) and the
			# card says how many are missing and where to get them (UI audit 2026-10-21)
			b.disabled = true
			b.add_theme_color_override("font_disabled_color", GOLD)
			b.tooltip_text = Lang.tf("You need %d more Spools.", short)
			var free := UiKit.button(Lang.tf("%d more needed: Free rewards", short), func(): tab = "free"; refresh(), 0, 15)
			free.name = "StoreNeed_" + pid
			free.add_theme_font_size_override("font_size", UiKit.tsz(7))
			free.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			note = free
		_card(str(prod["name"]), str(prod.get("text", "")), b, note)
	text("In the beta, Spools come from free rewards. Buying them with money comes later.", 7, UiKit.C_MUTED)

func _premium(c: Dictionary, left: int) -> void:
	text(Lang.t("Premium Time left: %s" % time_left(left)) if left > 0 else "You have no Premium Time.", 9, UiKit.C_GOOD if left > 0 else UiKit.C_TEXT)
	text("What Premium gives:", 8, GOLD)
	for b in c.get("benefits", []):
		text("•  " + Lang.t(str(b)), 8)
	text("Premium never gives more experience, damage or loot: it is comfort, not power.", 7, UiKit.C_MUTED)
	row([UiKit.button("Get free Premium", func(): tab = "free"; refresh(), 140, 20)])

func _free(c: Dictionary) -> void:
	text(Lang.t("Support Strings: watch a %d-second sponsor break and choose a reward. %d left today." % [int(c.get("ad_seconds", 15)), int(c.get("ads_left", 0))]), 8)
	_skill_picker(c.get("skills", []))
	for r in c.get("ads", []):
		var rid := str(r["id"])
		var n := int(r.get("left", 0))
		var b := UiKit.button(Lang.t("Watch (%d)" % n), func(): send({"t": Proto.C_AD_START, "reward": rid, "skill": skill}), 90, 20)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.disabled = n <= 0 or int(c.get("ads_left", 0)) <= 0
		_card(str(r["name"]), "", b)


## The sponsor break (beta: our own message; later a real ad network). The reward is asked for
## when the countdown ends; closing it early gives nothing.
class AdBreakWindow extends GameWindow:
	var token := ""
	var left := 15.0
	var bar: ProgressBar
	var count: Label
	var total := 15.0
	func _init(p_gc: Node, ad: Dictionary) -> void:
		token = str(ad.get("token", ""))
		total = maxf(1.0, float(ad.get("seconds", 15)))
		left = total
		super(p_gc, "Sponsor break", Vector2(280, 200) if UiKit.text_boost == 0 else Vector2(380, 270), "ad_break")
		var logo := TextureRect.new()
		logo.texture = load("res://assets/ui/logo.png")
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(0, 40)
		body.add_child(logo)
		text("Thank you for playing the Strings beta!", 9, CashShopWindow.GOLD)
		text("Join our Discord to meet other players, and send your ideas with the gold Ideas button.", 8)
		body.add_child(Screens.discord_button())
		text(Lang.t("Your reward: %s" % str(ad.get("reward", ""))), 8, UiKit.C_GOOD)
		bar = ProgressBar.new()
		bar.max_value = total
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		body.add_child(bar)
		count = UiKit.label("", 8, UiKit.C_MUTED)
		count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		body.add_child(count)
	func _process(delta: float) -> void:
		if token == "":
			return
		left -= delta
		bar.value = total - maxf(0.0, left)
		count.text = Lang.t("Reward in %d s" % ceili(maxf(0.0, left)))
		if left <= -0.3:                  # a little after the server's minimum
			send({"t": Proto.C_AD_DONE, "token": token})
			token = ""
			close()
