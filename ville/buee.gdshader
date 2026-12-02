shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float clock = 0.0;
varying float phase;

void vertex() {
	// Le voile de condensation reste face à la caméra lors du tour de la verrière.
	vec4 anchor = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	anchor.xy += VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	POSITION = PROJECTION_MATRIX * anchor;
	phase = MODEL_MATRIX[3].x * 0.73;
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	float vapour = 0.0;
	for (int i = 0; i < 3; i++) {
		float age = fract(clock * 0.26 + phase + float(i) / 3.0);
		vec2 center = vec2(-0.15 + 0.34 * age * age + 0.043 * sin(age * 5.2 + phase), 0.10 + age * 0.68);
		vec2 radius = vec2(0.11 + 0.18 * age, 0.11 + 0.15 * age);
		float cloud = 1.0 - smoothstep(0.0, 1.0, length((p - center) / radius));
		vapour += cloud * smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(0.56, 1.0, age));
	}
	ALBEDO = vec3(0.83, 0.91, 0.83);
	ALPHA = vapour * 0.43;
}
