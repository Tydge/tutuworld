shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec4 ivory : source_color = vec4(.96,.89,.83,1.);
uniform vec4 shadow_silk : source_color = vec4(.68,.65,.70,1.);
uniform vec4 rose : source_color = vec4(.89,.66,.68,1.);
varying vec3 world_normal;
void vertex() {
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	float u = UV.y;
	float v = UV.x;
	vec3 n = normalize(world_normal);
	float wrap = abs(dot(n, normalize(vec3(-.56,.82,.35))));
	float glint = pow(abs(dot(normalize(NORMAL),normalize(VIEW + vec3(-.42,.6,.35)))),6.);
	float crease = cos(v*10.5 + .42*sin(u*7.));
	float edge = smoothstep(.16,.48,abs(v-.5));
	vec3 tint = mix(ivory.rgb,rose.rgb,.44*smoothstep(.42,1.,u)+.08*edge);
	vec3 color = mix(shadow_silk.rgb,tint,.37+.48*wrap+.09*crease);
	color += vec3(.12,.105,.09)*glint;
	float hem = 1.-smoothstep(.007,.018,min(v,1.-v));
	color *= 1.-.12*hem;
	ALBEDO = color;
}
