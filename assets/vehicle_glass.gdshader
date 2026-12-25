shader_type spatial;
// Tinted window glass: the cabin shows through, the street and sky lie on top.
render_mode cull_back, blend_mix, depth_draw_never, diffuse_lambert, specular_schlick_ggx, shadows_disabled;

global uniform vec4 sky_glow : source_color;
uniform float tint = 0.55;
varying vec3 spot;
varying vec3 way;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 n = normalize(way);
	vec3 look = normalize(spot - CAMERA_POSITION_WORLD);
	vec3 r = reflect(look, n);
	float edge = pow(1.0 - clamp(dot(-look, n), 0.0, 1.0), 4.0);
	float turn = atan(r.x, r.z) * 3.2;
	float block = floor(turn);
	float roof = mix(hash(block), hash(block + 1.0), smoothstep(0.93, 1.0, fract(turn))) * 0.26 + 0.06;
	vec3 sky = mix(sky_glow.rgb * 1.2, sky_glow.rgb * 0.75, clamp(r.y * 1.3, 0.0, 1.0));
	vec3 seen = mix(sky_glow.rgb * 0.24, sky, smoothstep(roof - 0.02, roof + 0.02, r.y));
	seen = mix(sky_glow.rgb * 0.14, seen, smoothstep(-0.04, 0.04, r.y));
	float mirror = 0.16 + 0.75 * edge;
	ALBEDO = vec3(0.012, 0.016, 0.017);
	EMISSION = seen * mirror;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	ALPHA = clamp(tint + mirror * 0.7, 0.0, 1.0);
}
