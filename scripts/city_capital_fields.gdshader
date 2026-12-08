shader_type spatial;

uniform float snow = 0.0;
uniform float autumn = 0.0;
uniform float summer = 0.0;
uniform vec3 soil : source_color = vec3(0.42, 0.27, 0.17);
uniform vec3 shoots : source_color = vec3(0.43, 0.57, 0.23);
uniform vec3 wheat : source_color = vec3(0.77, 0.59, 0.29);
uniform vec3 stubble : source_color = vec3(0.59, 0.38, 0.20);
uniform vec3 frost : source_color = vec3(0.82, 0.85, 0.87);

void fragment() {
	float grain = sin(UV.y * 28.0 + sin(UV.x * 17.0) * 1.8) * 0.09;
	float crop = smoothstep(0.14, 0.82, COLOR.r + grain);
	vec3 leaf = mix(shoots, wheat, 0.15 + COLOR.g * 0.32 + summer * 0.42);
	leaf = mix(leaf, stubble, autumn * (0.65 + COLOR.g * 0.28));
	vec3 color = mix(soil * (0.88 + COLOR.g * 0.20), leaf, crop) * (1.0 + grain);
	ALBEDO = mix(color, frost, snow * mix(0.34, 0.86, crop));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
