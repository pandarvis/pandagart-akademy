shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;

uniform float clock = 0.0;
varying vec3 plant_color;

void vertex() {
	// Chaque rang est coupé en avançant dans le champ, puis repoussé au même endroit.
	float season = fract(clock / 48.0 + INSTANCE_CUSTOM.y);
	float cut = smoothstep(0.82 + INSTANCE_CUSTOM.z * 0.10, 0.84 + INSTANCE_CUSTOM.z * 0.10, season);
	float growth = (0.15 + 0.85 * smoothstep(0.01, 0.43, season)) * (1.0 - 0.88 * cut);
	float ripeness = smoothstep(0.25, 0.64, season);
	float species = INSTANCE_CUSTOM.x;
	float tip = UV.x;
	vec3 shoot = mix(vec3(0.33, 0.49, 0.25), vec3(0.62, 0.73, 0.41), tip);
	vec3 mature;
	if (species < 0.16) {
		mature = mix(vec3(0.72, 0.53, 0.27), vec3(0.99, 0.80, 0.38), tip);
	} else if (species < 0.50) {
		mature = mix(vec3(0.26, 0.49, 0.36), vec3(0.70, 0.81, 0.49), tip);
	} else if (species < 0.84) {
		mature = mix(vec3(0.31, 0.46, 0.24), vec3(0.99, 0.71, 0.21), smoothstep(0.42, 0.7, tip));
		mature = mix(mature, vec3(0.39, 0.23, 0.15), smoothstep(0.87, 0.98, tip));
	} else {
		mature = mix(vec3(0.35, 0.51, 0.44), vec3(0.77, 0.57, 0.86), tip);
	}
	plant_color = mix(shoot, mature, ripeness) * UV.y * (0.88 + INSTANCE_CUSTOM.w * 0.17);
	plant_color = mix(plant_color, vec3(0.68, 0.58, 0.36), cut * 0.72);
	float height = VERTEX.y;
	VERTEX.xz *= mix(0.42, 1.0, growth);
	VERTEX.y *= growth;
	vec2 root = MODEL_MATRIX[3].xz;
	float gust = sin(dot(root, vec2(0.94, 1.27)) - clock * 2.25)
			+ 0.32 * sin(root.y * 2.7 + root.x - clock * 4.2 + INSTANCE_CUSTOM.w);
	VERTEX.xz += vec2(0.15, 0.067) * gust * height * height * growth;
}

void fragment() {
	ALBEDO = plant_color;
	ROUGHNESS = 1.0;
	EMISSION = plant_color * 0.11;
}
