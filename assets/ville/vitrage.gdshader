// Vitrages, braises et cristaux du bourg : la teinte est portée par le sommet (kit de la cité).
// Les fenêtres restent lisibles de loin : far_glow monte quand la caméra recule vers le plan.
shader_type spatial;
render_mode shadows_disabled;
uniform float glow : hint_range(0.0, 2.0) = 0.5;
uniform float far_glow : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		tint = mix(pow((tint + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), tint * (1.0 / 12.92), lessThan(tint, vec3(0.04045)));
	}
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = tint * 0.74;
	ROUGHNESS = 0.27;
	SPECULAR = 0.6;
	EMISSION = tint * (glow + 0.14 + far_glow * 0.65) + rim * rim * vec3(0.12, 0.085, 0.045);
}
