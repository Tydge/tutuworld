shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 sea_color : source_color = vec3(.06, .39, .53);
uniform vec3 horizon_color : source_color = vec3(.4, .70, .83);
uniform vec3 solar_direction = vec3(-1., .1, 0.);
uniform float evening = 0.;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world_position);
	vec2 wind = vec2(.011, .005) * TIME;
	// Two scales and directions of the island's mipmapped ripple normal keep
	// the reflection continuous out to the horizon while the camera moves.
	vec2 broad = texture(ripples, p * vec2(.013,.019) + wind*.23).rg * 2. - 1.;
	vec2 fine = texture(ripples, vec2(p.y,-p.x)*vec2(.081,.057) - wind + broad*.055).rg * 2. - 1.;
	vec2 slope = broad*.17 + vec2(-fine.y,fine.x)*.095;
	vec3 normal = normalize(vec3(slope.x,1.,slope.y));
	float fresnel = pow(1. - clamp(dot(normal,eye),0.,1.), 2.8);
	float sun_height = smoothstep(-.075,.045,solar_direction.y);
	vec3 half_angle = normalize(eye + solar_direction + vec3(0.,.00001,0.));
	float alignment = max(dot(half_angle,normal),0.);
	float distance_to_eye = length(CAMERA_POSITION_WORLD - world_position);
	float far_water = smoothstep(15.,380.,distance_to_eye);
	vec3 water = mix(sea_color, horizon_color, (.28+.37*far_water)*fresnel);
	water *= 1. + .18*broad.y*(1.-far_water);
	float soft_glint = pow(alignment, 42.)*.19;
	float glint = pow(alignment, 310.)*.58 + pow(alignment, 1150.)*.58;
	vec3 warmth = mix(vec3(.84,.93,1.),vec3(1.,.50,.16),evening);
	ALBEDO = water + warmth*(soft_glint + glint)*sun_height;
}
