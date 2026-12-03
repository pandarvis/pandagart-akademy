shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float clock = 0.0;
varying float light;
void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float t = clock * (0.50 + seed.w * 0.34) + 60.0 * seed.x;
	vec3 anchor = MODEL_MATRIX[3].xyz + vec3(sin(t * 0.91) * 0.28, sin(t * 1.4) * 0.22, cos(t) * 0.27);
	vec4 eye = VIEW_MATRIX * vec4(anchor, 1.0);
	light = smoothstep(-0.45, 0.87, sin(t * (1.45 + seed.y * 0.4)));
	eye.xy += VERTEX.xy * (0.12 + seed.z * 0.13);
	POSITION = PROJECTION_MATRIX * eye;
}
void fragment() {
	float r = length(UV - 0.5);
	float core = 1.0 - smoothstep(0.025, 0.13, r);
	float haze = exp(-r * 9.0) * (1.0 - smoothstep(0.34, 0.49, r));
	ALBEDO = mix(vec3(0.62, 0.87, 0.25), vec3(1.0, 0.94, 0.62), core);
	ALPHA = (core + haze * 0.8) * light;
}
