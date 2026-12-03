shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

varying float phase;

void vertex() {
	phase = fract(dot(MODEL_MATRIX[3].xz, vec2(.27, .32)));
}

float ripple(float distance_, float age, float angle) {
	float crest = .34 + age * .60 + .019 * sin(4.0 * angle + age * 3.0);
	float fringe = (distance_ - crest) / (.016 + .007 * age);
	float arcs = smoothstep(-.55, .60, sin(angle * 2.0 + age * 4.0 + phase * 6.0));
	return exp(-fringe * fringe) * (.12 + .88 * arcs)
		* smoothstep(.0, .13, age) * (1.0 - smoothstep(.33, 1.0, age));
}

void fragment() {
	vec2 p = (UV - .5) * 2.0;
	float angle = atan(p.y, p.x);
	float d = length(p);
	float t = TIME * .285 + phase;
	float crest = ripple(d, fract(t), angle) + ripple(d, fract(t + .5), angle + 1.4);
	ALBEDO = vec3(.88, .98, .91);
	ALPHA = crest * .52;
}
