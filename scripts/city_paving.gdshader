// Pavés de rue (0,30 × 0,23) et dalles de place posées en diagonale (0,37 × 0,33). Porté de ville/pavage.gdshader.
// Lot 1 bis : sur une rue (along_street), les pavés suivent l’axe : UV porte l’abscisse curviligne et
// l’écart à l’axe, si bien que les rangs tournent avec la rue courbe et se prolongent d’une rue à l’autre.
// Âges de la ville : terre battue à ornières (I), empierrement de moellons (II), pavés (III), pavés réglés
// à caniveau central (IV), grande avenue dallée et pavés clairs (V). UV2.x porte la demi-largeur de la rue.
// Au passage d’âge, le nouvel âge gagne depuis l’Académie (wave_radius), bordé d’un liseré clair.
shader_type spatial;
uniform float wet = 0.0;
uniform float snow = 0.0;
uniform vec4 sky_tint : source_color = vec4(0.7, 0.8, 0.87, 1.0);
uniform bool parvis = false;
uniform bool along_street = false;
// Parvis de l’Académie : dallé à tout âge.
uniform bool academy = false;
uniform int age = 3;
uniform int previous_age = 3;
uniform vec2 wave_origin = vec2(0.0, -3.72);
uniform float wave_radius = 100000.0;
varying vec2 world_xz;
varying vec2 ground_xz;
varying float half_width;
void vertex() {
	ground_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	world_xz = along_street ? UV : ground_xz;
	half_width = UV2.x;
}
float hash(vec2 p) { return fract(sin(dot(mod(p, 127.0), vec2(37.17, 91.21))) * 4375.13); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Pavés ou dalles en quinconce ; au loin, la valeur moyenne.
vec3 setts(vec2 p, vec2 unit, vec3 low, vec3 high, vec3 joint) {
	vec2 grid = p / unit;
	grid.x += mod(floor(grid.y), 2.0) * .5;
	vec2 id = floor(grid);
	vec2 q = abs(fract(grid) - .5);
	float edge = max(q.x + q.y * .055, q.y + q.x * .055);
	float aa = max(fwidth(edge), .015);
	float grout = smoothstep(.474 - aa, .495 + aa, edge);
	vec3 stone = mix(low, high, hash(id));
	float far_fade = smoothstep(.12, .60, max(fwidth(grid).x, fwidth(grid).y));
	return mix(mix(stone, joint, grout * .72), mix(low, high, .5) * .97 + joint * .03, far_fade);
}
// Terre battue : deux ornières le long de l’axe, cailloux épars.
vec3 dirt(vec2 p, float lateral) {
	float n = noise(p * 1.7) * .6 + noise(p * 5.3) * .4;
	vec3 base = mix(vec3(.47, .39, .29), vec3(.57, .48, .36), n);
	float rut = along_street ? 1.0 - smoothstep(.0, .1, abs(abs(lateral) - .42)) : 0.0;
	base = mix(base, vec3(.39, .32, .24), rut * .5);
	vec2 cell = p * 9.0;
	float pebble = step(.9, hash(floor(cell))) * (1.0 - smoothstep(.16, .3, length(fract(cell) - .5)));
	base = mix(base, vec3(.63, .59, .52), pebble * .7);
	float far_fade = smoothstep(.25, .9, max(fwidth(cell).x, fwidth(cell).y));
	return mix(base, vec3(.51, .43, .32), far_fade);
}
// Empierrement : moellons irréguliers (cellules de Voronoï) dans la terre.
vec3 rubble(vec2 p) {
	vec2 g = p / .22;
	vec2 i = floor(g);
	vec2 f = fract(g);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 best = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 c = o + .15 + .7 * vec2(hash(i + o), hash(i + o + vec2(17.3, 41.9))) - f;
			float d = dot(c, c);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				best = i + o;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	float aa = max(fwidth(edge), .02);
	float stone_mask = smoothstep(.09 - aa, .17 + aa, edge);
	vec3 stone = mix(vec3(.46, .43, .39), vec3(.60, .56, .50), hash(best));
	vec3 c = mix(vec3(.43, .36, .27), stone, stone_mask);
	float far_fade = smoothstep(.15, .6, max(fwidth(g).x, fwidth(g).y));
	return mix(c, vec3(.52, .48, .42), far_fade);
}
vec3 paving(int a, vec2 p, float lateral) {
	if (academy) {
		vec2 d = mat2(vec2(.707, .707), vec2(-.707, .707)) * p;
		return setts(d, vec2(.37, .33), vec3(.497, .481, .472), vec3(.617, .586, .557), vec3(.33, .32, .335));
	}
	if (a <= 1) {
		return dirt(p, lateral);
	}
	if (a == 2) {
		return rubble(p);
	}
	if (parvis) {
		vec2 d = mat2(vec2(.707, .707), vec2(-.707, .707)) * p;
		vec3 lift = a >= 4 ? vec3(.04, .035, .03) : vec3(0.0);
		return setts(d, vec2(.37, .33), vec3(.497, .481, .472) + lift, vec3(.617, .586, .557) + lift, vec3(.33, .32, .335));
	}
	if (a == 3) {
		return setts(p, vec2(.30, .23), vec3(.43, .425, .43), vec3(.55, .53, .515), vec3(.33, .32, .335));
	}
	float side = abs(lateral);
	// Cité : la grande rue devient une avenue de grandes dalles claires, bordée d’un rang de pavés.
	if (a >= 5 && half_width > .85 && side < .8) {
		return setts(p, vec2(.62, .46), vec3(.57, .55, .52), vec3(.66, .63, .59), vec3(.42, .41, .40));
	}
	vec3 lift = a >= 5 ? vec3(.05, .045, .04) : vec3(.02, .018, .015);
	vec3 c = setts(p, vec2(.28, .22), vec3(.47, .46, .46) + lift, vec3(.56, .545, .53) + lift, vec3(.34, .33, .34));
	// Caniveau central des rues réglées.
	if (half_width > .5 && side < .1) {
		c = mix(c, vec3(.36, .36, .38), .55);
	}
	return c;
}
void fragment() {
	float reach = distance(ground_xz, wave_origin);
	int a = reach < wave_radius ? age : previous_age;
	float lateral = along_street ? world_xz.y / max(half_width, .05) : 0.0;
	vec3 color = paving(a, world_xz, lateral);
	// Liseré de l’onde de passage d’âge.
	if (wave_radius < 1000.0 && !academy) {
		color += vec3(.10, .08, .04) * (1.0 - smoothstep(0.0, 1.4, abs(reach - wave_radius)));
	}
	float pool = 0.0;
	if (wet > 0.0 || snow > 0.0) {
		float hollows = noise(ground_xz * vec2(1.8, 0.77));
		pool = smoothstep(0.46, 0.67, hollows) * wet;
		color *= 1.0 - wet * 0.25;
		color = mix(color, sky_tint.rgb, pool * 0.29);
		float margin = along_street ? smoothstep(0.46, 0.89, abs(lateral)) : 0.34;
		color = mix(color, vec3(0.84, 0.89, 0.94), snow * margin * smoothstep(0.25, 0.76, hollows));
	}
	ALBEDO = color;
	ROUGHNESS = mix(1.0, 0.14, pool);
	SPECULAR = 0.50 * pool;
}
