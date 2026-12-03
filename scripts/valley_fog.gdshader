shader_type canvas_item;
render_mode unshaded;

uniform vec2 ground_origin;
uniform vec2 ground_right;
uniform vec2 ground_down;
uniform float density = 0.975;
uniform float clock = 0.0;
uniform float night = 0.0;
uniform vec4 mist_color : source_color = vec4(0.13, 0.16, 0.24, 1.0);
uniform vec4 mist_highlight : source_color = vec4(0.39, 0.44, 0.54, 1.0);
// Clairières : îlots et corridors ouverts, lots accessibles (centre au sol, demi-axes).
const int MAX_CLEARINGS = 32;
uniform vec4 clearings[MAX_CLEARINGS];
uniform int clearing_count;
// Halos : la borne de chaque site de l’anneau suivant reste lisible dans la brume, qui s’éclaircit
// sans s’ouvrir (le site reste sous le voile).
const int MAX_HALOS = 6;
uniform vec4 halos[MAX_HALOS];
uniform int halo_count;
uniform float halo_strength = 0.58;

float mist_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	vec2 fade = local * local * (3.0 - 2.0 * local);
	float top = mix(fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453),
		fract(sin(dot(cell + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453), fade.x);
	float bottom = mix(fract(sin(dot(cell + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453),
		fract(sin(dot(cell + vec2(1.0), vec2(127.1, 311.7))) * 43758.5453), fade.x);
	return mix(top, bottom, fade.y);
}

void fragment() {
	vec2 ground = ground_origin + UV.x * ground_right + UV.y * ground_down;
	float drift = mist_noise(ground * vec2(0.52, 0.87) + vec2(clock * 0.042, -clock * 0.024));
	float edge = (drift - 0.5) * 0.25;
	float uncovered = 0.0;
	for (int index = 0; index < MAX_CLEARINGS; index++) {
		if (index >= clearing_count) {
			break;
		}
		vec4 region = clearings[index];
		vec2 offset = (ground - region.xy) / max(region.zw, vec2(0.001));
		uncovered = max(uncovered, 1.0 - smoothstep(0.65, 1.33, dot(offset, offset) + edge));
	}
	for (int index = 0; index < MAX_HALOS; index++) {
		if (index >= halo_count) {
			break;
		}
		vec4 halo = halos[index];
		vec2 offset = (ground - halo.xy) / max(halo.zw, vec2(0.001));
		uncovered = max(uncovered, halo_strength * (1.0 - smoothstep(0.25, 1.0, dot(offset, offset) + edge * 0.5)));
	}
	float bands = mist_noise(ground * vec2(0.24, 0.78) + vec2(-clock * 0.019, 2.1));
	vec3 shade = mix(mist_color.rgb, mist_highlight.rgb, drift * 0.31 + bands * 0.44);
	// Le voile existant porte la voûte étoilée uniquement au-delà de la clairière.
	if (night > 0.02) {
		vec2 pixel = UV / SCREEN_PIXEL_SIZE;
		vec2 cell = floor(pixel / 28.0);
		vec2 jitter = fract(sin(vec2(dot(cell, vec2(18.5, 76.3)), dot(cell, vec2(31.3, 52.1)))) * 14837.3);
		vec2 p = mod(pixel, 28.0) - (3.0 + 22.0 * jitter);
		float radius = 0.45 + jitter.x * 0.73;
		float star = (1.0 - smoothstep(radius * 0.3, radius + 0.6, length(p))) * smoothstep(0.62, 0.92, jitter.y);
		shade += vec3(0.70, 0.78, 0.89) * star * night * smoothstep(0.80, 0.98, 1.0 - uncovered);
	}
	COLOR = vec4(shade, (1.0 - uncovered) * density);
}
