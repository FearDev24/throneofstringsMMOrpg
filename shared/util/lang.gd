class_name Lang
extends Translation
## Game languages (docs/LANGUAGES.md): English (the source text) and Brazilian Portuguese.
##
## The whole client is written in English. This Translation answers Godot's own lookups, so every
## Label, Button and tooltip that shows an English text shows the Portuguese one instead, with no
## change at the call site. The catalog (resources/i18n/pt_BR.json) has two kinds of entries:
##   - exact texts: "Inventory" -> "Inventário";
##   - format texts, written as in the code: "Delivered %d %s (%d / %d)." -> "Entregue: %d %s (%d / %d).".
##     A finished text ("Delivered 3 Wolf Pelt (5 / 8).") is matched against the English pattern and
##     its values are put into the Portuguese one, so server messages translate too. "%2$s" picks a
##     value by position when Portuguese needs another order.
## A value that is itself a catalog text is translated as well; anything else (item, creature,
## spell, map and NPC names, player names, numbers) stays as it is.

const CATALOG := "res://resources/i18n/pt_BR.json"
const LANGS := {"en": "English", "pt_BR": "Português (Brasil)"}
const PREFS_KEY := "lang"

static var inst: Lang
static var current := "en"
## Test aid (--lang-report=<file>): every shown text left in English is written to that file.
static var report_path := ""
static var _reported := {}

var exact := {}            # English text -> Portuguese text
var pats: Array = []       # [RegEx, Portuguese format, literal length]
var by_head := {}          # first 2 literal chars -> [pattern index]
var by_tail := {}          # last 2 literal chars (patterns that start with a value) -> [pattern index]
var loose: Array = []      # patterns with values at both ends
var cache := {}
var templates := {}        # English format string with values -> its Portuguese format (Lang.tf)

static var _spec := RegEx.create_from_string("%(\\d+\\$)?[-+0]*\\d*(\\.\\d+)?([sdfcxXo%])")

## Loads the catalog once and registers it with Godot. Safe to call again.
static func setup() -> void:
	if inst != null:
		return
	inst = Lang.new()
	inst.locale = "pt_BR"
	inst._load()
	TranslationServer.add_translation(inst)

## "en" or "pt_BR". The first run follows the system language.
static func set_language(code: String) -> void:
	setup()
	current = code if LANGS.has(code) else "en"
	TranslationServer.set_locale(current)

## Unhooks the catalog before the engine shuts down (the game calls it when it exits): Godot
## frees its translations after the scripts, and a script translation left behind crashes the exit.
static func shutdown() -> void:
	if inst != null:
		TranslationServer.set_locale("en")
		TranslationServer.remove_translation(inst)
		inst = null

static func default_language() -> String:
	return "pt_BR" if OS.get_locale_language() == "pt" else "en"

## Explicit translation, for text that is drawn by hand (draw_string, BBCode lines).
static func t(text: String) -> String:
	if current == "en" or inst == null:
		return text
	return inst.lookup(text)

## A format string translated BEFORE its values go in: tf("Streak: %d days.", 3). For a piece
## of a longer sentence (the whole sentence, built in English, would match no entry).
static func tf(fmt: String, args = []) -> String:
	var a: Array = args if args is Array else [args]
	if current == "en" or inst == null:
		return fmt % a
	var tpl: String = inst.templates.get(fmt, "")
	if tpl == "" or tpl.contains("$"):              # no entry, or values reordered: match the filled text
		return inst.lookup(fmt % a)
	return tpl % a

# ---- catalog ------------------------------------------------------------------------------
func _load() -> void:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(CATALOG)) if FileAccess.file_exists(CATALOG) else null
	if not (raw is Dictionary):
		return
	var strings: Dictionary = raw.get("strings", {})
	for en in strings:
		var pt := str(strings[en])
		if pt == "" or en.begins_with("_"):
			continue
		if _spec.search(en) != null and not en.replace("%%", "").is_empty() and _has_value(en):
			_add_pattern(en, pt)
			templates[en] = pt
		else:
			exact[en] = pt.replace("%%", "%") if _spec.search(en) == null else pt
			if en == en.to_lower() and not en.contains(" ") and not strings.has(en.capitalize()):
				exact[en.capitalize()] = pt.left(1).to_upper() + pt.substr(1)      # NPC topics show as "Supplies"; pt-BR capitalises the first word only
	for list in [by_head, by_tail]:
		for k in list:
			list[k].sort_custom(func(a, b): return pats[a][2] > pats[b][2])
	loose.sort_custom(func(a, b): return pats[a][2] > pats[b][2])

static func _has_value(en: String) -> bool:
	for m in _spec.search_all(en):
		if m.get_string(3) != "%":
			return true
	return false

func _add_pattern(en: String, pt: String) -> void:
	var rx := "^"
	var lit := ""
	var pos := 0
	var head := ""
	var tail := ""
	var first := true
	for m in _spec.search_all(en):
		var part := en.substr(pos, m.get_start() - pos)
		rx += _escape(part)
		lit += part
		if first:
			head = part
			first = false
		pos = m.get_end()
		match m.get_string(3):
			"%": rx += "%"; lit += "%"
			"d", "c", "o": rx += "([+-]?[\\d,.]+)"
			"f": rx += "([+-]?[\\d,.]+)"
			"x", "X": rx += "([0-9a-fA-F]+)"
			_: rx += "(.+?)"
	tail = en.substr(pos)
	rx += _escape(tail) + "$"
	lit += tail
	if lit.strip_edges().length() < 2 or not RegEx.create_from_string("[A-Za-z]{2}").search(lit):
		return                           # "%s: %s" and the like would match anything
	var re := RegEx.new()
	if re.compile("(?s)" + rx) != OK:
		return
	var i := pats.size()
	pats.append([re, pt, lit.length()])
	if head.length() >= 2:
		by_head.get_or_add(head.substr(0, 2), []).append(i)
	elif tail.length() >= 2:
		by_tail.get_or_add(tail.substr(tail.length() - 2), []).append(i)
	else:
		loose.append(i)

static func _escape(s: String) -> String:
	var out := ""
	for ch in s:
		out += ("\\" + ch) if "\\^$.|?*+()[]{}/".contains(ch) else ch
	return out

# ---- lookups ------------------------------------------------------------------------------
func _get_message(src_message: StringName, _context: StringName) -> StringName:
	return StringName(lookup(String(src_message)))

func lookup(text: String) -> String:
	if text.length() < 2:
		return text
	var hit = exact.get(text)
	if hit != null:
		return hit
	hit = cache.get(text)
	if hit != null:
		return hit
	var out := _match(text)
	if cache.size() > 6000:
		cache.clear()
	cache[text] = out
	if out == text and report_path != "" and not _reported.has(text) and _letters.search(text):
		_reported[text] = true
		var f := FileAccess.open(report_path, FileAccess.READ_WRITE if FileAccess.file_exists(report_path) else FileAccess.WRITE)
		if f:
			f.seek_end()
			f.store_line(text.replace("\n", "\\n"))
	return out

static var _letters := RegEx.create_from_string("[A-Za-z]{3}")
static var _word := RegEx.create_from_string("[A-Za-z]{2}")

func _match(text: String) -> String:
	var tried := {}
	for list in [by_head.get(text.substr(0, 2), []), by_tail.get(text.substr(text.length() - 2), []), loose]:
		for i in list:
			if tried.has(i):
				continue
			tried[i] = true
			var m: RegExMatch = pats[i][0].search(text)
			if m != null:
				return _fill(pats[i][1], m)
	return _by_parts(text)

## Texts glued together in code ("Tracker  ·  25 lodge points  ·  Beastbreaker at 40",
## "Sword Fighting 10", "> Tasks"): each piece is translated on its own.
func _by_parts(text: String) -> String:
	for sep in ["\n", "  ·  ", " · ", "   ", " — ", "; ", ", "]:
		if text.contains(sep):
			var parts := text.split(sep)
			var changed := false
			for k in parts.size():
				var tr := lookup(parts[k]) if parts[k].length() >= 2 else parts[k]
				if tr != parts[k]:
					parts[k] = tr
					changed = true
			return sep.join(parts) if changed else text
	var m := _edges.search(text)
	if m != null:
		var core := m.get_string(2)
		var tr := lookup(core) if core != text else core
		if tr != core:
			return m.get_string(1) + tr + m.get_string(3)
	m = _num_tail.search(text)
	if m != null:
		var tr := lookup(m.get_string(1))
		if tr != m.get_string(1):
			return tr + m.get_string(2)
	return text

static var _edges := RegEx.create_from_string("^([\\s>*•\\-+(]*)(.*?[A-Za-z].*?)([\\s:.!?*)✓<]*)$")
static var _num_tail := RegEx.create_from_string("^(.*[A-Za-z].*?)(\\s+[\\d,.%/:+x-]+)$")

func _fill(pt: String, m: RegExMatch) -> String:
	var out := ""
	var pos := 0
	var n := 0
	for s in _spec.search_all(pt):
		out += pt.substr(pos, s.get_start() - pos)
		pos = s.get_end()
		if s.get_string(3) == "%":
			out += "%"
			continue
		n += 1
		var idx := n
		if s.get_string(1) != "":
			idx = int(s.get_string(1).trim_suffix("$"))
		var v := m.get_string(idx) if idx <= m.get_group_count() else ""
		out += lookup(v) if _word.search(v) else v          # a value may be a text of its own ("a PC")
	return out + pt.substr(pos)
