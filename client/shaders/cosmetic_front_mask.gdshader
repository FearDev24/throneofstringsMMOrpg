shader_type canvas_item;
// Cosmetic effects (D-092): the FRONT sheet of a body cosmetic (the part drawn over its owner)
// may never cover the owner's head, and may cross the torso and legs only at body_alpha.
// The sheets already follow this rule (tools/art/cosmetic_fx_v2.py, LAYER RULES); the shader
// keeps it true for any future art. Boxes are in the frame's own pixels (x0, y0, x1, y1);
// the head box is symmetric round the anchor, so it holds when the sprite is mirrored.
uniform float frame_w = 16.0;
uniform vec4 head_box = vec4(0.0);
uniform vec4 body_box = vec4(0.0);
uniform float body_alpha = 1.0;

void fragment() {
	vec2 px = UV / TEXTURE_PIXEL_SIZE;
	px.x = mod(px.x, frame_w);
	if (px.x >= head_box.x && px.x < head_box.z && px.y >= head_box.y && px.y < head_box.w) {
		COLOR.a = 0.0;
	} else if (px.x >= body_box.x && px.x < body_box.z && px.y >= body_box.y && px.y < body_box.w) {
		COLOR.a *= body_alpha;
	}
}
