shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform float clock = 0.0;

// UV.x distingue chaque plante. UV.y croît de la tige à la pointe.
// Le bois, les murets et les banquettes ont un poids nul.
void vertex() {
	float phase = UV.x * 6.28318 + MODEL_MATRIX[3].x * 0.71;
	float breeze = sin(clock * 1.18 + phase) + 0.34 * sin(clock * 2.03 + phase * 1.61);
	VERTEX.x += UV.y * 0.083 * breeze;
	VERTEX.z += UV.y * 0.038 * cos(clock * 1.24 + phase);
	VERTEX.y += UV.y * 0.032 * sin(clock * 1.18 + phase);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;
}
