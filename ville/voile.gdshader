shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 zones[24];
uniform int count=1;
varying vec2 world_xz;
void vertex() { world_xz=(MODEL_MATRIX*vec4(VERTEX,1.)).xz; }
float hash_lattice(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash_lattice(i),hash_lattice(i+vec2(1.,0.)),f.x),
		mix(hash_lattice(i+vec2(0.,1.)),hash_lattice(i+vec2(1.)),f.x),f.y);
}
void fragment() {
	float d=100.;
	for(int i=0; i<24; i++){
		if(i>=count) break;
		d=min(d,length(max(abs(world_xz-zones[i].xy)-zones[i].zw,vec2(0.))));
	}
	float grain=.59*noise2(world_xz*.48)+.41*noise2(world_xz*.16);
	float fade=1.-smoothstep(0.,7.,length(max(abs(world_xz-vec2(0.,1.5))-vec2(26.,38.),vec2(0.))));
	ALBEDO=mix(vec3(.18,.22,.33),vec3(.49,.50,.61),grain);
	ALPHA=.84*fade*smoothstep(.03,2.1,d+grain-.45);
}

