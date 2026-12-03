shader_type canvas_item;
render_mode unshaded;
uniform float reveal : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 lettering = texture(TEXTURE, UV);
	float beam = exp(-85.0 * pow(UV.x + 0.15 * UV.y - mix(-0.35, 1.52, reveal), 2.0));
	vec3 brass = mix(vec3(0.93, 0.77, 0.47), vec3(1.0, 0.97, 0.83), 1.0 - UV.y);
	COLOR = vec4(mix(brass, vec3(1.0), beam), lettering.a);
}
