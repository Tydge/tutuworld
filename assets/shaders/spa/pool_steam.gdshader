shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

varying float cloud_phase;

void vertex() {
	// The four plumes share one surface. Each quad stores its spring position
	// in VERTEX, dimensions in UV2 and a staggered phase in the red channel.
	vec4 origin = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 world_up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	vec3 rise = normalize(mix(vec3(0.0, 1.0, 0.0), world_up, .64));
	origin.x += (UV.x - .5) * UV2.x;
	origin.xyz += rise * (1.0 - UV.y) * UV2.y;
	POSITION = PROJECTION_MATRIX * origin;
	cloud_phase = COLOR.r + fract(dot(MODEL_MATRIX[3].xz, vec2(.073, .107)));
}

float puff(vec2 uv, float age, float seed) {
	float wind = sin(age * 4.8 + seed) * (.035 + age * .095);
	vec2 center = vec2(.48 + wind + .085 * sin(seed), .10 + age * .82);
	vec2 size = vec2(.090 + age * .259, .116 + age * .156);
	vec2 q = (uv - center) / size;
	float core = exp(-dot(q, q) * 1.95);
	vec2 lobe = q - vec2(.53 * sin(seed + 1.3), -.38);
	float edge = exp(-dot(lobe, lobe) * 3.4);
	return max(core, edge * .75) * smoothstep(0.0, .16, age) * (1.0 - smoothstep(.60, 1.0, age));
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float t = TIME * .205 + cloud_phase;
	float cloud = puff(uv, fract(t), cloud_phase * 7.0 + 1.7);
	cloud += puff(uv, fract(t + .333), cloud_phase * 8.0 + 3.3);
	cloud += puff(uv, fract(t + .667), cloud_phase * 9.0 + 5.2);
	float curl = sin(uv.y * 7.3 - TIME * .76 + cloud_phase * 6.0);
	float strand = (uv.x - .49 - curl * (.028 + .10 * uv.y)) / (.06 + .16 * uv.y);
	float foot = exp(-strand * strand * 1.38) * (1.0 - smoothstep(.28, .83, uv.y));
	cloud = cloud * .91 + foot * (.42 + .09 * curl);
	ALBEDO = mix(vec3(.76, .83, .84), vec3(1.0, .965, .88), smoothstep(.03, .80, cloud));
	ALPHA = min(.51, .53 * cloud) * smoothstep(.0, .075, uv.y);
}
