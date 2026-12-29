shader_type spatial;
// Leaf cards keep their outward crown normal from both sides, so the tree shades as one volume.
// Custom data: blossom colour, and how much of the crown flowers in summer (fraction) and winter (whole tenths).
render_mode cull_disabled, diffuse_lambert, specular_disabled;

global uniform float winter;
uniform sampler2D leaves : source_color, filter_linear_mipmap;
uniform sampler2D blossom : source_color, filter_linear_mipmap;
varying flat vec4 flower;
varying flat float card;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 4375.85);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	flower = INSTANCE_CUSTOM;
	card = COLOR.a;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.xz += vec2(sin(TIME * 1.3 + at.x * 0.7 + card * 5.0), cos(TIME * 1.1 + at.z * 0.6)) * 0.018 * max(0.0, VERTEX.y + 1.0);
}

void fragment() {
	float summer_share = fract(flower.a) / 0.9;
	float winter_share = floor(flower.a) / 10.0;
	float share = mix(summer_share, winter_share, winter);
	// Blossom sits in small clusters over every spray rather than on whole ones.
	bool blooms = share > 0.01 && noise(UV * 6.5 + card * 57.0) < share * 0.5;
	vec4 leaf = blooms ? texture(blossom, UV) : texture(leaves, UV);
	vec3 col = leaf.rgb * COLOR.rgb;
	if (blooms) {
		// White petals take the plant's colour; the leaves between them stay green.
		float petal = 1.0 - smoothstep(0.10, 0.34, max(leaf.r, max(leaf.g, leaf.b)) - min(leaf.r, min(leaf.g, leaf.b)) + (leaf.g < 0.25 ? 0.2 : 0.0));
		col = mix(col, leaf.rgb * flower.rgb * (0.7 + 0.4 * COLOR.g), petal);
	} else {
		col *= mix(vec3(0.86, 0.91, 0.85), vec3(1.04, 1.01, 0.91), fract(card * 7.0));
		// Dry season: dustier, yellower foliage.
		float grey = dot(col, vec3(0.3, 0.5, 0.2));
		col = mix(col, mix(vec3(grey), vec3(grey * 1.35, grey * 1.12, grey * 0.55), 0.7), winter * (0.35 + 0.4 * fract(card * 13.0)));
	}
	float luminance = dot(col, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(col, vec3(luminance), 0.16) * 0.92;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.48;
	ROUGHNESS = 1.0;
	// A little light comes through the leaves.
	BACKLIGHT = col * 0.065;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}

