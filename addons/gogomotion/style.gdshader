shader_type canvas_item;
// Turns two helper pictures into a finished look. `lit` holds the light with its shadows, `bent` which way
// a surface faces and the number of the body. A look is three passes: surface, light, finish. Each is one of
// the names in gogomotion_style.gd, 0 is none, and any three go together. Left of the wipe the new passes show.

uniform sampler2D lit : filter_nearest;
uniform sampler2D bent : filter_nearest;
uniform vec2 size = vec2(640.0, 400.0);
uniform ivec3 fresh = ivec3(0); // surface, light, finish left of the wipe
uniform ivec3 stale = ivec3(0); // and right of it
uniform float wipe = 1.0;
uniform float moment = 0.0; // changes with every held picture
uniform float ground_line = 0.7; // where the bodies stand, from the top
uniform vec3 ground = vec3(0.0030, 0.0033, 0.0040); // colours are given in linear light
uniform vec3 bodies[8];
uniform vec2 places[8]; // where each body is in the picture, so that grain and strokes stay with it
uniform sampler2D real : hint_screen_texture, filter_nearest; // what the camera itself sees
uniform bool keeps = false; // and whether it lies over the style
uniform float haze[8]; // above 0 a body sinks into the ground
uniform float stands_out = 0.0; // how much of its own colour the first body keeps, whatever the style
uniform bool night = false; // where a style prints dark on light paper, light lines on black instead
uniform float dark = 0.0; // 1: only a circle around the first body can be seen
uniform float reach = 1.0; // of that circle, in picture points
uniform int panes = 0; // rectangles with a style of their own, the later over the earlier
uniform vec3 pane_x[24]; // where a point lies in each, -1 to 1 from side to side: x * u + y * v + z
uniform vec3 pane_y[24];
uniform ivec3 pane_fresh[24];
uniform ivec3 pane_stale[24];
uniform float pane_wipe[24];
uniform float pane_light[24]; // below 1 it lies in the shade

float dice(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dice(i), dice(i + vec2(1, 0)), f.x), mix(dice(i + vec2(0, 1)), dice(i + vec2(1, 1)), f.x), f.y);
}

float rough(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1) * 0.3 + noise(p * 4.3) * 0.15; }

float bayer(vec2 p) { // 4 x 4, the pattern of old screens
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

int number(vec2 uv) { return int(texture(bent, uv).b * 8.0 + 0.5); } // 0 nothing, 1 the floor, 2 and up the bodies

vec3 normal(vec2 uv) {
	vec2 n = texture(bent, uv).rg * 2.0 - 1.0;
	return vec3(n, sqrt(max(0.0, 1.0 - dot(n, n))));
}

float firm(int id) { return id > 1 ? 1.0 - haze[id - 2] : 0.0; } // what sinks into the ground takes its lines along

// How strongly a line belongs here: where one thing ends, or where a surface turns sharply.
float edge(vec2 uv, float wide, float turn) {
	int here = number(uv);
	vec3 n = normal(uv);
	float found = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		vec2 at = uv + vec2(cos(a), sin(a)) * wide / size;
		int there = number(at);
		if (max(here, there) > 1 && there != here) found = max(found, here > 1 ? 1.0 : firm(there));
		else if (here > 1 && dot(n, normal(at)) < turn) found = 1.0;
	}
	return found;
}

vec3 tone(float v) { // four greens, light to dark
	vec3 t[4] = vec3[4](vec3(0.13, 0.22, 0.20), vec3(0.30, 0.42, 0.32), vec3(0.55, 0.66, 0.42), vec3(0.83, 0.90, 0.62));
	if (night) t = vec3[4](vec3(0.045, 0.062, 0.058), vec3(0.14, 0.20, 0.17), vec3(0.32, 0.41, 0.33), vec3(0.68, 0.76, 0.60));
	return t[int(clamp(v * 4.0, 0.0, 3.0))];
}

vec3 mirrored(vec3 n) { // a made-up room: bright above, dark below, with a hard horizon and two lamps
	vec3 r = reflect(vec3(0.0, 0.0, -1.0), n);
	float sky = smoothstep(-0.05, 0.08, r.y) * (0.35 + 0.65 * smoothstep(0.1, 0.9, r.y));
	float lamp = smoothstep(0.90, 0.95, dot(normalize(r), normalize(vec3(-0.6, 0.5, 0.6)))) + smoothstep(0.93, 0.97, dot(normalize(r), normalize(vec3(0.8, 0.2, 0.5))));
	return vec3(0.03, 0.03, 0.05) + vec3(0.9, 0.93, 1.0) * sky * step(0.25, fract(r.y * 2.2 + r.x * 0.7)) + lamp;
}

vec3 look(vec2 uv, ivec3 pass_) {
	int surface = pass_.x, light = pass_.y, finish = pass_.z;
	vec2 at = uv;
	if (light == 7 || finish == 7) at = (floor(uv * size / 5.0) + 0.5) * 5.0 / size; // pixelated, sprite_walk
	if (finish == 8) at = (floor(uv * size / 4.0) + 0.5) * 4.0 / size; // chunky
	if (light == 2) at.x += 0.016 * sin((uv.y - ground_line) * 16.0 + moment * 3.0) * smoothstep(0.0, -0.3, uv.y - ground_line); // curved_limbs
	if (finish == 12) at += (vec2(noise(uv * size * 0.16), noise(uv * size * 0.16 + 40.0)) - 0.5) * 5.0 / size; // rough_ink
	int id = number(at);
	bool body = id > 1;
	vec2 on = at * size - (body ? places[id - 2] : vec2(0.0)) + 300.0; // a point on the body, in picture points
	float l = pow(texture(lit, at).r, 2.2); // the light, with shadows
	vec3 n = normal(at);
	float faces = n.z;
	if (finish == 5 && body) { // stop_motion: thumbs have been at it, differently for each picture
		float dent = rough(on * 0.05 + floor(moment * 12.0) * 3.7) - 0.5;
		l = clamp(l + dent * 0.5, 0.0, 1.0);
	}

	// surface: what it is made of
	vec3 paper = ground;
	vec3 c = body ? bodies[id - 2] : ground;
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	bool plain = false; // not shaded unless a light pass does it
	if (surface == 1) { c = body ? c * vec3(1.05, 0.86, 0.62) + vec3(0.05, 0.02, 0.0) : c; paper = vec3(0.022, 0.015, 0.010); }
	if (surface == 2) { c = id == 2 ? vec3(0.09, 0.24, 0.22) : id == 3 ? vec3(0.44, 0.07, 0.05) : vec3(0.70, 0.38, 0.06); paper = vec3(0.93, 0.89, 0.77); plain = true; }
	if (surface == 3) { c = vec3(grey); paper = vec3(0.012); }
	if (surface == 4) { c *= 0.45 + 1.0 * rough(on * vec2(0.10, 0.16) + float(id) * 9.0); }
	if (surface == 5) { c = vec3(0.62, 0.13, 0.04); }
	if (surface == 6) { c = vec3(0.012, 0.09, 0.19); paper = vec3(0.002, 0.013, 0.045); plain = true; }
	if (surface == 7) { c = floor(clamp(c * 1.15, 0.0, 1.0) * 4.0 + 0.5) / 4.0; }
	if (surface == 9) { c = id == 2 ? vec3(0.03, 0.55, 0.72) : id == 3 ? vec3(0.83, 0.01, 0.15) : vec3(0.96, 0.62, 0.01); }
	if (surface == 10) { c = vec3(0.46, 0.47, 0.51); paper = vec3(0.006, 0.004, 0.014); }
	if (surface == 11) { c = id == 2 ? vec3(0.80, 0.01, 0.10) : id == 3 ? vec3(0.02, 0.55, 0.05) : vec3(0.42, 0.10, 0.01); paper = vec3(0.68, 0.73, 0.80); }
	if (surface == 12) { paper = vec3(0.90, 0.85, 0.75); }

	// light: how it shows its form
	float shade = body ? 0.28 + 0.72 * l : mix(1.0, 0.45 + 0.55 * l, id == 1 ? 1.0 : 0.0);
	if (plain) shade = body ? 0.9 + 0.1 * l : shade;
	if (surface == 11 && body) shade = 0.75 + 0.25 * l;
	if (light == 1) shade = body ? (l > 0.62 ? 1.0 : l > 0.2 ? 0.62 : 0.32) : shade;
	if (light == 2) shade = 1.0;
	if (light == 5) shade = body ? pow(0.5 + 0.5 * l, 1.3) * (0.75 + 0.25 * faces) + 0.12 * (1.0 - faces) : shade;
	if (light == 9) shade = 1.0;
	vec3 out_ = (body ? c : paper) * shade;
	if (surface == 10 && body) out_ = c * (0.25 + 0.75 * smoothstep(-0.6, 0.9, n.y + 0.4 * n.x)) + pow(faces, 24.0) * 0.5;
	if (light == 3) { // hard_shadow: one lamp from the side, and a pool of it on the floor
		float hard = smoothstep(0.30, 0.38, l);
		float pool = exp(-dot((uv - vec2(0.52, ground_line)) * vec2(2.3, 5.0), (uv - vec2(0.52, ground_line)) * vec2(2.3, 5.0)));
		out_ = body ? c * (0.03 + 1.1 * hard) : id == 1 ? vec3(0.42) * pool * (0.12 + 0.88 * hard) : paper;
	}
	if (light == 4) { // lighting: lamp, sky and a wet floor
		float gloss = pow(max(0.0, dot(n, normalize(vec3(-0.35, 0.75, 0.6)))), 40.0);
		if (body) out_ = c * (vec3(0.10, 0.13, 0.17) * (0.6 + 0.4 * n.y) + vec3(1.05, 0.98, 0.88) * l) + gloss * 0.35;
		else {
			vec2 back = vec2(uv.x + (noise(uv * size * 0.2) - 0.5) * 0.008, 2.0 * ground_line - uv.y + 0.012);
			int seen = number(back);
			vec3 under = seen > 1 ? bodies[seen - 2] * (0.15 + 0.6 * pow(texture(lit, back).r, 2.2)) : vec3(0.0);
			out_ = vec3(0.022, 0.029, 0.036) * (0.3 + 0.7 * (id == 1 ? l : 1.0)) + under * 0.35 * smoothstep(0.24, 0.0, uv.y - ground_line);
		}
	}
	if (surface == 8 || light == 8) { // four_tone, and ordered_dither between the tones
		float v = body ? grey * (0.25 + 0.95 * l) * 0.95 : (id == 1 ? 0.55 + 0.45 * l : 1.0);
		if (night) v = body ? v * 4.0 : id == 1 ? 0.1 + 0.3 * l : 0.0; // where there is nothing it is dark
		float grain = light == 8 ? (bayer(floor(at * size / (finish == 8 ? 4.0 : 2.0))) - 0.5) * 0.26 : 0.0;
		out_ = pow(tone(pow(max(v, 0.0), 0.6) + grain), vec3(2.2));
	}
	if (light == 9) out_ = body ? (l > 0.4 ? c : mix(c * 0.25, vec3(0.03, 0.02, 0.16), 0.75)) : paper * (id == 1 && l < 0.3 ? 0.5 : 1.0);
	if (light == 10 && body) out_ = mirrored(n);
	if (surface == 11 || light == 11) { // gel lets the ground through; refraction bends it and adds gloss
		vec2 through = uv * size + (light == 11 ? n.xy * 26.0 * float(body) : vec2(0.0));
		float lines = light == 11 ? smoothstep(0.86, 0.95, abs(fract(through.x / 26.0) * 2.0 - 1.0)) * 0.2 : 0.0;
		vec3 behind = paper * (1.0 - lines);
		if (body) {
			float thick = light == 11 ? mix(0.42, 0.95, faces) : 0.72;
			out_ = mix(behind, c * (light == 11 ? 0.55 + 0.9 * faces : shade), thick);
			if (light == 11) out_ += pow(max(0.0, dot(n, normalize(vec3(-0.4, 0.65, 0.65)))), 30.0) * 0.9 + pow(1.0 - faces, 3.0) * 0.5;
		} else out_ = behind * (id == 1 ? 0.75 + 0.25 * l : 1.0);
	}
	if (surface == 12) { // shadow_mass, then carved_light: strokes that thin out towards the light
		float ink = body ? step(l * (0.55 + 0.6 * grey), 0.24) : (id == 1 ? step(l, 0.3) : 0.0);
		if (light == 12) {
			float way = body ? on.y + n.x * 22.0 : on.y * 1.4;
			float stroke = abs(fract(way / 5.5) * 2.0 - 1.0) + (noise(on * 0.35) - 0.5) * 0.35;
			ink = body ? step(stroke, 1.05 - l * 1.45) : (id == 1 && l < 0.3 ? step(stroke, 0.55) : 0.0);
			if (body && l < 0.05) ink = max(ink, step(0.12, stroke));
		}
		out_ = night ? (body ? mix(vec3(0.62), vec3(0.006), ink) * (0.35 + 0.65 * grey / (grey + 0.12)) : ground) : mix(paper, vec3(0.012, 0.01, 0.008), ink);
	}
	if (light == 6) { // contour: every form is a line
		float line = edge(at, 1.0, 0.94);
		out_ = mix(out_, vec3(0.55, 0.85, 0.95), line);
	}
	if (light == 7) out_ = floor(clamp(out_ * 1.1, 0.0, 1.0) * 6.0 + 0.5) / 6.0;

	// finish: what holds it together
	if (finish == 1) out_ = mix(out_, vec3(0.012, 0.007, 0.004), edge(at, 1.7, 0.6)); // ink
	if (finish == 3) { // gobo_rim: light through a blind, and a thin bright line around the back
		float slats = smoothstep(0.38, 0.62, abs(fract((uv.x * 0.9 + uv.y * 2.3) * 5.5) * 2.0 - 1.0));
		out_ *= body ? 0.35 + 0.65 * slats : id == 0 && keeps ? 0.25 : 0.15 + 0.85 * slats; // where there is nothing no light falls
		if (body) out_ += vec3(0.75) * smoothstep(0.52, 0.22, faces) * step(0.1, n.x) + vec3(0.65) * edge(at, 1.2, -2.0) * step(0.15, n.x + 0.2);
	}
	if (finish == 4) { // fog_grade
		float fog = smoothstep(0.15, 0.95, 1.0 - abs(uv.y - ground_line + 0.08) * 2.2) * (0.35 + 0.3 * rough(uv * vec2(4.0, 9.0) + moment * 0.12));
		out_ = mix(out_, vec3(0.10, 0.14, 0.17), fog * (body ? 0.35 : 0.75));
		out_ = pow(max(out_, 0.0), vec3(1.08, 1.0, 0.92)) * vec3(1.06, 1.0, 0.94);
		out_ *= 1.0 - 0.75 * dot(uv - 0.5, uv - 0.5);
	}
	if (finish == 6) { // drafting_grid, and facets on what is round
		vec2 cell = abs(fract(uv * size / 20.0) - 0.5) * 20.0;
		vec2 big = abs(fract(uv * size / 100.0) - 0.5) * 100.0;
		if (!body) out_ += vec3(0.02, 0.07, 0.11) * step(9.4, max(cell.x, cell.y)) + vec3(0.03, 0.10, 0.15) * step(49.4, max(big.x, big.y));
		else {
			vec2 round_ = vec2(atan(n.x, n.z), asin(clamp(n.y, -1.0, 1.0))) * 3.82;
			vec2 off = abs(fract(round_) - 0.5) / max(fwidth(round_), vec2(0.0001));
			if (fwidth(n.x) + fwidth(n.y) > 0.004) out_ = mix(out_, vec3(0.20, 0.55, 0.72), step(min(0.5 / max(fwidth(round_.x), 0.0001) - off.x, 0.5 / max(fwidth(round_.y), 0.0001) - off.y), 0.7));
		}
	}
	if (finish == 7 && body) out_ = mix(out_, vec3(0.008), edge(at, 5.0, -2.0) * 0.85); // sprite_walk
	if (finish == 9) out_ = mix(out_, vec3(0.0), edge(at, 3.0, 0.5)); // graphic_outline
	if (finish == 10 && body) { // iridescent: the colour depends on the angle
		vec3 hue = 0.5 + 0.5 * cos(6.283 * (vec3(0.0, 0.33, 0.67) + faces * 1.5 + n.y * 0.55 + n.x * 0.25));
		out_ = out_ * mix(vec3(1.0), hue * 1.6, 0.8) + hue * 0.22 * (1.0 - faces);
	}
	if (finish == 12) out_ = mix(out_, night ? vec3(0.55) : vec3(0.012, 0.01, 0.008), edge(at, 1.5 + 1.4 * noise(on * 0.09), 0.55) * (night && body ? 0.35 + 0.65 * grey / (grey + 0.12) : 1.0)); // rough_ink
	if (body && haze[id - 2] > 0.0) {
		vec3 behind = finish == 3 && keeps ? paper * 0.25 : night && surface == 12 ? ground : paper;
		out_ = mix(out_, behind, haze[id - 2]);
	}
	if (id == 2) out_ = mix(out_, bodies[0] * (0.45 + 0.55 * l), stands_out);
	return out_;
}

void fragment() {
	ivec3 left = fresh, right = stale; // of the wipe
	float edge_at = wipe, across = UV.x, light = 1.0, one = 1.0 / size.x; // one: how much of the way a picture point is
	for (int i = 0; i < panes; i++) {
		vec2 at = vec2(dot(pane_x[i], vec3(UV * size, 1.0)), dot(pane_y[i], vec3(UV * size, 1.0)));
		if (max(abs(at.x), abs(at.y)) > 1.0) continue;
		left = pane_fresh[i];
		right = pane_stale[i];
		edge_at = pane_wipe[i];
		light = pane_light[i];
		across = at.x * 0.5 + 0.5;
		one = length(pane_x[i].xy) * 0.5;
	}
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 4; i++) { // four looks for each point keep the lines smooth
		vec2 off = (vec2(float(i % 2), float(i / 2)) - 0.5) * 0.5;
		sum += pow(max(look(UV + off / size, across + off.x * one < edge_at ? left : right), 0.0), vec3(1.0 / 2.2));
	}
	sum *= 0.25 * light;
	if (edge_at > 0.002 && edge_at < 0.998) sum = mix(sum, vec3(0.55), step(abs(across - edge_at) / one, 0.9));
	float near = smoothstep(1.0, 0.2, distance(UV * size, places[0]) / max(reach, 1.0));
	sum *= mix(1.0, near, dark);
	if (keeps) { // grey lines go out in the full dark, what has a colour shines on
		vec3 own = texture(real, SCREEN_UV).rgb;
		float most = max(own.r, max(own.g, own.b));
		float grey = 1.0 - (most - min(own.r, min(own.g, own.b))) / max(most, 0.001);
		own *= mix(1.0, near, grey * smoothstep(0.8, 1.0, dark));
		sum = sum * (1.0 - min(1.0, most * 1.6)) + own;
	}
	COLOR = vec4(sum, 1.0);
}
