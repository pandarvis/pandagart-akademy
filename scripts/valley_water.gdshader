shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec4 water_color : source_color = vec4(0.15, 0.26, 0.35, 1.0);
uniform vec4 ripple_color : source_color = vec4(0.29, 0.41, 0.49, 1.0);

varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 ground = ground_position;
	float swell = sin(ground.x * 0.23 + ground.y * 0.45 + sin(ground.x * 0.50) * 1.2);
	float eddy = sin(ground.x * 0.79 - ground.y * 0.24 + sin(ground.y * 0.61));
	float wash = swell * 0.12 + eddy * 0.07 + 0.21;
	float phase = ground.y * 3.3 + sin(ground.x * 0.53 + TIME * 0.21) * 1.1 - TIME * 0.48;
	float ripple = smoothstep(0.88, 1.0, sin(phase));
	float glints = smoothstep(0.26, 0.93, sin(ground.x * 1.34 + ground.y * 0.59));
	ALBEDO = mix(water_color.rgb, ripple_color.rgb, wash + ripple * glints * 0.18);
}
