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
varying flat vec2 made_of;
// Position across a lens, see tools/refine_traffic.py.
varying float across;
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
	vec3 road = sky_glow.rgb * 0.17;
	float soft = 0.012 + rough * 0.3;
	vec3 seen = mix(wall, sky, smoothstep(roof - soft, roof + soft, r.y));
	return mix(road, seen, smoothstep(-0.03 - soft, 0.03 + soft, r.y));
}

void vertex() {
	made_of = UV2;
	across = UV2.y;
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
	if (kind == 12) {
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
	} else if (kind == 3 && extra > 0.9) {
		// Tinted traffic glass stays opaque over simplified cabins on mobile.
		rough = 0.19;
		shine = 0.68;
		base = tone * 0.48;
		mirror = 0.19 + 0.57 * edge;
	} else if (kind == 3) {
		rough = 0.35;
		shine = 0.6;
		base = tone * 0.55;
		glow = tone * surroundings(r, 0.25) * 0.55;
	} else if (kind == 4) {
		rough = 0.95;
		shine = 0.12;
	} else if (kind == 5) {
		// Clear lens over a stepped reflector.
		vec2 q = UV * 2.0 - 1.0;
		float d = length(q);
		float ring = extra > 0.9 ? (1.0 - smoothstep(0.9, 1.0, d)) : 0.6;
		float bulb = extra > 0.9 ? (1.0 - smoothstep(0.30, 0.42, d)) : 0.0;
		base = mix(vec3(0.10, 0.105, 0.11), tone * 0.75, ring * (0.55 + 0.45 * abs(sin(atan(q.y, q.x + 0.00001) * 6.0))));
		base = mix(base, vec3(0.05), (1.0 - smoothstep(0.46, 0.52, d)) * step(0.9, extra) * 0.75);
		base = mix(base, tone, bulb);
		if (extra < 0.9) {
			// The artist's own lens: fluted glass over a bright bowl.
			base = vec3(0.62, 0.64, 0.66) * mix(0.55, 1.0, smoothstep(-0.5, 0.6, n.y));
			ring = 1.4;
		}
		mirror = 0.14 + 0.6 * edge;
		rough = 0.12;
		glow = vec3(1.0, 0.95, 0.84) * signals.x * (0.35 + 1.6 * bulb) * step(0.01, extra);
	} else if (kind == 6) {
		vec2 cell = fract(spot.xy * 38.0) - 0.5;
		base = tone * (0.62 + 0.5 * (1.0 - smoothstep(0.1, 0.5, length(cell))));
		mirror = 0.06 + 0.5 * edge;
		rough = 0.15;
		glow = vec3(1.0, 0.03, 0.015) * (signals.x * 0.42 + signals.y * 1.25);
	} else if (kind == 7 || kind == 8) {
		float on = kind == 7 ? signals.z : signals.w;
		base = tone * 0.85;
		mirror = 0.06 + 0.5 * edge;
		rough = 0.15;
		glow = vec3(1.0, 0.42, 0.03) * on * 1.7;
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
		glow = vec3(1.0, 0.42, 0.03) * amber * turn * 1.7;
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
	} else if (kind == 17) {
		// Panes painted on a livery sheet: people and curtains behind a reflection.
		base = texture(art, UV).rgb;
		rough = 0.16;
		shine = 0.65;
		mirror = 0.07 + 0.30 * edge;
	} else if (kind == 18) {
		// Livery sheet on a hard-worked bus: brushed paint, little shine left.
		base = texture(art, UV).rgb;
		rough = 0.5;
		shine = 0.4;
		mirror = 0.02 + 0.20 * edge;
	} else if (kind == 11) {
		// Windows of distant vehicles: no cabin behind them, only the reflection.
		mirror = 0.20 + 0.7 * edge;
		rough = 0.1;
		shine = 0.6;
	}
	if ((kind == 5 || kind == 6) && extra > 0.05 && extra < 0.9) {
		bool right = across > 0.475;
		float place = (across - (right ? 0.5 : 0.1)) / 0.35;
		float amber = smoothstep(0.735, 0.75, place);
		float seam = amber * (1.0 - smoothstep(0.76, 0.775, place));
		vec3 lit_amber = vec3(1.0, 0.42, 0.03) * (right ? signals.w : signals.z) * 1.7;
		base = mix(base, vec3(0.80, 0.24, 0.015), amber) * (1.0 - seam * 0.7);
		glow = mix(glow, lit_amber, amber);
	}
	ALBEDO = base * (1.0 - mirror);
	EMISSION = glow + surroundings(r, rough * 0.3) * mirror;
	ROUGHNESS = rough;
	SPECULAR = shine;
	// Flanks and sills sit in their own shade.
	AO = mix(0.55, 1.0, smoothstep(-0.9, 0.2, n.y));
	AO_LIGHT_AFFECT = 0.0;
}
