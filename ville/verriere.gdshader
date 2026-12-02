shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, specular_disabled;

uniform float clock = 0.0;
varying float phase;

void vertex() {
	phase = MODEL_MATRIX[3].x * 1.43;
}

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float glint = 0.5 + 0.5 * sin(clock * 0.82 + UV.x * 0.6 + UV.y * 1.1 + phase);
	vec3 tint = mix(vec3(0.45, 0.67, 0.62), vec3(0.76, 0.87, 0.73), glint * 0.53 + rim * 0.30);
	ALBEDO = tint;
	EMISSION = tint * (0.25 + 0.11 * glint);
	ALPHA = 0.24 + 0.21 * rim + 0.09 * glint;
}
