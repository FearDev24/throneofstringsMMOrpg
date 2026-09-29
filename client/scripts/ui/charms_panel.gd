class_name CharmsPanel
extends RefCounted
## The "Charms" tab of the Bestiary window (D-045). Lists every charm with its medallion,
## cost and the creature it marks. Unlock / Bind / Remove only send intents; the server
## answers with a fresh bestiary message and this panel redraws from it.

var pick := ""      # charm whose creature list is open (binding)
var confirm := ""   # charm whose removal waits for a second tap

func build(w: GameWindow) -> void:
	var b: Dictionary = w.state().bestiary
	var ch: Dictionary = b.get("charms", {})
	var unlocked: Array = ch.get("unlocked", [])
	var assigned: Dictionary = ch.get("assigned", {})
	var points := int(b.get("charm_points", 0))
	var cost := int(ch.get("remove_cost", 0))
	var gd := GameData.get_instance()
	w.row([UiKit.label("Charm points: %d" % points, 8, UiKit.C_ACCENT),
		UiKit.label("   Removing: %d gold" % cost, 7, UiKit.C_MUTED)])
	w.text("Unlock a charm with points, then bind it to a creature you completed. One charm per creature.", 7, UiKit.C_MUTED)
	if b.get("entries", []).is_empty():
		w.text("Loading...", 7, UiKit.C_MUTED)
		return
	for c in gd.charms.values():
		var cid: String = c.id
		var own := unlocked.has(cid)
		var on := str(assigned.get(cid, ""))
		var ic := UiKit.icon(AssetRegistry.texture("charms", cid), 16)
		ic.modulate = Color.WHITE if own else Color(0.55, 0.55, 0.6)
		var nl := UiKit.label(c.name, 8, CharmFx.color(c.element) if own else UiKit.C_TEXT)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var btn: Button
		if not own:
			btn = UiKit.button("Unlock %d" % c.cost, func(): w.send({"t": Proto.C_CHARM_UNLOCK, "charm": cid}), 52, 14)
			btn.disabled = points < c.cost
		elif on == "":
			btn = UiKit.button("Close" if pick == cid else "Bind", func(): pick = "" if pick == cid else cid; confirm = ""; w.refresh(), 52, 14)
		else:
			btn = UiKit.button("Sure? %dg" % cost if confirm == cid else "Remove", func(): _remove(w, cid), 52, 14)
		w.row([ic, nl, btn])
		w.text("  " + c.text, 7, UiKit.C_MUTED)
		if on != "":
			var md: Defs.MonsterDefinition = gd.monsters.get(on)
			w.text("  Marks: %s" % (md.name if md else on), 7, UiKit.C_GOOD)
		elif own and pick == cid:
			_creatures(w, cid, assigned)

## Completed creatures that hold no charm yet, each a button that binds the charm.
func _creatures(w: GameWindow, cid: String, assigned: Dictionary) -> void:
	var gd := GameData.get_instance()
	var taken := {}
	for k in assigned:
		taken[str(assigned[k])] = true
	var any := false
	for e in w.state().bestiary.get("entries", []):
		var mid := str(e.get("id", ""))
		var md: Defs.MonsterDefinition = gd.monsters.get(mid)
		if md == null or int(e.get("stage", 0)) < 3 or taken.has(mid):
			continue
		any = true
		var tex := AssetRegistry.texture("monsters", md.sprite)
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = UiKit.first_frame(tex)
		var nl := UiKit.label(md.name, 7)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.row([UiKit.label("   ", 7), UiKit.icon(at, 14), nl, UiKit.button("Here", func():
			pick = ""
			w.send({"t": Proto.C_CHARM_ASSIGN, "charm": cid, "monster": mid}), 40, 14)])
	if not any:
		w.text("    No free completed creature. Finish a bestiary entry first.", 7, UiKit.C_BAD)

func _remove(w: GameWindow, cid: String) -> void:
	if confirm != cid:
		confirm = cid          # removing costs gold: ask for a second tap
		w.refresh()
		return
	confirm = ""
	w.send({"t": Proto.C_CHARM_REMOVE, "charm": cid})
