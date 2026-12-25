shader_type spatial;
// Building fronts: rooms and window reveals recede behind the wall plane, panes mirror the sky,
// no two flats match, rain stains run down whole walls, and rooms light up after dark.
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

global uniform float night;
global uniform vec4 sky_glow : source_color;
global uniform float detail;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_map : filter_linear_mipmap, repeat_enable;
uniform vec2 metres = vec2(6.0, 6.0);  // real size of one sheet
uniform vec2 cells = vec2(2.0, 2.0);   // flats or shops per sheet
uniform float deepest = 0.9;
uniform float lit_share = 0.45;
uniform float stain = 0.24;
varying vec3 spot;
varying vec3 out_way;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = NORMAL;
}

void fragment() {
	vec3 n = normalize(out_way);
	vec3 along = normalize(vec3(-n.z, 0.0, n.x));
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	// Does the sheet run with or against this wall's own axis?
	float run = dot(dFdx(spot), along) * dx.x + dot(dFdy(spot), along) * dy.x;
	along *= run < 0.0 ? -1.0 : 1.0;
	vec3 look = spot - CAMERA_POSITION_WORLD;
	float far = length(look);
	look /= far;
	vec2 uv = UV;
	float level = 0.0;
	vec3 room = textureGrad(relief_map, uv, dx, dy).rgb;
	float opening = room.r;
	float reveal = 0.0;
	float before = 0.0;
	if (detail > 0.5 && far < 60.0) {
		float into = max(0.12, abs(dot(look, n)));
		vec2 slide = vec2(dot(look, along), -look.y) / into / metres * deepest;
		float reach = 1.0 - smoothstep(40.0, 60.0, far);
		const float STEPS = 9.0;
		for (float i = 0.0; i < STEPS; i += 1.0) {
			if (room.r * reach <= level + 0.004) {
				break;
			}
			// Short first steps for window reveals, longer ones for verandahs.
			before = level;
			level = min(level + (i < 4.0 ? 0.062 : 0.15), room.r * reach);
			vec2 next = UV + slide * level;
			vec3 there = textureGrad(relief_map, next, dx, dy).rgb;
			uv = next;
			if (there.r * reach < level - 0.03) {
				// Close in on where the side wall really is, so it shades smoothly.
				for (float k = 0.0; k < 5.0; k += 1.0) {
					float half_way = (before + level) * 0.5;
					if (textureGrad(relief_map, UV + slide * half_way, dx, dy).r * reach < half_way) {
						level = half_way;
					} else {
						before = half_way;
					}
				}
				reveal = 1.0;
				room = there;
				break;
			}
			room = there;
		}
	}
	// Landing on the blurred rim of an opening also means its side wall.
	reveal = max(reveal, step(room.r + 0.03, opening));
	vec3 base = textureGrad(albedo_map, uv, dx, dy).rgb;
	vec3 paint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float glass = room.g * (1.0 - reveal);
	float open = clamp(room.r * 6.0, 0.0, 1.0) * (1.0 - reveal);
	// One number per building face and one per flat.
	float face = floor(dot(spot, n) * 0.7) + n.x * 3.0;
	vec2 cell = floor(uv * cells) + vec2(face, floor(dot(spot, along) / (metres.x * 2.0)));
	float mine = hash(cell);
	float other = hash(cell + 17.3);
	vec3 tone = mix(paint, vec3(1.0), open * 0.75);
	vec3 col = base * tone;
	// The sides of an opening are plain plaster.
	col = mix(col, paint * 0.8, reveal);
	// Curtains and blinds: some drawn, some open, in different cloth.
	vec3 cloth = 0.5 + 0.42 * cos(6.283 * (other + vec3(0.0, 0.12, 0.28)));
	float drawn = smoothstep(0.45, 0.55, mine) * step(0.35, fract(mine * 7.7));
	col = mix(col, cloth * 0.34 * (0.85 + 0.15 * sin(uv.x * cells.x * 95.0)), glass * drawn * 0.7);
	// Depth shading: reveals and the back of verandahs get less sky.
	col *= mix(1.0, 0.62, reveal) * mix(1.0, 0.72, clamp(level * 1.4, 0.0, 1.0));
	// Weather over the whole wall, not per sheet.
	float side = dot(spot, along);
	// Streaks start under the eaves here and there and widen as they run; most of the wall stays plain.
	float streak = noise(vec2(side * 1.1 + noise(vec2(side, spot.y * 0.4)) * 0.8 + face * 9.0, spot.y * 0.10)) * noise(vec2(side * 0.19 + face, spot.y * 0.13));
	float patches = noise(vec2(side * 0.23 + face * 3.0, spot.y * 0.3));
	col *= 1.0 - stain * (1.0 - open) * (smoothstep(0.34, 0.8, streak) * 0.8 + patches * 0.55 - 0.15);
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.09, -UV.y + 0.03));
	ALBEDO = col;
	float facing = clamp(abs(dot(look, n)), 0.0, 1.0);
	float mirror = glass * (0.10 + 0.75 * pow(1.0 - facing, 3.0)) * (0.55 + 0.6 * other);
	vec3 lamp = mix(vec3(1.0, 0.72, 0.40), vec3(0.80, 0.92, 1.0), step(0.62, other));
	float on = step(1.0 - lit_share, mine) * night;
	EMISSION = sky_glow.rgb * mirror + lamp * on * room.b * (1.0 - reveal * 0.6) * (0.10 + base * 1.35) * (0.6 + 0.5 * other);
	ROUGHNESS = mix(0.93, 0.22, glass);
	SPECULAR = mix(0.15, 0.5, glass);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
