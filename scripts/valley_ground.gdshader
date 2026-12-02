shader_type spatial;

uniform vec4 soil_color : source_color = vec4(0.27, 0.31, 0.22, 1.0);
uniform vec4 grass_color : source_color = vec4(0.41, 0.49, 0.32, 1.0);

varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float field_hash(vec2 cell) {
	vec3 hashed = fract(cell.xyx * 0.1031);
	hashed += dot(hashed, hashed.yzx + 31.32);
	return fract((hashed.x + hashed.y) * hashed.z);
}

float field_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 fraction = fract(point);
	vec2 blend = fraction * fraction * (3.0 - 2.0 * fraction);
	return mix(mix(field_hash(cell), field_hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(field_hash(cell + vec2(0.0, 1.0)), field_hash(cell + vec2(1.0)), blend.x), blend.y);
}

void fragment() {
	float meadow = field_noise(ground_position * 0.23);
	float patches = field_noise(ground_position * 0.65 + 12.0);
	float grass = smoothstep(0.24, 0.84, meadow * 0.84 + patches * 0.16);
	vec3 field = mix(soil_color.rgb, grass_color.rgb, grass * 0.74) * mix(0.98, 1.02, patches);
	// La couleur de sommet du relief teinte berges sablées et crêtes rocheuses ; alpha = poids.
	ALBEDO = mix(field, COLOR.rgb, COLOR.a);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
