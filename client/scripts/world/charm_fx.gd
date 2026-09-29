class_name CharmFx
extends RefCounted
## Feedback for a charm proc (the server's "charm" fx, D-045): the charm's medallion pops
## over the creature it marks, its name floats in the charm's colour, and sigils add their
## element's impact sparks and light. Only shows what the server decided.

## Charm colours by element (DawnBringer-32, like the damage numbers).
const COLORS := {"fire": Color("df7126"), "ice": Color("5fcde4"), "energy": Color("d77bba"),
	"earth": Color("99e550"), "holy": Color("fbf236"), "death": Color("d95763"),
	"physical": Color("cbdbfc"), "heal": Color("99e550"), "mana": Color("639bff"),
	"life": Color("d95763"), "gold": Color("fbf236"), "xp": Color("eec39a")}

static func color(el: String) -> Color:
	return COLORS.get(el, Color("cbdbfc"))

static func play(wv: WorldView, msg: Dictionary, dst: EntityView) -> void:
	if dst == null:
		return
	var cid := str(msg.get("charm", ""))
	var c: CharmDefs.CharmDefinition = GameData.get_instance().charms.get(cid)
	if c == null:
		return
	var el := str(msg.get("el", c.element))
	var col := color(el)
	var at: Vector2 = dst.visual_center()
	var h := float(dst._sprite_h)
	# the name goes above the creature's name plate, the medallion beside it (bosses are 32 px)
	wv._float(at + Vector2(0, -h / 2.0 - 14.0), c.name, col, 0.9)
	if c.kind == "sigil":
		wv._anim(at, "hit_" + el, 0.35)
	elif c.kind == "dodge":
		wv._float(at, "dodge", col, 0.7)
	wv._fx_light(at, col, 2.0, 0.8, 0.4)
	_medallion(wv, at + Vector2(h / 2.0 + 10.0, -2.0), cid)

## The charm icon flashes in place (no drifting: the art stays on the pixel grid).
static func _medallion(wv: WorldView, pos: Vector2, cid: String) -> void:
	if not AssetRegistry.has_final("charms", cid):
		return
	var sp := Sprite2D.new()
	sp.texture = AssetRegistry.texture("charms", cid)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.position = pos.round()
	sp.modulate.a = 0.0
	wv.fx_layer.add_child(sp)
	var tw := sp.create_tween()
	tw.tween_property(sp, "modulate:a", 1.0, 0.08)
	tw.tween_interval(0.4)
	tw.tween_property(sp, "modulate:a", 0.0, 0.3)
	tw.tween_callback(sp.queue_free)
