shader_type spatial;

uniform sampler2D apron : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	// The circuit terrain provides world XZ multiplied by 0.19 as its UV.
	ALBEDO = texture(apron, UV / (416.0 * 0.19) + 0.5).rgb;
	ROUGHNESS = 0.90;
}

