// Pavés de rue (0,30 × 0,23) et dalles de place posées en diagonale (0,37 × 0,33). Porté de ville/pavage.gdshader.
// Lot 1 bis : sur une rue (along_street), les pavés suivent l’axe : UV porte l’abscisse curviligne et
// l’écart à l’axe, si bien que les rangs tournent avec la rue courbe et se prolongent d’une rue à l’autre.
shader_type spatial;
render_mode specular_disabled;
uniform bool parvis = false;
uniform bool along_street = false;
varying vec2 world_xz;
void vertex() { world_xz = along_street ? UV : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float hash(vec2 p) { return fract(sin(dot(mod(p, 127.0), vec2(37.17, 91.21))) * 4375.13); }
void fragment() {
	vec2 p = world_xz;
	if (parvis) { p = mat2(vec2(.707,.707),vec2(-.707,.707))*p; }
	vec2 unit = parvis ? vec2(.37,.33) : vec2(.30,.23);
	vec2 grid = p / unit;
	grid.x += mod(floor(grid.y),2.0)*.5;
	vec2 id = floor(grid);
	vec2 q = abs(fract(grid)-.5);
	float edge = max(q.x + q.y*.055, q.y + q.x*.055);
	float aa = max(fwidth(edge),.015);
	float grout = smoothstep(.474-aa,.495+aa,edge);
	float variation = hash(id);
	vec3 stone = mix(vec3(.43,.425,.43),vec3(.55,.53,.515),variation);
	if (parvis) { stone += vec3(.067,.056,.042); }
	float far_fade = smoothstep(.12,.60,max(fwidth(grid).x,fwidth(grid).y));
	ALBEDO = mix(mix(stone,vec3(.33,.32,.335),grout*.72),vec3(.49,.48,.475),far_fade);
	ROUGHNESS = 1.0;
}
