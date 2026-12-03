shader_type canvas_item;
render_mode unshaded;
uniform vec2 world_origin;
uniform vec2 world_per_pixel = vec2(1.0);
uniform float phase = 0.0;
varying vec2 world;
void vertex() {
	world = VERTEX * world_per_pixel + world_origin;
}
float field(vec2 p) {
	return sin(p.x + sin(p.y * 1.3)) * .45 + cos(p.y + p.x * .4) * .32 + sin(p.y * 2.4 - p.x * 2.1) * .19;
}
void fragment() {
	vec2 wind = vec2(phase * 19.0, phase * 7.0);
	float shade = smoothstep(-.30, .58, field((world - wind) / vec2(128.0, 93.0)));
	COLOR = vec4(.055, .105, .17, shade * .23);
}
