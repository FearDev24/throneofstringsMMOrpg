class_name AudioService
extends Node
## Client-only sound layer (D-048, docs/AUDIO.md). Owned by GameClient; the server never
## loads it. It only LISTENS to what the client already has (ClientState signals, the map
## definition), so the world view and the HUD need no audio code:
##   fx messages -> hits, shots, spells, deaths, level ups ...
##   entity updates -> footsteps by ground type, doors; new fields -> burn / zap
##   self / inv / npc changes -> low-HP heartbeat, coins, loot, equip, NPC greeting
##   map + visible bosses -> crossfaded music and ambient beds.
## Every sound id and file comes from resources/data/audio.json. A missing file or id is
## reported once and skipped: the game never breaks because a sound is absent.

const DATA := "res://resources/data/audio.json"
const BUSES := ["Music", "SFX", "Ambient", "UI"]
const DEFAULT_VOLUME := {"Master": 0.1, "Music": 0.1, "SFX": 0.1, "Ambient": 0.2, "UI": 0.3}   # the owner's chosen mix
const PREFS_SECTION := "audio"
const TS := 16
## Mobile budget: few simultaneous voices. When all are busy, the oldest world voice is
## reused, so a big fight never piles up sounds.
const WORLD_VOICES := 8
const FLAT_VOICES := 4
const HEAR_PX := 22.0 * TS          # beyond this a world sound is not played at all
const MUSIC_FADE := 1.6
const AMBIENT_FADE := 1.2
const BOSS_HOLD_MS := 5000           # boss music keeps playing a moment after the boss leaves the screen
const LOW_HP := 0.25

static var current: AudioService = null

var prefs_path := "user://ui_prefs.cfg"   # the client's UI prefs file (GameClient.UI_PREFS)
var volumes := DEFAULT_VOLUME.duplicate()
var muted := false
var data := {}
var missing := {}                    # id or path -> true (warned once)
var log_path := ""                   # --audio-log=<file>: every played sound, for proofs
var played: Array = []               # recent [ms, id] (tests, debug)

var gc: Node = null
var state: ClientState = null
var _streams := {}                   # path -> AudioStream (null when missing)
var _last := {}                      # gap key -> msec of the last play
var _voices: Array = []              # AudioStreamPlayer2D under the world
var _voice_parent: Node = null
var _flat: Array = []                # AudioStreamPlayer (UI, own-character sounds)
var _music: Array = []               # two players, crossfaded
var _music_on := 0
var music_id := ""
var _ambient := {}                   # id -> AudioStreamPlayer
var ambient_target := {}             # id -> linear gain (0..1) the bed fades toward
var area := ""
var _area_music := ""
var _water := {}                     # Vector2i -> true: water tiles / fountain footprint
var _boss_seen_ms := -BOSS_HOLD_MS
var _tick := 0.0
var _beat_at := 0
var _map_enter_ms := 0
var _prev_inv := {}
var _prev_npc := ""
var _spell_ms := {}                  # caster id -> msec of its last spell fx (potion vs heal spell)
var _shot_ms := {}                   # shooter id -> msec of its last shot (its hit is not a melee blow)
var _log: FileAccess = null

func _init() -> void:
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			data = d
	if data.is_empty():
		push_warning("audio: %s missing or invalid, the game runs silent" % DATA)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--audio-log="):
			log_path = a.get_slice("=", 1)
	current = self
	ensure_buses()
	load_prefs()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		add_child(p)
		_music.append(p)
	for i in FLAT_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if current == self:
			current = null
		if _log:
			_log.close()
			_log = null

## Called once by GameClient: listen to the state mirror.
func setup(p_gc: Node) -> void:
	gc = p_gc
	state = gc.state
	state.fx.connect(_on_fx)
	state.entity_updated.connect(_on_entity_updated)
	state.entity_added.connect(_on_entity_added)
	state.changed.connect(_on_changed)
	state.map_entered.connect(_on_map_entered)
	state.notice.connect(func(_t, kind): if kind == "error": play_ui("ui_error"))
	state.logged_out.connect(func(_m): stop_world())

# ---- buses & prefs ----------------------------------------------------------------------
## Master is Godot's; Music / SFX / Ambient / UI are created here (no bus layout resource,
## so nothing changes for the server or the editor).
static func ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")

func set_volume(bus: String, v: float) -> void:
	volumes[bus] = clampf(v, 0.0, 1.0)
	apply_volumes()

func set_muted(on: bool) -> void:
	muted = on
	apply_volumes()

func apply_volumes() -> void:
	ensure_buses()
	for b in volumes:
		var i := AudioServer.get_bus_index(b)
		if i < 0:
			continue
		var v: float = volumes[b]
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.0 or (b == "Master" and muted))

## Volumes live in the client's UI prefs file, section [audio]; the other sections are kept.
func load_prefs(path := "") -> void:
	if path != "":
		prefs_path = path
	var c := ConfigFile.new()
	if c.load(prefs_path) == OK:
		for b in DEFAULT_VOLUME:
			volumes[b] = clampf(float(c.get_value(PREFS_SECTION, b.to_lower(), DEFAULT_VOLUME[b])), 0.0, 1.0)
		muted = bool(c.get_value(PREFS_SECTION, "muted", false))
	apply_volumes()

func save_prefs() -> void:
	var c := ConfigFile.new()
	c.load(prefs_path)
	for b in volumes:
		c.set_value(PREFS_SECTION, b.to_lower(), snappedf(float(volumes[b]), 0.01))
	c.set_value(PREFS_SECTION, "muted", muted)
	c.save(prefs_path)

# ---- streams ----------------------------------------------------------------------------
func stream(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	var s: AudioStream = null
	if path != "" and ResourceLoader.exists(path):
		s = load(path) as AudioStream
	if s == null:
		_warn(path, "audio: missing file %s (sound skipped)" % path)
	_streams[path] = s
	return s

func sfx_def(id: String) -> Dictionary:
	var d = data.get("sfx", {}).get(id)
	return d if d is Dictionary else {}

func _warn(key: String, text: String) -> void:
	if not missing.has(key):
		missing[key] = true
		push_warning(text)

# ---- playing ----------------------------------------------------------------------------
## World sound at a pixel position (2D panning + distance fade), or flat when pos is INF.
## Returns false when skipped (unknown id, missing file, too far, too soon).
func play(id: String, pos := Vector2.INF, db := 0.0, gap_key := "") -> bool:
	var d := sfx_def(id)
	if d.is_empty():
		_warn(id, "audio: unknown sound id '%s'" % id)
		return false
	var now := Time.get_ticks_msec()
	var key := gap_key if gap_key != "" else id
	if now - int(_last.get(key, -100000)) < int(d.get("gap_ms", 60)):
		return false
	var listener := _listener()
	if pos != Vector2.INF and listener != Vector2.INF and pos.distance_to(listener) > HEAR_PX:
		return false
	var s := stream(str(d.get("file", "")))
	if s == null:
		return false
	_last[key] = now
	_record(id)
	if not is_inside_tree():
		return true           # tools / tests: accepted and logged, nothing to hear
	var bus := str(d.get("bus", "SFX"))
	var vol := float(d.get("db", 0.0)) + db
	var pitch := randf_range(0.94, 1.06) if id.begins_with("step_") or id.begins_with("hit_") or id.begins_with("hurt_") else 1.0
	if pos != Vector2.INF and _world_ready():
		var v: AudioStreamPlayer2D = _pick(_voices)
		v.stream = s
		v.bus = bus
		v.volume_db = vol
		v.pitch_scale = pitch
		v.position = pos
		v.play()
	else:
		var p: AudioStreamPlayer = _pick(_flat)
		if p == null:
			return false
		p.stream = s
		p.bus = bus
		p.volume_db = vol
		p.pitch_scale = pitch
		p.play()
	return true

## Interface sound (clicks, windows). Static so UiKit / GameWindow need no reference.
static func ui(id: String) -> void:
	if current:
		current.play_ui(id)

func play_ui(id: String) -> void:
	play(id)

## The own character is always heard at full level, even in the PC layout's map frame.
func play_self(id: String, db := 0.0) -> void:
	play(id, Vector2.INF, db)

func _record(id: String) -> void:
	var now := Time.get_ticks_msec()
	played.append([now, id])
	if played.size() > 200:
		played.pop_front()
	if log_path != "":
		if _log == null:
			_log = FileAccess.open(log_path, FileAccess.WRITE)
		if _log:
			var d := sfx_def(id)
			_log.store_line("%8d  sfx    %-16s %-7s %s" % [now, id, str(d.get("bus", "SFX")), str(d.get("file", ""))])
			_log.flush()

func _log_line(kind: String, id: String, extra := "") -> void:
	played.append([Time.get_ticks_msec(), kind + ":" + id])
	if log_path == "":
		return
	if _log == null:
		_log = FileAccess.open(log_path, FileAccess.WRITE)
	if _log:
		_log.store_line("%8d  %-6s %-16s %s" % [Time.get_ticks_msec(), kind, id, extra])
		_log.flush()

## A free voice, else the one that has played longest (voice stealing).
func _pick(pool: Array) -> Node:
	var best: Node = null
	var best_pos := -1.0
	for v in pool:
		if not v.playing:
			return v
		var p: float = v.get_playback_position()
		if p > best_pos:
			best_pos = p
			best = v
	return best

## World voices live under the current WorldView (recreated on every enter), so they share
## its viewport and camera; in the PC layout that viewport is a SubViewport, which must be
## told to act as the 2D listener.
func _world_ready() -> bool:
	var w: Node = gc.world if gc else null
	if w == null or not is_instance_valid(w):
		return false
	if _voice_parent != w:
		for v in _voices:
			if is_instance_valid(v):
				v.queue_free()
		_voices.clear()
		_voice_parent = w
		for i in WORLD_VOICES:
			var v := AudioStreamPlayer2D.new()
			v.max_distance = HEAR_PX
			v.attenuation = 1.4
			v.panning_strength = 0.6
			w.add_child(v)
			_voices.append(v)
	var vp := w.get_viewport()
	if vp and vp != get_tree().root and not vp.audio_listener_enable_2d:
		vp.audio_listener_enable_2d = true
	return true

func _listener() -> Vector2:
	var w = gc.world if gc else null
	if w == null or not is_instance_valid(w) or w.camera == null:
		return Vector2.INF
	return w.camera.get_screen_center_position()

# ---- music & ambience -------------------------------------------------------------------
func play_music(id: String) -> void:
	if id == music_id:
		return
	music_id = id
	var s: AudioStream = null
	if id != "":
		s = stream(str(data.get("music", {}).get(id, "")))
	if not is_inside_tree():
		return
	var old: AudioStreamPlayer = _music[_music_on]
	_music_on = 1 - _music_on
	var nxt: AudioStreamPlayer = _music[_music_on]
	_fade(old, -60.0, MUSIC_FADE, true)
	if s:
		_set_loop(s)
		nxt.stream = s
		nxt.volume_db = -40.0
		nxt.play()
		_fade(nxt, 0.0, MUSIC_FADE, false)
	_log_line("music", id if id != "" else "(none)", str(data.get("music", {}).get(id, "")))

func set_ambient(beds: Dictionary) -> void:
	for id in ambient_target.keys():
		if not beds.has(id):
			ambient_target[id] = 0.0
	for id in beds:
		ambient_target[id] = float(beds[id])
		if not _ambient.has(id) and is_inside_tree():
			var s := stream(str(data.get("ambient", {}).get(id, "")))
			if s == null:
				continue
			_set_loop(s)
			var p := AudioStreamPlayer.new()
			p.bus = "Ambient"
			p.stream = s
			p.volume_db = -60.0
			add_child(p)
			p.play(randf() * 4.0)
			_ambient[id] = p
			_log_line("amb", id, str(data.get("ambient", {}).get(id, "")))

static func _set_loop(s: AudioStream) -> void:
	# imports already loop (docs/AUDIO.md); this keeps a re-imported file looping anyway
	if s is AudioStreamOggVorbis or s is AudioStreamMP3:
		s.loop = true

func _fade(p: AudioStreamPlayer, to_db: float, dur: float, stop_after: bool) -> void:
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", to_db, dur)
	if stop_after:
		tw.tween_callback(p.stop)

## Area of a map: audio.json map_areas override, else the map's own area_type.
func area_of(map_id: String) -> String:
	var ov: Dictionary = data.get("map_areas", {})
	if ov.has(map_id):
		return str(ov[map_id])
	var m: Defs.MapDefinition = GameData.get_instance().maps.get(map_id)
	return m.area_type if m else "hunt"

func _on_map_entered(map_id: String) -> void:
	var first := area == ""
	area = area_of(map_id)
	var a: Dictionary = data.get("areas", {}).get(area, {})
	_area_music = str(a.get("music", ""))
	if Time.get_ticks_msec() - _boss_seen_ms > BOSS_HOLD_MS or area == "boss":
		play_music(_area_music)
	set_ambient(a.get("ambient", {}))
	_scan_water(map_id)
	if not first:
		play_self("portal")
	_map_enter_ms = Time.get_ticks_msec()

func _scan_water(map_id: String) -> void:
	_water.clear()
	var m: Defs.MapDefinition = GameData.get_instance().maps.get(map_id)
	if m == null:
		return
	var w: Dictionary = data.get("water", {})
	var tiles: Array = w.get("tiles", [])
	var gd := GameData.get_instance()
	for y in m.height:
		var row: String = m.rows[y]
		for x in mini(m.width, row.length()):
			var t := gd.tile_for_symbol(row[x])
			if t and tiles.has(t.id):
				_water[Vector2i(x, y)] = true
	for d in m.decor:
		if (w.get("decor", []) as Array).has(str(d.get("sprite", ""))):
			for dy in int(d.get("h", 1)):
				for dx in int(d.get("w", 1)):
					_water[Vector2i(int(d.get("x", 0)) + dx, int(d.get("y", 0)) + dy)] = true

## Water bed: louder the closer the nearest water tile / fountain (checked around the player).
func _water_gain() -> float:
	if _water.is_empty() or state == null or not state.in_game:
		return 0.0
	var r := int(data.get("water", {}).get("radius_tiles", 7))
	var me := state.my_tile()
	var best := 999.0
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if _water.has(me + Vector2i(dx, dy)):
				best = minf(best, Vector2(dx, dy).length())
	return 0.0 if best > r else clampf(1.0 - (best - 1.0) / float(r), 0.0, 1.0)

func _process(delta: float) -> void:
	# ambient beds glide toward their target level (no pops when the area changes)
	for id in _ambient.keys():
		var p: AudioStreamPlayer = _ambient[id]
		var target_db := linear_to_db(maxf(float(ambient_target.get(id, 0.0)), 0.001))
		p.volume_db = move_toward(p.volume_db, target_db, delta * 40.0 / AMBIENT_FADE)
		if float(ambient_target.get(id, 0.0)) <= 0.0 and p.volume_db <= -59.0:
			p.queue_free()
			_ambient.erase(id)
			ambient_target.erase(id)
	_tick += delta
	if _tick < 0.25:
		return
	_tick = 0.0
	if state == null or not state.in_game:
		return
	var wid := str(data.get("water", {}).get("ambient", "water"))
	var wg := _water_gain()
	if wg > 0.0 and not _ambient.has(wid):
		set_ambient(_merge_beds({wid: wg}))
	elif _ambient.has(wid) or wg > 0.0:
		ambient_target[wid] = wg
	_update_boss()
	_update_heartbeat()

func _merge_beds(extra: Dictionary) -> Dictionary:
	var out := {}
	for id in ambient_target:
		if float(ambient_target[id]) > 0.0:
			out[id] = ambient_target[id]
	out.merge(extra, true)
	return out

## Boss music while a boss is on screen (and a few seconds after), then back to the area's.
func _update_boss() -> void:
	var me := state.my_tile()
	var now := Time.get_ticks_msec()
	for e in state.entities.values():
		if str(e.get("k", "")) == "m" and bool(e.get("boss", false)) and int(e.get("hp", 0)) > 0:
			if absi(int(e.get("x", 0)) - me.x) <= 20 and absi(int(e.get("y", 0)) - me.y) <= 12:
				_boss_seen_ms = now
				break
	var boss := str(data.get("boss_music", "boss"))
	if now - _boss_seen_ms <= BOSS_HOLD_MS:
		play_music(boss)
	elif music_id != _area_music:
		play_music(_area_music)

## Low-HP heartbeat: faster as health drops, silent when dead or healthy.
func _update_heartbeat() -> void:
	var mx := float(state.me.get("max_hp", 0))
	var hp := float(state.me.get("hp", 0))
	if mx <= 0.0 or hp <= 0.0 or hp / mx >= LOW_HP:
		return
	var now := Time.get_ticks_msec()
	if now >= _beat_at:
		play_self("heartbeat")
		_beat_at = now + (650 if hp / mx < LOW_HP / 2.0 else 950)

func stop_world() -> void:
	play_music("")
	set_ambient({})
	area = ""

# ---- game events ------------------------------------------------------------------------
static func tile_px(e: Dictionary) -> Vector2:
	return Vector2(int(e.get("x", 0)) * TS + TS / 2, int(e.get("y", 0)) * TS + TS / 2)

func _is_self(id: int) -> bool:
	return state != null and id == state.player_id and id != 0

## Own character: flat (always clear); anyone else: positional.
func _at(id: String, e: Dictionary, db := 0.0, gap_key := "") -> void:
	if e.is_empty():
		return
	if _is_self(int(e.get("id", 0))):
		play(id, Vector2.INF, db, gap_key)
	else:
		play(id, tile_px(e), db - 2.0, gap_key)

## small | medium | large, from the monster's bestiary class and size.
func creature_size(e: Dictionary) -> String:
	if int(e.get("sz", 16)) > 16 or bool(e.get("boss", false)):
		return "large"
	var gd := GameData.get_instance()
	var m: Defs.MonsterDefinition = gd.monsters.get(str(e.get("s", "")))
	var cls := m.bestiary_class if m else "easy"
	return str(data.get("creature_size", {}).get(cls, "medium"))

## Melee hit sound: own weapon category, other players by vocation, creatures by size.
func melee_sfx(src: Dictionary) -> String:
	if str(src.get("k", "")) == "m":
		return "hit_bite" if creature_size(src) == "small" else "hit_claw"
	if _is_self(int(src.get("id", 0))):
		var st = state.inv.get("eq", {}).get("weapon")
		var d: Defs.ItemDefinition = GameData.get_instance().item(str(st.get("id", ""))) if st is Dictionary else null
		var cat := d.weapon.category if d and d.weapon else "unarmed"
		return str(data.get("weapon_hits", {}).get(cat, "hit_fist"))
	return str(data.get("vocation_hits", {}).get(str(src.get("voc", "")), "hit_fist"))

func _on_fx(msg: Dictionary) -> void:
	var t := str(msg.get("type", ""))
	var src: Dictionary = state.entities.get(int(msg.get("src", 0)), {})
	var dst: Dictionary = state.entities.get(int(msg.get("dst", 0)), {})
	var el := str(msg.get("el", "physical"))
	if el == "":
		el = "physical"
	var sid := int(msg.get("src", 0))
	# adjacent attacker, and not a shot or spell landing point-blank (their own sounds cover it)
	var now := Time.get_ticks_msec()
	var melee := not src.is_empty() and not dst.is_empty() and src != dst and str(src.get("k", "")) in ["p", "m"] \
		and GridUtil.dist(Vector2i(int(src["x"]), int(src["y"])), Vector2i(int(dst["x"]), int(dst["y"]))) <= 1 \
		and now - int(_shot_ms.get(sid, -10000)) > 250 and now - int(_spell_ms.get(sid, -10000)) > 400
	match t:
		"hit":
			if int(msg.get("amount", 0)) <= 0:
				return
			if melee:
				_at(melee_sfx(src), dst)
			elif src.is_empty() or str(src.get("k", "")) == "f":
				_at({"fire": "field_burn", "energy": "field_zap", "earth": "field_venom"}.get(el, "impact_physical"), dst)
			if str(dst.get("k", "")) == "m":
				_at("hurt_" + creature_size(dst), dst, 0.0, "hurt:%d" % int(dst.get("id", 0)))
			elif str(dst.get("k", "")) == "p":
				_at("player_hurt", dst, 0.0, "hurt:%d" % int(dst.get("id", 0)))
		"miss":
			if melee:
				_at("swing_miss", src)
		"block":
			_at("block", dst)
		"shot":
			_shot_ms[sid] = now
			var ranged := "bow_shot" if str(src.get("k", "")) == "p" else "throw"
			_at(ranged if el == "physical" else "wand_" + el, src)
		"spell", "aoe":
			_on_spell(msg, src, dst, el)
		"heal", "mana":
			# a heal with no spell from that caster just before is a potion
			if sid == int(msg.get("dst", 0)) and now - int(_spell_ms.get(sid, -10000)) > 400:
				_at("potion", dst)
		"mana_hit":
			_at("mana_shield", dst)
		"paralyze":
			_at("bind", dst)
		"level_up":
			_at("level_up", dst)
		"skill_up", "combo":
			if _is_self(int(msg.get("dst", 0))):
				play_self("skill_up", -4.0 if t == "combo" else 0.0)
		"death":
			if str(dst.get("k", "")) == "m":
				_at("death_" + creature_size(dst), dst)
			elif str(dst.get("k", "")) == "p":
				_at("player_death", dst)
		"train":
			_at("train_thud", dst if not dst.is_empty() else src)
		"quest":
			if _is_self(int(msg.get("dst", 0))):
				play_self("quest")
		"tg":                                     # a boss winds up a marked blow (D-087)
			if str(msg.get("kind", "")) != "summon":
				_at("boss_warn", src)
		"tg_hit":
			var kind := str(msg.get("kind", ""))
			_at({"front3": "boss_slam", "cross": "boss_rupture", "diagonal": "boss_rupture", "charge": "boss_charge"}.get(kind, "portal"), src)
		"boss_shout":
			_at("boss_roar", src)
		"boss_phase":
			if not src.is_empty():
				_at("boss_phase", src)
			else:
				play_self("boss_phase")

func _on_spell(msg: Dictionary, src: Dictionary, dst: Dictionary, el: String) -> void:
	var sd: Defs.SpellDefinition = GameData.get_instance().spells.get(str(msg.get("spell", "")))
	if not src.is_empty():
		_spell_ms[int(src.get("id", 0))] = Time.get_ticks_msec()
	var center := Vector2(int(msg.get("x", 0)) * TS + TS / 2, int(msg.get("y", 0)) * TS + TS / 2)
	var impact_at := tile_px(dst) if not dst.is_empty() and int(msg.get("r", 0)) == 0 and (msg.get("tiles", []) as Array).is_empty() else center
	if bool(msg.get("rune", false)):
		_at("rune_throw", src)
		_later("impact_" + el, impact_at, 0.25)
		return
	var type := sd.type if sd else "target_damage"
	match type:
		"self_heal", "target_heal", "party_heal", "heal_over_time":
			_at("heal", src)
			return
		"buff", "party_buff":
			_at("buff", src)
			return
		"conjure":
			_at("conjure", src)
			return
		"taunt":
			_at("cast_physical", src)
			return
		"paralyze":
			_at("bind", src)
			return
		"barrier":
			_at("barrier", src)
			return
	_at("cast_" + el, src)
	var strike := sd != null and sd.type == "target_damage" and sd.formula == "weapon" and sd.range_tiles <= 1
	_later("impact_" + el, impact_at, 0.0 if strike else 0.15)

func _later(id: String, pos: Vector2, delay: float) -> void:
	if delay <= 0.0:
		play(id, pos)
		return
	get_tree().create_timer(delay).timeout.connect(func(): play(id, pos))

func _on_entity_updated(e: Dictionary, old: Dictionary) -> void:
	var k := str(e.get("k", ""))
	if k != "p" or not old.has("x"):
		return
	var to := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
	if to == Vector2i(int(old["x"]), int(old["y"])):
		return
	var own := _is_self(int(e.get("id", 0)))
	if not own and GridUtil.dist(to, state.my_tile()) > 8:
		return
	var tid := ground_at(to)
	var step := str(data.get("ground", {}).get(tid, data.get("ground", {}).get("default", "step_stone")))
	_at(step, e, 0.0 if own else -6.0, "step:%d" % int(e.get("id", 0)))
	if own and (data.get("doors", []) as Array).has(tid):
		play_self("door")

## Tile id under a cell of the current map ("" outside).
func ground_at(c: Vector2i) -> String:
	var m: Defs.MapDefinition = GameData.get_instance().maps.get(state.map_id) if state else null
	if m == null or c.y < 0 or c.y >= m.height or c.x < 0 or c.x >= str(m.rows[c.y]).length():
		return ""
	var t := GameData.get_instance().tile_for_symbol(str(m.rows[c.y])[c.x])
	return t.id if t else ""

func _on_entity_added(e: Dictionary) -> void:
	# fields appearing (not the ones already there when a map loads)
	if str(e.get("k", "")) != "f" or Time.get_ticks_msec() - _map_enter_ms < 500:
		return
	var id := str(data.get("fields", {}).get(str(e.get("s", "")), ""))
	if id != "":
		play(id, tile_px(e))

func _on_changed(what: String) -> void:
	match what:
		"inv":
			var inv := state.inv
			if not _prev_inv.is_empty():
				if int(inv.get("gold", 0)) > int(_prev_inv.get("gold", 0)):
					play_self("coin")
				elif _count(inv) > _count(_prev_inv):
					play_self("loot")
				if str(inv.get("eq", {})) != str(_prev_inv.get("eq", {})):
					play_self("equip")
			_prev_inv = inv.duplicate(true)
		"npc":
			var n := str(state.npc.get("npc", ""))
			if n != "" and n != _prev_npc:
				var e := {}
				for v in state.entities.values():
					if str(v.get("k", "")) == "n" and str(v.get("npc", "")) == n:
						e = v
				if e.is_empty():
					play_self("npc_greet")
				else:
					play("npc_greet", tile_px(e))
			_prev_npc = n
		"self":
			if not state.in_game:
				_prev_inv = {}

static func _count(inv: Dictionary) -> int:
	var n := 0
	for st in inv.get("items", []):
		n += int(st.get("count", 1))
	return n
