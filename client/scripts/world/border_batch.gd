class_name BorderBatch
extends Node2D
## The terrain borders of a map (WorldView._build_borders), batched for the renderer
## (docs/PERFORMANCE.md, D-043). Every border piece is a 16x16 texture of its own, so
## drawing them one by one cost a draw call per piece (about 600 on Greenwood, three
## quarters of the frame's draw calls). Here the pieces are packed into one atlas and the
## map is cut into CHUNK-tile blocks, each its own canvas item: a block is one texture
## (a few draw calls) and blocks off screen are culled. Pieces never leave their tile and
## keep their order inside it, so the pixels are exactly the same.

const TS := 16
const CHUNK := 16
const COLS := 32                    # atlas cells per row

var draws: Array = []               # [Texture2D, Vector2 top-left], in drawing order
var atlas: ImageTexture = null

## Rebuilds the atlas and the blocks from `p_draws`.
func set_draws(p_draws: Array) -> void:
	draws = p_draws
	for c in get_children():
		c.queue_free()
	atlas = null
	if draws.is_empty():
		return
	var cell_of := {}               # texture -> atlas cell index
	var images: Array = []
	for d in draws:
		var tex: Texture2D = d[0]
		if not cell_of.has(tex):
			cell_of[tex] = images.size()
			images.append(tex.get_image())
	var rows := ceili(images.size() / float(COLS))
	var img := Image.create_empty(COLS * TS, rows * TS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in images.size():
		var src: Image = images[i]
		if src.get_format() != Image.FORMAT_RGBA8:
			src = src.duplicate()
			src.convert(Image.FORMAT_RGBA8)
		img.blit_rect(src, Rect2i(0, 0, TS, TS), Vector2i((i % COLS) * TS, (i / COLS) * TS))
	atlas = ImageTexture.create_from_image(img)
	var blocks := {}                # Vector2i block -> Block
	for d in draws:
		var pos: Vector2 = d[1]
		var bk := Vector2i(floori(pos.x / (TS * CHUNK)), floori(pos.y / (TS * CHUNK)))
		var b: Block = blocks.get(bk)
		if b == null:
			b = Block.new()
			b.atlas = atlas
			blocks[bk] = b
			add_child(b)
		var i: int = cell_of[d[0]]
		b.cmds.append(Rect2(pos, Vector2(TS, TS)))
		b.cmds.append(Rect2((i % COLS) * TS, (i / COLS) * TS, TS, TS))

class Block extends Node2D:
	var atlas: Texture2D
	var cmds: Array = []            # dest Rect2, source Rect2, dest, source...
	func _draw() -> void:
		for i in range(0, cmds.size(), 2):
			draw_texture_rect_region(atlas, cmds[i], cmds[i + 1])
