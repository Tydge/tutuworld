shader_type spatial;
render_mode cull_back;
uniform vec4 limestone : source_color = vec4(.68,.65,.56,1.);
uniform vec4 grout : source_color = vec4(.38,.39,.33,1.);
uniform vec4 border : source_color = vec4(.21,.46,.47,1.);
uniform vec2 tile_metres = vec2(1.72,.84);
uniform sampler2D stone_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 world_xz;
varying vec2 local_xz;

float variation(vec2 tile) {
	return fract(sin(dot(tile,vec2(127.1,311.7)))*4375.5453);
}

void vertex() {
	world_xz = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	local_xz = VERTEX.xz;
}

void fragment() {
	vec2 tile = world_xz/tile_metres;
	tile.x += mod(floor(tile.y),2.)*.5;
	vec2 seam = min(fract(tile),1.-fract(tile))*tile_metres;
	float bevel = smoothstep(.005,.026+fwidth(world_xz.x)*.35,min(seam.x,seam.y));
	float grain = dot(texture(stone_map,world_xz*.21).rgb,vec3(.27,.52,.21));
	vec3 slab = limestone.rgb*(.86+.14*variation(floor(tile))+.14*grain);
	float setback = 20.4-max(abs(local_xz.x),abs(local_xz.y));
	float aa = max(.012,fwidth(setback));
	float stripe = 1.-smoothstep(.028,.028+aa,abs(setback-.51));
	float inner = 1.-smoothstep(.014,.014+aa,abs(setback-.72));
	ALBEDO = mix(mix(grout.rgb,slab,bevel),border.rgb,.69*max(stripe,inner));
	ROUGHNESS = .81;
}
