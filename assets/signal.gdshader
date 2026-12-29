shader_type spatial;
render_mode cull_back;

// One mesh for every traffic signal. COLOR.rgb is paint. UV2.x says what a face is: 0 painted, 1 red,
// 2 amber, 3 green lens, 4 countdown window. UV2.y says how it follows the arm: 0 fixed, 1 stretched with
// the arm, 2 carried at its end, 3 there only with an arm. INSTANCE_CUSTOM: lamp (0 green, 1 amber, 2 red), seconds, digits on, arm length.
varying flat vec4 now;
varying flat float part;

void vertex() {
	now = INSTANCE_CUSTOM;
	part = floor(UV2.x + 0.5);
	float arm = INSTANCE_CUSTOM.w;
	if (UV2.y > 0.5) {
		if (arm < 0.1) {
			VERTEX = vec3(0.0);
		} else if (UV2.y > 2.5) {
			// The upper pole only disappears together with the arm.
		} else if (UV2.y > 1.5) {
			VERTEX.x += arm;
		} else {
			VERTEX.x *= arm;
		}
	}
}

float bar(vec2 p, vec2 a, vec2 b) {
	vec2 along = b - a;
	float t = clamp(dot(p - a, along) / dot(along, along), 0.0, 1.0);
	return 1.0 - smoothstep(0.045, 0.075, length(p - a - along * t));
}

float digit(vec2 p, int value) {
	// Segments a to g, one bit each.
	const int shapes[10] = int[](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
	int on = shapes[clamp(value, 0, 9)];
	float lit = 0.0;
	if ((on & 1) != 0) { lit = max(lit, bar(p, vec2(0.26, 0.86), vec2(0.74, 0.86))); }
	if ((on & 2) != 0) { lit = max(lit, bar(p, vec2(0.80, 0.80), vec2(0.80, 0.56))); }
	if ((on & 4) != 0) { lit = max(lit, bar(p, vec2(0.80, 0.44), vec2(0.80, 0.20))); }
	if ((on & 8) != 0) { lit = max(lit, bar(p, vec2(0.26, 0.14), vec2(0.74, 0.14))); }
	if ((on & 16) != 0) { lit = max(lit, bar(p, vec2(0.20, 0.44), vec2(0.20, 0.20))); }
	if ((on & 32) != 0) { lit = max(lit, bar(p, vec2(0.20, 0.80), vec2(0.20, 0.56))); }
	if ((on & 64) != 0) { lit = max(lit, bar(p, vec2(0.26, 0.50), vec2(0.74, 0.50))); }
	return lit;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	ROUGHNESS = 0.62;
	METALLIC = 0.0;
	vec3 lamps[3] = vec3[](vec3(1.0, 0.05, 0.03), vec3(1.0, 0.50, 0.02), vec3(0.03, 1.0, 0.36));
	int lamp = int(now.x + 0.5);
	if (part > 0.5 && part < 3.5) {
		int which = int(part) - 1;
		bool lit = which == 2 - lamp;
		// A field of small diodes behind a clear cover; they run together from further off.
		vec2 cell = fract(UV * 9.0) - 0.5;
		float fine = clamp(1.0 - fwidth(UV.x) * 14.0, 0.0, 1.0);
		float dots = mix(0.8, 1.0 - smoothstep(0.26, 0.46, length(cell)) * 0.75, fine);
		float disc = 1.0 - smoothstep(0.80, 1.0, length(UV * 2.0 - 1.0));
		paint = mix(vec3(0.03), lamps[which] * 0.10, disc);
		ROUGHNESS = 0.25;
		if (lit) {
			EMISSION = lamps[which] * 2.6 * dots * disc;
		}
	} else if (part > 3.5) {
		paint = vec3(0.012);
		ROUGHNESS = 0.3;
		if (now.z > 0.5) {
			int count = int(now.y + 0.5);
			vec2 at = vec2(UV.x * 2.0, UV.y);
			int place = at.x < 1.0 ? count / 10 : count % 10;
			vec2 p = vec2(fract(at.x) * 1.04 - 0.02, 1.0 - UV.y);
			EMISSION = (at.x < 1.0 && count < 10) ? vec3(0.0) : lamps[2 - lamp] * digit(p, place) * 2.4;
		}
	}
	ALBEDO = paint;
}
