class_name GameHud
extends Control
## In-game HUD, laid out for landscape phones (keeps the screen center clear):
##  top-left vitals + party list, top-center target, top-right minimap/menu/battle list,
##  bottom-left joystick, bottom-center chat, bottom-right attack/skills/potions/loot/use.

var gc: Node
var state: ClientState
var vitals: HudWidgets.Vitals
var target_frame: HudWidgets.TargetFrame
var minimap: HudWidgets.Minimap
var cd_strip: HudWidgets.CooldownStrip       # group cooldowns beside the action bar (PC)
var preset_label: Label                      # "1/3": the action-bar preset (Ctrl+J or click)
## Announced restart (docs/RESTART.md): the countdown box at the corner of the map.
var restart_box: PanelContainer
var restart_label: Label
var restart_end_ms := 0
var restart_fx: HudWidgets.RestartFx
var restart_banner: PanelContainer
var restart_banner_sub: Label
var _banner_left := 0.0
var _banner_marks := {}
var training_bar: HudWidgets.TrainingBar
var battle_list: HudPanels.BattleList
var party_list: HudPanels.PartyList
var chat: HudPanels.ChatBox
var joystick: Fe4rJoystick
var btn_attack: TouchButton
var btn_stop: TouchButton
var btn_mode: TouchButton
var btn_hp: TouchButton
var btn_mp: TouchButton
var btn_loot: TouchButton
var btn_use: TouchButton
## Mobile "turn in place" (the PC's Shift + direction): while TURN is on, the joystick only
## turns the character (to aim a wave) and never walks. Tap TURN again to walk.
var btn_turn: TouchButton
var turn_mode := false
var btn_menu: TouchButton
var btn_bl: TouchButton
var spell_btns: Array = []
var spell_ids: Array = []          # spell id per bar slot ("" = not a spell)
## Hotkey bar: every slot is configured by the player (right-click a slot, or Menu > Hotkeys)
## and holds a spell, an item or an action. PC: 12 slots with rebindable keys; mobile: 6.
var slots: Array = []              # per slot: {"t": "spell" | "item" | "action" | "", "id": String}
var slot_keys: Array = []          # keycode per slot (0 = no key)
var capture_slot := -1             # the Hotkey window is waiting for a key for this slot
var edit_bar := false              # Menu > Hotkeys: the next slot tap opens its settings
var aim_rune := ""                 # a rune waiting for a tile click (docs/RUNES.md)
## PC action bar (L8, layout C): two rows of PC_ROW slots. The second row starts empty.
const PC_ROW := 12
const PC_SLOTS := 24
const ACTIONS := {
	"attack": ["Attack next monster", "icon_attack", Color(1, 0.35, 0.3)],
	"stop": ["Stop (clear target)", "icon_stop", Color(0.8, 0.3, 0.3)],
	"potion_hp": ["Best health potion", "icon_potion_hp", Color(0.86, 0.26, 0.26)],
	"potion_mp": ["Best mana potion", "icon_potion_mp", Color(0.32, 0.5, 0.95)],
	"loot": ["Quick loot", "icon_loot", Color(0.5, 1, 0.5)],
	"use": ["Use / talk / open", "icon_use", Color(0.6, 0.85, 1)],
	"mode": ["Chase / stand", "icon_chase", Color(0.95, 0.72, 0.3)],
}
const PC_DEFAULT_ACTIONS := ["potion_hp", "potion_mp", "loot", "use", "mode", "attack"]
const DEFAULT_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_F1, KEY_F2, KEY_F, KEY_R, KEY_X, KEY_SPACE,
	KEY_7, KEY_8, KEY_9, KEY_0, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_V]
## Keys that can't be bound (movement, chat, closing windows)
const RESERVED_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_Z, KEY_C, KEY_UP, KEY_DOWN,
	KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_TAB, KEY_KP_1, KEY_KP_2, KEY_KP_3,
	KEY_KP_4, KEY_KP_6, KEY_KP_7, KEY_KP_8, KEY_KP_9]
var _bar_sig := ""                 # name|voc|level the bar was built for
var _assign_spell := ""            # spell waiting for a slot tap (from the Spellbook)
const SPELL_SLOTS := 6
const SPELLBAR_CFG := "user://spellbar.cfg"
var windows := {}
var mission_tracking: MissionTracking
var world_drop: WorldDrop        # catches items dragged out of a window onto the map
## PC layout: the map sits in a clean frame; panels live around it (right sidebar with
## vitals, minimap, battle list and docked windows; bottom strip with chat and hotbar).
var pc := false
## Mobile interface options (Menu > Interface, docs/HUD.md), saved in the UI prefs [hud]: the
## parts the player hides. The interface size is applied by GameClient (set_hud_scale).
const HIDEABLE := ["chat", "battle", "minimap", "turn"]
var hidden_parts := {}
var side_bg: Panel
var bottom_bg: Panel
var dock_scroll: ScrollContainer
var dock: VBoxContainer
## second column on the left of the map when the screen is wide enough (two columns fit)
var side_bg_left: Panel
var dock_left_scroll: ScrollContainer
var dock_left: VBoxContainer
## L8, layout C (owner, 2026-10-29): a window column on each side of the map, the map centred
## between them. Docked windows are tabs of their column (one shown at a time); the right
## column also keeps the minimap, the vitals, an icon menu and the battle list in view.
const DOCK_LEFT := ["inventory", "analyzer", "quests", "tracker", "party", "character"]
const COL_MIN := 200.0
const DOCK_SIDES_KEY := "dock_sides_c"     # the layout-C column of each window (older layouts' choices are not reused)
var tabs_right: HFlowContainer
var tabs_left: HFlowContainer
var _active_tab := {}                      # "right" / "left" -> window id shown in that column
var top_bars: HudWidgets.TopBars
var menu_grid: GridContainer
var zoom_box: HBoxContainer
var drop_marker: ColorRect          # PC: where a dragged docked window will land
var name_overlay: HudWidgets.NameOverlay
const DOCKABLE := ["bestiary", "bosstiary", "tracker", "inventory", "backpack", "analyzer", "quests", "character", "party", "spellbook"]
var window_layer: Control
var debug_label: Label
var vignette: HudWidgets.DangerVignette
var fade: ColorRect
var toast: Label
var _toast_left := 0.0
var _cd_end := {}          # cooldown key -> ms (client clock)
var _kb_dir := 0
var _joy_dir := 0
var _sent_dir := 0
var _held: Array[int] = []
var _ctx: Dictionary = {}

func setup(p_gc: Node) -> void:
	gc = p_gc
	state = gc.state
	mission_tracking = MissionTracking.new(gc.UI_PREFS, str(state.me.get("name", "")))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_hud_prefs()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pc:
		side_bg = Panel.new(); side_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(side_bg)
		bottom_bg = Panel.new(); bottom_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bottom_bg)
		bottom_bg.add_theme_stylebox_override("panel", UiKit.box(Color("11121a"), Color("403b36"), 1, 0, 4))
	vignette = HudWidgets.DangerVignette.new(state); add_child(vignette)
	vitals = HudWidgets.Vitals.new(state); add_child(vitals)
	party_list = HudPanels.PartyList.new(state); add_child(party_list)
	party_list.member_tapped.connect(_on_member_tapped)
	target_frame = HudWidgets.TargetFrame.new(state); add_child(target_frame)
	training_bar = HudWidgets.TrainingBar.new(state); add_child(training_bar)
	minimap = HudWidgets.Minimap.new(state); add_child(minimap)
	minimap.world_map_requested.connect(func(): toggle_window("worldmap"))
	minimap.tile_clicked.connect(func(t: Vector2i):
		_pending = {}
		gc.send({"t": Proto.C_WALK_TO, "x": t.x, "y": t.y, "r": 0})
		notify("Walking to %d, %d." % [t.x, t.y]))
	battle_list = HudPanels.BattleList.new(state); add_child(battle_list)
	battle_list.entry_tapped.connect(_on_entity_chosen)
	chat = HudPanels.ChatBox.new(state); add_child(chat)
	chat.send_text.connect(func(ch, t):
		if _gm_reveal(t):
			return                         # the secret command never leaves this computer
		gc.send({"t": Proto.C_CHAT, "ch": ch, "text": t}))
	joystick = Fe4rJoystick.new(); add_child(joystick)
	joystick.dir_changed.connect(_on_joy)
	btn_menu = _tb("", 22, false, func(): toggle_window("menu"))
	btn_bl = _tb("", 22, false, func(): battle_list.visible = not battle_list.visible)
	btn_menu.icon = AssetRegistry.texture("ui", "icon_menu")
	btn_bl.icon = AssetRegistry.texture("ui", "icon_list")
	for b in [btn_menu, btn_bl]:
		b.custom_minimum_size = Vector2(24, 22)
		b.size = b.custom_minimum_size
	btn_attack = _tb("", 46, true, target_next)
	btn_attack.tint = Color(1, 0.35, 0.3)
	btn_attack.icon = AssetRegistry.texture("ui", "icon_attack")
	btn_stop = _tb("", 22, true, func(): gc.send({"t": Proto.C_TARGET, "id": 0}); gc.send({"t": Proto.C_FOLLOW, "id": 0}))
	btn_stop.icon = AssetRegistry.texture("ui", "icon_stop")
	btn_stop.tint = Color(0.8, 0.3, 0.3)
	btn_mode = _tb("CHASE", 26, true, _toggle_mode)
	btn_mode.icon = AssetRegistry.texture("ui", "icon_chase")
	btn_hp = _tb("", 26, true, func(): _potion("hp"))
	btn_hp.tint = UiKit.C_HP
	btn_hp.icon = AssetRegistry.texture("ui", "icon_potion_hp")
	btn_mp = _tb("", 26, true, func(): _potion("mp"))
	btn_mp.tint = UiKit.C_MP
	btn_mp.icon = AssetRegistry.texture("ui", "icon_potion_mp")
	btn_loot = _tb("", 26, true, func(): gc.send({"t": Proto.C_QUICK_LOOT}))
	btn_loot.tint = Color(0.5, 1, 0.5)
	btn_loot.icon = AssetRegistry.texture("ui", "icon_loot")
	btn_turn = _tb("TURN", 24, true, _toggle_turn)
	btn_turn.tint = Color(1.0, 0.82, 0.35)
	btn_use = _tb("USE", 26, true, _use_context)
	btn_use.tint = Color(0.6, 0.85, 1)
	btn_use.icon = AssetRegistry.texture("ui", "icon_use")
	_load_keys()
	for i in slot_count():
		var b := _tb("", 30, true, _cast.bind(i))
		b.tint = Color(0.75, 0.6, 1)
		b.alt_pressed.connect(open_hotkey.bind(i))
		b.long_press = 0.6                # phones: hold a slot to choose what it does
		spell_btns.append(b)
	cd_strip = HudWidgets.CooldownStrip.new()
	cd_strip.hud = self
	add_child(cd_strip)
	preset_label = UiKit.label("", 8, UiKit.C_ACCENT)
	preset_label.mouse_filter = Control.MOUSE_FILTER_STOP
	preset_label.tooltip_text = "Action bar preset (Ctrl+J)"
	preset_label.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: cycle_preset())
	add_child(preset_label)
	world_drop = WorldDrop.new()
	world_drop.hud = self
	world_drop.set_anchors_preset(Control.PRESET_FULL_RECT)
	world_drop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(world_drop)
	window_layer = Control.new()
	window_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	window_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window_layer)
	restart_box = PanelContainer.new()
	restart_box.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.03, 0.04, 0.9), Color(0.95, 0.35, 0.3), 2, 3, 5))
	restart_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	restart_box.visible = false
	restart_label = UiKit.label("", 12, Color(1, 0.85, 0.6))
	restart_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # set with Lang.t each frame
	restart_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	restart_label.add_theme_constant_override("outline_size", 2)
	restart_box.add_child(restart_label)
	add_child(restart_box)
	# the Weaver's threads at the screen edges and a banner at the top: never a window, never
	# in the way of the fight
	restart_fx = HudWidgets.RestartFx.new()
	restart_fx.visible = false
	add_child(restart_fx)
	restart_banner = PanelContainer.new()
	restart_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	restart_banner.add_theme_stylebox_override("panel", UiKit.box(Color(0.06, 0.04, 0.1, 0.82), Color(0.98, 0.8, 0.35), 1, 4, 6))
	var bv := VBoxContainer.new()
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	restart_banner.add_child(bv)
	var bt := UiKit.label("The Weaver is coming to stitch the world", 11, Color(0.98, 0.8, 0.35))
	bt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bt.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	bt.add_theme_constant_override("outline_size", 3)
	bv.add_child(bt)
	restart_banner_sub = UiKit.label("", 8, Color(0.93, 0.9, 0.97))
	restart_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	restart_banner_sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # set with Lang.t
	bv.add_child(restart_banner_sub)
	restart_banner.visible = false
	add_child(restart_banner)
	toast = UiKit.label("", 8, Color(1, 0.95, 0.8))
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	toast.add_theme_constant_override("outline_size", 3)
	# a long notice (an event) wraps to three lines instead of running off the screen (mobile audit 2026-11-09)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.max_lines_visible = 3
	add_child(toast)
	debug_label = UiKit.label("", 7, Color(0.7, 1, 0.7))
	debug_label.visible = false
	debug_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	debug_label.add_theme_constant_override("outline_size", 2)
	add_child(debug_label)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fade)
	state.changed.connect(_on_state_changed)
	state.notice.connect(func(t, k): notify(t, k))
	state.party_invite.connect(func(_id, n): notify("%s invited you to a party (Menu > Party)." % n); open_window("party"))
	state.died.connect(_on_died)
	state.offline_report.connect(_on_offline_report)
	if pc:
		joystick.visible = false
		top_bars = HudWidgets.TopBars.new(state)
		add_child(top_bars)
		menu_grid = GridContainer.new()
		menu_grid.columns = 4
		menu_grid.add_theme_constant_override("h_separation", 2)
		menu_grid.add_theme_constant_override("v_separation", 2)
		add_child(menu_grid)
		for e in [["Equip", "inventory"], ["Bag", "backpack"], ["Char", "character"], ["Spells", "spellbook"], ["Quests", "quests"],
				["Hunt", "analyzer"], ["Party", "party"], ["Battle", "!battle"], ["Beasts", "bestiary"], ["Keys", "!keys"], ["Menu", "menu"],
				["Help", "codex"], ["Bosses", "bosstiary"], ["Daily", "daily"], ["Pass", "pass"], ["Mail", "mail"], ["Pets", "pets"], ["Awards", "achievements"], ["Guild", "guild"], ["Friends", "friends"], ["Ideas", "ticket"], ["Store", "cash"], ["GM", "admin"]]:
			var id: String = e[1]
			# layout C: an icon bar (the name is the tooltip), so the narrow column keeps room
			var b := UiKit.button("", func():
				if id == "!battle":
					battle_list.visible = not battle_list.visible
				elif id == "!keys":
					begin_edit_bar()
				else:
					toggle_window(id), 24, 24)
			b.tooltip_text = e[0]
			b.icon = menu_icon(id)
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_constant_override("icon_max_width", 16)
			b.name = "Menu_" + id.trim_prefix("!")
			b.set_meta("window", id)          # tutorial hints find it (HintAnchors)
			menu_grid.add_child(b)
			if id == "admin":
				gm_btn = b
				b.visible = gc.state.gm_revealed
		btn_menu.visible = false
		btn_bl.visible = false
		zoom_box = HBoxContainer.new()
		zoom_box.add_theme_constant_override("separation", 2)
		var zl := UiKit.label("Map", 7, UiKit.C_MUTED)
		zoom_box.add_child(zl)
		zoom_box.add_child(UiKit.button("-", func(): gc.zoom_map(-1.0), 16, 16))
		zoom_box.add_child(UiKit.button("+", func(): gc.zoom_map(1.0), 16, 16))
		add_child(zoom_box)
		side_bg_left = Panel.new(); side_bg_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(side_bg_left); move_child(side_bg_left, 0)
		dock_scroll = ScrollContainer.new()
		dock_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(dock_scroll)
		dock = VBoxContainer.new()
		dock.add_theme_constant_override("separation", 3)
		dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dock_scroll.add_child(dock)
		dock_left_scroll = ScrollContainer.new()
		dock_left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(dock_left_scroll)
		dock_left = VBoxContainer.new()
		dock_left.add_theme_constant_override("separation", 3)
		dock_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dock_left_scroll.add_child(dock_left)
		tabs_right = _tab_strip()
		tabs_left = _tab_strip()
		# hotbar: square buttons with their keyboard key written on them
		# hotbar: 12 square slots with their key written on them; the fixed round action
		# buttons of the mobile layout are replaced by configurable slots
		for b in spell_btns:
			b.is_round = false
			b.custom_minimum_size = Vector2(38, 46)   # 32 px icons (2x art) and a key strip under them (art review item 16)
			b.size = b.custom_minimum_size
		for b in [btn_hp, btn_mp, btn_attack, btn_stop, btn_mode, btn_loot, btn_use, btn_turn]:
			b.visible = false
		move_child(world_drop, 0)
		chat.enable_tabs()
		chat.set_log_collapsed(bool(_read_hud_pref("compact_chat", false)))
		chat.compact_changed.connect(func(collapsed):
			_save_hud_pref("compact_chat", collapsed)
			_layout())
		drop_marker = ColorRect.new()
		drop_marker.color = UiKit.C_ACCENT
		drop_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drop_marker.visible = false
		drop_marker.z_index = 50
		add_child(drop_marker)
		name_overlay = HudWidgets.NameOverlay.new(gc)
		add_child(name_overlay)
		move_child(name_overlay, 1)
		# the battle list lives in the side column like any docked window
		remove_child(battle_list)
		dock.add_child(battle_list)
		# the Hunt Analyzer waits for the quest log: a newcomer starts without it (D-083)
		call_deferred("open_window", "backpack")
		call_deferred("open_window", "inventory")
		if is_inside_tree():
			get_tree().create_timer(3.0).timeout.connect(_first_quest_log)   # no log at all: as before
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	_refresh_spells()
	refresh_menu(false)                      # both layouts: the menu settles in silence at first
	_layout()
	call_deferred("_layout")
	if not mission_tracking.selected.is_empty():
		call_deferred("open_window", "tracker")

## The first quest log after entering decides the starting layout (D-083). A newcomer (its
## first story quest not handed in) follows the story in the tracker and, on PC, starts
## without the empty Hunt Analyzer and with the biggest map that still leaves a window
## column (only if this client never chose a map size). Everyone else gets the analyzer
## as before; saved tracking choices and map sizes are never touched.
var _layout_decided := false

func _first_quest_log() -> void:
	if _layout_decided or not is_inside_tree():
		return
	_layout_decided = true
	var newcomer := MissionTracking.is_newcomer(state)
	var zoom_pref = gc.get("map_zoom_pref")
	if pc and newcomer and zoom_pref != null and float(zoom_pref) <= 0.0 and float(gc.map_zoom_max) > 1.0:
		gc.zoom_map(float(gc.map_zoom_max) - float(gc.map_zoom) * float(get_tree().root.content_scale_factor))
	if pc and newcomer and windows.has("inventory"):
		# the column holds the tracker, the equipment and the backpack: the paperdoll starts
		# folded so the backpack (loot, potions) is in sight; "Equip" opens it (A16 review)
		(windows["inventory"] as GameWindow).set_collapsed(true)
		_layout()
	if pc and not newcomer:
		open_window("analyzer")
		var w: GameWindow = windows.get("analyzer")
		if w and w.get_parent() == dock:
			dock.move_child(w, dock.get_child_count() - 1)    # under the backpack, where it always was
	# a character that follows the story sees it from the start (even the tracker was closed)
	if mission_tracking.follow_story(state) or (mission_tracking.follows_story() and not mission_tracking.visible_entries(state).is_empty()):
		open_window("tracker")

## Later quest logs: a story quest that just began is tracked, and the tracker shown once
## for it (closing the tracker is respected until the next story quest).
func _follow_story() -> void:
	if mission_tracking.follow_story(state):
		open_window("tracker")

func set_mission_tracked(key: String, enabled: bool) -> void:
	mission_tracking.set_tracked(key, enabled)
	if enabled:
		open_window("tracker")
	for w in windows.values():
		w.on_state_changed("tracking")

func _read_hud_pref(key: String, fallback):
	var cfg := ConfigFile.new()
	cfg.load(gc.UI_PREFS)
	return cfg.get_value("hud", key, fallback)

func _tb(label: String, sz: int, is_round: bool, cb: Callable) -> TouchButton:
	var b := TouchButton.new(label, sz, is_round)
	b.pressed.connect(cb)
	add_child(b)
	return b

## PC geometry (virtual pixels): the map keeps a whole-number zoom and never stretches; the
## rest of the screen is split into window columns - one on the right, plus one on the left
## of the map when both fit - and the hotbar/chat strip under the map, which takes the
## leftover height.
func _geom() -> Dictionary:
	var vs := get_viewport_rect().size
	var k: float = gc.map_zoom if gc else 1.0
	var vw = gc.get("world_view_px") if gc else null       # test stand-ins may not have it
	var ms := (Vector2(vw if vw is Vector2i else Vector2i(640, 360)) * k).floor()
	var free := vs.x - ms.x - 16
	var left := floorf(free / 2) if free >= COL_MIN * 2 else 0.0      # layout C: both columns share the room
	var mx := floorf(3 + (left + 5 if left > 0 else 1.0))
	var rx := mx + ms.x + 5
	return {"map": Rect2(Vector2(mx, top_h() + 1), ms), "left": left, "rx": rx, "rw": vs.x - rx - 3}

## PC: the full-width HP / mana strip at the top of the screen repeats the vitals panel, so it is
## off by default (UI audit 2026-10-21, Menu > Interface turns it back on); the map and the
## columns start right under it, or at the top of the screen.
func top_h() -> float:
	return 21.0 if show_top_bars else 1.0

var show_top_bars := false

func set_top_bars(on: bool) -> void:
	show_top_bars = on
	_save_hud_pref("top_bars", on)
	if top_bars:
		top_bars.visible = on
	_layout()

## Width of each window column in layout C for a screen `w` virtual pixels wide, and the room
## both columns (and their margins) take beside the map. GameClient picks the map zoom with it.
static func col_w(w: float) -> float:
	return clampf(floorf(w * 0.17), 216.0, 330.0)

static func pc_reserve(w: float) -> int:
	return int(col_w(w) * 2 + 18)

## The map's frame in the PC layout (virtual pixels); the full screen on mobile.
func world_rect() -> Rect2:
	if pc:
		return _geom()["map"]
	return Rect2(Vector2.ZERO, view_size())

## The HUD's size in its coordinates (virtual pixels).
func view_size() -> Vector2:
	return get_viewport_rect().size

func _load_hud_prefs() -> void:
	var uc := ConfigFile.new()
	uc.load(gc.UI_PREFS)
	hidden_parts.clear()
	for id in HIDEABLE:
		if bool(uc.get_value("hud", "hide_" + id, false)):
			hidden_parts[id] = true
	show_top_bars = bool(uc.get_value("hud", "top_bars", false))
	if top_bars:
		top_bars.visible = show_top_bars

## Menu > Interface: what is shown (mobile; saved, applied at once).
func set_hidden(id: String, hide: bool) -> void:
	if hide:
		hidden_parts[id] = true
	else:
		hidden_parts.erase(id)
	_save_hud_pref("hide_" + id, hide)
	_layout()

func _save_hud_pref(key: String, value) -> void:
	var uc := ConfigFile.new()
	uc.load(gc.UI_PREFS)
	uc.set_value("hud", key, value)
	uc.save(gc.UI_PREFS)

## Which column a window docks in: the player's choice (saved), else the default sides.
func _dock_for(id: String) -> VBoxContainer:
	if float(_geom()["left"]) <= 0:
		return dock
	var side := str(_dock_side().get(id, "left" if id in DOCK_LEFT else "right"))
	return dock_left if side == "left" else dock

var _sides := {}
func _dock_side() -> Dictionary:
	if _sides.is_empty():
		var uc := ConfigFile.new()
		if uc.load(gc.UI_PREFS) == OK:
			_sides = uc.get_value("ui", DOCK_SIDES_KEY, {})
		if _sides.is_empty():
			_sides = {"_": true}
	return _sides

## Docked-window drag (PC): the column under the pointer (left/right of the map's middle)
## and the place among its windows; the battle list stays first in the right column.
func _dock_target(w: GameWindow, p: Vector2) -> Dictionary:
	var g := _geom()
	var d: VBoxContainer = dock
	if float(g["left"]) > 0 and p.x < (g["map"] as Rect2).get_center().x:
		d = dock_left
	var idx := d.get_child_count()
	for i in d.get_child_count():
		var c: Control = d.get_child(i)
		if c == w:
			continue
		if p.y < c.global_position.y + c.size.y * 0.5:
			idx = i
			break
	if d == dock and battle_list.get_parent() == dock and idx <= battle_list.get_index():
		idx = battle_list.get_index() + 1
	return {"dock": d, "index": idx}

func dock_drag_preview(w: GameWindow, p: Vector2) -> void:
	var t := _dock_target(w, p)
	var d: VBoxContainer = t["dock"]
	var sc: ScrollContainer = d.get_parent()
	var y: float
	var idx: int = t["index"]
	var others: Array = d.get_children().filter(func(c): return c != w)
	var at: int = mini(idx if d != w.get_parent() or idx <= w.get_index() else idx - 1, others.size())
	if at < others.size():
		y = (others[at] as Control).global_position.y - 2
	elif not others.is_empty():
		var last: Control = others[others.size() - 1]
		y = last.global_position.y + last.size.y + 1
	else:
		y = sc.global_position.y
	drop_marker.position = Vector2(sc.global_position.x, clampf(y, sc.global_position.y, sc.global_position.y + sc.size.y - 3))
	drop_marker.size = Vector2(sc.size.x - 10, 3)
	drop_marker.visible = true

func dock_drop(w: GameWindow, p: Vector2) -> void:
	drop_marker.visible = false
	var t := _dock_target(w, p)
	var d: VBoxContainer = t["dock"]
	var idx: int = t["index"]
	var from := w.get_parent()
	if from == d and w.get_index() < idx:
		idx -= 1
	from.remove_child(w)
	d.add_child(w)
	d.move_child(w, mini(idx, d.get_child_count() - 1))
	if float(_geom()["left"]) > 0 and from != d:
		_dock_side()[w.window_id] = "left" if d == dock_left else "right"
		var uc := ConfigFile.new()
		uc.load(gc.UI_PREFS)
		uc.set_value("ui", DOCK_SIDES_KEY, _sides)
		uc.save(gc.UI_PREFS)
	show_tab(w)
	if from != d:
		_retab(from)

## Title-bar "<>" of a docked window: move it to the other column and remember it.
func swap_column(w: GameWindow) -> void:
	if not pc or w.get_parent() not in [dock, dock_left] or float(_geom()["left"]) <= 0:
		return
	var to_left := w.get_parent() == dock
	_dock_side()[w.window_id] = "left" if to_left else "right"
	var uc := ConfigFile.new()
	uc.load(gc.UI_PREFS)
	uc.set_value("ui", DOCK_SIDES_KEY, _sides)
	uc.save(gc.UI_PREFS)
	var from := w.get_parent()
	from.remove_child(w)
	var d := dock_left if to_left else dock
	d.add_child(w)
	show_tab(w)
	_retab(from)

# ---- layout C: the column tabs ----------------------------------------------------------------
func _tab_strip() -> HFlowContainer:
	var t := HFlowContainer.new()
	t.add_theme_constant_override("h_separation", 2)
	t.add_theme_constant_override("v_separation", 2)
	t.visible = false
	return t

func _strip_for(d: VBoxContainer) -> HFlowContainer:
	return tabs_left if d == dock_left else tabs_right

## The windows of a column that are tabs (the battle list stays in view above them).
func _tabs_of(d: VBoxContainer) -> Array:
	return d.get_children().filter(func(c): return c is GameWindow and c != battle_list and not c.is_queued_for_deletion())

## Shows `w` in its column and hides the column's other tabs.
func show_tab(w: GameWindow) -> void:
	var d := w.get_parent() as VBoxContainer
	if d == null or not (d in [dock, dock_left]):
		return
	_active_tab["left" if d == dock_left else "right"] = w.window_id
	if w.is_collapsed():
		w.set_collapsed(false)
	_retab(d)
	(d.get_parent() as ScrollContainer).scroll_vertical = 0

## Rebuilds a column's tab strip and shows only its active tab.
func _retab(d: Node) -> void:
	if not (d is VBoxContainer) or not (d in [dock, dock_left]):
		return
	var strip := _strip_for(d)
	var side := "left" if d == dock_left else "right"
	var tabs := _tabs_of(d)
	var active := str(_active_tab.get(side, ""))
	if not tabs.any(func(c): return c.window_id == active):
		active = tabs[0].window_id if not tabs.is_empty() else ""
		_active_tab[side] = active
	if strip.get_parent() != d:
		if strip.get_parent():
			strip.get_parent().remove_child(strip)
		d.add_child(strip)
	d.move_child(strip, battle_list.get_index() + 1 if d == dock and battle_list.get_parent() == dock else 0)
	for c in strip.get_children():
		strip.remove_child(c)
		c.queue_free()
	for w in tabs:
		w.visible = w.window_id == active
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = w.visible
		b.focus_mode = Control.FOCUS_NONE
		b.text = _tab_name(w)
		b.icon = menu_icon(w.window_id)
		b.add_theme_constant_override("icon_max_width", 16)     # 16 px art at 1x: never a blurry 12 px
		b.add_theme_font_size_override("font_size", UiKit.tsz(7))
		b.custom_minimum_size = Vector2(0, 18)
		b.name = "Tab_" + w.window_id
		b.tooltip_text = w.title_label.text if w.title_label else ""
		var ww: GameWindow = w
		b.pressed.connect(func(): show_tab(ww))
		strip.add_child(b)
	strip.visible = not tabs.is_empty()
	call_deferred("_layout")

## The short name on a column tab (the menu's names; the window title otherwise).
const TAB_NAMES := {"inventory": "Equip", "backpack": "Bag", "character": "Char", "spellbook": "Spells", "quests": "Quests",
	"analyzer": "Hunt", "party": "Party", "bestiary": "Beasts", "bosstiary": "Bosses", "tracker": "Tracker"}
func _tab_name(w: GameWindow) -> String:
	return str(TAB_NAMES.get(w.window_id, w.title_label.text if w.title_label else w.window_id))

## Width of a window docked in a PC side column (virtual pixels).
func _dock_width(d: VBoxContainer = null) -> float:
	var g := _geom()
	return (float(g["left"]) if d == dock_left else float(g["rw"]) - 2) - 14

func _fit_dock(d: VBoxContainer, width: float) -> void:
	# shrink the windows first, or the scroll container stays clamped to their old width
	for w in d.get_children():
		if w.custom_minimum_size.x != width:
			w.custom_minimum_size.x = width
			if w.has_method("refresh") and w != battle_list:
				w.refresh()   # text wraps to the window width at build time
	d.custom_minimum_size.x = 0
	d.reset_size()

func _layout_pc() -> void:
	battle_list.max_bottom = 0.0                 # PC: docked, no USE button to keep clear
	# Tibia-like: HP/mana bars on top, the map (whole-number zoom, never stretched), window
	# columns at its sides, the hotbar and chat under it. Every area is a filled panel.
	var vs := get_viewport_rect().size
	var W := vs.x
	var H := vs.y
	var g := _geom()
	var wr: Rect2 = g["map"]
	var left: float = g["left"]
	top_bars.position = Vector2(2, 1)
	top_bars.size = Vector2(W - 4, 19)
	top_bars.visible = show_top_bars
	var t := top_h()
	# windows move between columns when the left one appears / disappears
	var moved := false
	for w in dock.get_children() + dock_left.get_children():
		if w is GameWindow and w != battle_list and w.get_parent() != _dock_for(w.window_id):
			w.get_parent().remove_child(w)
			_dock_for(w.window_id).add_child(w)
			moved = true
	if moved:
		_retab(dock)
		_retab(dock_left)
	side_bg_left.visible = left > 0
	dock_left_scroll.visible = left > 0
	if left > 0:
		side_bg_left.position = Vector2(1, t); side_bg_left.size = Vector2(left + 6, H - t - 1)
		_fit_dock(dock_left, left - 14)
		dock_left_scroll.position = Vector2(4, t + 4)
		dock_left_scroll.size = Vector2(left, H - t - 8)
	var sx: float = float(g["rx"]) + 2
	var sw: float = float(g["rw"]) - 2
	side_bg.position = Vector2(sx - 3, t); side_bg.size = Vector2(sw + 6, H - t - 1)
	var by := wr.end.y + 4
	bottom_bg.position = Vector2(wr.position.x - 3, by - 1); bottom_bg.size = Vector2(wr.size.x + 6, H - by)
	# right column (layout C): the minimap across the top, the vitals with the group cooldowns
	# beside them, the target, the icon menu, then the battle list and the column's tabs
	minimap.set_base_zoom(2.0)
	minimap.custom_minimum_size = Vector2(sw - 2, clampf(roundf((sw - 2) * 0.58), 100.0, 170.0))
	minimap.size = minimap.custom_minimum_size
	minimap.position = Vector2(sx + 1, t + 4)
	vitals.fit(sw - 2 - cd_strip.size.x - 6)          # as wide as the column allows, beside the cooldowns
	vitals.position = Vector2(sx + 1, minimap.position.y + minimap.size.y + 4)
	cd_strip.visible = sw - vitals.size.x - 6 >= cd_strip.size.x
	cd_strip.position = Vector2(sx + sw - cd_strip.size.x - 2, vitals.position.y + 2)
	target_frame.position = Vector2(sx + 1, vitals.position.y + maxf(vitals.size.y, 56.0) + 2)
	var gy := target_frame.position.y + target_frame.size.y + 4
	menu_grid.position = Vector2(sx + 1, gy)
	var gap := float(menu_grid.get_theme_constant("h_separation"))
	# as many icons per row as fit, spread evenly over the rows (no icon alone on the last row)
	var fit := clampi(int(floor((sw - 2 + gap) / (24.0 + gap))), 4, 14)
	var shown := menu_grid.get_children().filter(func(b): return b.visible).size()
	var rows := maxi(1, ceili(float(shown) / fit))
	menu_grid.columns = clampi(ceili(float(shown) / rows), 1, fit)
	menu_grid.size = Vector2(sw - 2, 24)
	menu_grid.custom_minimum_size.x = sw - 2
	var dy := gy + maxf(24.0, menu_grid.get_combined_minimum_size().y) + 4.0
	_fit_dock(dock, sw - 14)
	dock_scroll.position = Vector2(sx + 1, dy)
	dock_scroll.size = Vector2(sw - 2, maxf(40.0, H - dy - 4))
	# over the map: only transient feedback
	party_list.position = wr.position + Vector2(4, 4)
	training_bar.position = Vector2(wr.get_center().x - 70, wr.position.y + 4)
	toast.position = Vector2(wr.get_center().x - 150, wr.position.y + 28)
	toast.custom_minimum_size.x = 300
	toast.size = Vector2(300, 12)
	vignette.position = wr.position
	vignette.size = wr.size
	debug_label.position = wr.position + Vector2(wr.size.x / 2 - 60, 50)
	world_drop.position = wr.position
	world_drop.size = wr.size
	name_overlay.position = wr.position
	name_overlay.size = wr.size
	# under the map (layout C): the two-row action bar on the left (keys written on the slots,
	# the preset beside it, the map zoom under it) and the chat on its right; on a narrow map the
	# chat goes under the bar
	var slot := 41.0
	var row := spell_btns
	var bar_w := PC_ROW * slot - 3
	var bx := wr.position.x + 6
	var row_h := (row[0] as Control).size.y + 3
	for i in row.size():
		row[i].position = Vector2(bx + (i % PC_ROW) * slot, by + 5 + floori(float(i) / PC_ROW) * row_h)
	preset_label.visible = true
	preset_label.text = "%d/%d" % [bar_preset(), PRESETS]
	preset_label.position = Vector2(bx + bar_w + 4, by + 18)
	zoom_box.reset_size()
	var bar_end := by + 5 + 2 * row_h
	var chat_x := bx + bar_w + 30
	var chat_w := wr.end.x - 9 - chat_x
	if chat_w >= 260:
		zoom_box.position = Vector2(bx, bar_end + 1)
		chat.log_label.custom_minimum_size = Vector2(chat_w, clampf(H - by - 66, 24.0, 120.0))
		chat.input.custom_minimum_size.x = 120
		chat.custom_minimum_size.x = chat_w
		chat.reset_size()
		chat.position = Vector2(chat_x, by + 3)
	else:
		var cy: float = bar_end + 4
		zoom_box.position = Vector2(wr.end.x - zoom_box.size.x - 9, cy + 1)
		chat.log_label.custom_minimum_size = Vector2(wr.size.x - 18, clampf(H - cy - 65, 24.0, 92.0))
		chat.input.custom_minimum_size.x = 120
		chat.custom_minimum_size.x = wr.size.x - 18
		chat.reset_size()
		chat.position = Vector2(wr.position.x + 9, cy)
	for w in windows.values():
		if not (w.get_parent() in [dock, dock_left]):
			_center(w)

func _layout() -> void:
	if pc:
		_layout_pc()
		return
	chat.visible = not hidden_parts.has("chat")
	minimap.visible = not hidden_parts.has("minimap")
	cd_strip.visible = false                     # phones: the slots show the cooldowns
	preset_label.visible = false                 # phones: presets from the hotkey window
	btn_turn.visible = not hidden_parts.has("turn")
	btn_bl.visible = not hidden_parts.has("battle")
	if hidden_parts.has("battle"):
		battle_list.visible = false
	var vs := view_size()
	var W := vs.x
	var H := vs.y
	vitals.position = Vector2(4, 4)
	party_list.position = Vector2(4, 62)
	target_frame.position = Vector2(W / 2 - 62, 4)
	training_bar.position = Vector2(W / 2 - 70, 28)
	# between the vitals and the minimap / battle list, so it is never under them
	var tw := clampf(W - 240.0, 200.0, 360.0)
	toast.custom_minimum_size.x = tw
	toast.size = Vector2(tw, 12)
	toast.position = Vector2(roundf(W / 2 - tw / 2), 48)
	minimap.position = Vector2(W - 76, 4)
	btn_menu.position = Vector2(W - 102, 4)
	btn_bl.position = Vector2(W - 102, 30)
	battle_list.position = Vector2(W - 116, 62)
	joystick.position = Vector2(6, H - joystick.custom_minimum_size.y - 6)
	btn_turn.position = Vector2(joystick.position.x + joystick.custom_minimum_size.x - 20, joystick.position.y - 20)
	var chat_w := clampf(W - joystick.custom_minimum_size.x - 12 - 200, 160, 260)   # ends before the potions
	chat.log_label.custom_minimum_size.x = chat_w
	chat.input.custom_minimum_size.x = chat_w - 70
	chat.reset_size()
	chat.position = Vector2(joystick.custom_minimum_size.x + 12, H - chat.size.y - 3)
	# action cluster (bottom-right)
	btn_attack.position = Vector2(W - 52, H - 52)
	btn_stop.position = Vector2(W - 26, H - 76)
	btn_mode.position = Vector2(W - 84, H - 30)
	var sp := [Vector2(W - 86, H - 64), Vector2(W - 78, H - 98), Vector2(W - 44, H - 108), Vector2(W - 118, H - 50),
		Vector2(W - 112, H - 120), Vector2(W - 146, H - 96)]
	for i in SPELL_SLOTS:
		spell_btns[i].position = sp[i]
	btn_hp.position = Vector2(W - 180, H - 30)       # the two potions side by side, whole on the screen
	btn_mp.position = Vector2(W - 150, H - 30)
	btn_loot.position = Vector2(W - 150, H - 62)
	btn_use.position = Vector2(W - 28, H - 138)
	battle_list.max_bottom = btn_use.position.y - 4.0
	debug_label.position = Vector2(W / 2 - 60, 60)
	for w in windows.values():
		_center(w)

func _center(w: Control) -> void:
	w.reset_size()
	var vs := view_size()
	if pc:
		var wr := world_rect()
		w.position = (wr.position + (wr.size - w.size) / 2).round()
		w.position.y = maxf(wr.position.y, w.position.y)
		return
	if w is GameWindow and w.user_moved:
		w.position = w.position.clamp(Vector2.ZERO, (vs - w.size).max(Vector2.ZERO))
		return
	w.position = ((vs - w.size) / 2).round().max(Vector2.ZERO)    # never above the screen (D-080)
	if w is GameWindow and w.dock == "left":
		w.position.x = 4
	elif w is GameWindow and w.dock == "right":
		w.position.x = vs.x - w.size.x - 4
	if w is GameWindow and w.window_id == "tracker":
		w.position.y = minf(68.0, maxf(2.0, vs.y - w.size.y - 4))
		# phone (D-083): the tracker ends above the joystick and its TURN button, so walking
		# stays possible with it open (its list scrolls); a size the player set is kept
		var limit := btn_turn.position.y - 4.0
		w.min_height = 60.0
		if not pc and not w._user_sized and w.position.y + w.size.y > limit and limit - w.position.y >= 60.0:
			w._set_window_size(Vector2(w.size.x, limit - w.position.y))
	w.position.y = maxf(2.0, w.position.y)

# ---- windows ---------------------------------------------------------------------
## Equipment + backpack (PC: two docked windows; mobile: the combined window). The I key
## toggles both.
func open_inventory() -> void:
	open_window("inventory")
	if pc:
		open_window("backpack")

func toggle_inventory() -> void:
	if windows.has("inventory") or windows.has("backpack"):
		for id in ["inventory", "backpack"]:
			if windows.has(id): close_window(windows[id])
	else:
		open_inventory()

func open_window(id: String, arg = null) -> void:
	if id == "hunt" and windows.has(id) and arg != null:
		windows[id].npc_id = int(arg)            # opened again from a Huntmaster: actions allowed
	if windows.has(id):
		windows[id].refresh()
		return
	var w: GameWindow
	match id:
		"menu": w = Windows.MenuWindow.new(gc)
		"inventory": w = Windows.InventoryWindow.new(gc, "eq" if pc else "both")
		"backpack": w = Windows.InventoryWindow.new(gc, "bag")
		"character": w = Windows.CharacterWindow.new(gc)
		"quests": w = Windows.QuestWindow.new(gc)
		"analyzer": w = Windows.AnalyzerWindow.new(gc)
		"npc": w = Windows.NpcWindow.new(gc)
		"corpse": w = Windows.CorpseWindow.new(gc)
		"storage": w = Windows.StorageWindow.new(gc)
		"party": w = Windows.PartyWindow.new(gc)
		"training": w = Windows.TrainingWindow.new(gc, int(arg))
		"offline": w = Windows.OfflineTrainingWindow.new(gc, int(arg))
		"player_actions": w = Windows.PlayerActionsWindow.new(gc, arg)
		"spellbook": w = Windows.SpellbookWindow.new(gc)
		"hud_choice": w = Windows.HudChoiceWindow.new(gc, str(arg))
		"hotkey": w = Windows.HotkeyWindow.new(gc, int(arg))
		"tracker": w = Windows.QuestTrackerWindow.new(gc)
		"bestiary": w = Windows.BestiaryWindow.new(gc)
		"bosstiary": w = BosstiaryWindow.new(gc)
		"forge": w = ForgeWindow.new(gc)
		"market": w = MarketWindow.new(gc)
		"hunt": w = HuntWindow.new(gc, int(arg) if arg != null else 0)
		"daily": w = DailyWindow.new(gc)
		"pass": w = PassWindow.new(gc)
		"mail": w = MailWindow.new(gc)
		"lfg": w = LfgWindow.new(gc)
		"pets": w = PetsWindow.new(gc)
		"ticket": w = TicketWindow.new(gc)
		"cash": w = CashShopWindow.new(gc)
		"friends": w = FriendsWindow.new(gc)
		"lootfilter": w = LootFilterWindow.new(gc)
		"whatsnew": w = WhatsNewWindow.new(gc)
		"ad_break": w = CashShopWindow.AdBreakWindow.new(gc, state.ad)
		"outfit": w = OutfitWindow.new(gc)
		"achievements": w = AchievementsWindow.new(gc)
		"guild": w = GuildWindow.new(gc)
		"worldmap": w = WorldMapWindow.new(gc)
		"trade": w = TradeWindow.new(gc)
		"codex": w = CodexWindow.new(gc)
		"sound": w = SoundWindow.new(gc)
		"interface": w = Windows.InterfaceWindow.new(gc)
		"admin": w = AdminWindow.new(gc) if gc.state.is_admin else GmAuthWindow.new(gc)
		_: return
	if id != "menu" and windows.has("menu"):
		close_window(windows["menu"])
	windows[id] = w
	if pc and id in DOCKABLE:
		# PC: docked into the sidebar column (like the classic client's side panels)
		var d := _dock_for(id)
		w.custom_minimum_size.x = _dock_width(d)
		w.refresh()
		d.add_child(w)
		w.set_docked()
		show_tab(w)                             # layout C: the new window is its column's tab
		return
	window_layer.add_child(w)
	_center(w)
	call_deferred("_center", w)

## The newcomer's menu (launch review 2026-10-22, suggestion 5): a level 1 character saw 21
## buttons, half of them useless for the first half hour. A button not listed here is always
## there (Party too: friends start together, and first-time tips point at it); the others
## appear when they become useful, with a short glow and a notice (the PC grid and the phone's
## Menu window alike):
##   0  = after the tutorial (done or skipped), or from level 3 for characters without one;
##   N  = from level N (the guild at 10; bosses, the pass and pets with the Orc Fortress, 20).
const MENU_UNLOCK := {"character": 0, "analyzer": 0, "!battle": 0, "!keys": 0, "daily": 0,
	"friends": 0, "achievements": 0, "guild": 10, "bosstiary": 20, "pass": 20, "pets": 20, "mail": 0}
## Names for the notice (the PC grid's labels; the phone has no grid to read them from).
const MENU_NAMES := {"character": "Char", "analyzer": "Hunt", "!battle": "Battle", "!keys": "Keys", "daily": "Daily",
	"friends": "Friends", "achievements": "Awards", "guild": "Guild", "bosstiary": "Bosses", "pass": "Pass", "pets": "Pets", "mail": "Mail"}
## The character's level and tutorial arrive just after the HUD is built: until this time the
## menu settles in silence, so a veteran logging in is not told about buttons it always had.
var _menu_quiet_until := 0
var _menu_open := {}                     # id -> true for the entries this character has now
var _store_lit := false                  # Ideas and Store wear the gold frame from the end of the tutorial

func menu_unlocked(id: String) -> bool:
	if not MENU_UNLOCK.has(id):
		return true
	if id == "mail":                          # the Mail (D-116) shows once the account has a message
		return not state.mail.get("messages", []).is_empty()
	var lvl := int(state.me.get("level", 1))
	var need := int(MENU_UNLOCK[id])
	if need > 0:
		return lvl >= need
	var tut: Dictionary = state.tutorial
	return lvl >= 3 or bool(tut.get("done", false)) or bool(tut.get("skipped", false))

## Shows the menu entries this character has reached. With `glow`, the ones that just appeared
## flash (PC) and one notice names them (the first build of the menu never glows).
func refresh_menu(glow := true) -> void:
	if not glow:
		_menu_quiet_until = Time.get_ticks_msec() + 4000
	elif Time.get_ticks_msec() < _menu_quiet_until or not state.me.has("level"):
		glow = false
	var fresh: Array = []
	for id in MENU_UNLOCK:
		var on := menu_unlocked(id)
		if on and not _menu_open.has(id) and glow:
			fresh.append(id)
		if on:
			_menu_open[id] = true
		else:
			_menu_open.erase(id)
	if not fresh.is_empty():                 # one notice for all of them, not one each
		state.notice.emit(Lang.tf("New in the menu: %s", [", ".join(fresh.map(func(i): return Lang.t(str(MENU_NAMES.get(i, i)))))]), "info")
	if menu_grid == null:
		return
	var changed := false
	for b in menu_grid.get_children():
		var id := str(b.get_meta("window", ""))
		if id == "" or id == "admin":
			continue
		var on := menu_unlocked(id)
		changed = changed or b.visible != on
		b.visible = on
		if fresh.has(id):
			var tw: Tween = (b as Control).create_tween()
			for i in 3:
				tw.tween_property(b, "modulate", Color(1.6, 1.35, 0.7), 0.25)
				tw.tween_property(b, "modulate", Color.WHITE, 0.35)
		# the gold frame of Ideas and Store waits for the end of the tutorial (A16 review: at
		# level 1 the Store was the loudest call on the screen)
		if (id == "ticket" or id == "cash") and not _store_lit and menu_unlocked("character"):
			TicketWindow.highlight(b)
	if menu_unlocked("character"):
		_store_lit = true
	if changed:
		call_deferred("_layout")         # the grid changed size (deferred: also during set-up)

## Icon of a menu button (PC grid and the Menu window): new art in assets/ui/menu_*
## (tools/art/menu_icons.py) and item / skill / HUD icons that already say the same thing.
const MENU_ICONS := {"character": "ui/menu_sheet", "inventory": "items/iron_helmet", "backpack": "ui/menu_bag", "spellbook": "ui/menu_spells",
	"quests": "items/sealed_orders", "analyzer": "ui/menu_hunt", "party": "ui/menu_party", "!battle": "ui/menu_battle",
	"bestiary": "ui/menu_beasts", "!keys": "ui/menu_keys", "menu": "ui/icon_menu", "codex": "ui/menu_help",
	"bosstiary": "ui/menu_bosses", "daily": "ui/menu_daily", "pass": "ui/menu_pass", "mail": "ui/menu_mail", "pets": "ui/menu_pets", "achievements": "ui/menu_awards", "guild": "ui/menu_guild",
	"ticket": "ui/menu_ideas", "cash": "ui/menu_shop", "friends": "ui/menu_friends", "admin": "items/rimeguard_shield",
	"tracker": "ui/menu_tracker"}

func menu_icon(id: String) -> Texture2D:
	var path := str(MENU_ICONS.get(id, ""))
	if path == "":
		return null
	var tex = load("res://assets/%s.png" % path)
	if tex is Texture2D and tex.get_width() > 16:  # a sheet: its first frame
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(0, 0, 16, 16)
		return at
	return tex

func toggle_window(id: String) -> void:
	if windows.has(id) and pc and not (windows[id] as Control).visible and (windows[id] as Control).get_parent() in [dock, dock_left]:
		show_tab(windows[id])                    # docked behind another tab: bring it to the front
	elif windows.has(id) and (windows[id] as GameWindow).is_collapsed():
		(windows[id] as GameWindow).set_collapsed(false)      # folded in the column: open it up
		_layout()
	elif windows.has(id):
		close_window(windows[id])
	else:
		open_window(id)

func close_window(w: GameWindow) -> void:
	for k in windows.keys():
		if windows[k] == w:
			windows.erase(k)
	if w.window_id == "storage":
		state.storage = {}
	if w.window_id == "corpse":
		state.corpse = {}
	if w.window_id == "market":
		state.market = {}
		state.market_item = {}
	if w.window_id == "forge":
		state.forge.erase("result")
	var from := w.get_parent()
	if pc and from in [dock, dock_left]:
		from.remove_child(w)                    # out of the column now: its next tab shows at once
		_retab(from)
	w.queue_free()

func close_all_windows() -> void:
	for w in windows.values().duplicate():
		close_window(w)

## Mobile: the loot button lights up and shows how many corpses with loot are in reach
## (quick loot takes them all at once), so the player sees there is something to pick up.
var _loot_acc := 0.0
func _loot_hint(delta: float) -> void:
	if pc or btn_loot == null:
		return
	_loot_acc += delta
	if _loot_acc < 0.25:
		return
	_loot_acc = 0.0
	var me := state.my_tile()
	var rng := GameData.get_instance().combat.quick_loot_range
	var n := 0
	for e in state.entities.values():
		if str(e.get("k", "")) == "c" and not bool(e.get("empty", true)) 				and GridUtil.dist(me, Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))) <= rng:
			n += 1
	var on := n > 0
	if btn_loot.active != on or btn_loot.badge != (str(n) if on else ""):
		btn_loot.active = on
		btn_loot.badge = str(n) if on else ""
		btn_loot.queue_redraw()

## The server announced (or cancelled) a restart: the banner and the Weaver's threads (no
## window: it must never cover the fight), then the countdown next to the map.
func _on_restart(m: Dictionary) -> void:
	var left := int(m.get("left", -1))
	if left < 0:
		restart_end_ms = 0
		restart_box.visible = false
		restart_fx.visible = false
		restart_banner.visible = false
		notify("The server restart was cancelled.")
		return
	var first := restart_end_ms == 0
	restart_end_ms = Time.get_ticks_msec() + left * 1000
	restart_box.visible = true
	restart_fx.visible = true
	# over every panel, bar and docked window (they are made after these layers)
	for layer in [restart_fx, restart_banner, restart_box]:
		move_child(layer, get_child_count() - 1)
	if first:
		_banner_marks.clear()
		for mark in [120, 60, 30, 10]:
			if left <= mark:
				_banner_marks[mark] = true          # already past: no reminder for it
		AudioService.ui("ui_error")
		_show_banner(left, 9.0)
	_tick_restart()

func _show_banner(left: int, seconds: float) -> void:
	restart_banner_sub.text = Lang.t("The world is saved in %s. Log out before then to keep all your progress." % ("%d:%02d" % [left / 60, left % 60]))
	_banner_left = seconds
	restart_banner.visible = true
	restart_fx.flare(seconds * 0.6)

func _tick_restart() -> void:
	var left := maxi(0, ceili((restart_end_ms - Time.get_ticks_msec()) / 1000.0))
	for mark in [120, 60, 30, 10]:
		if left <= mark and not _banner_marks.has(mark):
			_banner_marks[mark] = true
			_show_banner(left, 5.0)
	restart_fx.urgent = left <= 10
	restart_fx.hole = world_rect() if pc else Rect2()      # PC: weave around the map, never over it
	var what := "Server save in %s" if str(state.restart.get("reason", "")) == "server_save" else "Restart in %s"
	restart_label.text = Lang.t(what) % ("%d:%02d" % [left / 60, left % 60])
	restart_label.add_theme_color_override("font_color", Color(1, 0.4, 0.35) if left <= 30 else Color(1, 0.85, 0.6))
	restart_box.modulate.a = (0.55 + 0.45 * absf(sin(Time.get_ticks_msec() / 250.0))) if left <= 30 else 1.0
	restart_box.reset_size()
	var wr := world_rect()
	if pc:
		restart_box.position = Vector2(wr.end.x - restart_box.size.x - 4, wr.position.y + 4)
	else:
		restart_box.position = Vector2(btn_menu.position.x - restart_box.size.x - 4, 6)
	if restart_banner.visible:
		restart_banner.reset_size()
		restart_banner.position = Vector2(wr.position.x + (wr.size.x - restart_banner.size.x) / 2.0, wr.position.y + (36.0 if pc else 52.0))
		restart_banner.modulate.a = clampf(_banner_left, 0.0, 1.0)

## Death: the threads snap (DeathScreen) over the whole screen, above every window.
func _on_died(m: Dictionary) -> void:
	var d := DeathScreen.new(str(m.get("killer", "?")), int(m.get("xp_lost", 0)))
	add_child(d)
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _tutorial_running() -> bool:
	return not state.tutorial.is_empty() and not bool(state.tutorial.get("done", true)) and not bool(state.tutorial.get("skipped", false))

func _show_message(title: String, lines: Array) -> void:
	var w := Windows.MessageWindow.new(gc, title, lines, "msg_%d" % Time.get_ticks_msec())
	windows[w.window_id] = w
	window_layer.add_child(w)
	_center(w)
	call_deferred("_center", w)

## GM button, hidden for everyone (even the GM account) until the owner types the secret
## command in chat. Only its SHA-256 is in the client; the owner can change it in the GM panel
## (saved as a hash in the UI prefs). Typing it is never sent to the server or shown in chat,
## and for any other account nothing happens. The real protection is on the server
## (docs/SECURITY.md); this only keeps GM things out of players' sight.
const GM_REVEAL_DEFAULT := "91ccb194b575a3d9e0b765e84d89c8b52ed2db74a8d21e1da15e411f5d093135"
var gm_btn: Button

func gm_reveal_hash() -> String:
	var uc := ConfigFile.new()
	uc.load(gc.UI_PREFS)
	return str(uc.get_value("gm", "reveal", GM_REVEAL_DEFAULT))

func set_gm_reveal(command: String) -> void:
	var uc := ConfigFile.new()
	uc.load(gc.UI_PREFS)
	uc.set_value("gm", "reveal", command.strip_edges().to_lower().sha256_text())
	uc.save(gc.UI_PREFS)

func _gm_reveal(t: String) -> bool:
	if t.strip_edges().to_lower().sha256_text() != gm_reveal_hash():
		return false
	if gc.state.gm_capable:
		gc.state.gm_revealed = true
		if gm_btn:
			gm_btn.visible = true
			_layout()                        # the menu grid grew a row: move the panels below it
	return true

func notify(text: String, kind := "info") -> void:
	toast.text = text
	toast.reset_size()
	toast.add_theme_color_override("font_color", UiKit.C_BAD if kind == "error" else Color(1, 0.95, 0.8))
	_toast_left = 3.0 + text.length() / 40.0     # time to read a long notice

func toggle_debug() -> void:
	debug_label.visible = not debug_label.visible

func _on_offline_report(r: Dictionary) -> void:
	var lines: Array = []
	if r.has("training"):
		var t: Dictionary = r["training"]
		if t.get("too_short", false):
			lines.append("Offline training: you were away only %d min (minimum 10)." % int(t.get("elapsed_min", 0)))
		else:
			lines.append("Offline training (%s): %d minutes trained." % [str(t["skill"]).capitalize(), int(t.get("trained_min", 0))])
			for sid in t.get("levels", {}):
				lines.append("  %s: %d -> %d" % [str(sid).capitalize(), int(t["levels"][sid][0]), int(t["levels"][sid][1])])
			lines.append("  Progress to next level: %d%%" % int(t.get("pct", 0)))
		lines.append("Offline training left: %d:%02d" % [int(t.get("counter_left", 0)) / 60, int(t.get("counter_left", 0)) % 60])
	if r.has("stamina_gained"):
		lines.append("Stamina regenerated: %d min." % int(r["stamina_gained"]))
	if lines.is_empty():
		return
	if not r.has("training"):
		# only stamina: a line in the Server Log and a toast, no window to close
		for l in lines:
			state._add_chat({"ch": "system", "from": "", "text": "Welcome back. " + str(l)})
		notify("Welcome back. " + str(lines[0]))
		return
	_show_message("Welcome back", lines)

var _was_tutorial := false

func _on_state_changed(what: String) -> void:
	if what in ["self", "tutorial", "mail"]:
		refresh_menu()
	if what == "tutorial":
		# the tutorial just ended (finished or skipped): today's chest, held back during it, opens
		# now (first-hour review 2026-11-09: a newcomer never saw the 500-gold day 1)
		var running := _tutorial_running()
		if _was_tutorial and not running and bool(state.daily.get("can_claim", false)) and not windows.has("daily"):
			open_window("daily")
		_was_tutorial = running
	match what:
		"self":
			_refresh_spells()
			# a character the owner made GM for a while sees its GM button without the secret command
			if gm_btn and not gm_btn.visible and state.is_admin and state.gm_on("granted_until"):
				gm_btn.visible = true
				_layout()
			var cds: Dictionary = state.me.get("cooldowns", {})
			var now := Time.get_ticks_msec()
			_cd_end.clear()
			for k in cds:
				_cd_end[k] = now + int(cds[k])
			var fm := str(state.me.get("fight_mode", "chase"))
			btn_mode.text = fm.to_upper()
			btn_mode.icon = AssetRegistry.texture("ui", "icon_chase" if fm == "chase" else "icon_stand")
			btn_mode.active = str(state.me.get("fight_mode", "")) == "chase"
			btn_mode.queue_redraw()
		"npc":
			if not state.npc.is_empty():
				open_window("npc")
		"quests":
			if not _layout_decided:
				# after the backpack and equipment are docked (deferred at setup): the tracker
				# then sits on top of the column, in sight
				call_deferred("_first_quest_log")
			else:
				_follow_story()
		"corpse":
			if not state.corpse.is_empty():
				open_window("corpse")
		"read":
			# a sign, tablet or book: its paragraphs in a window that can be read again by using it
			var paras: Array = Array(str(state.reading.get("text", "")).split("\n\n"))
			for w0 in windows.values().duplicate():
				if w0 is Windows.MessageWindow and w0.window_id.begins_with("read_"):
					close_window(w0)                    # one sign at a time
			var rw := Windows.MessageWindow.new(gc, str(state.reading.get("title", "")), paras.map(func(t): return Lang.t(t)), "read_%d" % Time.get_ticks_msec())
			rw.close_when_far(state.my_tile())     # closes once the player walks away (D-084)
			windows[rw.window_id] = rw
			window_layer.add_child(rw)
			_center(rw)
			call_deferred("_center", rw)
		"storage":
			if not state.storage.is_empty() and not windows.has("market"):     # the market replaces the depot view
				open_window("storage")
		"forge":
			if not windows.has("forge"):
				open_window("forge")
		"restart":
			_on_restart(state.restart)
		"ad":
			if not state.ad.is_empty():
				if windows.has("ad_break"):
					close_window(windows["ad_break"])
				open_window("ad_break")
		"daily":
			# today's chest waits (sent at login): show it once
			# (not over a newcomer's first steps: the tutorial and Chapter I come first)
			if bool(state.daily.get("can_claim", false)) and not windows.has("daily") and not _tutorial_running():
				open_window("daily")
		"map":
			if windows.has("npc"): close_window(windows["npc"])
			pass                          # the map opens behind the world's own pixel wipe (D-133)
		"trade":
			# lot L6: the trade window follows the server (opens on an invite, closes when it ends)
			if not state.trade.is_empty() and not windows.has("trade"):
				open_window("trade")
			elif state.trade.is_empty() and windows.has("trade"):
				close_window(windows["trade"])
		"inv":
			btn_hp.badge = str(state.item_count("health_potion") + state.item_count("strong_health_potion"))
			btn_mp.badge = str(state.item_count("mana_potion") + state.item_count("strong_mana_potion"))
			btn_hp.queue_redraw()
			btn_mp.queue_redraw()
	for w in windows.values():
		w.on_state_changed(what)

# ---- spell bar ----------------------------------------------------------------------
## The bar is a client preference saved per character (12 entries; mobile shows the first
## 6). Without a saved layout: the best spells for the level, then potions and actions.
func slot_count() -> int:
	return PC_SLOTS if pc else SPELL_SLOTS

func _refresh_spells(force := false) -> void:
	var voc: Defs.VocationDefinition = GameData.get_instance().vocations.get(str(state.me.get("voc", "")))
	var sig := "%s|%s|%d" % [_bar_key(), state.me.get("voc", ""), int(state.me.get("level", 1))]
	if sig == _bar_sig and not force:
		return
	_bar_sig = sig
	var full := _full_bar(voc)
	slots = full.slice(0, slot_count())
	spell_ids = []
	for sl in slots:
		spell_ids.append(sl["id"] if sl["t"] == "spell" else "")
	_draw_slots(voc != null)

## All 12 entries: the saved layout (old spell-only bars are converted) or the defaults.
func _full_bar(voc: Defs.VocationDefinition) -> Array:
	var out: Array = []
	var saved := _load_bar()
	if saved.is_empty():
		var sp: Array = default_bar(voc, int(state.me.get("level", 1))) if voc else []
		for i in SPELL_SLOTS:
			out.append({"t": "spell", "id": sp[i]} if i < sp.size() and str(sp[i]) != "" else {"t": "", "id": ""})
		for a2 in PC_DEFAULT_ACTIONS:
			out.append({"t": "action", "id": a2})
	else:
		for v in saved:
			out.append(_norm_slot(v))
		if saved[0] is String:              # old spell-only bar: keep the default actions
			while out.size() < SPELL_SLOTS: out.append({"t": "", "id": ""})
			for a2 in PC_DEFAULT_ACTIONS: out.append({"t": "action", "id": a2})
	while out.size() < PC_SLOTS:
		out.append({"t": "", "id": ""})
	if saved.size() < PC_SLOTS and voc:
		_suggest_second_row(out, voc)
	for i in out.size():
		var e: Dictionary = out[i]
		var bad: bool = (e["t"] == "spell" and (voc == null or not (voc.spells.has(e["id"]) or state.my_spells().has(e["id"])))) \
			or (e["t"] == "item" and GameData.get_instance().item(e["id"]) == null) \
			or (e["t"] == "action" and not ACTIONS.has(e["id"]))
		if bad:
			out[i] = {"t": "", "id": ""}
	return out.slice(0, PC_SLOTS)

static func _norm_slot(v) -> Dictionary:
	if v is Dictionary:
		return {"t": str(v.get("t", "")), "id": str(v.get("id", ""))}
	var sid := str(v) if v != null else ""
	return {"t": "spell" if sid != "" else "", "id": sid}

func _draw_slots(show := true) -> void:
	for i in slots.size():
		var b: TouchButton = spell_btns[i]
		var sl: Dictionary = slots[i]
		b.visible = show
		b.empty = false
		b.badge = ""
		b.active = false
		b.text = ""
		match sl["t"]:
			"spell":
				b.icon = AssetRegistry.texture("skills", sl["id"])
				b.tint = Color(0.75, 0.6, 1)
			"item":
				var d := GameData.get_instance().item(sl["id"])
				b.icon = AssetRegistry.texture("items", d.icon if d and d.icon != "" else sl["id"])
				b.tint = Color(0.9, 0.8, 0.5)
			"action":
				var ad: Array = ACTIONS[sl["id"]]
				b.icon = AssetRegistry.texture("ui", ad[1])
				b.tint = ad[2]
			_:
				b.icon = null
				b.tint = Color(0.45, 0.45, 0.5)
				b.empty = true
				b.text = "+"
		if pc:
			b.text = short_key(slot_key_name(i)) if slot_keys[i] != 0 else ("+" if b.empty else "")
			# an empty second-row slot reads as room to fill, not as a missing thing
			b.modulate.a = 0.45 if b.empty and i >= PC_ROW else 1.0
		b.tooltip_text = _slot_tooltip(i)
		b.queue_redraw()

## Hover text of a bar slot: what it does, its cost and its key.
func _slot_tooltip(i: int) -> String:
	var sl: Dictionary = slots[i]
	var key := "  [%s]" % slot_key_name(i) if pc and slot_keys[i] != 0 else ""
	match sl["t"]:
		"spell":
			var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(sl["id"])
			if sd:
				return "%s%s
%d mana, cooldown %ss, level %d" % [sd.name, key, sd.mana, str(sd.cooldown_ms / 1000.0), sd.level_req]
		"item":
			return slot_desc(i).trim_prefix("Item: ") + key
		"action":
			return str(ACTIONS[sl["id"]][0]) + key
	return "Empty slot%s
Right-click to set it up." % key

## "Spell: Spark", "Item: Health Potion", "Action: Quick loot" or "Empty".
func slot_desc(i: int) -> String:
	if i >= slots.size():
		return "Empty"
	var sl: Dictionary = slots[i]
	match sl["t"]:
		"spell":
			var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(sl["id"])
			return "Spell: %s" % (sd.name if sd else sl["id"])
		"item":
			var d := GameData.get_instance().item(sl["id"])
			return "Item: %s" % (d.name if d else sl["id"])
		"action":
			return "Action: %s" % ACTIONS[sl["id"]][0]
	return "Empty"

## Put `v` in slot `i` (if the same entry is on another slot, the two swap) and save.
func set_slot(i: int, v: Dictionary) -> void:
	var voc: Defs.VocationDefinition = GameData.get_instance().vocations.get(str(state.me.get("voc", "")))
	var full := _full_bar(voc)
	if v["t"] != "":
		for j in full.size():
			if j != i and full[j]["t"] == v["t"] and full[j]["id"] == v["id"]:
				full[j] = full[i]
	full[i] = v
	_save_bar(full)

## PC (launch review 2026-11-04): a bar never saved with two rows gets its second row filled
## with the spells of the level that are not on the first one (conjures last), newest first.
## Changing any slot saves all 24, and from then on the row is the player's.
func _suggest_second_row(out: Array, voc: Defs.VocationDefinition) -> void:
	var gd := GameData.get_instance()
	var level := int(state.me.get("level", 1))
	var used := {}
	for e in out:
		if e["t"] == "spell":
			used[e["id"]] = true
	var plain: Array = []
	var conj: Array = []
	for sid in voc.spells:
		var sd: Defs.SpellDefinition = gd.spells[sid]
		if sd.level_req <= level and not used.has(sid):
			(conj if sd.type == "conjure" else plain).push_front(sid)
	var i := PC_ROW
	for sid in plain + conj:
		while i < PC_SLOTS and out[i]["t"] != "":
			i += 1
		if i >= PC_SLOTS:
			break
		out[i] = {"t": "spell", "id": sid}

## Best kit for a level: newest attacks, newest heals, newest support.
static func default_bar(voc: Defs.VocationDefinition, level: int) -> Array:
	var gd := GameData.get_instance()
	var heals: Array = []
	var attacks: Array = []
	var support: Array = []
	for sid in voc.spells:
		var s: Defs.SpellDefinition = gd.spells[sid]
		if s.level_req > level or s.type == "conjure":
			continue
		if s.group == "heal": heals.push_front(sid)
		elif s.group == "attack": attacks.push_front(sid)
		else: support.push_front(sid)
	var out: Array = []
	out.append_array(attacks.slice(0, 3))
	out.append_array(heals.slice(0, 2))
	out.append_array(support.slice(0, 1))
	for rest in [attacks.slice(3), heals.slice(2), support.slice(1)]:
		for sid in rest:
			if out.size() < SPELL_SLOTS: out.append(sid)
	return out.slice(0, SPELL_SLOTS)

## Lot L3: opens the chat with "@Name " typed, ready for a private message.
func start_private_message(name: String) -> void:
	if name == "":
		return
	if hidden_parts.has("chat") or not chat.visible:
		chat.visible = true
	chat.input.text = "@%s " % name
	chat.input.grab_focus()
	chat.input.caret_column = chat.input.text.length()

func _bar_key() -> String:
	var k := str(state.me.get("name", "")).to_lower()
	var pr := bar_preset()
	return k if pr <= 1 else "%s:p%d" % [k, pr]      # preset 1 keeps the saved bar as it was

## Action-bar presets (lot L4): which of the PRESETS layouts is in use, saved per character
## next to the bars. Preset 1 is the bar every character already had.
const PRESETS := 3
func bar_preset() -> int:
	var cf := ConfigFile.new()
	cf.load(SPELLBAR_CFG)
	return clampi(int(cf.get_value("preset", str(state.me.get("name", "")).to_lower(), 1)), 1, PRESETS)

func cycle_preset() -> void:
	set_preset(bar_preset() % PRESETS + 1)

func set_preset(nxt: int) -> void:
	nxt = clampi(nxt, 1, PRESETS)
	var cf := ConfigFile.new()
	cf.load(SPELLBAR_CFG)
	cf.set_value("preset", str(state.me.get("name", "")).to_lower(), nxt)
	cf.save(SPELLBAR_CFG)
	if preset_label:
		preset_label.text = "%d/%d" % [nxt, PRESETS]
	_refresh_spells(true)
	if windows.has("hotkey"):
		windows["hotkey"].refresh()
	notify("Action bar preset %d of %d." % [nxt, PRESETS])

func _load_bar() -> Array:
	var cf := ConfigFile.new()
	if cf.load(SPELLBAR_CFG) != OK:
		return []
	for sec in ["hotbar", "bars"]:
		if cf.has_section_key(sec, _bar_key()):
			var v = cf.get_value(sec, _bar_key(), [])
			if v is Array and not v.is_empty():
				return v
	return []

func _save_bar(full) -> void:
	var cf := ConfigFile.new()
	cf.load(SPELLBAR_CFG)
	for sec in ["hotbar", "bars"]:
		if cf.has_section_key(sec, _bar_key()): cf.erase_section_key(sec, _bar_key())
	if full != null:
		cf.set_value("hotbar", _bar_key(), full)
	cf.save(SPELLBAR_CFG)
	_refresh_spells(true)
	if windows.has("hotkey"):
		windows["hotkey"].refresh()

## Spellbook "SET": the next tap on a bar slot receives this spell.
func begin_assign(spell_id: String) -> void:
	_assign_spell = spell_id
	var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(spell_id)
	notify("Tap a spell slot to place %s." % (sd.name if sd else spell_id))

func reset_bar() -> void:
	_save_bar(null)
	notify("Hotkey bar reset to the recommended layout.")

# ---- hotkey keys (global, saved in the UI prefs) ---------------------------------------
func _load_keys() -> void:
	var uc := ConfigFile.new()
	uc.load(gc.UI_PREFS)
	var k = uc.get_value("ui", "hotkeys", [])
	slot_keys = []
	for i in PC_SLOTS:
		slot_keys.append(int(k[i]) if k is Array and i < k.size() else 0)
	for i in PC_SLOTS:                      # new slots (the second row) get their default key if it is free
		if not (k is Array and i < k.size()) and not slot_keys.has(int(DEFAULT_KEYS[i])):
			slot_keys[i] = int(DEFAULT_KEYS[i])

func set_slot_key(i: int, key: int) -> void:
	for j in slot_keys.size():
		if slot_keys[j] == key:
			slot_keys[j] = 0                # a key belongs to one slot only
	slot_keys[i] = key
	var uc := ConfigFile.new()
	uc.load(gc.UI_PREFS)
	uc.set_value("ui", "hotkeys", slot_keys)
	uc.save(gc.UI_PREFS)
	_draw_slots()
	if windows.has("hotkey"):
		windows["hotkey"].refresh()

func slot_key_name(i: int) -> String:
	return OS.get_keycode_string(slot_keys[i]) if i < slot_keys.size() and slot_keys[i] != 0 else "none"

## The key as written ON a bar slot (UI audit 2026-10-21): short enough for a 34 px slot
## ("Kp 5" -> "Num5", "Space" -> "Spc"); tooltips and the hotkey window keep the full name.
static func short_key(full: String) -> String:
	var s := full
	for pair in [["Kp ", "Num"], ["Space", "Spc"], ["Escape", "Esc"], ["Backspace", "Bksp"], ["Enter", "Ent"],
			["Shift+", "S+"], ["Ctrl+", "C+"], ["Alt+", "A+"], ["PageUp", "PgUp"], ["PageDown", "PgDn"], ["Delete", "Del"], ["Insert", "Ins"]]:
		s = s.replace(pair[0], pair[1])
	return s

func open_hotkey(i: int) -> void:
	if windows.has("hotkey"):
		close_window(windows["hotkey"])
	capture_slot = -1
	open_window("hotkey", i)

## Menu > Hotkeys: the next slot tap opens its settings (mobile has no right click).
func begin_edit_bar() -> void:
	edit_bar = true
	notify("Tap a hotkey slot to set it up.")

# ---- using a slot ----------------------------------------------------------------------
func _cast(i: int) -> void:
	if i >= slots.size():
		return
	if edit_bar:
		edit_bar = false
		open_hotkey(i)
		return
	if _assign_spell != "":
		set_slot(i, {"t": "spell", "id": _assign_spell})
		_assign_spell = ""
		return
	var sl: Dictionary = slots[i]
	match sl["t"]:
		"spell": _cast_spell(sl["id"])
		"item": _use_item(sl["id"])
		"action": _action(sl["id"])
		_: open_hotkey(i)

func _cast_spell(spell_id: String) -> void:
	var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(spell_id)
	if sd == null:
		return
	var target := 0
	if sd.needs_enemy_target():
		target = state.target_id
		if target == 0:
			target_next()
			target = state.target_id
	elif sd.type == "target_heal":
		target = state.friendly_target_id
	gc.send({"t": Proto.C_CAST, "spell": sd.id, "target": target})

func _use_item(id: String) -> void:
	var d := GameData.get_instance().item(id)
	if d and d.rune != "":
		use_rune(id)
		return
	if state.item_count(id) <= 0:
		notify("No %s left." % (d.name if d else id), "error")
		return
	gc.send({"t": Proto.C_USE_ITEM, "item": id})

## Throws a rune: attack runes and the Binding Rune fly to the current target; without one
## (and always for walls, barriers and growths) the next click on the map picks the tile.
func use_rune(id: String) -> void:
	var it := GameData.get_instance().item(id)
	if it == null or it.rune == "":
		return
	if state.item_count(id) <= 0:
		notify("No %s left." % it.name, "error")
		return
	var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(it.rune)
	var at_target: bool = sd != null and sd.type in ["circle", "cross", "bomb", "paralyze"]
	if at_target and state.target_id != 0 and state.entities.has(state.target_id):
		gc.send({"t": Proto.C_USE_RUNE, "item": id, "target": state.target_id})
		return
	aim_rune = id
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	notify("Click where to throw the %s (Esc cancels)." % it.name)

func _end_aim() -> void:
	aim_rune = ""
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func _action(id: String) -> void:
	match id:
		"attack": target_next()
		"stop":
			gc.send({"t": Proto.C_TARGET, "id": 0})
			gc.send({"t": Proto.C_FOLLOW, "id": 0})
		"potion_hp": _potion("hp")
		"potion_mp": _potion("mp")
		"loot": gc.send({"t": Proto.C_QUICK_LOOT})
		"use": _use_context()
		"mode": _toggle_mode()

func _potion(kind: String) -> void:
	var lvl := int(state.me.get("level", 1))
	var ids := ["strong_health_potion", "health_potion"] if kind == "hp" else ["strong_mana_potion", "mana_potion"]
	for id in ids:
		var d := GameData.get_instance().item(id)
		if state.item_count(id) > 0 and lvl >= d.level_req:
			gc.send({"t": Proto.C_USE_ITEM, "item": id})
			return
	notify("No %s potions." % ("health" if kind == "hp" else "mana"), "error")

func _on_joy(d: int) -> void:
	if turn_mode:
		if d >= 1 and d <= 4:              # straight directions only, like the PC shortcut
			gc.send({"t": Proto.C_TURN, "d": d})
		return
	_joy_dir = d
	_push_dir()

func _toggle_turn() -> void:
	turn_mode = not turn_mode
	btn_turn.active = turn_mode
	btn_turn.queue_redraw()
	if turn_mode and _joy_dir != 0:        # stop walking at once
		_joy_dir = 0
		_push_dir()
	notify("Turn: move the stick to face a side (tap TURN again to walk)." if turn_mode else "Walking.")

func _toggle_mode() -> void:
	var m := "stand" if str(state.me.get("fight_mode", "chase")) == "chase" else "chase"
	gc.send({"t": Proto.C_FIGHT_MODE, "mode": m})

func _monsters_by_distance() -> Array:
	var me := state.my_tile()
	var list: Array = []
	for e in state.entities.values():
		if str(e.get("k", "")) == "m":
			var d := GridUtil.dist(me, Vector2i(int(e["x"]), int(e["y"])))
			if d <= 10:
				list.append([d, int(e["id"])])
	list.sort_custom(func(a, b): return a[0] < b[0])
	return list

## Target nearest monster, or cycle to the next one.
func target_next() -> void:
	var list := _monsters_by_distance()
	if list.is_empty():
		notify("No monsters nearby.")
		return
	var idx := -1
	for i in list.size():
		if list[i][1] == state.target_id:
			idx = i
	var pick: int = list[(idx + 1) % list.size()][1]
	gc.send({"t": Proto.C_TARGET, "id": pick})

func target_prev() -> void:
	var list := _monsters_by_distance()
	if list.is_empty():
		return
	var idx := 0
	for i in list.size():
		if list[i][1] == state.target_id:
			idx = i
	gc.send({"t": Proto.C_TARGET, "id": list[(idx - 1 + list.size()) % list.size()][1]})

func _on_entity_chosen(id: int) -> void:
	var e: Dictionary = state.entities.get(id, {})
	if e.is_empty():
		return
	_interact(e)

func _on_member_tapped(m: Dictionary) -> void:
	var id := int(m.get("id", 0))
	if id != 0 and state.entities.has(id):
		open_window("player_actions", state.entities[id])
	else:
		open_window("party")

var _pending: Dictionary = {}     # entity we are walking to before interacting

func _reach(k: String) -> int:
	return 3 if k == "n" else 1

func on_tile_tapped(t: Vector2i) -> void:
	if aim_rune != "":
		gc.send({"t": Proto.C_USE_RUNE, "item": aim_rune, "x": t.x, "y": t.y})
		_end_aim()
		return
	if Input.is_key_pressed(KEY_SHIFT):
		look_at_tile(t)
		return
	# the tapped tile itself first, then its neighbours (sprites are tiny): tapping remains
	# next to a monster opens the remains instead of attacking the neighbour
	var best: EntityView = null
	for tol in [0, 1]:
		var views: Array = gc.world.entities_near(t, tol)
		for pri in ["m", "n", "o", "c", "p"]:
			for v in views:
				if v.kind == pri and v.id != state.player_id:
					best = v
					break
			if best:
				break
		if best:
			break
	if best:
		_interact(best.data)
	else:
		_pending = {}
		gc.send({"t": Proto.C_WALK_TO, "x": t.x, "y": t.y, "r": 0})

## "Look": describes what is on a tile in the Server Log (Shift+click or right-click).
func look_at_tile(t: Vector2i) -> void:
	var text := ""
	var views: Array = gc.world.entities_near(t, 0)
	var e: Dictionary = {}
	for pri in ["m", "p", "n", "f", "c", "o"]:
		for v in views:
			if v.kind == pri:
				e = v.data
				break
		if not e.is_empty():
			break
	var n := str(e.get("n", ""))
	match str(e.get("k", "")):
		"m":
			text = "You see %s%s%s. It has %d%% of its health." % ["" if bool(e.get("boss", false)) else "a ", "furious " if bool(e.get("fury", false)) else "", n, int(e.get("hp", 100))]
		"p":
			var ttl := str(e.get("ttl", ""))
			text = "You see yourself." if int(e["id"]) == state.player_id else "You see %s." % n
			if ttl != "":
				text = text.trim_suffix(".") + " (%s)." % ttl          # hunter rank (D-058)
			if str(e.get("gld", "")) != "":
				text = text.trim_suffix(".") + ", member of %s." % str(e["gld"])     # guild (D-066)
		"n":
			text = "You see %s." % n
		"c":
			text = "You see a %s. %s" % [n.to_lower(), "It is empty." if bool(e.get("empty", true)) else "It still holds loot."]
		"f":
			text = "You see %s %s." % ["an" if n.to_lower()[0] in "aeiou" else "a", n.to_lower() + ("" if bool(e.get("bar", false)) else " field")]
		"o":
			text = "You see %s." % {"depot": "a depot chest (drag items onto it to store them)",
				"training_dummy": "a training dummy", "training_statue": "a training statue",
				"sign": n + " (use it to read)", "altar": n + " (use it to make an offering)",
				"mechanism": n + " (use it to sound it)", "seal": n, "gate": n, "portal": n,
				"gather": n + " (use it to gather)", "brew": n + " (use it to prepare a remedy)",
				"valve": n + " (use it to turn it)", "gauge": n + " (use it to read the water level)",
				"forge": "the Weaver's Anvil (item tiers: fusion, transfer, soul threads)"}.get(str(e.get("obj", "")), n.to_lower())
		_:
			var md: Defs.MapDefinition = GameData.get_instance().maps.get(state.map_id)
			if md:
				var td := GameData.get_instance().tile_for_symbol(md.char_at(t))
				if td:
					text = "You see %s%s." % [td.id.replace("_", " "), "" if td.walkable else " (blocked)"]
	if text != "":
		state._add_chat({"ch": "system", "from": "", "text": text})
		notify(text)

func _interact(e: Dictionary) -> void:
	var k := str(e.get("k", ""))
	if k in ["n", "o", "c"]:
		var tile := Vector2i(int(e["x"]), int(e["y"]))
		if GridUtil.dist(state.my_tile(), tile) > _reach(k):
			_pending = e
			gc.send({"t": Proto.C_WALK_TO, "x": tile.x, "y": tile.y, "r": _reach(k)})
			return
	_pending = {}
	_do_interact(e)

func _do_interact(e: Dictionary) -> void:
	var id := int(e["id"])
	match str(e.get("k", "")):
		"m":
			gc.send({"t": Proto.C_TARGET, "id": id})
		"n":
			gc.send({"t": Proto.C_NPC_TALK, "npc": id, "topic": ""})
		"c":
			gc.send({"t": Proto.C_CORPSE_OPEN, "id": id})
		"o":
			match str(e.get("obj", "")):
				"depot": gc.send({"t": Proto.C_STORAGE_OPEN, "obj": id})
				"training_dummy": open_window("training", id)
				"training_statue": open_window("offline", id)
				"boss_lever": gc.send({"t": Proto.C_BOSS_LEVER, "obj": id})
				"forge": gc.send({"t": Proto.C_FORGE_OPEN, "obj": id})
				"sign", "altar", "mechanism", "seal", "gate", "portal", "gather", "brew", "valve", "gauge":
					gc.send({"t": Proto.C_OBJECT_USE, "obj": id})       # dungeon objects (D-084; the Sanctum's D-089)
		"p":
			if id != state.player_id:
				open_window("player_actions", e)

## Contextual USE button: nearest interactable (NPC ≤3 tiles, objects/corpses ≤1).
func _find_context() -> Dictionary:
	var me := state.my_tile()
	var best := {}
	var best_d := 99
	for e in state.entities.values():
		var k := str(e.get("k", ""))
		var d := GridUtil.dist(me, Vector2i(int(e["x"]), int(e["y"])))
		var limit := 3 if k == "n" else 1
		if k in ["n", "o", "c"] and d <= limit and d < best_d:
			if k == "c" and e.get("empty", false):
				continue
			best = e
			best_d = d
	return best

func _use_context() -> void:
	if _ctx.is_empty():
		notify("Nothing to use here.")
		return
	_interact(_ctx)

# ---- per-frame ------------------------------------------------------------------------
var _acc := 0.0
func _badge(b: TouchButton, t: String) -> void:
	if b.badge != t:
		b.badge = t
		b.queue_redraw()

func _process(delta: float) -> void:
	_acc += delta
	_loot_hint(delta)
	if restart_end_ms > 0:
		if _banner_left > 0.0:
			_banner_left -= delta
			if _banner_left <= 0.0:
				restart_banner.visible = false
		_tick_restart()
	# The map only accepts drops while an item is being dragged (never steals taps).
	var dragging := get_viewport().gui_is_dragging()
	world_drop.mouse_filter = Control.MOUSE_FILTER_STOP if dragging else Control.MOUSE_FILTER_IGNORE
	if _toast_left > 0.0:
		_toast_left -= delta
		toast.modulate.a = clampf(_toast_left, 0.0, 1.0)
	var now := Time.get_ticks_msec()
	var pot_cd := float(maxi(0, int(_cd_end.get("potion", 0)) - now)) / 1000.0
	for i in slots.size():
		var b: TouchButton = spell_btns[i]
		var sl: Dictionary = slots[i]
		match sl["t"]:
			"spell":
				var sd: Defs.SpellDefinition = GameData.get_instance().spells[sl["id"]]
				var left := maxi(int(_cd_end.get(sd.id, 0)) - now, int(_cd_end.get("g:" + sd.group, 0)) - now)
				b.set_cooldown(float(maxi(0, left)) / maxf(1.0, float(sd.cooldown_ms)), maxi(0, left) / 1000.0)
				b.disabled = (int(state.me.get("mana", 0)) < sd.mana and not state.gm_on("god")) 					or (int(state.me.get("level", 1)) < sd.level_req and not state.gm_on("all"))
				if state.gm_on("nocd"):
					b.set_cooldown(0.0)
			"item":
				var n := state.item_count(sl["id"])
				_badge(b, str(n))
				b.disabled = n <= 0
				b.set_cooldown(pot_cd)
			"action":
				match sl["id"]:
					"potion_hp":
						b.set_cooldown(pot_cd)
						_badge(b, str(state.item_count("health_potion") + state.item_count("strong_health_potion")))
					"potion_mp":
						b.set_cooldown(pot_cd)
						_badge(b, str(state.item_count("mana_potion") + state.item_count("strong_mana_potion")))
					"mode":
						var chase := str(state.me.get("fight_mode", "chase")) == "chase"
						if b.active != chase:
							b.active = chase
							if not pc: b.text = "CHASE" if chase else "STAND"
							b.queue_redraw()
					"use":
						if b.disabled != _ctx.is_empty():
							b.disabled = _ctx.is_empty()
							b.queue_redraw()
			_:
				b.set_cooldown(0.0)
				b.disabled = false
	btn_attack.pulse = state.target_id != 0 and state.entities.has(state.target_id)
	btn_hp.set_cooldown(float(maxi(0, int(_cd_end.get("potion", 0)) - now)) / 1000.0)
	btn_mp.set_cooldown(float(maxi(0, int(_cd_end.get("potion", 0)) - now)) / 1000.0)
	if _acc >= 0.2:
		_acc = 0.0
		if not _pending.is_empty():
			var pe: Dictionary = state.entities.get(int(_pending["id"]), {})
			if pe.is_empty():
				_pending = {}
			elif GridUtil.dist(state.my_tile(), Vector2i(int(pe["x"]), int(pe["y"]))) <= _reach(str(pe.get("k", ""))):
				_pending = {}
				_do_interact(pe)
		_ctx = _find_context()
		var label := "USE"
		match str(_ctx.get("k", "")):
			"n": label = "TALK"
			"c": label = "OPEN"
			"o":
				label = {"depot": "DEPOT", "training_dummy": "TRAIN", "training_statue": "REST", "boss_lever": "PULL", "forge": "FORGE"}.get(str(_ctx.get("obj", "")), "USE")
		btn_use.text = label
		btn_use.disabled = _ctx.is_empty()
		btn_use.queue_redraw()
		if debug_label.visible:
			var me := state.my_tile()
			debug_label.text = "FPS %d  ping %dms  ents %d  %s %d,%d\nnet in %dKB out %dKB  target %d  follow %d" % [Engine.get_frames_per_second(), gc.net.last_rtt_ms, state.entities.size(), state.map_id, me.x, me.y, gc.net.bytes_in / 1024, gc.net.bytes_out / 1024, state.target_id, state.follow_id]

# ---- movement input -------------------------------------------------------------------
## The window lost focus (Alt+Tab, a click outside): releases never arrive, so let go of
## every direction key, or the character would keep walking.
func release_all_keys() -> void:
	_held.clear()
	_kb_dir = 0
	_push_dir()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all_keys()

## After a reconnect the new session stands still: send the direction still held again.
func resync_input() -> void:
	_sent_dir = 0
	_push_dir()

func _push_dir() -> void:
	var d := _joy_dir if _joy_dir != 0 else _kb_dir
	if d != 0:
		_pending = {}
	if d != _sent_dir:
		_sent_dir = d
		gc.send({"t": Proto.C_MOVE, "d": d})
		if gc.world:
			gc.world.predictor.set_dir(d)

func handle_key(event: InputEventKey) -> bool:
	# the Hotkey window's "Change key": the next key press is the new binding
	if capture_slot >= 0 and not windows.has("hotkey"):
		capture_slot = -1
	if capture_slot >= 0 and event.pressed and not event.echo:
		var k := event.keycode
		if k == KEY_ESCAPE:
			capture_slot = -1
			windows["hotkey"].refresh()
		elif k in RESERVED_KEYS:
			notify("%s is used for movement, chat or closing windows." % OS.get_keycode_string(k), "error")
		else:
			var slot := capture_slot
			capture_slot = -1
			set_slot_key(slot, k)
		return true
	if aim_rune != "" and event.pressed and event.keycode == KEY_ESCAPE:
		_end_aim()
		notify("Rune put away.")
		return true
	# Straight: WASD / arrows / numpad 8-6-2-4. Diagonals: Q E Z C / numpad 7-9-1-3.
	var dir_keys := {KEY_W: 1, KEY_UP: 1, KEY_KP_8: 1, KEY_D: 2, KEY_RIGHT: 2, KEY_KP_6: 2,
		KEY_S: 3, KEY_DOWN: 3, KEY_KP_2: 3, KEY_A: 4, KEY_LEFT: 4, KEY_KP_4: 4,
		KEY_E: 5, KEY_KP_9: 5, KEY_C: 6, KEY_KP_3: 6, KEY_Z: 7, KEY_KP_1: 7, KEY_Q: 8, KEY_KP_7: 8}
	if chat.input.has_focus():
		# typing: a walking key let go while the chat has focus must still stop the walk
		if not event.pressed and dir_keys.has(event.keycode) and _held.has(dir_keys[event.keycode]):
			_held.erase(dir_keys[event.keycode])
			_kb_dir = _held[_held.size() - 1] if not _held.is_empty() else 0
			_push_dir()
		if event.pressed and event.keycode == KEY_ESCAPE:
			chat.input.release_focus()
			return true
		return false
	if dir_keys.has(event.keycode):
		var d: int = dir_keys[event.keycode]
		# Shift + straight direction: turn in place (classic), e.g. to aim a wave. Only the
		# PRESS turns; a release always counts below, or a key let go while Shift is down
		# would stay "held" and the character would keep walking.
		if event.shift_pressed and d <= 4 and event.pressed:
			if not event.echo:
				gc.send({"t": Proto.C_TURN, "d": d})
			return true
		if event.pressed and not event.echo:
			_held.erase(d)
			_held.append(d)
		elif not event.pressed:
			_held.erase(d)
		_kb_dir = _held[_held.size() - 1] if not _held.is_empty() else 0
		_push_dir()
		return true
	if not event.pressed or event.echo:
		return false
	if event.ctrl_pressed and event.keycode == KEY_J:
		cycle_preset()
		return true
	var si := slot_keys.find(event.keycode)
	if si >= 0 and si < slots.size():
		_cast(si)
		return true
	# PC: these keys only work through the (rebindable) hotkey slots
	if pc and event.keycode in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_F1, KEY_F2, KEY_F, KEY_R, KEY_X, KEY_SPACE]:
		return false
	match event.keycode:
		KEY_SPACE, KEY_TAB: target_next()
		KEY_ESCAPE:
			# closes floating windows (menu, NPC, ...); docked side windows stay put
			var floating: Array = windows.values().filter(func(w): return not pc or not (w.get_parent() in [dock, dock_left]))
			if not floating.is_empty():
				for w in floating:
					close_window(w)
			else:
				gc.send({"t": Proto.C_TARGET, "id": 0})
		KEY_B: toggle_window("spellbook")
		KEY_F1: _potion("hp")
		KEY_F2: _potion("mp")
		KEY_F: gc.send({"t": Proto.C_QUICK_LOOT})
		KEY_R: _use_context()
		KEY_X: _toggle_mode()
		KEY_I: toggle_inventory()
		KEY_K: toggle_window("character")
		KEY_J: toggle_window("quests")
		KEY_H: toggle_window("analyzer")
		KEY_P: toggle_window("party")
		KEY_M: toggle_window("menu")
		KEY_G: toggle_window("codex")
		KEY_N: toggle_window("worldmap")
		KEY_F3: toggle_debug()
		KEY_ENTER: chat.input.grab_focus()
		_: return false
	return true


## Drop target covering the map: an item dragged from the backpack onto a depot tile is
## stored there (Tibia-style). The server checks that the player stands next to it.
class WorldDrop extends Control:
	var hud: GameHud
	func _depot_at(screen_pos: Vector2) -> Dictionary:
		if hud.gc.world == null:
			return {}
		var t: Vector2i = hud.gc.world_tile_at(screen_pos)
		for e in hud.state.entities.values():
			if str(e.get("k", "")) == "o" and str(e.get("obj", "")) == "depot":
				var et := Vector2i(int(e["x"]), int(e["y"]))
				if GridUtil.dist(et, t) <= 0 or (et.x == t.x and et.y == t.y + 1):
					return e
		return {}
	func _can_drop_data(at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("fe4r_item", false) and data["src"] == "inv"
	func _drop_data(at: Vector2, data: Variant) -> void:
		var dep := _depot_at(get_viewport().get_mouse_position())
		if dep.is_empty():
			hud.notify("Drop items on a depot to store them.", "error")
			return
		if GridUtil.dist(hud.state.my_tile(), Vector2i(int(dep["x"]), int(dep["y"]))) > 1:
			hud.notify("Stand next to the depot first.", "error")
			return
		hud.gc.send({"t": Proto.C_STORAGE_DEPOSIT, "inv": int(data["index"]), "count": 0, "obj": int(dep["id"])})
