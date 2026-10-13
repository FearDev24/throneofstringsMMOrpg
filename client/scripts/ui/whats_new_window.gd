class_name WhatsNewWindow
extends GameWindow
## "What's new" (D-074): what the latest update brought, from resources/data/whats_new.json.
## Opens by itself once after an update (the newest entry the player has not seen, kept in
## ui_prefs [news] seen); Menu > What's new opens it again.

const FILE := "res://resources/data/whats_new.json"
const PREFS := "user://ui_prefs.cfg"

func _init(p_gc: Node) -> void:
	super(p_gc, "What's new", Vector2(300, 300) if UiKit.text_boost == 0 else Vector2(420, 440), "whatsnew")
	refresh()
	mark_seen()

static func entries() -> Array:
	var d = DefUtil.load_json(FILE)
	return d.get("entries", []) if d is Dictionary else []

## True when the newest entry has not been shown on this device yet.
static func unseen() -> bool:
	var e := entries()
	if e.is_empty():
		return false
	var uc := ConfigFile.new()
	uc.load(PREFS)
	return str(uc.get_value("news", "seen", "")) != str(e[0].get("id", ""))

static func mark_seen() -> void:
	var e := entries()
	if e.is_empty():
		return
	var uc := ConfigFile.new()
	uc.load(PREFS)
	uc.set_value("news", "seen", str(e[0].get("id", "")))
	uc.save(PREFS)

static func _tr(v) -> String:
	if v is Dictionary:
		return str(v.get(Lang.current, v.get("en", "")))
	return str(v)

func refresh() -> void:
	UiKit.clear(body)
	var first := true
	for e in entries():
		var head := UiKit.label(_tr(e.get("title", "")), 9 if first else 8, UiKit.C_ACCENT)
		head.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(head)
		var date := UiKit.label(str(e.get("date", "")), 7, UiKit.C_MUTED)
		date.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		body.add_child(date)
		body.add_child(UiKit.thread_rule())
		for it in e.get("items", []):
			var l := UiKit.label("•  " + _tr(it), 8)
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = custom_minimum_size.x - 30
			body.add_child(l)
		first = false
	row([UiKit.button("Got it", close, 60, 16)])
