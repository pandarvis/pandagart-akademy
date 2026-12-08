shader_type canvas_item;
render_mode unshaded;

void fragment() {
	float head = 1.0 - smoothstep(0.11, 0.40, UV.y);
	float foot = smoothstep(0.78, 1.0, UV.y);
	COLOR = vec4(0.035, 0.060, 0.087, head * 0.59 + foot * 0.52);
}
