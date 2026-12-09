shader_type spatial;
render_mode cull_disabled;
uniform vec4 cinnabar : source_color = vec4(.71,.14,.14,1.);
uniform vec4 gold : source_color = vec4(.94,.65,.26,1.);
uniform vec4 cream : source_color = vec4(.94,.84,.65,1.);
uniform vec4 jade : source_color = vec4(.12,.35,.31,1.);
void fragment() {
	float scallop = .036*cos(UV.x*6.283185*12.);
	float u = UV.y + scallop;
	vec3 c = cinnabar.rgb;
	for(int i=0; i<3; i++){
		float d=abs(u-(.22+.245*float(i)));
		c=mix(c,jade.rgb,1.-smoothstep(.052,.065,d));
		c=mix(c,gold.rgb,1.-smoothstep(.030,.043,d));
		c=mix(c,cream.rgb,1.-smoothstep(.006,.015,d));
	}
	c=mix(c,cream.rgb,smoothstep(.90,.97,UV.y));
	ALBEDO=c;
	ROUGHNESS=.75;
}
