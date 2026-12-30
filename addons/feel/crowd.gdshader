shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// Works out the sentences of FeelCrowd: every body looks up which events it had and how long ago.
// Same formulas as feel_kernel.gd.

uniform highp sampler2D clauses : filter_nearest; // three points each: what, how much, where to
uniform highp sampler2D events : filter_nearest; // first clause, number of clauses
uniform highp sampler2D bodies : filter_nearest; // three points each: newest event, the one before, size and dice
uniform highp float clock = 0.0;
uniform vec2 vary = vec2(1.0);
uniform bool upright = false; // stretches upwards instead of forwards
uniform vec3 flash_color : source_color = vec3(1.0, 0.54, 0.12);

varying flat vec3 paint;
varying flat vec2 shown; // flash, alpha

const float TURN = 6.28318530718;
const int WIDE = 1536;

float dice(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

float swing(float n, float seed) {
	float size = n < 0.5 ? 1.0 : 0.4 + 0.6 * dice(n * 7.919 + seed);
	return mod(n, 2.0) < 0.5 ? size : -size;
}

float tremble(float cycles, float seed) {
	float half_ = cycles * 2.0;
	float n = floor(half_);
	return mix(swing(n, seed), swing(n + 1.0, seed), smoothstep(0.0, 1.0, half_ - n));
}

// A spring and a kick that are damped with 1 or more and so do not swing. Not inside the switch: Godot takes no blocks there.
float creep(float t, float w, float b) {
	if (b < 1.0001) return 1.0 - (1.0 + w * t) * exp(-w * t);
	float slow = w * (b - sqrt(b * b - 1.0)), quick = w * w / slow;
	return 1.0 - (quick * exp(-slow * t) - slow * exp(-quick * t)) / (quick - slow);
}

float push(float t, float w, float b) {
	if (b < 1.0001) return w * t * exp(1.0 - w * t);
	float slow = w * (b - sqrt(b * b - 1.0)), quick = w * w / slow, top = log(quick / slow) / (quick - slow);
	return (exp(-slow * t) - exp(-quick * t)) / (exp(-slow * top) - exp(-quick * top));
}

float share(int kind, float t, float a, float b, float seed) {
	if (t < 0.0) return 0.0;
	float s = clamp(t / max(b, 0.00001), 0.0, 1.0);
	float w = TURN * a, wd = w * sqrt(max(0.0, 1.0 - b * b));
	switch (kind) {
		case 1: return pow(s, a);
		case 2: return 1.0 - pow(1.0 - s, a);
		case 3: return s < 0.5 ? 0.5 * pow(2.0 * s, a) : 1.0 - 0.5 * pow(2.0 - 2.0 * s, a);
		case 4: return 1.0 - exp(-t / a);
		case 5: return b > 0.9999 ? creep(t, w, b) : 1.0 - exp(-b * w * t) * (cos(wd * t) + b * w / wd * sin(wd * t));
		case 6: return exp(-t / a);
		case 7: {
			if (b > 0.9999) return push(t, w, b);
			float peak = atan(sqrt(1.0 - b * b), b) / wd;
			return exp(-b * w * (t - peak)) * sin(wd * t) / sin(wd * peak);
		}
		case 8: return tremble(t * a, seed) * (b > 0.0 ? exp(-t / b) : 1.0);
		case 9: return t < a - 0.000001 ? 1.0 : 0.0;
	}
	return 1.0;
}

// The values of one body: place, then stretch, lean, spin, roll, yaw, flash, alpha.
void answer(vec4 had, float seed, vec2 varied, inout vec3 pos, inout float v[7]) {
	if (had.y < 0.0) return;
	vec4 row = texelFetch(events, ivec2(int(had.y), 0), 0);
	for (int i = 0; i < int(row.y); i++) {
		int at = (int(row.x) + i) * 3;
		vec4 what = texelFetch(clauses, ivec2(at % WIDE, at / WIDE), 0);
		vec4 much = texelFetch(clauses, ivec2(at % WIDE + 1, at / WIDE), 0);
		vec4 way = texelFetch(clauses, ivec2(at % WIDE + 2, at / WIDE), 0);
		float t = (clock - had.x) / varied.y - what.w;
		if (t < 0.0) continue;
		float size = much.z;
		if (way.w > 1.5) { size = much.z == much.w ? much.z * had.z : mix(much.z, much.w, had.z); way.w -= 2.0; }
		int channel = int(what.x), op = int(what.y), kind = int(what.z);
		if (channel == 0) {
			vec3 to = way.w > 0.5 ? vec3(cos(had.w), 0.0, -sin(had.w)) * way.x : way.xyz;
			size *= varied.x;
			if (kind == 10) { // up to the height and down again
				float up = sqrt(2.0 * size / much.x);
				pos += to * max(0.0, much.x * t * (up - 0.5 * t));
			} else if (kind == 8 && dot(way.xyz, way.xyz) < 0.01) {
				pos += vec3(share(kind, t, much.x, much.y, seed), 0.7 * share(kind, t, much.x, much.y, seed + 1.0), 0.0) * size;
			} else pos += to * size * share(kind, t, much.x, much.y, seed);
			continue;
		}
		float k = share(kind, t, much.x, much.y, seed);
		int n = channel - 1;
		if (op == 0) v[n] = mix(v[n], size, k);
		else if (op == 1) v[n] += size * varied.x * k;
		else v[n] *= mix(1.0, 1.0 + (size - 1.0) * varied.x, k);
	}
}

void vertex() {
	int at = INSTANCE_ID * 3;
	vec4 newest = texelFetch(bodies, ivec2(at % WIDE, at / WIDE), 0);
	vec4 older = texelFetch(bodies, ivec2(at % WIDE + 1, at / WIDE), 0);
	vec4 own = texelFetch(bodies, ivec2(at % WIDE + 2, at / WIDE), 0);
	vec2 varied = mix(vec2(vary.x), vec2(vary.y), vec2(dice(own.w), dice(own.w + 31.7)));
	vec3 pos = vec3(0.0);
	float v[7] = float[7](1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0);
	answer(older, own.w, varied, pos, v);
	answer(newest, own.w, varied, pos, v);
	float s = max(0.05, v[0]);
	vec3 scale = own.xyz * (upright ? vec3(1.0 / sqrt(s), s, 1.0 / sqrt(s)) : vec3(s, 1.0 / s, 1.0));
	float lean = radians(-v[1] - v[2]), roll = radians(v[3]), yaw = radians(v[4]);
	mat3 turn = mat3(vec3(cos(yaw), 0.0, -sin(yaw)), vec3(0.0, 1.0, 0.0), vec3(sin(yaw), 0.0, cos(yaw)))
		* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(roll), sin(roll)), vec3(0.0, -sin(roll), cos(roll)))
		* mat3(vec3(cos(lean), sin(lean), 0.0), vec3(-sin(lean), cos(lean), 0.0), vec3(0.0, 0.0, 1.0));
	float spin = radians(v[2]);
	bool stands = pos.y < 0.01;
	float rise = 0.5 * (stands ? scale.y : own.y); // on the ground it stays on the ground, also on its corners
	if (stands && abs(sin(spin * 2.0)) > 0.01) rise = 0.5 * (abs(sin(spin)) * scale.x + abs(cos(spin)) * scale.y);
	VERTEX = turn * (VERTEX * scale) + vec3(0.0, rise, 0.0) + pos;
	NORMAL = normalize(turn * (NORMAL / scale));
	paint = COLOR.rgb;
	shown = vec2(clamp(v[5], 0.0, 1.0), clamp(v[6], 0.0, 1.0));
}

void fragment() {
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	ivec2 p = ivec2(FRAGCOORD.xy) % 4;
	if (shown.y < 0.996 && shown.y <= (float(m[p.y * 4 + p.x]) + 0.5) / 16.0) discard; // fades as a pattern, so nothing needs sorting
	ALBEDO = mix(paint, vec3(0.0), shown.x);
	EMISSION = flash_color * shown.x;
	ROUGHNESS = 1.0;
}
