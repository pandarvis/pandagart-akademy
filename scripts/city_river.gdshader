shader_type spatial;

uniform float clock = 0.0;
uniform float wet = 0.0;
uniform float night = 0.0;
uniform vec4 deep_water : source_color = vec4(0.13, 0.34, 0.39, 1.0);
uniform vec4 shallows : source_color = vec4(0.36, 0.59, 0.55, 1.0);
uniform vec4 sunset : source_color = vec4(0.97, 0.75, 0.48, 1.0);

void fragment() {
	float across = UV.x;
	float along = UV.y;
	float banks = smoothstep(0.48, 1.63, abs(across));
	float swell = sin(along * 0.91 - clock * 0.54 + across * 2.3);
	float reflected_sky = 0.5 + 0.5 * sin(along * 0.26 + across * 1.75 + 0.3 * swell);
	vec3 water = mix(deep_water.rgb, shallows.rgb, banks * 0.72 + reflected_sky * 0.23);
	// Reflets cassés par de courtes rides. Leur largeur en pixels filtre les traits sur le plan.
	float phase = across * 17.0 + along * 1.6 - clock * 1.25 + 1.3 * swell;
	float ripples = smoothstep(0.76, 0.99, sin(phase));
	float crest = sin(along * 5.3 - clock * 0.7 + sin(across * 5.0 + along));
	float glint = ripples * smoothstep(0.25, 0.88, crest) * smoothstep(0.35, 0.9, reflected_sky);
	glint *= 1.0 - smoothstep(0.5, 2.6, fwidth(phase));
	if (wet > 0.0) {
		vec2 cell = UV * 3.1;
		float seed = fract(sin(dot(floor(cell), vec2(34.8, 51.9))) * 13897.1);
		float age = fract(clock * 0.88 + seed);
		float ring = abs(length(fract(cell) - vec2(0.31 + seed * 0.34, 0.5)) - age * 0.4);
		glint += (1.0 - smoothstep(0.018, 0.076, ring)) * smoothstep(0.1, 0.3, age) * (1.0 - age) * step(0.55, seed) * wet;
	}
	water = mix(water, vec3(0.11, 0.19, 0.35), night * 0.85);
	ALBEDO = mix(water, sunset.rgb, glint * 0.35);
	ROUGHNESS = 0.30;
	SPECULAR = 0.52;
	EMISSION = mix(sunset.rgb, vec3(0.63, 0.73, 1.0), night) * glint * (0.06 + night * 0.23 + wet * 0.12);
}
