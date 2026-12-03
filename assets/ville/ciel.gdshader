shader_type sky;
uniform vec4 zenith : source_color = vec4(0.35, 0.49, 0.65, 1.0);
uniform vec4 horizon : source_color = vec4(0.96, 0.72, 0.53, 1.0);
uniform float night = 0.0;

void sky() {
	vec3 sky_color = mix(horizon.rgb, zenith.rgb, smoothstep(0.0, 0.86, EYEDIR.y));
	vec2 grid = SKY_COORDS * vec2(580.0, 290.0);
	float seed = fract(sin(dot(floor(grid), vec2(32.7, 57.1))) * 13851.7);
	float star = (1.0 - smoothstep(0.04, 0.22, length(fract(grid) - vec2(seed, fract(seed * 8.3))))) * step(0.91, seed);
	float moon = smoothstep(0.9991, 0.9996, dot(EYEDIR, normalize(vec3(-0.54, 0.46, 0.7))));
	COLOR = sky_color + night * vec3(0.78, 0.86, 1.0) * (moon + star * smoothstep(0.03, 0.4, EYEDIR.y));
}
