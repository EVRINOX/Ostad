// Shared wheel finish: rounded rubber, circumferential grooves, sidewall bead,
// and recessed stamped steel/alloy centres. No texture samples or extra passes.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
varying vec2 wheel_info;
void vertex() {
	wheel_info = UV2;
}
void fragment() {
	float radius = UV.y;
	float angle = UV.x * 6.28318530718;
	float style = wheel_info.x;
	float across = abs(wheel_info.y * 2.0 - 1.0);
	if (radius > 0.60) {
		// Subtle dust on the raised shoulder, with dark channels in the tread.
		float tread = smoothstep(0.86, 0.98, radius);
		float lines = smoothstep(0.045, 0.09, abs(fract(across * 3.0) - 0.5));
		float sipes = smoothstep(0.08, 0.17, abs(sin(angle * 38.0 + across * 9.0)));
		float rib = mix(1.0, lines * mix(0.76, 1.0, sipes), tread);
		float sidewall = 0.85 + 0.15 * smoothstep(0.0, 0.04, abs(radius - 0.77));
		float emboss = 0.012 * smoothstep(0.32, 0.8, sin(angle * 21.0)) * (1.0 - smoothstep(0.008, 0.025, abs(radius - 0.83)));
		ALBEDO = mix(vec3(0.037, 0.040, 0.041), vec3(0.078, 0.074, 0.065), tread * 0.55) * rib * sidewall + emboss;
		ROUGHNESS = 0.91;
		METALLIC = 0.0;
		SPECULAR = 0.18;
	} else {
		float heavy = step(0.5, style);
		float spoke_count = mix(5.0, 8.0, heavy);
		float sector = abs(sin(angle * spoke_count * 0.5));
		float spokes = 1.0 - smoothstep(0.25, 0.46, sector);
		float recess = smoothstep(0.27, 0.31, radius) * (1.0 - smoothstep(0.49, 0.54, radius));
		float vents = recess * (1.0 - spokes);
		float bolt_r = mix(0.23, 0.28, heavy);
		float bolt = 1.0 - smoothstep(0.018, 0.032, length(vec2(radius - bolt_r, sector * 0.10)));
		vec3 steel = mix(vec3(0.30, 0.32, 0.34), vec3(0.24, 0.25, 0.25), heavy);
		float polished = smoothstep(0.52, 0.57, radius);
		vec3 hub = mix(steel, steel * 1.35, polished);
		hub = mix(hub, vec3(0.047, 0.048, 0.049), vents * 0.94);
		ALBEDO = mix(hub, vec3(0.46, 0.47, 0.48), bolt);
		METALLIC = mix(0.72, 0.22, vents);
		ROUGHNESS = mix(0.32, 0.78, max(vents, heavy * 0.4));
		SPECULAR = 0.42;
	}
}
