class_name HintAnchors
extends RefCounted
## Where a tutorial hint or a first-time tip points (docs/ONBOARDING.md). An anchor id names
## a real HUD control or a spot on the map; `resolve` returns its rectangle in HUD (UI)
## coordinates for the layout in use, or an empty Rect2 when it is not on screen now.
##   joystick            the mobile joystick
##   btn:<name>          a mobile button (use, attack, loot, hp, mp, menu, bl, mode, stop)
##   slot:<action>       PC hotbar slot holding that action (attack, loot, potion_hp, ...)
##   menu:<window>       PC: the menu-grid button; mobile: MENU, then that entry in the Menu
##   win:<window>        an open window
##   wbtn:<window>:<text>  a button with that text in an open window (e.g. Equip)
##   item:<item id>      that item in an open inventory / backpack window
##   self, npc:<def>, monster:<def>, corpse    creatures and remains on the map
## "a|b" tries each alternative in order.

## Menu-window entries (mobile) by the window they open: the button text starts with it.
const MENU_LABELS := {"inventory": "Inventory", "character": "Character", "spellbook": "Spellbook",
	"quests": "Quests", "analyzer": "Hunt Analyzer", "party": "Party", "bestiary": "Bestiary", "codex": "Help"}
const WORLD_KINDS := ["self", "npc", "monster", "corpse"]

static func kind(id: String) -> String:
	return id.get_slice(":", 0)

static func is_world(id: String) -> bool:
	return kind(id) in WORLD_KINDS

## First alternative of `spec` that is on screen: {"id", "rect", "world"} or {}.
static func resolve(hud: GameHud, spec: String) -> Dictionary:
	for alt in spec.split("|"):
		var r := rect(hud, alt)
		if r.has_area():
			return {"id": alt, "rect": r, "world": is_world(alt)}
	return {}

static func rect(hud: GameHud, id: String) -> Rect2:
	var arg := id.get_slice(":", 1)
	match kind(id):
		"joystick":
			return _ctl(hud.joystick)
		"btn":
			var b = hud.get("btn_" + arg)
			return _ctl(b) if b is Control else Rect2()
		"slot":
			for i in mini(hud.slots.size(), hud.spell_btns.size()):
				var sl: Dictionary = hud.slots[i]
				if str(sl.get("t", "")) == "action" and str(sl.get("id", "")) == arg:
					return _ctl(hud.spell_btns[i])
			return Rect2()
		"menu":
			return _menu(hud, arg)
		"win":
			return _ctl(hud.windows.get(arg))
		"wbtn":
			var w2 = hud.windows.get(arg)
			if w2 is Control:
				for b in w2.find_children("*", "Button", true, false):
					if (b as Button).text == id.get_slice(":", 2):
						return _ctl(b)
			return Rect2()
		"item":
			for wid in ["backpack", "inventory"]:
				var w = hud.windows.get(wid)
				if w is Control and w.is_visible_in_tree():
					var r := _find_item(w, arg)
					if r.has_area():
						return r
			return Rect2()
		"self":
			return world_rect(hud, hud.state.player_id)
		"npc":
			var nd: Defs.NpcDefinition = GameData.get_instance().npcs.get(arg)
			return world_rect(hud, nearest(hud, "n", nd.name if nd else "")) if nd else Rect2()
		"monster":
			var md: Defs.MonsterDefinition = GameData.get_instance().monsters.get(arg)
			return world_rect(hud, nearest(hud, "m", md.name if md else "")) if md else Rect2()
		"corpse":
			return world_rect(hud, nearest(hud, "c", ""))
	return Rect2()

## A visible control's rectangle in HUD coordinates.
static func _ctl(c) -> Rect2:
	if not (c is Control) or not is_instance_valid(c) or not c.is_visible_in_tree():
		return Rect2()
	var r: Rect2 = c.get_global_rect()
	return r if r.size.x > 1 and r.size.y > 1 else Rect2()

static func _menu(hud: GameHud, win_id: String) -> Rect2:
	if hud.pc:
		if hud.menu_grid:
			for b in hud.menu_grid.get_children():
				if str(b.get_meta("window", "")) == win_id:
					return _ctl(b)
		return Rect2()
	var mw = hud.windows.get("menu")
	if mw is Control:
		var label := str(MENU_LABELS.get(win_id, "~"))
		for b in mw.find_children("*", "Button", true, false):
			if (b as Button).text.begins_with(label):
				return _ctl(b)
	return _ctl(hud.btn_menu)

static func _find_item(root: Node, item_id: String) -> Rect2:
	for c in root.find_children("*", "", true, false):
		if c is ItemSlot and str(c.stack.get("id", "")) == item_id:
			return _ctl(c)
	return Rect2()

## Nearest entity of kind `k` (and name, if given) to the player; 0 = none on this map.
static func nearest(hud: GameHud, k: String, name: String) -> int:
	var me := hud.state.my_tile()
	var best := 0
	var best_d := 1 << 20
	for e in hud.state.entities.values():
		if str(e.get("k", "")) != k or (name != "" and str(e.get("n", "")) != name):
			continue
		if k == "c" and bool(e.get("empty", false)):
			continue
		var d := GridUtil.dist(me, Vector2i(int(e["x"]), int(e["y"])))
		if d < best_d:
			best_d = d
			best = int(e["id"])
	return best

## Where an entity is drawn, in HUD coordinates (both layouts), or empty if unknown.
## The rect may lie outside the visible map: TutorialHud then points at it from the edge.
static func world_rect(hud: GameHud, entity_id: int) -> Rect2:
	var w = hud.gc.world if hud.gc else null
	if w == null or not is_instance_valid(w) or entity_id == 0:
		return Rect2()
	var v = w.views.get(entity_id)
	var wp: Vector2
	if v:
		wp = v.global_position + Vector2(0, -8)
	else:
		var e: Dictionary = hud.state.entities.get(entity_id, {})
		if e.is_empty():
			return Rect2()
		wp = Vector2(int(e["x"]) * 16 + 8, int(e["y"]) * 16 + 8)
	return tile_rect(hud, wp)

## A 16x16 world spot (centre `wp`, world pixels) as a HUD rectangle.
static func tile_rect(hud: GameHud, wp: Vector2) -> Rect2:
	var xf: Transform2D = hud.gc.world.get_viewport().get_canvas_transform()
	var z: float = hud.gc.map_zoom if hud.pc else 1.0
	var at: Vector2 = hud.world_rect().position + (xf * wp) * z if hud.pc else xf * wp
	var hs = hud.gc.get("hud_scale")      # mobile: the camera zooms out by the interface size
	var ks: float = float(hs) if (hs != null and not hud.pc) else 1.0
	var sz := Vector2(16, 16) * z / ks
	return Rect2(at - sz / 2, sz)
