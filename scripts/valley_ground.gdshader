shader_type spatial;

uniform vec4 soil_color : source_color = vec4(0.27, 0.31, 0.22, 1.0);
uniform vec4 grass_color : source_color = vec4(0.41, 0.49, 0.32, 1.0);
uniform float snow = 0.0;
uniform float autumn = 0.0;

varying vec2 ground_position;
varying float ridge_distance;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	// Ce modelé ne gagne que les crêtes au-delà des quartiers.
	ridge_distance = smoothstep(0.0, 29.0, max(abs(ground_position.x) - 25.0, abs(ground_position.y) - 39.0));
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
	float grass = smoothstep(0.20, 0.82, meadow * 0.75 + patches * 0.25);
	vec3 field = mix(soil_color.rgb, grass_color.rgb, grass);
	// Les petites touches d’herbe se fondent en masses de couleur au recul.
	vec2 tuft_grid = ground_position * vec2(5.5, 8.5);
	tuft_grid.x += floor(tuft_grid.y) * 0.47;
	float tuft = 1.0 - smoothstep(0.12, 0.36, length((fract(tuft_grid) - 0.5) * vec2(0.85, 1.4)));
	float near_grass = 1.0 - smoothstep(0.15, 0.62, max(fwidth(tuft_grid.y), fwidth(ground_position.x) * 5.5));
	field *= 1.0 + (field_hash(floor(tuft_grid)) - 0.30) * tuft * near_grass * 0.28;
	// La couleur de sommet du relief teinte berges sablées et crêtes rocheuses ; alpha = poids.
	vec3 ground = mix(field, COLOR.rgb, COLOR.a);
	ground = mix(ground, mix(vec3(0.54, 0.36, 0.22), vec3(0.71, 0.55, 0.28), patches), autumn * 0.44);
	vec3 frost = mix(vec3(0.55, 0.65, 0.75), vec3(0.85, 0.90, 0.94), grass);
	ground = mix(ground, frost, snow * (0.69 + patches * 0.25));
	ALBEDO = mix(ground, vec3(0.56, 0.48, 0.58), ridge_distance * 0.56);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
