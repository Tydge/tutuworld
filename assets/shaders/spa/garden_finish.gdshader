shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D timber : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap;
instance uniform float float_motion = 0.;
varying vec3 local_position;
varying vec3 local_normal;
varying flat float surface_kind;

void vertex() {
	local_position = VERTEX;
	VERTEX.y += float_motion*(sin(TIME*1.14+VERTEX.x*1.6+VERTEX.z)*.018+sin(TIME*.7+VERTEX.z*2.)*.013);
	local_normal = NORMAL;
	surface_kind = UV2.x;
}

void fragment() {
	vec3 p = local_position;
	vec3 n = abs(normalize(local_normal));
	vec2 uv = n.y > .67 ? p.xz : (n.x > n.z ? p.zy : p.xy);
	vec3 pigment = COLOR.rgb;
	float kind = surface_kind;
	ROUGHNESS = .77;
	if (kind < .5) {
		float grain = dot(texture(stone,uv*.64).rgb,vec3(.25,.57,.18));
		pigment *= .86+.37*grain;
	} else if (kind < 1.5 || kind > 6.5) {
		vec2 grain_uv = kind > 6.5 ? uv.yx : uv;
		float grain = dot(texture(timber,grain_uv*vec2(.48,1.8)).rgb,vec3(.24,.56,.2));
		pigment *= .79+grain*.65;
		ROUGHNESS = .59;
	} else if (kind < 2.5) {
		ROUGHNESS = .24;
		CLEARCOAT = .23;
		CLEARCOAT_ROUGHNESS = .25;
	} else if (kind < 3.5) {
		ROUGHNESS = .34;
		METALLIC = .58;
	} else if (kind < 4.5) {
		ROUGHNESS = .70;
		SPECULAR = .25;
		pigment *= .93+.07*sin(p.y*5.+p.x*3.);
	} else if (kind < 5.5) {
		float fade = 1.-smoothstep(.05,.29,max(fwidth(uv.x),fwidth(uv.y))*75.);
		pigment *= 1.+.045*fade*sin(uv.x*160.)*sin(uv.y*170.);
		ROUGHNESS = .92;
	} else if (kind < 6.5) {
		EMISSION = pigment*.86;
		ROUGHNESS = .56;
	}
	ALBEDO = pigment;
}
