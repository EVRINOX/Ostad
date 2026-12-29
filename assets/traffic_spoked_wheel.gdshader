// Original rickshaw/motorcycle spoke meshes and shared artist atlas are retained.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
uniform sampler2D art : source_color, filter_linear_mipmap;
uniform float radius = 0.355;
uniform float rubber_start = 0.88;
uniform float tread_width = 0.025;
varying vec3 local_point;
void vertex() {
	local_point = VERTEX;
}
void fragment() {
	vec3 authored = texture(art, UV).rgb;
	float dist = length(local_point.yz) / radius;
	float angle = atan(local_point.z, local_point.y);
	float rubber = smoothstep(rubber_start, rubber_start + 0.025, dist);
	float tread = smoothstep(0.94, 0.99, dist);
	float across = abs(local_point.x) / tread_width;
	float groove = smoothstep(0.08, 0.22, abs(sin(angle * 36.0 + across * 3.0)));
	float ribs = smoothstep(0.06, 0.16, abs(fract(across * 2.1) - 0.5));
	vec3 tyre = vec3(0.047, 0.047, 0.044) * mix(1.0, 0.55 + 0.45 * groove * ribs, tread);
	ALBEDO = mix(authored, tyre, rubber);
	METALLIC = 0.65 * (1.0 - rubber) * smoothstep(0.20, 0.5, max(authored.r, max(authored.g, authored.b)));
	ROUGHNESS = mix(0.38, 0.92, rubber);
	SPECULAR = mix(0.45, 0.18, rubber);
}
