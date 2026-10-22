extends "res://tests/e2e/ui_tickets_e2e.gd"
## UI audit captures (skill game-ui-polish): the real PC client on a scratch server, the HUD in
## a few places and every main window opened one at a time, each saved as a screenshot (only the
## game's own pixels). Nothing here changes the game.
##   hud      the HUD in town, in a hunt and in a dungeon
##   windows  each window from WINDOWS, alone over the map
##   topbars  Menu > Interface switches the PC top HP / mana strip on and back off
##   context  screens that need a place: NPC talk, the shop, the banker, the item card, the market
##   newbie   a brand-new character's first minute (run with --register on a new account)
##   signs    the level signposts at Hollowmere's east and south gates, read in the client
##   help_a   (with help_b, together) asks in the Help channel from the town; help_b hears it in the Greenwood

const WINDOWS := ["menu", "inventory", "backpack", "character", "spellbook", "quests", "tracker", "analyzer", "party",
	"bestiary", "bosstiary", "hunt", "daily", "pass", "pets", "achievements", "guild", "friends", "ticket", "cash",
	"outfit", "worldmap", "codex", "interface", "sound", "lootfilter", "whatsnew"]
const PLACES := [["town", 40, 33, "cidade"], ["greenwood", 30, 30, "floresta"], ["orc_fortress", 30, 40, "fortaleza"]]

func run() -> void:
	var phase := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--e2e-phase="):
			phase = a.get_slice("=", 1)
	match phase:
		"hud": await _hud()
		"windows": await _windows()
		"topbars": await _topbars()
		"context": await _context()
		"newbie": await _newbie()
		"signs": await _signs()
		"help_a": await _help_a()
		"help_b": await _help_b()
		_: check("known phase", false, phase)

func _close_all() -> void:
	var hud = gc.hud
	for id in hud.windows.keys():
		if is_instance_valid(hud.windows[id]):
			hud.close_window(hud.windows[id])
	await frames(6)

func _hud() -> void:
	await gm("/level 40")
	for s in PLACES:
		var ok := await travel(int(s[1]), int(s[2]), str(s[0]))
		check("travel " + str(s[0]), ok)
		await sleep(1.5)
		await _close_all()                           # the start-up prompts (HUD choice, daily chest)
		await _screen_shot("hud_" + str(s[3]))

func _windows() -> void:
	await gm("/level 40")
	await _close_all()
	await sleep(0.5)
	await _screen_shot("00_hud_limpo")
	var i := 1
	for id in WINDOWS:
		gc.hud.open_window(id)
		var opened: bool = await wait(func(): return gc.hud.windows.has(id), 4, "window " + id)
		check("opens " + id, opened)
		if opened:
			await sleep(0.8)                         # its data arrives from the server
			await _screen_shot("%02d_%s" % [i, id])
		await _close_all()
		i += 1

func _topbars() -> void:
	var hud = gc.hud
	check("the strip is off by default", not hud.top_bars.visible and hud.world_rect().position.y < 5.0, str(hud.world_rect()))
	hud.open_window("interface")
	await wait(func(): return hud.windows.has("interface"), 4, "interface")
	await frames(6)
	check("switch it on", await _click_node("TopBars"))
	check("the strip shows, the map moves down", await wait(func(): return hud.top_bars.visible and hud.world_rect().position.y > 20.0, 4, "on"), str(hud.world_rect()))
	await _close_all()
	await sleep(0.5)
	await _screen_shot("topbars_on")
	hud.open_window("interface")
	await wait(func(): return hud.windows.has("interface"), 4, "interface")
	await frames(6)
	check("switch it off", await _click_node("TopBars"))
	check("back off", await wait(func(): return not hud.top_bars.visible and hud.world_rect().position.y < 5.0, 4, "off"))
	await _close_all()
	await _screen_shot("topbars_off")

const NPCS := [["merchant", 30, 13, "brom"], ["captain", 36, 36, "capitao"], ["banker", 42, 31, "banqueiro"], ["blacksmith", 42, 13, "ferreiro"]]

func _context() -> void:
	await gm("/level 40")
	await _close_all()
	for n in NPCS:
		check("travel near " + str(n[0]), await travel(int(n[1]), int(n[2]), "town"))
		await sleep(0.6)
		if await talk(str(n[0])):
			await sleep(0.6)
			await _screen_shot("npc_" + str(n[3]))
			if str(n[0]) == "merchant" and find_button("Trade") != null:
				await _click_button("Trade")
				await sleep(0.8)
				await _screen_shot("npc_brom_loja")
			await close_npc()
		await _close_all()
	# the item card: hover a backpack item
	var hud = gc.hud
	hud.open_inventory()
	await wait(func(): return hud.windows.has("backpack"), 6, "backpack")
	await frames(10)
	var all: Array = []
	hud.windows["backpack"]._collect_slots(hud.windows["backpack"].body, all)
	var slot = null
	for c in all:
		if c.source == "inv" and not c.stack.is_empty():
			slot = c
			break
	check("an item to hover", slot != null)
	if slot:
		_move_mouse(slot.get_global_transform_with_canvas() * (slot.size / 2.0))
		await sleep(1.4)
		await _screen_shot("cartao_item")
	await _close_all()
	hud.open_window("market")
	if await wait(func(): return hud.windows.has("market"), 4, "market"):
		await sleep(1.0)
		await _screen_shot("mercado")
	await _close_all()

func _click_button(text: String) -> bool:
	var hold: Array = [null]
	if not await wait(func(): hold[0] = find_button(text); return hold[0] != null, 8, "button " + text):
		return false
	var b: Button = hold[0]
	await _click(b.get_global_transform_with_canvas() * (b.size / 2.0))
	await frames(6)
	return true

func _newbie() -> void:
	# a new character: what the first screens show, without touching anything
	await sleep(1.0)
	await _screen_shot("novato_00_entrada")
	say("WINDOWS %s" % str(gc.hud.windows.keys()))
	await sleep(4.0)
	await _screen_shot("novato_01_5s")
	say("WINDOWS %s" % str(gc.hud.windows.keys()))
	await sleep(6.0)
	await _screen_shot("novato_02_11s")
	say("WINDOWS %s" % str(gc.hud.windows.keys()))
	var qs: Array = gc.state.quests.get("active", []) if gc.state.quests is Dictionary else []
	say("QUESTS %s" % str(qs.map(func(q): return str(q.get("id", "")))))
	gc.hud.open_window("quests")
	await sleep(1.0)
	await _screen_shot("novato_03_missoes")
	await _close_all()

func _signs() -> void:
	await _close_all()
	for sg in [[53, 20, 54, 19, "placa_leste"], [27, 35, 28, 36, "placa_sul"]]:
		check("travel near " + str(sg[4]), await travel(int(sg[0]), int(sg[1]), "town"))
		await sleep(0.8)
		await _screen_shot(str(sg[4]) + "_mundo")
		var got := await use(int(sg[2]), int(sg[3]))
		say("READ %s" % got)
		await sleep(0.8)
		await _screen_shot(str(sg[4]) + "_lida")
		await _close_all()

func _help_a() -> void:
	await sleep(4.0)                                 # the other client is in the world
	gc.hud.chat.channel = "help"
	gc.send({"t": Proto.C_CHAT, "ch": "help", "text": "alguem para a fortaleza orc?"})
	await sleep(1.0)
	await _screen_shot("ajuda_quem_pergunta")
	check("my own line shows in the Help channel", gc.state.chat_log.any(func(l): return str(l["ch"]) == "help"))

func _help_b() -> void:
	check("travel to the Greenwood", await travel(30, 30, "greenwood"))
	var ok := await wait(func(): return gc.state.chat_log.any(func(l): return str(l["ch"]) == "help" and str(l["from"]) != gc.state.me.get("name", "")), 20, "help line")
	check("a Help message from another map arrives", ok)
	await sleep(0.5)
	await _screen_shot("ajuda_quem_ouve")
