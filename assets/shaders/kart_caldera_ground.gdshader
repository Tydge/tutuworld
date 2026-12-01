shader_type spatial;
render_mode cull_back;
uniform sampler2D tuff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;
varying float up;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; up = (MODEL_NORMAL_MATRIX*NORMAL).y; }
void fragment() {
	float strata = sin(world.y * 1.86 + .48*sin(world.z*.085) + .37*sin(world.x*.13));
	float face = 1.0-smoothstep(.38,.87,up);
	float grain = .5*sin(world.x*.73 + world.z*.29) + .5*cos(world.z*.94-world.x*.21);
	float band = mix(1., .89+.13*strata, face);
	vec3 base = COLOR.rgb * band * (1.+grain*.032);
	vec3 grain_rock = texture(tuff, vec2(world.z+.36*world.x,-world.y)*.043).rgb;
	ALBEDO = mix(base, mix(base,grain_rock,.66)*band, face);
	ROUGHNESS = .96;
}
