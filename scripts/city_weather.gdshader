shader_type canvas_item;
render_mode unshaded;

uniform int kind = 1; // 1 pluie, 2 neige, 3 feuilles.
uniform float clock = 0.0;

vec2 random_pair(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.xx + p.yz) * p.zy);
}

vec4 layer(vec2 pixel, float depth) {
	bool rain = kind == 1;
	bool leaves = kind == 3;
	vec2 grid_size = rain ? vec2(37.0, 62.0) : (leaves ? vec2(112.0, 95.0) : vec2(53.0, 58.0));
	grid_size *= depth;
	float t = clock / depth;
	pixel.y -= t * (rain ? 221.0 : (leaves ? 27.0 : 33.0));
	pixel.x += rain ? pixel.y * 0.22 : -t * 13.0 - sin(pixel.y * 0.012 + t * 1.4) * 7.0;
	vec2 cell = floor(pixel / grid_size);
	vec2 seed = random_pair(cell + depth * 92.4);
	vec2 p = mod(pixel, grid_size) - grid_size * (0.25 + 0.5 * seed);
	float a;
	vec3 tint;
	if (rain) {
		a = (1.0 - smoothstep(0.15, 1.08, abs(p.x))) * (1.0 - smoothstep(1.0, 7.0 + seed.y * 6.0, abs(p.y)));
		tint = vec3(0.76, 0.87, 0.96);
		a *= 0.49;
	} else if (leaves) {
		float angle = seed.x * 6.28 + t * 1.7;
		vec2 blade = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
		float breadth = (1.1 + abs(sin(angle * 0.85)) * 1.55) * depth;
		float shape = abs(blade.x / (4.6 * depth)) + abs(blade.y / breadth);
		a = (1.0 - smoothstep(0.70, 1.08, shape)) * 0.87;
		tint = mix(vec3(0.77, 0.29, 0.11), vec3(1.0, 0.79, 0.33), seed.y);
	} else {
		float radius = (0.78 + seed.x * 1.30) * depth;
		a = (1.0 - smoothstep(0.18 * radius, 1.3 * radius, length(p))) * (0.56 + seed.y * 0.4);
		tint = vec3(0.94, 0.97, 1.0);
	}
	return vec4(tint, a);
}

void fragment() {
	vec2 pixel = UV / SCREEN_PIXEL_SIZE;
	vec4 far = layer(pixel, 0.74);
	vec4 near = layer(pixel, 1.32);
	COLOR = vec4(mix(far.rgb, near.rgb, near.a), max(far.a * 0.62, near.a));
}
