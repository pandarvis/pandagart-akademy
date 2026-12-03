shader_type sky;
uniform vec4 zenith : source_color = vec4(0.35, 0.49, 0.65, 1.0);
uniform vec4 horizon : source_color = vec4(0.96, 0.72, 0.53, 1.0);
uniform float night = 0.0;
uniform float aurora = 0.0;
uniform float veille = 0.0;

float stitch(vec2 p, vec2 a, vec2 b) {
	vec2 offset = b - a;
	float t = clamp(dot(p - a, offset) / dot(offset, offset), 0.0, 1.0);
	return 1.0 - smoothstep(0.0006, 0.0025, length(p - a - t * offset));
}

vec3 constellation(vec2 p, bool path) {
	const vec2 stars[8] = {vec2(-0.122,0.008), vec2(-0.058,0.075), vec2(0.018,0.051), vec2(0.072,0.098), vec2(0.059,0.008), vec2(0.004,-0.051), vec2(-0.060,-0.034), vec2(-0.122,0.008)};
	const vec2 way[8] = {vec2(-0.15,-0.05),vec2(-0.093,-0.012),vec2(-0.048,-0.024),vec2(0.01,0.055),vec2(0.072,0.035),vec2(0.126,0.084),vec2(0.16,0.075),vec2(0.16,0.075)};
	float wick = 0.0;
	float line = 0.0;
	for (int i = 0; i < 7; i++) {
		vec2 a = path ? way[i] : stars[i];
		vec2 b = path ? way[i+1] : stars[i+1];
		vec2 delta = abs(p - a);
		float distance_to_star = length(delta);
		wick += exp(-distance_to_star * 185.0) + 1.3 * (1.0 - smoothstep(0.0006, 0.0042, distance_to_star));
		wick += 0.42 * exp(-min(delta.x,delta.y) * 950.0 - max(delta.x,delta.y) * 90.0);
		if (!path || i < 6) { line += stitch(p, a, b); }
	}
	return vec3(0.39,0.58,0.82) * line * 0.33 + vec3(1.0,0.84,0.56) * wick;
}

void sky() {
	vec3 sky_color = mix(horizon.rgb, zenith.rgb, smoothstep(0.0, 0.86, EYEDIR.y));
	COLOR = sky_color;
	if (night > 0.001 && EYEDIR.y > -0.02) {
		vec2 grid = SKY_COORDS * vec2(580.0, 290.0);
		float seed = fract(sin(dot(floor(grid), vec2(32.7, 57.1))) * 13851.7);
		float star = (1.0 - smoothstep(0.04, 0.22, length(fract(grid) - vec2(seed, fract(seed * 8.3))))) * step(0.91, seed);
		float moon = smoothstep(0.9991, 0.9996, dot(EYEDIR, normalize(vec3(-0.54, 0.46, 0.7))));
		float az = atan(EYEDIR.x, -EYEDIR.z);
		float alt = asin(clamp(EYEDIR.y,-1.0,1.0));
		vec2 chart = vec2(az + 0.33, alt - 0.19);
		vec3 figures = vec3(0.0);
		if (abs(chart.x) < 0.20 && abs(chart.y) < 0.16) { figures = constellation(chart, false); }
		vec2 path = vec2(az - 1.02, alt - 0.29);
		if (abs(path.x) < 0.22 && abs(path.y) < 0.15) { figures = constellation(path,true); }
		vec3 light = vec3(0.0);
		if (aurora > 0.001) {
			float fold = 0.10 + 0.085 * sin(az * 5.0 + 1.4 + veille * 0.10) + 0.035 * sin(az * 12.0 - veille * 0.15);
			float above = alt - fold;
			float ray = 0.68 + 0.32 * sin(52.0 * az + sin(15.0 * az) + veille * 0.24);
			float ribbon = smoothstep(-0.025,0.018,above) * exp(-max(above,0.0)*9.4) * ray;
			vec3 silk = mix(vec3(0.06,0.52,0.38),vec3(0.32,0.14,0.48),smoothstep(0.03,0.17,above));
			light = aurora * silk * ribbon;
		}
		COLOR += light + night * (vec3(0.78, 0.86, 1.0) * (moon + star * smoothstep(0.03, 0.4, EYEDIR.y)) + figures);
	}
}
