extends "res://tests/e2e/ui_tickets_e2e.gd"
## UI audit captures (skill game-ui-polish): the real PC client on a scratch server, the HUD in
## a few places and every main window opened one at a time, each saved as a screenshot (only the
## game's own pixels). Nothing here changes the game.
##   hud      the HUD in town, in a hunt and in a dungeon
##   windows  each window from WINDOWS, alone over the map
##   topbars  Menu > Interface switches the PC top HP / mana strip on and back off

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
