shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A puff of dust. Each one is a flat piece that faces the camera, torn by noise that wears it away with age.
// The instance says: its x axis = which way it is drawn out and how big it is, custom = age, seed, stretch, strength.

varying flat vec4 puff;
varying vec2 at;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloud(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 7.7) * 0.27 + noise(p * 4.3 + 3.1) * 0.15 + noise(p * 8.9 + 1.7) * 0.08;
}

void vertex() {
	puff = INSTANCE_CUSTOM;
	vec3 long_side = MODEL_MATRIX[0].xyz;
	float wide = length(long_side);
	vec2 way = (VIEW_MATRIX * vec4(long_side / wide, 0.0)).xy;
	way = length(way) > 0.1 ? normalize(way) : vec2(1.0, 0.0);
	at = VERTEX.xy * 2.0;
	vec2 p = VERTEX.xy * wide * vec2(puff.z, 1.0);
	vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(middle + vec3(way.x * p.x - way.y * p.y, way.y * p.x + way.x * p.y, 0.0), 1.0);
}

void fragment() {
	vec2 grain = vec2(at.x * puff.z * 0.62, at.y * 1.0) + puff.y * vec2(37.0, 91.0);
	float bend = cloud(grain * 1.3 + 11.0) - 0.5;
	float thick = cloud(grain * vec2(1.0, 1.45) + vec2(bend * 0.9 - puff.x * 0.35, bend * 1.4));
	float left = (1.0 - dot(at, at)) * 0.95 + (thick - 0.5) * 2.6 - 0.1 - puff.x * 0.5;
	ALBEDO = COLOR.rgb;
	float thin = clamp(left, 0.0, 1.4);
	ALPHA = clamp(thin * thin * puff.w, 0.0, 1.0); // squared: a dark middle and long pale edges
}
