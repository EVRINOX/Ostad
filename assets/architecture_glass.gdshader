shader_type spatial;
// Opaque, view-dependent sky reflection: no translucent sorting or overdraw.
render_mode diffuse_lambert, specular_schlick_ggx;
global uniform vec4 sky_glow : source_color;
global uniform float night;
void fragment() {
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	float horizon = smoothstep(-0.15, 0.65, reflected.y);
	float fresnel = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 3.0);
	vec3 sky = mix(sky_glow.rgb * 0.44, sky_glow.rgb * 0.92, horizon);
	ALBEDO = mix(vec3(0.045, 0.075, 0.086), sky, 0.26 + 0.44 * fresnel);
	ROUGHNESS = 0.28;
	METALLIC = 0.08;
	SPECULAR = 0.45;
	EMISSION = sky * (0.12 + fresnel * 0.14) * (1.0 - night);
}
