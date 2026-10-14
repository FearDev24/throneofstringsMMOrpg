extends TestCase
## Languages (docs/LANGUAGES.md): the pt-BR catalog translates exact texts, finished format texts
## (server messages), glued pieces, and leaves official names and player text alone.

func before_each() -> void:
	Lang.setup()
	Lang.set_language("pt_BR")

func after_each() -> void:
	Lang.set_language("en")

func test_exact_and_through_godot() -> void:
	assert_eq(Lang.t("Inventory"), "Inventário")
	assert_eq(String(TranslationServer.translate("Inventory")), "Inventário", "Godot's own lookup (labels, buttons) uses it")
	var l := Label.new()
	l.text = "Backpack"
	assert_eq(l.atr(l.text), "Mochila", "a Label shows the Portuguese text")
	l.free()

func test_finished_server_messages_are_translated() -> void:
	assert_eq(Lang.t("Delivered 3 Wolf Pelt (5 / 8)."), "Entregue: 3 Wolf Pelt (5 / 8).")
	assert_eq(Lang.t("You need level 54 to use the Binding Rune."), "Você precisa de nível 54 para usar Binding Rune.")
	assert_eq(Lang.t("Adm Leo must wait 18 h 55 min before facing Unspooler again."),
		"Adm Leo precisa esperar 18 h 55 min para enfrentar Unspooler de novo.")
	assert_eq(Lang.t("Gold 76,255   Bank 3,500   Armor 1   Def 0"), "Ouro 76,255   Banco 3,500   Armadura 1   Def 0", "numbers with commas")
	assert_eq(Lang.t("Orc Chief enters a new phase: Call of the Horde!"), "Orc Chief entra em uma nova fase: Chamado da Horda!",
		"a boss's phase notice, with the phase name translated too (D-088)")

func test_positional_values_and_plurals() -> void:
	assert_eq(Lang.t("Killed 3 times · loot +10%"), "Derrotado 3 vez(es) · espólio +10%")

func test_glued_pieces_and_values_that_are_texts() -> void:
	assert_eq(Lang.t("> Tasks"), "> Tarefas", "decorations around a known text")
	assert_eq(Lang.t("Sword Fighting 10"), "Luta com espada 10", "a name followed by a number")
	assert_eq(Lang.t("Shared Experience has been enabled."), "A Experiência Compartilhada foi ligada.", "a value that is a text too")
	assert_eq(Lang.t("You seem to be playing on a PC. Switch to the PC HUD?"), "Parece que você está jogando em um PC. Trocar para a interface de PC?")

func test_names_and_player_text_stay() -> void:
	for s in ["Wolf", "Unspooler", "Hollowmere", "Binding Rune", "Brom", "Adm Leo", "lol vamos caçar", "Frayed Ruins"]:
		assert_eq(Lang.t(s), s, s + " is not translated")
	var gd := GameData.get_instance()
	var names := {}
	for d in gd.items.values(): names[d.name] = true
	for d in gd.monsters.values(): names[d.name] = true
	for d in gd.spells.values(): names[d.name] = true
	for d in gd.maps.values(): names[d.name] = true
	for k in Lang.inst.exact:
		if names.has(k):
			assert_eq(Lang.inst.exact[k], k, "official name %s keeps its name" % k)

func test_english_is_the_source() -> void:
	Lang.set_language("en")
	assert_eq(Lang.t("Inventory"), "Inventory")
	assert_eq(String(TranslationServer.translate("Inventory")), "Inventory")

func test_catalog_values_match_their_patterns() -> void:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(Lang.CATALOG))
	var spec := RegEx.create_from_string("%(\\d+\\$)?[-+0]*\\d*(\\.\\d+)?([sdfcxXo%])")
	for en in raw["strings"]:
		var pt: String = raw["strings"][en]
		assert_false(pt.strip_edges() == "" and en.strip_edges() != "", "%s has a translation" % en)
		var a := spec.search_all(en).filter(func(m): return m.get_string(3) != "%").size()
		var positional := spec.search_all(pt).any(func(m): return m.get_string(1) != "")
		if not positional:
			var b := spec.search_all(pt).filter(func(m): return m.get_string(3) != "%").size()
			assert_eq(a, b, "values in %s" % en)
