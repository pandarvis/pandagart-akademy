shader_type canvas_item;
// Portraits et illustrations des héros : coins arrondis, filet et fondu bas, en pixels du dessin.

uniform vec2 rect_origin = vec2(0.0);
uniform vec2 rect_size = vec2(1.0);
uniform float radius = 0.0;
uniform float outline_width = 0.0;
uniform vec4 outline_color : source_color = vec4(0.0);
uniform float fade_from = 1.0e6;
// Niveaux de gris assombris (1) ou couleurs (0) : héros pas encore débloqué.
uniform float grey : hint_range(0.0, 1.0) = 0.0;

// Les petites vignettes gardent motif_energy à zéro. Le foyer de chaque grand
// dessin est repéré dans l’illustration source pour suivre naturellement son recadrage.
uniform float motif_energy = 0.0;
uniform float motif_phase = 0.0;
uniform vec2 motif_center = vec2(0.7, 0.45);
uniform vec2 face = vec2(0.5, 0.3);
uniform vec4 motif_tint : source_color = vec4(1.0);
uniform int motif_kind = 0;
varying vec2 local;
varying vec4 canvas_tint;

void vertex() {
	local = VERTEX - rect_origin;
	canvas_tint = COLOR;
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 corner = abs(local - half_size) - (half_size - radius);
	float distance = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
	float edge = max(fwidth(distance), 0.001);
	vec4 color = COLOR;
	if (motif_energy > .001) {
		// Presque fixe près du visage, le décor peint se décale de quelques texels
		// autour de lui. Le corps conserve le lent changement de cadrage du Control.
		vec2 depth_uv = (UV - face) * vec2(1.28, .76);
		float depth = smoothstep(.18,.51,length(depth_uv));
		vec2 parallax = vec2(5.5 * sin(motif_phase * 1.32), 3.8 * sin(motif_phase * .91));
		vec2 sample_uv = clamp(UV + depth * motif_energy * parallax * TEXTURE_PIXEL_SIZE,
			TEXTURE_PIXEL_SIZE * .5, vec2(1.0) - TEXTURE_PIXEL_SIZE * .5);
		color = texture(TEXTURE, sample_uv) * canvas_tint;
		vec2 delta = (sample_uv - motif_center) * vec2(1.0, 1.5);
		float face_guard = smoothstep(.12, .23, length((UV - face) * vec2(1.0,1.5)));
		float pulse = .5 + .5 * sin(motif_phase * 2.5);
		float halo = exp(-dot(delta,delta) * 95.0) * (.13 + .22 * pulse);
		float flecks = 0.0;
		for (int i = 0; i < 7; i++) {
			float index = float(i);
			float age = fract(motif_phase * .44 + index * .137);
			float spread = sin(index * 9.17) * .083;
			vec2 position = vec2(spread + .019 * sin(age * 5.0 + index), -.022 - age * .18);
			if (motif_kind == 1) {
				float angle = index * .898 + motif_phase * .18;
				position = vec2(cos(angle),sin(angle)) * (.031 + .048 * age);
			} else if (motif_kind == 2) {
				position.x += .038 * sin(age * 5.0 + index * 2.0);
			}
			vec2 d = delta - position;
			if (motif_kind == 2) {
				d = mat2(vec2(.82,-.57),vec2(.57,.82)) * d;
			}
			vec2 radii = motif_kind == 0 ? vec2(.008,.019) : vec2(.009,.013);
			float diamond = abs(d.x) / radii.x + abs(d.y) / radii.y;
			float spark = 1.0 - smoothstep(.60,1.16,diamond);
			if (motif_kind == 1) {
				spark *= smoothstep(.18,.45,diamond);
			}
			flecks += spark * sin(age * 3.14159);
		}
		if (motif_kind == 0) {
			// Éclairer aussi le ruban de feu déjà peint, y compris si le foyer
			// principal est en partie hors champ dans un portrait très étroit.
			float painted_flame = smoothstep(.23,.64,color.r-color.b) * smoothstep(.15,.55,color.g);
			float front = sin(motif_phase * 3.2 - length(delta) * 23.0);
			halo += painted_flame * smoothstep(.26,.9,front) * .19;
		}
		float energy = face_guard * motif_energy;
		color.rgb = mix(color.rgb, motif_tint.rgb, clamp(halo * energy + flecks * energy * .83, 0.0, .93));
	}
	if (grey > 0.0) {
		float luma = dot(color.rgb, vec3(0.299, 0.587, 0.114));
		color.rgb = mix(color.rgb, vec3(luma) * vec3(0.98, 0.96, 0.92), grey) * (1.0 - 0.3 * grey);
	}
	if (outline_width > 0.0) {
		float ring = clamp(0.5 + (distance + outline_width) / edge, 0.0, 1.0);
		color.rgb = mix(color.rgb, outline_color.rgb, ring * outline_color.a);
	}
	// smoothstep n’est défini que pour un bord bas au-dessus du bord haut.
	float fade = fade_from < rect_size.y ? 1.0 - smoothstep(fade_from, rect_size.y, local.y) : 1.0;
	color.a *= clamp(0.5 - distance / edge, 0.0, 1.0) * fade;
	COLOR = color;
}
