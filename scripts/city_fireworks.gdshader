shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float clock = 0.0;
varying float energy;
varying vec3 dye;
void vertex() {
	vec4 s = INSTANCE_CUSTOM;
	float volley = round(s.x * 6.0);
	float ray = round(s.y * 34.0);
	float elapsed = clock - 0.10 - 0.80 * volley;
	float flight = clamp(elapsed / 0.62, 0.0, 1.0);
	float age = max(elapsed - 0.62, 0.0);
	vec3 p = MODEL_MATRIX[3].xyz;
	p.y += (4.8 + s.w * 2.9) * (1.0 - pow(1.0 - flight, 1.6));
	float a = ray * 2.399963;
	float h = (ray - 1.0) / 32.0 * 2.0 - 1.0;
	float radius = sqrt(max(0.0, 1.0 - h * h));
	vec3 direction = vec3(cos(a) * radius, h, sin(a) * radius);
	p += direction * (1.6 + s.z * 1.2) * (1.0 - exp(-age * 2.9));
	p.y -= age * age * 0.79;
	float tail = 1.0 - smoothstep(0.5, 1.55, age);
	energy = ray < 0.5 ? step(0.0, elapsed) * (1.0 - smoothstep(0.0, 0.18, age)) : step(0.62, elapsed) * tail;
	float pixel = ray < 0.5 ? 0.43 : 0.17 + s.z * 0.15;
	vec4 eye = VIEW_MATRIX * vec4(p, 1.0);
	eye.xy += VERTEX.xy * pixel;
	POSITION = PROJECTION_MATRIX * eye;
	dye = mix(vec3(1.0, 0.65, 0.29), vec3(0.47, 1.0, 0.84), mod(volley, 3.0) * 0.50);
	if (mod(volley, 3.0) > 1.5) { dye = vec3(0.92, 0.58, 1.0); }
}
void fragment() {
	vec2 p = abs(UV - 0.5);
	float r = length(p);
	float star = max(1.0 - smoothstep(0.03, 0.18, r), (1.0 - smoothstep(0.015, 0.049, min(p.x, p.y))) * (1.0 - smoothstep(0.07, 0.45, max(p.x, p.y))));
	ALBEDO = mix(dye, vec3(1.0, 0.97, 0.82), star * 0.65);
	ALPHA = energy * (star + exp(-r * 7.5) * 0.55) * (1.0 - smoothstep(0.42, 0.5, r));
}
