extends TestCase
## UI polish rounds 4-8 (docs/POLISH_BACKLOG.md, audit docs/ui_polish/2026-10-21_ui_audit.md):
## templates translated before their values go in, numbers grouped the Portuguese way, short key
## labels on bar slots, one tab look, NPC topics capitalised the Portuguese way.

func before_each() -> void:
	Lang.setup()
	Lang.set_language("pt_BR")

func after_each() -> void:
	Lang.set_language("en")

func test_a_template_is_translated_before_its_values() -> void:
	assert_eq(Lang.tf("Streak: %d days.", 3), "Sequência: 3 dias.")
	assert_eq(Lang.tf("Streak: %d day.", 1), "Sequência: 1 dia.", "singular and plural are their own sentences")
	assert_eq(Lang.tf("%s at %d points", ["Trapper", 10]), "Trapper com 10 pontos", "a piece of a longer line")
	assert_eq(Lang.tf("area radius %d", 3), "área de raio 3")
	assert_eq(Lang.tf("Defeated %d times · loot +%d%%", [2, 10]), "Derrotado 2 vezes · espólio +10%")
	assert_eq(Lang.tf("No such template %d", 4), "No such template 4", "an unknown template is filled as it is")
	Lang.set_language("en")
	assert_eq(Lang.tf("Streak: %d days.", 3), "Streak: 3 days.", "English fills the template itself")

func test_numbers_are_grouped_by_language() -> void:
	assert_eq(UiKit.fmt_num(1500), "1.500")
	assert_eq(UiKit.fmt_num(917800), "917.800")
	assert_eq(UiKit.fmt_num(-1234567), "-1.234.567")
	assert_eq(UiKit.fmt_num(999), "999")
	Lang.set_language("en")
	assert_eq(UiKit.fmt_num(1500), "1,500", "English keeps the comma")

func test_bar_slot_keys_are_short() -> void:
	assert_eq(GameHud.short_key("Kp 5"), "Num5")
	assert_eq(GameHud.short_key("Space"), "Spc")
	assert_eq(GameHud.short_key("Shift+F1"), "S+F1")
	assert_eq(GameHud.short_key("F2"), "F2", "short names stay")

func test_a_tab_is_the_pressed_button_and_stays_chosen() -> void:
	var on := UiKit.tab("Tarefas", true, func(): pass)
	var off := UiKit.tab("Semanal", false, func(): pass)
	assert_true(on.toggle_mode and on.button_pressed, "the active tab is pressed")
	assert_false(off.button_pressed)
	assert_false(on.text.begins_with(">"), "no '> ' marker")
	on.button_pressed = false
	assert_true(on.button_pressed, "clicking the active tab again does not unpress it")
	on.free()
	off.free()

func test_npc_topics_capitalise_only_the_first_word() -> void:
	assert_eq(Lang.t("Warhorn"), "Trompa de guerra")

## Every player-facing data text (descriptions, NPC lines, quest texts) has its pt-BR entry, so a
## new item or quest cannot ship in English (UI audit 2026-10-22).
const DATA_FIELDS := ["description", "text", "greeting", "offer_text", "complete_text", "progress_text", "accept_text", "intro", "farewell", "how", "summary"]

func _texts(node, out: Array) -> void:
	if node is Dictionary:
		for k in node:
			if str(k).begins_with("_"):
				continue
			var v = node[k]
			if str(k) in DATA_FIELDS and v is String and v.length() > 12:
				out.append(v)
			_texts(v, out)
	elif node is Array:
		for v in node:
			_texts(v, out)

func test_every_data_text_has_a_translation() -> void:
	var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/i18n/pt_BR.json"))["strings"]
	var dir := DirAccess.open("res://resources/data")
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var texts: Array = []
		_texts(JSON.parse_string(FileAccess.get_file_as_string("res://resources/data/" + f)), texts)
		for t in texts:
			assert_true(cat.has(t), "%s: '%s' has a pt-BR entry" % [f, t.left(60)])
