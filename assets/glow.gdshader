shader_type spatial;
// Lamps and the light they throw on the road; only there after dark.
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

global uniform float night;
uniform float strength = 1.0;
uniform bool beam = false;
uniform float least = 0.0;
uniform vec4 tone : source_color = vec4(1.0);
uniform bool halo = false;

void vertex() {
	if (halo) {
		// Always turned to the viewer.
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float light;
	if (beam) {
		// UV.y runs from the bumper (1) outwards (0).
		float reach = 1.0 - UV.y;
		float wide = mix(0.30, 1.0, reach);
		light = (1.0 - smoothstep(0.35, 1.0, abs(p.x) / wide)) * smoothstep(0.0, 0.10, reach) * pow(1.0 - reach, 1.6);
	} else {
		float r = length(p);
		light = pow(clamp(1.0 - r, 0.0, 1.0), 2.0);
	}
	ALBEDO = COLOR.rgb * tone.rgb * light * strength * max(night, least);
}
