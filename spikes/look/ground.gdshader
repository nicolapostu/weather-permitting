shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Reads the simulation grid as a texture: r = wet, g = temperature (0.5 neutral), b = snow.
uniform sampler2D grid_tex : filter_linear, repeat_disable;
uniform float grid_size = 96.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz / grid_size + 0.5;
	vec3 cell = texture(grid_tex, uv).rgb;
	float wet = smoothstep(0.15, 0.7, cell.r);
	float cold = smoothstep(0.42, 0.25, cell.g);
	float ice = wet * cold;
	float snow = smoothstep(0.1, 0.55, cell.b);
	vec3 base = pow(COLOR.rgb, vec3(2.2)); // vertex colours are authored in sRGB
	base = mix(base, base * vec3(0.34, 0.40, 0.55), wet * (1.0 - cold));
	base = mix(base, vec3(0.70, 0.87, 0.95), ice);
	base = mix(base, vec3(0.96, 0.97, 1.0), snow);
	ALBEDO = base;
	ROUGHNESS = mix(0.95, 0.22, max(wet * 0.8, ice));
	SPECULAR = mix(0.2, 0.6, max(wet, ice));
}
