// Outfit colours (docs/OUTFITS.md, D-071): the pixels painted in the outfit's own dye colours
// (src0..src5) are redrawn in the colours the player picked (dst0..dst5), shade for shade.
// Everything else in the sprite (skin, eyes, metal, wood) is left as drawn.
// The colours are given in sRGB; the texture may reach the shader in sRGB or linear space
// (renderer / project settings), so both are matched.
shader_type canvas_item;

uniform vec4 src0; uniform vec4 dst0;
uniform vec4 src1; uniform vec4 dst1;
uniform vec4 src2; uniform vec4 dst2;
uniform vec4 src3; uniform vec4 dst3;
uniform vec4 src4; uniform vec4 dst4;
uniform vec4 src5; uniform vec4 dst5;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 swap(vec3 c, vec4 s, vec4 d, inout bool hit) {
	if (hit || s.a < 0.5) {
		return c;
	}
	if (distance(c, s.rgb) < 0.02) {
		hit = true;
		return d.rgb;
	}
	if (distance(c, to_linear(s.rgb)) < 0.01) {
		hit = true;
		return to_linear(d.rgb);
	}
	return c;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	bool hit = false;
	vec3 o = c.rgb;
	o = swap(o, src0, dst0, hit);
	o = swap(o, src1, dst1, hit);
	o = swap(o, src2, dst2, hit);
	o = swap(o, src3, dst3, hit);
	o = swap(o, src4, dst4, hit);
	o = swap(o, src5, dst5, hit);
	// COLOR arrives as texture x modulate: keep only the modulate (fury flush, fades)
	vec4 tint = COLOR / max(c, vec4(0.0001));
	COLOR = vec4(o, c.a) * tint;
}
