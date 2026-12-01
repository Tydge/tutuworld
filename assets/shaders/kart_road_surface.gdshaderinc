uniform float lamps = 0.0;
uniform float lamp_offset = 9.35;
uniform float course_length = 500.0;
uniform float dash_count = 50.0;
uniform vec4 surface_color : source_color = vec4(0.30,0.345,0.376,1.0);
uniform sampler2D surface_detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_strength = 0.0;
uniform float tile_scale = 0.22;
#ifdef KART_ICE_ROAD
uniform vec2 ice_limits = vec2(0.235,0.465);
uniform float ice_ramp_m = 5.0;
#endif
uniform vec4 chalk : source_color = vec4(1.0,0.953,0.81,1.0);
uniform vec4 dash_paint : source_color = vec4(0.890,0.863,0.686,1.0);
uniform vec4 start_dark : source_color = vec4(0.145,0.243,0.298,1.0);
uniform vec4 start_light : source_color = vec4(1.0,0.953,0.843,1.0);
#ifdef KART_ICE_ROAD
#include "res://assets/shaders/polar_ice_surface.gdshaderinc"
#endif
varying vec3 road_position;

void vertex() {
	road_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float band(float position, float half_width, float footprint) {
	float radius = max(footprint, 0.001) * 0.5;
	// Pixel coverage of an interval, including lines narrower than a distant pixel.
	return clamp((min(position+radius,half_width)-max(position-radius,-half_width))/(2.0*radius),0.0,1.0);
}

void fragment() {
	vec2 p=road_position.xz;
	float lap=UV.x/24.0;
	float along=lap*course_length;
	float across=UV.y;
	float longitudinal_px=fwidth(along);
	float lateral_px=fwidth(across);
	float ice=0.0;

#ifdef KART_ICE_ROAD
	ice=smoothstep(ice_limits.x*course_length,ice_limits.x*course_length+ice_ramp_m,along)
			*(1.0-smoothstep(ice_limits.y*course_length-ice_ramp_m,ice_limits.y*course_length,along));
#endif
	vec3 surface=surface_color.rgb;
	float detail=0.5;
	if (detail_strength>0.0) {
		detail=dot(texture(surface_detail,p*tile_scale).rgb,vec3(0.299,0.587,0.114));
		surface*=mix(1.0,0.75+detail,detail_strength);
	} else {
		float grain=fract(sin(dot(floor(p*12.0),vec2(12.9898,78.233)))*43758.5453);
		float fade=1.0-smoothstep(0.03,0.28,max(fwidth(p.x),fwidth(p.y)));
		surface*=1.0+(grain-0.5)*0.28*fade+sin(p.x*0.27+sin(p.y*0.24))*0.025;
	}
	vec3 ice_glow=vec3(0.0);
	float ice_rough=.94;
	float ice_spec=.5;
#ifdef KART_ICE_ROAD
	if (ice>0.0) {
		vec3 blue, ice_normal;
		polar_ice(road_position,clamp(dot(NORMAL,VIEW),0.,1.),blue,ice_normal,ice_glow,ice_rough,ice_spec);
		surface=mix(surface,blue,ice);
		NORMAL_MAP=mix(vec3(.5,.5,1.),ice_normal,ice);
		NORMAL_MAP_DEPTH=.34;
	}
#endif

	float edge=band(abs(across)-6.655,0.055,lateral_px);
	vec3 edge_paint=mix(chalk.rgb,vec3(0.54,0.94,1.0),ice);
	surface=mix(surface,edge_paint,edge);
	float dash_period=course_length/dash_count;
	float dash_at=(fract(along/dash_period+0.5)-0.5)*dash_period;
	float dash=band(across,0.07,lateral_px)*band(dash_at,1.3,longitudinal_px);
	surface=mix(surface,dash_paint.rgb,dash);
	float start_at=(fract(lap+0.5)-0.5)*course_length;
	float grid=band(start_at,0.55,longitudinal_px)*band(across,6.72,lateral_px);
	float cell_wave=sin((across+6.72)*3.14159265/0.56);
	float cell_px=max(0.001,lateral_px*3.14159265/0.56);
	float columns=smoothstep(-cell_px,cell_px,cell_wave)*2.0-1.0;
	float rows=smoothstep(-max(longitudinal_px*0.5,0.001),max(longitudinal_px*0.5,0.001),start_at)*2.0-1.0;
	surface=mix(surface,mix(start_light.rgb,start_dark.rgb,0.5+0.5*columns*rows),grid);

	float station=(fract(UV.x*0.5+0.5)-0.5)*2.0;
	float opposite=(fract(UV.x*0.5)-0.5)*2.0;
	vec2 near_pool=vec2(station*2.7,(across-lamp_offset)*0.105);
	vec2 far_pool=vec2(opposite*2.7,(across+lamp_offset)*0.105);
	float pool=exp(-dot(near_pool,near_pool))+exp(-dot(far_pool,far_pool));
	ALBEDO=surface;
	EMISSION=lamps*(vec3(0.013,0.022,0.038)+vec3(0.19,0.123,0.051)*pool);
	float bare_ice=ice*(1.0-max(edge,max(dash,grid)));
	EMISSION+=ice_glow*bare_ice;
	ROUGHNESS=mix(.94,ice_rough,bare_ice);
	SPECULAR=mix(.50,ice_spec,bare_ice);
	METALLIC=.05*bare_ice;
}
