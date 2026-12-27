shader_type spatial;
// One material for whole vehicles. The second UV channel says what each surface is made of; lamps,
// paint colour and number plate are per instance, so every car can share this material.
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

global uniform vec4 sky_glow : source_color;
uniform sampler2D plates : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
instance uniform vec4 paint : source_color = vec4(0.8, 0.8, 0.8, 1.0);
// Lamps on, braking, left and right indicator.
instance uniform vec4 signals = vec4(0.0);
instance uniform float plate = 0.0;
// The cabin behind the glass, in the model's own metres: half width, height of the heads, seat pitch, first row;
// then rows (none: plain glass), roof, floor, and a number that seats different people in every vehicle.
instance uniform vec4 cabin = vec4(0.7, 1.2, 0.9, 0.0);
instance uniform vec4 crew = vec4(0.0, 1.5, 0.5, 0.0);
// The lens of the head and tail lamps: inner edge, outer edge, lower edge, upper edge. Zero width: none measured.
instance uniform vec4 head_lens = vec4(0.0);
instance uniform vec4 tail_lens = vec4(0.0);
uniform bool simple = false;
varying vec3 here;
varying vec3 eye;
varying vec3 face;
varying flat vec2 made_of;
varying vec3 spot;
varying vec3 way;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

vec3 surroundings(vec3 r, float rough) {
	// What polished paint sees in a city street: sky, a broken skyline, and the road.
	float turn = atan(r.x, r.z) * 3.2;
	float block = floor(turn);
	float roof = mix(mix(hash(block), hash(block + 1.0), smoothstep(0.93, 1.0, fract(turn))), 0.5, rough) * 0.26 + 0.06;
	vec3 sky = mix(sky_glow.rgb * 1.25, sky_glow.rgb * 0.72, clamp(r.y * 1.3, 0.0, 1.0));
	vec3 wall = sky_glow.rgb * mix(0.34, 0.20, hash(block + 7.0));
	// Rows of windows on those buildings, only where the reflection is sharp.
	wall *= 1.0 - 0.42 * (1.0 - smoothstep(0.02, 0.09, rough)) * step(0.45, fract(r.y * 26.0)) * step(0.3, fract(turn * 5.0));
	vec3 road = sky_glow.rgb * 0.17;
	float soft = 0.012 + rough * 0.3;
	vec3 seen = mix(wall, sky, smoothstep(roof - soft, roof + soft, r.y));
	return mix(road, seen, smoothstep(-0.03 - soft, 0.03 + soft, r.y));
}

float chance(vec2 n) {
	return fract(sin(dot(n, vec2(12.989, 78.233))) * 43758.5453);
}

vec3 inside(vec3 p, vec3 d, vec3 world_d, float far, float lamp) {
	// Follow the view into the cabin: seats, people and the light of the windows opposite, all in their places,
	// so they shift behind the pane as one drives past. No geometry and no transparency needed.
	bool coach = crew.x > 3.5;
	d += vec3(0.0001) * (step(vec3(0.0), d) * 2.0 - 1.0);
	float wide = cabin.x;
	float front = cabin.w - (coach ? 1.5 : 1.0);
	float back = cabin.w + (crew.x - 1.0) * cabin.z + (coach ? 0.9 : 0.75);
	p.x = clamp(p.x, -wide, wide);
	p.z = clamp(p.z, front, back);
	float sky = dot(sky_glow.rgb, vec3(0.3, 0.55, 0.15));
	vec3 warm = coach ? vec3(1.0, 0.88, 0.66) * lamp * 0.34 : vec3(0.0);
	vec3 t = (vec3(d.x > 0.0 ? wide : -wide, d.y > 0.0 ? crew.y : crew.z, d.z > 0.0 ? back : front) - p) / d;
	float best = min(t.x, min(t.y, t.z));
	vec3 q = p + d * best;
	float belt = cabin.y - (coach ? 0.42 : 0.26);
	vec3 seen;
	bool pane = q.y > belt && q.y < crew.y - 0.10;
	if (best == t.y) {
		seen = d.y > 0.0 ? vec3(0.30, 0.30, 0.29) * (sky * 0.35 + warm) : vec3(0.05) * (sky + warm);
	} else if (pane) {
		float post = best == t.x ? abs(fract((q.z - cabin.w) / (coach ? 1.25 : cabin.z) + 0.5) - 0.5) : 0.5;
		seen = mix(vec3(0.03) * sky, surroundings(world_d, 0.5) * 0.52, smoothstep(0.035, 0.05, post));
	} else {
		seen = vec3(0.16, 0.155, 0.15) * (sky * 0.4 + warm);
	}
	if (far > 60.0 || simple) {
		return mix(seen, vec3(0.06) * sky, 0.35);
	}
	bool lengthwise = abs(face.z) > 0.6;
	if (face.z < -0.35 && d.z > 0.0) {
		// Dashboard and wheel rim behind the windscreen.
		float at = (front + (coach ? 0.75 : 0.45) - p.z) / d.z;
		vec3 q2 = p + d * at;
		float rim = length(vec2(q2.x - wide * (coach ? 0.80 : 0.5), (q2.y - belt - 0.02) * 1.25));
		if (at > 0.0 && (q2.y < belt + 0.03 || abs(rim - 0.19) < 0.014)) {
			return vec3(0.040, 0.040, 0.043) * (sky + warm) * (0.6 + 0.8 * smoothstep(belt - 0.12, belt + 0.03, q2.y));
		}
	}
	int columns = coach ? 4 : 2;
	for (int i = 0; i < 4; i++) {
		float row;
		int c;
		if (lengthwise) {
			row = d.z > 0.0 ? float(i) : crew.x - 1.0 - float(i);
			float x = p.x + d.x * (cabin.w + row * cabin.z - p.z) / d.z;
			c = int(clamp(floor((x / wide * 0.5 + 0.5) * float(columns)), 0.0, float(columns - 1)));
		} else {
			if (i >= columns) {
				break;
			}
			c = d.x > 0.0 ? i : columns - 1 - i;
		}
		float x = coach ? (float(c) < 1.5 ? (c == 0 ? -0.80 : -0.40) : (c == 2 ? 0.40 : 0.80)) * wide : (c == 0 ? -0.5 : 0.5) * wide;
		if (!lengthwise) {
			row = floor((p.z + d.z * (x - p.x) / d.x - cabin.w) / cabin.z + 0.5);
		}
		// The driver sits alone in front on a bus, on the right.
		if (row < 0.0 || row > crew.x - 0.5 || (coach && row < 0.5 && c != 3)) {
			continue;
		}
		float who = chance(vec2(row * 7.0 + float(c) * 3.1, crew.w));
		vec3 seat = vec3(x, cabin.y, cabin.w + row * cabin.z);
		vec3 half_size = vec3(coach ? 0.19 : 0.23, 0.36, 0.05);
		vec3 middle = seat + vec3(0.0, -0.37, 0.17);
		vec3 a = (middle - half_size - p) / d;
		vec3 b = (middle + half_size - p) / d;
		vec3 low = min(a, b);
		vec3 high = max(a, b);
		float enter = max(low.x, max(low.y, low.z));
		if (enter > 0.0 && enter < min(high.x, min(high.y, high.z)) && enter < best) {
			best = enter;
			float turn = enter == low.y ? 1.0 : (enter == low.x ? 0.75 : 0.5);
			seen = (coach ? mix(vec3(0.20, 0.035, 0.04), vec3(0.03, 0.06, 0.16), step(0.5, chance(vec2(crew.w, 3.0)))) : vec3(0.10, 0.095, 0.09)) * turn * (sky * 0.75 + warm);
		}
		if (who > (coach ? 0.70 : 0.62) && !(row < 0.5 && x > 0.0)) {
			continue;
		}
		vec3 skin = mix(vec3(0.15, 0.085, 0.055), vec3(0.30, 0.18, 0.125), fract(who * 17.0));
		vec3 shirt = mix(vec3(0.34), vec3(fract(who * 31.0), fract(who * 53.0), fract(who * 79.0)), 0.28) * (0.20 + 0.75 * fract(who * 97.0));
		// Shoulders.
		vec3 size = vec3(0.20, 0.26, 0.12);
		vec3 o = (p - seat - vec3(0.0, -0.37, 0.0)) / size;
		vec3 e = d / size;
		float k = dot(e, e);
		float m = dot(o, e) / k;
		float disc = m * m - (dot(o, o) - 1.0) / k;
		if (disc > 0.0) {
			float hit = -m - sqrt(disc);
			if (hit > 0.0 && hit < best) {
				best = hit;
				vec3 n = normalize((o + e * hit) / size);
				seen = shirt * (0.30 + 0.45 * max(n.y, 0.0) + 0.45 * abs(n.x)) * (sky + warm * 1.6);
			}
		}
		// Head, with hair over the top and back; some wear a scarf.
		o = p - seat;
		m = dot(o, d);
		disc = m * m - dot(o, o) + 0.0100;
		if (disc > 0.0) {
			float hit = -m - sqrt(disc);
			if (hit > 0.0 && hit < best) {
				best = hit;
				vec3 n = (o + d * hit) * 10.0;
				bool hair = n.y > 0.30 - n.z * 0.9 || n.z > 0.45;
				vec3 cover = fract(who * 23.0) > 0.76 && row > 0.5 ? shirt.zxy : vec3(0.012, 0.010, 0.010);
				seen = (hair ? cover : skin) * (0.38 + 0.4 * max(n.y, 0.0) + 0.5 * abs(n.x)) * (sky + warm * 1.6);
			}
		}
	}
	return seen;
}

vec2 behind(vec3 p, vec3 d, float deep) {
	// Where the eye meets a plane this far behind the lens, folded so that both sides of the car are alike.
	vec3 q = p + d * min(deep / max(abs(d.z), 0.35), deep * 2.2);
	return vec2(q.x * sign(p.x), q.y);
}

vec3 cup(vec2 q, vec3 d, float steep) {
	// Polished bowl: each point throws back the street in front of the car, upside down as a real reflector does.
	return surroundings(reflect(d, normalize(vec3(-q * steep, -1.0))), 0.16);
}

void head_lamp(vec3 p, vec3 d, out vec3 base, out vec3 glow, float turn) {
	// Clear cover over a satin housing: a projector for the dipped beam, a smooth bowl for the main beam and
	// an amber strip at the outer end.
	float wide = head_lens.y - head_lens.x;
	float tall = head_lens.w - head_lens.z;
	float size = min(tall * 0.40, wide * 0.21);
	vec2 from = vec2(head_lens.x, head_lens.z + tall * 0.5);
	vec2 rim = behind(p, d, 0.020) - from;
	vec2 deep = behind(p, d, 0.060) - from;
	vec3 sky = vec3(dot(sky_glow.rgb, vec3(0.3, 0.55, 0.15))) * 0.55 + sky_glow.rgb * 0.45;
	vec3 flat_d = vec3(d.x * sign(p.x), d.yz);
	float beam = signals.x;
	vec3 lit = vec3(1.0, 0.95, 0.85);
	base = vec3(0.10);
	// The housing steps back in shallow terraces and is brighter towards the ground.
	float terrace = 0.90 + 0.10 * smoothstep(0.1, 0.3, abs(fract(deep.y / tall * 5.0) - 0.5));
	glow = sky * mix(0.30, 0.13, smoothstep(-0.45, 0.45, rim.y / tall)) * terrace;
	// Outer strip.
	float strip = smoothstep(0.86, 0.872, rim.x / wide);
	float flute = 0.75 + 0.45 * smoothstep(0.5, -0.5, deep.y / tall);
	glow = mix(glow, vec3(0.85, 0.36, 0.05) * sky * 0.72 * flute + vec3(1.0, 0.30, 0.02) * turn * (0.75 + 0.75 * exp(-dot(deep - vec2(wide * 0.93, 0.0), deep - vec2(wide * 0.93, 0.0)) / (size * size))), strip);
	for (int i = 0; i < 2; i++) {
		vec2 at = vec2(wide * (i == 0 ? 0.24 : 0.64), 0.0);
		float edge = length(rim - at) / size;
		if (edge > 1.12) {
			continue;
		}
		vec2 q = (deep - at) / size;
		float far = length(q);
		vec3 seen;
		if (i == 1) {
			// Projector: black shroud, then a thick glass ball with the street hanging in it.
			seen = mix(sky * 0.06, sky * 0.42, smoothstep(0.70, 0.78, far) * smoothstep(0.90, 0.84, far));
			vec2 ball = q / 0.68;
			float inner = length(ball);
			if (inner < 1.0) {
				vec3 n = normalize(vec3(ball * 0.95, -sqrt(max(1.0 - inner * inner * 0.9, 0.0))));
				seen = surroundings(reflect(flat_d, n), 0.05) * 0.40 + sky * 0.10 * smoothstep(0.3, -0.9, ball.y);
				seen += sky * 0.9 * smoothstep(0.20, 0.08, length(ball - vec2(-0.32, 0.40)));
			}
			seen += lit * beam * (0.10 + 3.2 * exp(-far * far * 3.6));
		} else {
			seen = cup(q, flat_d, 1.25) * mix(0.62, 0.92, smoothstep(0.15, 0.95, far));
			seen = mix(seen, sky * 0.20, smoothstep(0.24, 0.19, far));
			seen += lit * beam * (0.10 + 1.5 * exp(-far * far * 4.5));
		}
		glow = mix(glow, seen, smoothstep(1.0, 0.95, edge));
		// A thin bright bezel.
		glow = mix(glow, sky * mix(0.75, 0.28, smoothstep(-0.9, 0.9, rim.y / size)), smoothstep(0.95, 0.99, edge) * smoothstep(1.12, 1.05, edge));
	}
	// The seal round the lens.
	vec2 away = min(rim - vec2(0.0, -tall * 0.5), vec2(wide, tall * 0.5) - rim);
	glow *= mix(0.45, 1.0, smoothstep(-0.004, 0.010, min(away.x, away.y)));
	glow += lit * beam * 0.07 * (1.0 - strip);
}

void tail_lamp(vec3 p, vec3 d, float side_turn, out vec3 base, out vec3 glow) {
	// Red moulding in three chambers: brake, indicator, reversing lamp; stacked if the lamp is tall.
	float wide = tail_lens.y - tail_lens.x;
	float tall = tail_lens.w - tail_lens.z;
	bool upright = tall > wide * 1.15;
	vec2 near = behind(p, d, 0.0) - vec2(tail_lens.x, tail_lens.z);
	vec2 deep = behind(p, d, 0.05) - vec2(tail_lens.x, tail_lens.z);
	vec3 sky = sky_glow.rgb;
	if (near.x < -0.03 || near.y < -0.03 || near.x > wide + 0.03 || near.y > tall + 0.03) {
		// Third brake lamp, reflectors and other red bits.
		base = vec3(0.16, 0.006, 0.006);
		glow = vec3(1.0, 0.035, 0.02) * signals.y * step(abs(p.x), 0.32) * 0.8;
		return;
	}
	float run = upright ? near.y / tall : near.x / wide;
	float run_deep = upright ? deep.y / tall : deep.x / wide;
	float across_lamp = upright ? wide : tall;
	float along_lamp = upright ? tall : wide;
	// Chambers: 0..0.22 reversing, 0.22..0.46 indicator, the rest tail and brake.
	int part = run < 0.22 ? 0 : (run < 0.46 ? 1 : 2);
	float middle = part == 0 ? 0.11 : (part == 1 ? 0.34 : 0.73);
	vec2 q = vec2((run_deep - middle) * along_lamp, upright ? deep.x - wide * 0.5 : deep.y - tall * 0.5);
	float far = length(q) / (across_lamp * 0.5);
	float wall = min(min(abs(run - 0.22), abs(run - 0.46)) * along_lamp, min(min(near.x, wide - near.x), min(near.y, tall - near.y)));
	float seam = smoothstep(0.003, 0.009, wall);
	vec2 grain = near * 95.0;
	float prism = mix(1.0, 0.72 + 0.56 * abs(fract(grain.x) - 0.5) + 0.56 * abs(fract(grain.y) - 0.5), clamp(1.6 - fwidth(grain.y) * 2.0, 0.0, 1.0));
	vec3 tint = part == 0 ? vec3(0.50, 0.50, 0.48) : (part == 1 ? vec3(0.50, 0.15, 0.012) : vec3(0.34, 0.010, 0.012));
	base = tint * 0.45 * prism * mix(0.25, 1.0, seam);
	// The bowl behind shows through the moulding.
	glow = tint * sky * (0.10 + 0.34 * (1.0 - smoothstep(0.0, 1.1, far))) * prism;
	float hot = 0.16 + 1.25 * exp(-far * far * 2.6);
	if (part == 1) {
		glow += vec3(1.0, 0.27, 0.015) * side_turn * hot * 1.25 * prism;
	} else if (part == 2) {
		glow += vec3(1.0, 0.030, 0.018) * (signals.x * 0.28 + signals.y * 1.0) * hot * prism;
		glow += vec3(0.9, 0.35, 0.16) * signals.y * exp(-far * far * 16.0) * 0.8;
	}
	glow *= mix(0.12, 1.0, seam);
}

void vertex() {
	here = VERTEX;
	face = NORMAL;
	eye = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	made_of = UV2;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	int kind = int(made_of.x + 0.5);
	float extra = made_of.y;
	vec3 tone = COLOR.rgb;
	vec3 n = normalize(way);
	vec3 look = normalize(spot - CAMERA_POSITION_WORLD);
	vec3 r = reflect(look, n);
	float edge = pow(1.0 - clamp(dot(-look, n), 0.0, 1.0), 5.0);
	vec3 base = tone;
	vec3 glow = vec3(0.0);
	float rough = 0.6;
	float shine = 0.3;
	float mirror = 0.0;
	bool glazed = (kind == 3 && extra > 0.9) || kind == 17 || kind == 11;
	float clear = glazed ? 1.0 : 0.0;
	if (kind == 17 || kind == 19 || kind == 20) {
		// Livery sheet: pure black marks clear glass, anything else is paint or lettering.
		vec3 sheet = texture(art, UV).rgb;
		clear = 1.0 - smoothstep(0.0015, 0.006, max(sheet.r, max(sheet.g, sheet.b)));
		glazed = clear > 0.01;
		base = kind == 20 ? sheet * mix(vec3(1.0), paint.rgb, smoothstep(0.10, 0.30, sheet.g)) : sheet;
	}
	if (glazed && clear > 0.5 || kind == 17) {
		float far = distance(spot, CAMERA_POSITION_WORLD);
		vec3 through = vec3(0.0);
		if (clear > 0.01) {
			vec3 d = normalize(here - eye);
			through = crew.x > 0.5 ? inside(here, d, look, far, signals.x) : vec3(0.05) * sky_glow.rgb;
			through *= vec3(0.62, 0.70, 0.68);
			// A shade band along the top of the windscreen and dust along the bottom of every pane.
			float up = crew.x > 0.5 ? clamp((here.y - cabin.y) / max(crew.y - cabin.y, 0.1), -1.0, 1.0) : 0.0;
			through *= 1.0 - 0.5 * smoothstep(0.55, 0.95, up) * step(face.z, -0.5);
			through += vec3(0.052, 0.047, 0.040) * sky_glow.rgb * (0.12 + 0.55 * smoothstep(0.1, -0.9, up));
		}
		glow = through * clear;
		base = mix(base, vec3(0.012), clear);
		rough = 0.06;
		shine = 0.75;
		mirror = 0.065 + 0.70 * edge;
	} else if (kind == 19 || kind == 20) {
		rough = kind == 20 ? 0.30 : 0.42;
		shine = 0.45;
		mirror = kind == 20 ? 0.05 + 0.55 * edge : 0.025 + 0.26 * edge;
	} else if (kind == 12) {
		// Original neutral paint texture, including panel shading and door seams.
		base = texture(art, UV).rgb * paint.rgb;
		rough = 0.33;
		shine = 0.5;
		mirror = 0.055 + 0.66 * edge;
	} else if (kind == 0 || kind == 10) {
		base = kind == 0 ? paint.rgb * tone : texture(art, UV).rgb;
		rough = kind == 0 ? 0.32 : 0.42;
		shine = 0.5;
		mirror = kind == 0 ? 0.05 + 0.75 * edge : 0.03 + 0.5 * edge;
	} else if (kind == 1) {
		rough = 0.7;
		shine = 0.25;
	} else if (kind == 2) {
		rough = 0.75;
		shine = 0.25;
		mirror = 0.02 * edge;
	} else if (kind == 3) {
		rough = 0.35;
		shine = 0.6;
		base = tone * 0.55;
		glow = tone * surroundings(r, 0.25) * 0.55;
	} else if (kind == 4) {
		rough = 0.95;
		shine = 0.12;
	} else if (kind == 5 && extra < 0.9 && head_lens.y > 0.0) {
		vec3 d = normalize(here - eye);
		vec2 q = vec2(abs(here.x), here.y);
		if (here.z < 0.0 && q.x > head_lens.x - 0.05 && q.y > head_lens.z - 0.05 && q.y < head_lens.w + 0.05) {
			head_lamp(here, d, base, glow, here.x > 0.0 ? signals.w : signals.z);
		} else {
			base = vec3(0.10, 0.105, 0.11);
			glow = sky_glow.rgb * 0.12 * smoothstep(-0.4, 0.8, n.y);
		}
		rough = 0.05;
		shine = 0.7;
		mirror = 0.06 + 0.80 * edge;
	} else if (kind == 5) {
		// A round lamp: fluted glass over a stepped bowl.
		vec2 q = UV * 2.0 - 1.0;
		vec3 d = normalize(here - eye);
		q += vec2(d.x, -d.y) * 0.30 / max(abs(d.z), 0.4);
		float d2 = length(q);
		float ribs = 0.92 + 0.08 * sin(q.x * 30.0);
		float bulb = 1.0 - smoothstep(0.20, 0.30, d2);
		base = vec3(0.05);
		glow = sky_glow.rgb * mix(0.12, 0.62, smoothstep(0.5, -0.8, -q.y)) * ribs * (1.0 - smoothstep(0.88, 1.0, d2));
		glow = mix(glow, sky_glow.rgb * 0.10, bulb);
		glow += vec3(1.0, 0.94, 0.82) * signals.x * (0.18 + 2.4 * exp(-d2 * d2 * 5.0)) * step(0.01, extra);
		mirror = 0.06 + 0.8 * edge;
		rough = 0.06;
	} else if (kind == 6) {
		if (tail_lens.y > 0.0) {
			tail_lamp(here, normalize(here - eye), here.x > 0.0 ? signals.w : signals.z, base, glow);
		} else {
			vec2 cell = fract(spot.xy * 38.0) - 0.5;
			base = tone * (0.45 + 0.4 * (1.0 - smoothstep(0.1, 0.5, length(cell))));
			glow = vec3(1.0, 0.03, 0.015) * (signals.x * 0.25 + signals.y * 0.95);
		}
		mirror = 0.05 + 0.75 * edge;
		rough = 0.07;
		shine = 0.7;
	} else if (kind == 7 || kind == 8) {
		float on = kind == 7 ? signals.z : signals.w;
		base = tone * 0.85;
		mirror = 0.06 + 0.5 * edge;
		rough = 0.15;
		base *= vec3(0.62, 0.40, 0.25);
		glow = vec3(1.0, 0.27, 0.015) * on * 1.2;
	} else if (kind == 9) {
		// Number plate: one of sixteen on the sheet, two columns by eight rows.
		float pick = floor(plate + 0.5);
		base = texture(plates, (vec2(mod(pick, 2.0), floor(pick * 0.5)) + clamp(UV, 0.01, 0.99)) / vec2(2.0, 8.0)).rgb;
		rough = 0.5;
	} else if (kind == 13) {
		// Rubber, plastic and bare metal on a vehicle's own texture sheet.
		base = texture(art, UV).rgb;
		rough = 0.72;
		shine = 0.25;
		mirror = 0.015 + 0.12 * edge;
	} else if (kind == 14 || kind == 15) {
		// Lamps drawn on the texture sheet: the colour under each point says which bulb lies behind it.
		base = texture(art, UV).rgb;
		float amber = smoothstep(1.2, 1.5, base.r / max(base.g, 0.02)) * smoothstep(0.35, 0.5, base.g / max(base.r, 0.02)) * step(base.b, base.g * 0.75);
		float red = smoothstep(1.7, 2.3, base.r / max(base.g, 0.02)) * (1.0 - amber);
		float turn = extra > 0.5 ? signals.w : signals.z;
		glow = vec3(1.0, 0.27, 0.015) * amber * turn * 1.3;
		if (kind == 14) {
			glow += vec3(1.0, 0.95, 0.84) * (1.0 - amber) * signals.x * smoothstep(0.25, 0.8, base.g) * 1.3;
		} else {
			glow += vec3(1.0, 0.03, 0.015) * red * (signals.x * 0.42 + signals.y * 1.25);
		}
		mirror = 0.10 + 0.55 * edge;
		rough = 0.15;
	} else if (kind == 16) {
		// Roof beacon: red and blue take turns, each with a quick double flash.
		float beat = fract(TIME * 1.1 + extra * 0.5);
		float flash = step(beat, 0.09) + step(0.16, beat) * step(beat, 0.25);
		base = tone * 0.8;
		glow = tone * flash * 3.0;
		mirror = 0.08 + 0.5 * edge;
		rough = 0.2;
	} else if (kind == 18) {
		// Livery sheet on a hard-worked bus: brushed paint, little shine left.
		base = texture(art, UV).rgb;
		rough = 0.5;
		shine = 0.4;
		mirror = 0.02 + 0.20 * edge;
	}
	ALBEDO = base * (1.0 - mirror);
	EMISSION = glow * (1.0 - mirror * clear) + surroundings(r, rough * 0.3) * mirror;
	ROUGHNESS = rough;
	SPECULAR = shine;
	// Flanks and sills sit in their own shade.
	AO = mix(0.55, 1.0, smoothstep(-0.9, 0.2, n.y));
	AO_LIGHT_AFFECT = 0.0;
}
