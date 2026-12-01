shader_type spatial;
render_mode cull_back;
varying vec3 wp;
varying float surface_up;
uniform sampler2D tuff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D flagstones : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
vec2 hash2(vec2 p){return vec2(hash(p),hash(p+vec2(23.7,81.2)));}
float coarse(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);}
float west(float z){float t=clamp((z+36.)*.005,-1.,1.);float promontory=39.*pow(max(0.,sin(3.14159265*clamp((z+119.)/103.,0.,1.))),1.6);return 165.-235.*sqrt(max(0.,1.-t*t))+7.*sin(z*.028)+3.*sin(z*.071)-promontory;}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;surface_up=abs(normalize(MODEL_NORMAL_MATRIX*NORMAL).y);}
void fragment(){
	vec2 p=wp.xz;float depth=p.x-west(p.y);float street=min(min(abs(depth-5.),abs(depth-23.)),min(abs(depth-47.),abs(depth-82.)));
	float crossing=1000.;
	for(int i=0;i<8;i++){float z=-103.+float(i)*30.;crossing=min(crossing,abs(p.y-z));}
	float thoroughfare=(1.-smoothstep(2.63,3.18,street))*smoothstep(-145.,-139.,p.y)*(1.-smoothstep(105.,111.,p.y));
	thoroughfare=max(thoroughfare,(1.-smoothstep(1.45,1.95,crossing))*smoothstep(1.,4.,depth)*(1.-smoothstep(83.,88.,depth)));
	thoroughfare*=smoothstep(.45,.82,surface_up);
	float dist=distance(wp,CAMERA_POSITION_WORLD);
	float fade=1.-smoothstep(55.,126.,dist);
	float weather=coarse(p*.40)*.55+coarse(p*1.73)*.30+coarse(p*5.5)*.15;
	float town=smoothstep(.7,4.,depth)*(1.-smoothstep(92.,145.,depth))*smoothstep(-148.,-123.,p.y)*(1.-smoothstep(98.,124.,p.y));
	vec3 land=mix(COLOR.rgb,vec3(.48,.453,.402),town*.76)*(.79+.30*weather);
	// Broad civic courtyards are set in rectangular limestone. Steep terraces expose volcanic rubble.
	if(town>.002){
		vec2 coursed=mat2(vec2(.97,.24),vec2(-.24,.97))*p*.225;
		vec3 block=texture(flagstones,coursed).rgb;
		vec3 limestone=vec3(.14,.128,.104)+block*vec3(.89,.84,.74);
		float grit=dot(texture(tuff,vec2(p.y*.073,(p.x*.021-wp.y*.084))).rgb,vec3(.30,.59,.11));
		vec3 rubble=mix(vec3(.23,.204,.171),vec3(.46,.405,.32),grit);
		land=mix(land,mix(rubble,limestone,smoothstep(.62,.85,surface_up)),town*(.95-.10*weather));
	}
	vec3 stone=mix(vec3(.29,.28,.25),vec3(.46,.44,.39),weather);
	if(thoroughfare>.001 && fade>.001){
		vec2 uv=(p+vec2(.11*sin(p.y*3.2),.083*sin(p.x*3.7)))*vec2(1.37,1.82);
		vec2 id=floor(uv);float d1=5.;float d2=5.;float variation=.5;
		for(int x=-1;x<=1;x++){for(int z=-1;z<=1;z++){
			vec2 cell=id+vec2(float(x),float(z));
			vec2 delta=cell+.19+.62*hash2(cell)-uv;
			float sq=dot(delta,delta);
			if(sq<d1){d2=d1;d1=sq;variation=hash(cell+12.);}else if(sq<d2){d2=sq;}
		}}
		float seam=sqrt(d2)-sqrt(d1);
		float mortar=1.-smoothstep(.019,.066+min(.10,fwidth(seam)),seam);
		vec3 block=mix(vec3(.237,.245,.235),vec3(.414,.406,.374),variation)*(.92+.17*weather);
		stone=mix(stone,mix(block,vec3(.55,.52,.46),mortar),fade);
	}
	if(depth < 0.0){
		vec3 cliff=texture(tuff,vec2(wp.z*.055,-wp.y*.069+wp.x*.011)).rgb;
		float wet=1.-smoothstep(-.3,1.3,wp.y);
		land=mix(land,cliff*(1.-.36*wet),smoothstep(0.,2.,-depth));
	}
	ALBEDO=mix(land,stone,thoroughfare);ROUGHNESS=.92;
}
