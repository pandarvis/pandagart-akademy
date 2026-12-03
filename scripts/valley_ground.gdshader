shader_type spatial;

uniform vec4 soil_color : source_color = vec4(0.27, 0.31, 0.22, 1.0);
uniform vec4 grass_color : source_color = vec4(0.41, 0.49, 0.32, 1.0);
// Campagne (city_countryside.gd) : au-delà de l’emprise de la cité, les prés se partagent en parcelles
// de teintes voisines (foin, herbe drue, pré fauché). city_edge donne le rayon de l’emprise pour chacun
// des 160 secteurs angulaires autour de city_center ; dedans, le pré reste uni.
const int EDGE_BINS = 160;
uniform vec2 city_center = vec2(0.0, 2.0);
uniform float city_edge[EDGE_BINS];
uniform float parcel_angle = 0.38;
uniform vec2 parcel_size = vec2(9.0, 6.5);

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

// Part de campagne : 0 dans l’emprise de la cité, 1 au-delà (fondu de 3 unités).
float countryside(vec2 point) {
	vec2 rel = point - city_center;
	float slot = fract(atan(rel.y, rel.x) / 6.2831853) * float(EDGE_BINS);
	int bin = int(floor(slot)) % EDGE_BINS;
	float edge = mix(city_edge[bin], city_edge[(bin + 1) % EDGE_BINS], fract(slot));
	return smoothstep(edge, edge + 3.0, length(rel));
}

void fragment() {
	float meadow = field_noise(ground_position * 0.23);
	float patches = field_noise(ground_position * 0.65 + 12.0);
	float grass = smoothstep(0.24, 0.84, meadow * 0.84 + patches * 0.16);
	vec3 field = mix(soil_color.rgb, grass_color.rgb, grass * 0.74) * mix(0.98, 1.02, patches);
	// Parcellaire tourné, rangées décalées d’une demi-parcelle (mêmes bords que les haies).
	float c = cos(parcel_angle);
	float s = sin(parcel_angle);
	vec2 q = vec2(c * ground_position.x + s * ground_position.y, -s * ground_position.x + c * ground_position.y);
	float row = floor(q.y / parcel_size.y);
	q.x += mod(row, 2.0) * 0.5 * parcel_size.x;
	vec2 parcel = vec2(floor(q.x / parcel_size.x), row);
	vec2 inside = fract(q / parcel_size);
	float pick = field_hash(parcel + vec2(17.0, 3.0));
	vec3 tinted = field;
	if (pick < 0.28) {
		tinted = mix(field, field * vec3(1.1, 1.06, 0.86), 0.5);
	} else if (pick < 0.52) {
		tinted = field * vec3(0.95, 0.98, 0.95);
	} else if (pick < 0.7) {
		tinted = field * (1.015 + 0.025 * step(0.5, fract(inside.x * 7.0)));
	}
	// Une marge d’herbe plus sombre au pied des bords de parcelle.
	float rim = 1.0 - smoothstep(0.0, 0.035, min(min(inside.x, 1.0 - inside.x), min(inside.y, 1.0 - inside.y)));
	tinted *= 1.0 - rim * 0.05;
	field = mix(field, tinted, countryside(ground_position));
	// La couleur de sommet du relief teinte berges sablées et crêtes rocheuses ; alpha = poids.
	ALBEDO = mix(field, COLOR.rgb, COLOR.a);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
