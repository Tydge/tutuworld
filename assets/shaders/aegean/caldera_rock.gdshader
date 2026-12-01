shader_type spatial;
render_mode specular_disabled;

uniform sampler2D face : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 p;
varying vec3 land_normal;

void vertex() {
	p = VERTEX;
	land_normal = NORMAL;
}

void fragment() {
	vec3 n = normalize(land_normal);
	vec3 blend = pow(abs(n),vec3(5.));
	blend /= max(dot(blend,vec3(1.)),.001);
	vec2 shear = vec2(p.y*.003, sin(p.x*.039+p.z*.061)*.043);
	vec3 rock = texture(face,p.zy*vec2(.025,-.029)+shear).rgb*blend.x
		+ texture(face,p.xz*.030).rgb*blend.y
		+ texture(face,p.xy*vec2(.026,-.031)+shear).rgb*blend.z;
	float heath = smoothstep(.65,.97,n.y) * smoothstep(7.,22.,p.y);
	float dry = .5+.5*sin(p.z*.093 + p.x*.087 + sin(p.z*.032)*2.8);
	rock = mix(rock,vec3(.226,.225,.145)*(.8+.35*dry),heath*(.31+.33*dry));
	float offshore = smoothstep(160.,760.,length(CAMERA_POSITION_WORLD-p));
	ALBEDO = mix(rock,vec3(.17,.25,.35),offshore*.72);
	ROUGHNESS = .93;
}
