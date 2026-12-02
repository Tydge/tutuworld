shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float strength = .27;
instance uniform float phase = 0.;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}

void fragment() {
	float h = 1.-UV.y;
	float bend = sin(h*6.-TIME*.93+phase)*.097+sin(h*11.-TIME*1.3+phase)*.036;
	float d = (UV.x-.50-bend)/(.09+.29*h);
	float curls = .57+.43*sin(h*13.-TIME*1.37+phase+sin(UV.x*6.));
	float a = exp(-d*d*1.5)*curls*smoothstep(.015,.20,h)*(1.-smoothstep(.50,1.,h));
	ALBEDO = vec3(.93,.93,.84);
	ALPHA = a*strength;
}
