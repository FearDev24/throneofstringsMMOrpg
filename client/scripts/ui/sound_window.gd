class_name SoundWindow
extends GameWindow
## Menu > Sound (D-048): one row per bus (Master, Music, Effects, Ambience, Interface) with
## big -/+ buttons and a bar (easy on a phone, no thin slider), plus a mute toggle.
## Changes apply at once and are saved in the client's UI prefs.

const ROWS := [["Master", "Master"], ["Music", "Music"], ["Effects", "SFX"], ["Ambience", "Ambient"], ["Interface", "UI"]]
const STEP := 0.1

func _init(p_gc: Node) -> void:
	super(p_gc, "Sound", Vector2(200, 196 if UiKit.text_boost == 0 else 270), "sound")
	auto_height = true                   # as tall as its content, no empty panel (UI audit 2026-10-21)
	refresh()

func refresh() -> void:
	call_deferred("fit_to_content")      # a new tab or new data: fit again
	UiKit.clear(body)
	var au: AudioService = AudioService.current
	if au == null:
		text("Sound is not available.", 8, UiKit.C_MUTED)
		return
	for r in ROWS:
		var bus: String = r[1]
		var v := float(au.volumes.get(bus, 0.0))
		var name := UiKit.label(r[0], 8)
		name.custom_minimum_size.x = 52
		var bar := UiKit.bar(UiKit.C_ACCENT, 64, 6)
		bar.value = v * 100.0
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pct := UiKit.label("%d%%" % roundi(v * 100.0), 7, UiKit.C_MUTED)
		pct.custom_minimum_size.x = 26
		row([name, UiKit.button("-", func(): _step(bus, -STEP), 18, 16), bar,
			UiKit.button("+", func(): _step(bus, STEP), 18, 16), pct])
	row([UiKit.button("Sound: %s" % ("OFF" if au.muted else "ON"), func():
		au.set_muted(not au.muted)
		au.save_prefs()
		refresh(), 90, 18)])
	text("Music and ambience follow the area; bosses bring their own theme.", 7, UiKit.C_MUTED)

func _step(bus: String, d: float) -> void:
	var au: AudioService = AudioService.current
	if au == null:
		return
	au.set_volume(bus, snappedf(float(au.volumes.get(bus, 0.0)) + d, STEP))
	au.save_prefs()
	refresh()
