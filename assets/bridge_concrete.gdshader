shader_type spatial;
// One texture read plus sparse procedural construction seams. World coordinates
// give continuous concrete weathering across independently streamed tiles.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D concrete_photo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = abs(normalize(world_normal));
	vec2 surface_uv = n.y > 0.65 ? world_pos.xz * 0.32 :
		vec2(n.x > n.z ? world_pos.z : world_pos.x, world_pos.y) * 0.42;
	vec3 tex = texture(concrete_photo, surface_uv).rgb;
	float stone = dot(tex, vec3(0.299, 0.587, 0.114));
	// Formwork panel lines and runoff, subtle rather than black painted stripes.
	float band = abs(fract(world_pos.y * 0.55 + 0.14) - 0.5);
	float seams = (1.0 - smoothstep(0.0, 0.018, band)) * (1.0 - n.y);
	float drip = sin(world_pos.x * 2.13 + world_pos.z * 2.91) * sin(world_pos.x * 0.21 - world_pos.z * 0.19);
	float stain = 0.94 + drip * 0.045 * (1.0 - n.y);
	vec3 concrete = mix(vec3(0.41, 0.40, 0.37), COLOR.rgb * 0.70, 0.48);
	concrete *= (0.62 + stone * 0.85) * stain * (1.0 - seams * 0.11);
	ALBEDO = concrete;
	ROUGHNESS = 0.94;
	SPECULAR = 0.12;
}
