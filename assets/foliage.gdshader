shader_type spatial;
// Leaf cards keep their outward crown normal from both sides, so the tree shades as one volume.
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D leaves : source_color, filter_linear_mipmap;

void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALBEDO = leaf.rgb * COLOR.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
