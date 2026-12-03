shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
uniform float amount = 0.0;
uniform float clock = 0.0;
void fragment() {
	float across = UV.x;
	float along = UV.y;
	float sheets = sin(along * 0.63 + 1.7 * sin(across * 1.7 - clock * 0.12) + clock * 0.16);
	sheets += 0.52 * sin(along * 1.35 - across * 1.4 - clock * 0.20);
	float edges = 1.0 - smoothstep(0.48, 1.98, abs(across + sin(along * 0.3 + clock * 0.12) * 0.27));
	ALBEDO = vec3(0.90, 0.82, 0.88);
	ALPHA = edges * smoothstep(-1.45, 1.25, sheets) * amount * 0.49;
}
