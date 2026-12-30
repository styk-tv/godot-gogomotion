shader_type spatial;
render_mode unshaded;
// Red and green: which way a surface faces, seen from the camera. Blue: the number of the body.

uniform float number;

void fragment() {
	ALBEDO = vec3(NORMAL.xy * 0.5 + 0.5, number / 8.0);
}
