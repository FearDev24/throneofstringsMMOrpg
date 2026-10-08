class_name VocationCard
extends PanelContainer
## Character creation (docs/ONBOARDING.md): one vocation at a glance. Its real game sprite
## walks in place (the sheet's own walk frames, no bob), with its role, starting health and
## mana, strengths and 2-3 signature spells with the level that unlocks them. Texts come
## from resources/data/onboarding.json ("vocation_cards"); numbers from the game data.

const SCALE := 3
var _atlas := AtlasTexture.new()
var _frames: Array = [0]
var _frame_ms := 150
var _t := 0.0
var _i := 0
var _fs := 16
var _title: Label
var _role: Label
var _stats: Label
var _strengths: VBoxContainer
var _spells: VBoxContainer

func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color(0.03, 0.02, 0.05, 0.6), UiKit.C_FRAME_GOLD_DK, 1, 2, 4))
	var v := VBoxContainer.new()
	add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	v.add_child(top)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.box(UiKit.C_SLOT, UiKit.C_FRAME_GOLD, 1, 2, 2))
	var pic := TextureRect.new()
	pic.texture = _atlas
	pic.custom_minimum_size = Vector2(16, 16) * SCALE
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(pic)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(frame)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	top.add_child(info)
	_title = UiKit.label("", 10, UiKit.C_ACCENT)
	_role = UiKit.label("", 7, UiKit.C_TEXT)
	_stats = UiKit.label("", 7, UiKit.C_MUTED)
	_strengths = VBoxContainer.new()
	_strengths.add_theme_constant_override("separation", 0)
	for c in [_title, _role, _stats, _strengths]:
		info.add_child(c)
	v.add_child(UiKit.label("Signature spells", 7, UiKit.C_MUTED))
	_spells = VBoxContainer.new()
	_spells.add_theme_constant_override("separation", 1)
	v.add_child(_spells)

func show_vocation(voc_id: String) -> void:
	var gd := GameData.get_instance()
	var voc: Defs.VocationDefinition = gd.vocations.get(voc_id)
	if voc == null:
		return
	var card := Onboarding.vocation_card(voc_id)
	var sprite := voc.sprite if voc.sprite != "" else voc_id
	var tex := AssetRegistry.texture("characters", sprite)
	_atlas.atlas = tex
	_fs = tex.get_height()
	var a := EntityView.anim_for(sprite)
	var n := EntityView.frame_count(tex)
	_frames = (a["walk"] as Array).filter(func(f): return int(f) < n)
	if _frames.is_empty():
		_frames = [0]
	_frame_ms = maxi(130, int(a["frame_ms"]))     # a calm pace for a portrait
	_i = 0
	_show_frame()
	_title.text = voc.name
	_role.text = str(card.get("role", ""))
	_stats.text = "Health %d · Mana %d" % [voc.base_hp, voc.base_mana]
	UiKit.clear(_strengths)
	for s in card.get("strengths", []):
		# translated before the "+ " is added: a list with commas is not split into pieces
		var l := UiKit.label("+ " + Lang.t(str(s)), 7, UiKit.C_GOOD)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_strengths.add_child(l)
	UiKit.clear(_spells)
	for sid in card.get("spells", []):
		var sd: Defs.SpellDefinition = gd.spells.get(str(sid))
		if sd == null:
			continue
		var nl := UiKit.label("%s  \"%s\"" % [sd.name, sd.words], 7)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := UiKit.hbox([UiKit.icon(AssetRegistry.texture("skills", sd.id), 16), nl, UiKit.label("Lv %d" % sd.level_req, 7, UiKit.C_MUTED)])
		_spells.add_child(h)

func _show_frame() -> void:
	_atlas.region = Rect2(int(_frames[_i % _frames.size()]) * _fs, 0, _fs, _fs)

func _process(delta: float) -> void:
	_t += delta * 1000.0
	if _t >= _frame_ms:
		_t = 0.0
		_i += 1
		_show_frame()
