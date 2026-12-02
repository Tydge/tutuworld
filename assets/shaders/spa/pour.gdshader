shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform float strength = .67;
varying vec3 at;
void vertex() {at=VERTEX;}
void fragment() {
	float strands = .5+.5*sin((at.x+at.z)*58.+sin(at.y*4.+TIME*9.)*.9);
	float dashes = .5+.5*sin(at.y*21.+TIME*13.+(at.x-at.z)*27.);
	ALBEDO = mix(vec3(.32,.63,.66),vec3(.85,.96,.94),strands*dashes);
	ROUGHNESS = .24;
	SPECULAR = .64;
	ALPHA = strength*(.48+.46*strands*dashes);
}
