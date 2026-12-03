shader_type canvas_item;
render_mode unshaded;
uniform float reveal : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float ink = texture(TEXTURE, UV).a;
	vec2 relief = TEXTURE_PIXEL_SIZE * vec2(0.9, 1.3);
	float lower = texture(TEXTURE, UV - relief).a;
	float upper = texture(TEXTURE, UV + relief).a;
	float beam = exp(-135.0 * pow(UV.x + 0.17 * UV.y - mix(-0.35, 1.52, reveal), 2.0));
	float facing = 0.5 + 0.5 * cos((UV.y - 0.19) * 7.0);
	vec3 brass = mix(vec3(0.80, 0.54, 0.26), vec3(1.0, 0.92, 0.69), facing);
	brass += clamp(ink - lower, 0.0, 1.0) * vec3(0.27, 0.25, 0.19);
	brass = mix(brass, vec3(1.0, 0.98, 0.87), beam * 0.86);
	float face = max(ink, upper * 0.42);
	COLOR = vec4(mix(vec3(0.33, 0.20, 0.10), brass, face), max(face, lower * 0.94));
}
