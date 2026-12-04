shader_type canvas_item;
render_mode unshaded;
uniform sampler2D profile : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 extent;
uniform float local_grid = 0.0;
uniform float snow = 0.0;
uniform float weather = 1.0;
uniform float mist = 0.0;
uniform float flakes = 0.0;
uniform sampler2D river_mask : filter_linear, repeat_disable;
uniform float clock = 0.0;
uniform vec4 daylight : source_color = vec4(1.0);
uniform float night = 0.0;

// Les quatre sommets utilisent exactement la même clé entière sur les cases adjacentes.
float lattice(ivec2 cell) {
	uint key = uint(cell.x)*1597334677u ^ uint(cell.y)*3812015801u;
	key ^= key >> 16u;
	key *= 2246822519u;
	key ^= key >> 13u;
	return float(key & 65535u)/65535.0;
}
float n2(vec2 p) {
	ivec2 cell=ivec2(floor(p));
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(lattice(cell),lattice(cell+ivec2(1,0)),f.x),
		mix(lattice(cell+ivec2(0,1)),lattice(cell+ivec2(1,1)),f.x),f.y);
}
vec4 geo(vec2 p) {
	float r=p.y/1.5;
	vec2 qr=vec2(p.x/1.7320508-r*.5,r);
	vec4 sample_land=texture(profile,(qr+vec2(120.5))/241.0);
	float outside=smoothstep(111.0,120.0,max(abs(qr.x),abs(qr.y)));
	float relief=n2(p*.032+vec2(11.9,17.4))*.74+n2(p*.07)*.26;
	vec4 outer=vec4(.22+.65*relief,1.0-smoothstep(.43,.58,relief),n2(p*.12)*.88,.42);
	return mix(sample_land,outer,outside);
}

vec2 stream(vec2 p) {
	float r=p.y/1.5;
	float q=p.x/1.7320508-r*.5;
	float i=floor(r);
	float a=round(5.0+sin(i*.21)*4.6+cos(i*.37)*1.9);
	float b=round(5.0+sin((i+1.0)*.21)*4.6+cos((i+1.0)*.37)*1.9);
	float s=fract(r);
	float from=texture(river_mask,(vec2(a,i)+vec2(120.5))/241.0).r;
	float to=texture(river_mask,(vec2(b,i+1.0)+vec2(120.5))/241.0).r;
	float center=mix(a,b,mix(s,s*s*(3.0-2.0*s),.42));
	return vec2(abs(center-q),mix(from,to,s));
}
void fragment() {
	vec2 p=origin+UV*extent;
	float pixel=max(fwidth(p.x),fwidth(p.y));
	vec4 g=geo(p);
	float broad=n2(p*.135+vec2(13.9,4.7));
	float fine=n2(p*1.35);
	float brushed=n2(vec2(p.x+.41*p.y,p.y*.31)*1.8);
	float river=g.g;
	vec2 channel=stream(p);
	float coast=smoothstep(.40,.63,river+(fine-.5)*.11);
	float width=.38+(.5-broad)*.18;
	float ribbon=1.0-smoothstep(width-.10,width+.10,channel.x);
	coast=mix(coast,ribbon,channel.y*(1.0-smoothstep(.72,1.36,channel.x)));
	float woods=smoothstep(.34,.80,g.b);
	float rock=smoothstep(.57,.84,g.r);
	float grass=clamp(broad*.7+fine*.30,0.0,1.0);
	vec3 moss=mix(vec3(.37,.47,.32),vec3(.54,.55,.37),grass);
	moss=mix(moss,vec3(.44,.34,.40),smoothstep(.66,.93,g.a)*.74);
	moss=mix(moss,mix(vec3(.19,.35,.30),vec3(.39,.46,.34),brushed),woods*.82);
	vec2 axis=vec2(dot(p,vec2(.89,.45)),dot(p,vec2(-.37,.91)));
	axis+=vec2(.32*sin(axis.y*.76),.25*sin(axis.x*.49));
	vec2 plot=vec2(axis.x/3.3,axis.y/2.1);
	float lot=lattice(ivec2(floor(plot)));
	float croft=(1.0-woods)*(1.0-rock)*smoothstep(.57,.72,broad)*smoothstep(.24,.57,g.a);
	vec2 edge=min(fract(plot),1.0-fract(plot))*vec2(3.3,2.1);
	float hedge=1.0-smoothstep(.022,.11+pixel*.6,min(edge.x,edge.y));
	float rows=(.5+.5*cos((lot>.50?axis.x:axis.y)*37.0))*(1.0-smoothstep(.028,.12,pixel));
	moss=mix(moss,mix(vec3(.49,.44,.30),vec3(.60,.54,.38),lot)*(1.0-rows*.14-hedge*.24),croft*.73);
	float shelter=smoothstep(.38,.67,.55*broad+.29*grass+.16*brushed);
	vec3 frost=mix(vec3(.59,.70,.70),vec3(.82,.83,.73),grass);
	moss=mix(moss,frost,snow*(.10+.79*shelter)*(1.0-woods*.40));
	float ridges=abs(sin(p.x*.65+p.y*.46+2.7*n2(p*.32)));
	vec3 stone=mix(vec3(.31,.38,.40),vec3(.61,.65,.63),ridges);
	stone=mix(stone,frost,snow*(.19+.57*smoothstep(.66,1.0,ridges)));
	vec3 land=mix(moss,stone,rock*.85);
	float gradient=geo(p-vec2(.43,.58)).r-geo(p+vec2(.43,.58)).r;
	land*=1.0-gradient*.55;
	float bank=smoothstep(.22,.47,river);
	land=mix(land,mix(vec3(.31,.40,.34),vec3(.58,.60,.50),fine),bank*.70);
	float flow_light=.5+.5*sin(p.y*4.4-clock*.74+2.0*sin(p.x*3.1)+fine);
	vec3 water=mix(vec3(.14,.37,.40),vec3(.27,.53,.49),broad*.35+flow_light*.25+(1.0-river)*.38);
	float glint=smoothstep(.83,.96,flow_light)*smoothstep(.49,.76,brushed)*(1.0-smoothstep(.09,.26,pixel));
	water+=vec3(.09,.13,.11)*glint;
	vec3 ink=mix(land,water,coast);
	vec2 pitch=vec2(1.7320508,3.0);
	vec2 a=mod(p+pitch*.5,pitch)-pitch*.5;
	vec2 b=mod(p,pitch)-pitch*.5;
	vec2 h=dot(a,a)<dot(b,b)?a:b;
	float rim=.8660254-max(abs(h.x),dot(abs(h),vec2(.5,.8660254)));
	float seam=(1.0-smoothstep(.004,.012+pixel*.75,rim))*local_grid;
	ink*=1.0-seam*.16;
	vec2 drift=p*.035+vec2(clock*.01,clock*.0042);
	float cloud=smoothstep(.42,.81,n2(drift)*.78+n2(drift*2.3)*.22);
	ink*=mix(vec3(1.0),vec3(.84,.89,.92),cloud*weather);
	ink*=daylight.rgb;
	ink=mix(ink,ink*vec3(.56,.67,.89)+vec3(.025,.038,.074),night*.82);
	if (mist>.005 && coast>.01) {
		float r=p.y/1.5;
		float stream_mask=channel.y*(1.0-smoothstep(.39,.75,channel.x));
		float veil=smoothstep(.30,.73,n2(vec2(p.x*.62+clock*.038,p.y*1.35-clock*.022))*.72+n2(p*.28)*.28);
		ink=mix(ink,vec3(.69,.75,.73),mist*coast*stream_mask*veil*.53);
	}
	if (flakes>.5 && pixel<.23) {
		vec2 snowcell=p*1.7+vec2(clock*.14,clock*-.45);
		vec2 cell=floor(snowcell);
		float seed=lattice(ivec2(cell));
		vec2 offset=fract(snowcell)-vec2(.17+.62*seed,.22+.56*fract(seed*7.7));
		float flake=1.0-smoothstep(.018,.056+pixel*.25,length(offset));
		ink=mix(ink,vec3(.85,.89,.86),flake*step(.71,seed)*(.23+.32*cloud));
	}
	COLOR=vec4(ink,1.0);
}
