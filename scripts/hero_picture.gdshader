shader_type canvas_item;
// Portraits et illustrations des héros : coins arrondis, filet et fondu bas, en pixels du dessin.

uniform vec2 rect_origin = vec2(0.0);
uniform vec2 rect_size = vec2(1.0);
uniform float radius = 0.0;
uniform float outline_width = 0.0;
uniform vec4 outline_color : source_color = vec4(0.0);
uniform float fade_from = 1.0e6;

varying vec2 local;

void vertex() {
	local = VERTEX - rect_origin;
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 corner = abs(local - half_size) - (half_size - radius);
	float distance = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
	float edge = max(fwidth(distance), 0.001);
	vec4 color = COLOR;
	if (outline_width > 0.0) {
		float ring = clamp(0.5 + (distance + outline_width) / edge, 0.0, 1.0);
		color.rgb = mix(color.rgb, outline_color.rgb, ring * outline_color.a);
	}
	// smoothstep n’est défini que pour un bord bas au-dessus du bord haut.
	float fade = fade_from < rect_size.y ? 1.0 - smoothstep(fade_from, rect_size.y, local.y) : 1.0;
	color.a *= clamp(0.5 - distance / edge, 0.0, 1.0) * fade;
	COLOR = color;
}
