shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D ripple_normals : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 deep : source_color = vec4(.36,.67,.65,1.);
uniform vec4 shore : source_color = vec4(.77,.87,.74,1.);
uniform float opacity : hint_range(.3,1.) = .71;
uniform float absorption = 2.2;
uniform int spring_kind = 0;
instance uniform vec2 splash_center = vec2(0.);
instance uniform float splash_phase : hint_range(0.,1.) = 1.;
instance uniform float splash_strength = .8;
varying vec2 local_xz;
float hash2(vec2 p) {return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}

void vertex() {
	local_xz = VERTEX.xz;
	float distance_to_ring = length(local_xz-splash_center)-splash_phase*2.25;
	VERTEX.y += .035*exp(-14.*abs(distance_to_ring))*(1.-splash_phase)*splash_strength;
}

void fragment() {
	vec2 p = local_xz;
	vec2 n1 = texture(ripple_normals,p*.41+vec2(TIME*.012,TIME*.017)).rg-.5;
	vec2 n2 = texture(ripple_normals,p*.27-vec2(TIME*.019,TIME*.009)).gr-.5;
	vec2 field = n1*.68+n2*.46;
	float view_glaze = pow(1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.),2.4);
	float crest = sin(p.x*6.4+p.y*4.7+field.x*4.+TIME*1.27);
	float cross_crest = sin(p.y*5.-p.x*3.8+field.y*4.-TIME*.90);
	float caustic = pow(clamp(.60+.24*crest+.21*cross_crest,0.,1.),9.);
	float boundary = smoothstep(.91,.995,UV.x+field.x*.038);
	vec3 dye = mix(deep.rgb,shore.rgb,.13+UV.x*.13+boundary*.36);
	dye += shore.rgb*caustic*(spring_kind == 1 ? .07 : .17);
	if (spring_kind == 1 || spring_kind == 5) {
		float vein = .5+.5*sin(p.x*1.6-p.y*2.5+field.x*11.+sin(p.y+TIME*.18));
		dye = mix(dye,shore.rgb,.09*vein*vein);
	}
	if (spring_kind == 6) {
		vec2 grid = p*2.2;
		float random = hash2(floor(grid));
		float cycle = fract(TIME*.43+random);
		vec2 centered = fract(grid)-(.30+.38*vec2(random,fract(random*17.)));
		float radial = length(centered);
		float bubble = (1.-smoothstep(.010,.041,abs(radial-cycle*.20)))*(1.-cycle);
		dye += shore.rgb*bubble*.42;
	}
	float radial = length(p-splash_center);
	float delta = radial-splash_phase*2.25;
	float wake = exp(-8.*abs(delta))*sin(delta*26.)*(1.-splash_phase)*splash_strength;
	dye += shore.rgb*max(wake,0.)*.50;
	field += normalize(p-splash_center+vec2(.0001))*.35*wake;
	ALBEDO = mix(dye,shore.rgb,view_glaze*.29);
	NORMAL_MAP = vec3(.50+field,.98);
	NORMAL_MAP_DEPTH = .43;
	ROUGHNESS = .24;
	SPECULAR = .61;
	METALLIC = .08;
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float path = clamp(VERTEX.z - behind.z / max(behind.w, .00001), 0.0, 5.0);
	float transmitted = exp(-absorption * path);
	float surface_alpha = clamp(opacity + view_glaze*.13 + boundary*.08 + max(wake,0.)*.2, 0.0, .98);
	ALBEDO *= mix(.92, 1.0, transmitted);
	ALPHA = min(.995, 1.0 - (1.0 - surface_alpha) * transmitted);
}
