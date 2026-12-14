shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

// Preserve the measured photographic lighting. Only dynamic actors cast new
// shadows; the city itself must not add a second set of baked building shadows.
uniform sampler2D survey_texture : source_color, filter_linear_mipmap_anisotropic;

void fragment() {
	ALBEDO = texture(survey_texture, UV).rgb * 0.58;
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += vec3(mix(0.62, 1.0, ATTENUATION)) * 0.7;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) / 3.14159265;
	}
}
