// Le kit cuit les couleurs des pièces dans les sommets et regroupe les maisons par secteur.
// Le décor en coordonnées monde reste continu lors du passage des modèles aux lots du plan.
shader_type spatial;

uniform bool roofing = false;
uniform float snow = 0.0;
uniform float wet = 0.0;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		tint = mix(pow((tint + 0.055) / 1.055, vec3(2.4)), tint / 12.92, lessThan(tint, vec3(0.04045)));
	}
	if (roofing) {
		// Les assises suivent la hauteur sur les deux pans, quelle que soit l’orientation du logis.
		float row = world_pos.y * 6.0;
		float across = dot(world_pos.xz, vec2(-world_normal.z, world_normal.x)) * 3.8;
		float detail = 1.0 - smoothstep(0.13, 0.48, max(fwidth(row), fwidth(across)));
		float tile = across + 0.5 * mod(floor(row), 2.0);
		float seam = 1.0 - smoothstep(0.0, 0.12, fract(row));
		float variation = fract(dot(vec2(floor(tile), floor(row)), vec2(0.38197, 0.61803)));
		float pitch = smoothstep(0.05, 0.4, length(world_normal.xz));
		tint *= 1.0 + detail * pitch * (0.13 * (variation - 0.5) - 0.23 * seam);
		float settled = smoothstep(0.25, 0.78, world_normal.y + 0.09 * variation) * snow;
		tint = mix(tint, vec3(0.83, 0.89, 0.93), settled * (0.82 + variation * 0.12));
		ROUGHNESS = mix(0.57, 0.28, wet);
		SPECULAR = 0.48;
	} else {
		float foot = 1.0 - smoothstep(0.12, 0.88, world_pos.y);
		tint *= mix(vec3(1.0), vec3(0.80, 0.78, 0.80), foot * (1.0 - abs(world_normal.y)));
		ROUGHNESS = 0.94;
		SPECULAR = 0.21;
	}
	ALBEDO = tint;
}
