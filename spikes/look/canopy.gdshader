shader_type spatial;
render_mode cull_disabled;
// One umbrella mesh, many skins: UV.x runs around the canopy, UV.y from tip to rim.
uniform vec3 color_a : source_color = vec3(0.9, 0.2, 0.2);
uniform vec3 color_b : source_color = vec3(1.0, 0.95, 0.85);
uniform int pattern = 0; // 0 panels, 1 rings, 2 dots, 3 plain with rim

void fragment() {
	float m = 0.0;
	if (pattern == 0) {
		m = step(0.5, fract(UV.x * 4.0));
	} else if (pattern == 1) {
		m = step(0.5, fract(UV.y * 2.5));
	} else if (pattern == 2) {
		vec2 g = vec2(fract(UV.x * 12.0) - 0.5, fract(UV.y * 3.5) - 0.5);
		m = step(length(g * vec2(1.0, 0.8)), 0.26);
	} else {
		m = step(0.86, UV.y);
	}
	ALBEDO = mix(color_a, color_b, m);
	ROUGHNESS = 0.7;
	if (!FRONT_FACING) { ALBEDO *= 0.62; }
}
