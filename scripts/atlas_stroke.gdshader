shader_type canvas_item;
uniform float width_scale = 1.0;
void vertex() {
	if (UV.x > 16.0) {
		VERTEX += (UV - vec2(32.0,0.0)) * (width_scale-1.0);
	}
}
