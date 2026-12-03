shader_type canvas_item;
render_mode unshaded;

void fragment() {
	float head = 1.0 - smoothstep(0.06, 0.49, UV.y);
	float foot = smoothstep(0.68, 0.99, UV.y);
	float corners = smoothstep(0.29, 0.69, length((UV - vec2(0.5, 0.49)) * vec2(0.71, 0.88)));
	COLOR = vec4(mix(vec3(0.078, 0.115, 0.174), vec3(0.045, 0.099, 0.113), UV.y),
		clamp(head * 0.89 + foot * 0.90 + corners * 0.12, 0.0, 0.97));
}
