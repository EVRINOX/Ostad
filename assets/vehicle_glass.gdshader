shader_type spatial;
// See-through window glass: the cabin shows through, the street of assets/vehicle.gdshader is mirrored on top.
render_mode cull_disabled, blend_mix, depth_draw_never, diffuse_lambert, specular_schlick_ggx, shadows_disabled, unshaded;

global uniform vec4 sky_glow : source_color;
global uniform float night;
uniform sampler2D street_day : source_color, filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D street_night : source_color, filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform float tint = 0.55;
instance uniform float travel : instance_index(7) = 0.0;
varying vec3 here;
varying vec3 eye;
varying vec3 face;

void vertex() {
	here = VERTEX;
	face = NORMAL;
	eye = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec3 look = normalize(here - eye);
	vec3 n = normalize(face);
	n = dot(look, n) > 0.0 ? -n : n;
	vec3 r = reflect(look, n);
	float edge = pow(1.0 - clamp(dot(-look, n), 0.0, 1.0), 5.0);
	vec3 pale = mix(vec3(dot(sky_glow.rgb, vec3(0.3, 0.55, 0.15))), sky_glow.rgb, 0.4);
	float t = (11.0 - sign(r.x) * here.x) / max(abs(r.x), 0.015);
	float up = max(here.y, 0.25) + r.y * t;
	vec2 at = vec2(abs(fract((here.z + r.z * t - travel) / 192.0 + (r.x > 0.0 ? 0.185 : 0.0)) * 2.0 - 1.0), 1.0 - up / 24.0);
	vec4 wall = texture(street_day, at);
	vec3 house = mix(wall.rgb * pale * 0.8, sky_glow.rgb * 0.95, (1.0 - exp(-t / 85.0)) * 0.8) + texture(street_night, at).rgb * night * 0.85;
	vec3 sky = mix(sky_glow.rgb * 1.15, sky_glow.rgb * 0.6, smoothstep(0.0, 0.9, r.y));
	sky = mix(sky, pale * 1.45, texture(clouds, r.xz / (abs(r.y) + 0.28) * 0.16).r * 0.75 * (1.0 - night));
	vec3 seen = mix(pale * 0.22, mix(sky, house, wall.a * step(up, 24.0)), smoothstep(-0.02, 0.02, up)) * mix(1.85, 1.15, night);
	float mirror = 0.10 + 0.85 * edge;
	float cover = clamp(tint * (1.0 - mirror) + mirror, 0.02, 1.0);
	ALBEDO = (seen * mirror + vec3(0.010, 0.016, 0.014) * tint) / cover;
	ALPHA = cover;
}
