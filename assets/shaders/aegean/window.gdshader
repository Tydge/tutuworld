shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform float lit=0.;
uniform float warmth=.62;
void fragment(){
	float muntin=max(1.-smoothstep(.017,.034,abs(UV.x-.5)),1.-smoothstep(.014,.032,abs(UV.y-.52)));
	float shade=smoothstep(.02,.20,UV.x)*smoothstep(.01,.16,1.-UV.x);
	ALBEDO=mix(vec3(.84,.37,.12),vec3(1.,.67,.29),warmth)*(.75+.24*UV.y);
	ALPHA=lit*shade*(1.-muntin)*(.83+.16*warmth);
}
