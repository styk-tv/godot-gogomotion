shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
// Only the light with its shadows. A floor is lit evenly.

uniform bool even = false;

void fragment() {
	ALBEDO = vec3(1.0);
}

void light() {
	DIFFUSE_LIGHT += vec3((even ? 1.0 : clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION);
}
