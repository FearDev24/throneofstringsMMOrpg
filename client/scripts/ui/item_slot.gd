class_name ItemSlot
extends Control
## One item cell (backpack, equipment, depot, corpse). Tap selects; press-and-drag moves
## the item. Drop rules are supplied by the owner window (`accepts` / `dropped`); every
## move is only an INTENT, and the server validates it.

signal tapped(slot: ItemSlot)

const SIZE := 22

var stack: Dictionary = {}          # {id, count, charges?} or {} when empty
var source := ""                    # "inv" | "eq" | "store"
var index := -1                     # position in the inventory / storage list
var slot := ""                      # equipment slot name ("head", ...)
var silhouette := ""                # ui/slot_<name> shown faintly when empty
var selected := false
var accepts: Callable               # func(data: Dictionary) -> bool
var dropped: Callable               # func(data: Dictionary) -> void

func _init(p_stack: Dictionary = {}, p_source := "", p_index := -1, p_slot := "") -> void:
	stack = p_stack
	source = p_source
	index = p_index
	slot = p_slot
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not stack.is_empty():
		tooltip_text = GameWindow.item_name(str(stack["id"]))

func item_def() -> Defs.ItemDefinition:
	return GameData.get_instance().item(str(stack.get("id", ""))) if not stack.is_empty() else null

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# recessed cell: dark fill, darker top-left edge, lighter bottom-right edge
	draw_rect(r, UiKit.C_SLOT)
	draw_line(Vector2(0.5, 0.5), Vector2(size.x - 0.5, 0.5), UiKit.C_SLOT_DARK)
	draw_line(Vector2(0.5, 0.5), Vector2(0.5, size.y - 0.5), UiKit.C_SLOT_DARK)
	draw_line(Vector2(1, size.y - 0.5), Vector2(size.x - 0.5, size.y - 0.5), UiKit.C_SLOT_LIGHT)
	draw_line(Vector2(size.x - 0.5, 1), Vector2(size.x - 0.5, size.y - 0.5), UiKit.C_SLOT_LIGHT)
	var inner := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	if stack.is_empty():
		if silhouette != "" and AssetRegistry.has_final("ui", "slot_" + silhouette):
			draw_texture_rect(AssetRegistry.texture("ui", "slot_" + silhouette), inner, false, Color(1, 1, 1, 0.55))
	else:
		var d := item_def()
		var tex := AssetRegistry.texture("items", d.icon if d and d.icon != "" else str(stack["id"]))
		draw_texture_rect(tex, inner, false)
		var f := ThemeDB.fallback_font
		var label := ""
		if stack.has("charges"):
			label = str(int(stack["charges"]))
		elif int(stack.get("count", 1)) > 1:
			label = str(int(stack["count"]))
		if label != "":
			var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
			var p := Vector2(size.x - w - 1.5, size.y - 2)
			draw_string_outline(f, p, label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz(7), 2, Color(0, 0, 0, 0.9))
			draw_string(f, p, label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz(7), Color(1, 1, 1))
	if selected:
		draw_rect(r.grow(-0.5), UiKit.C_ACCENT, false, 1.0)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if not get_viewport().gui_is_dragging():
			tapped.emit(self)
			accept_event()

func _get_drag_data(_at: Vector2) -> Variant:
	if stack.is_empty() or source == "":
		return null
	var prev := TextureRect.new()
	var d := item_def()
	prev.texture = AssetRegistry.texture("items", d.icon if d and d.icon != "" else str(stack["id"]))
	prev.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prev.size = Vector2(20, 20)
	prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prev.position = Vector2(-10, -10)
	prev.modulate = Color(1, 1, 1, 0.85)
	var holder := Control.new()
	holder.add_child(prev)
	set_drag_preview(holder)
	return {"fe4r_item": true, "src": source, "index": index, "slot": slot, "id": str(stack["id"])}

func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("fe4r_item", false) and accepts.is_valid() and accepts.call(data)

func _drop_data(_at: Vector2, data: Variant) -> void:
	if dropped.is_valid():
		dropped.call(data)
