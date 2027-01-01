shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// P2.2: the live ground grid as a texture, moved out of spikes/look/ground.gdshader.
// R = wet / wet_max, G = (temp - temp_min) / (temp_max - temp_min),
// B = snow / snow_max and A is 255 (1.0 in 0..1) on a live puddle, 0 otherwise
// (GroundView.LIVE_ALPHA). Every threshold and range is a uniform set by
// GroundView from content/tuning.json's ground block.
uniform sampler2D grid_tex : filter_linear, repeat_disable;
uniform float grid_size = 96.0;
uniform float wet_max;
uniform float temp_min;
uniform float temp_max;
uniform float snow_max;
uniform float damp_wet;
uniform float puddle_wet;
uniform float ice_wet;
uniform float ice_temp;
uniform float snow_cover;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz / grid_size + 0.5;
	vec4 cell = texture(grid_tex, uv);
	// The texture is 8-bit: recover the whole numbers the grid holds, so the
	// state read order below matches the simulation's (DECISIONS 23).
	float wet = floor(cell.r * wet_max + 0.5);
	float temp = floor(mix(temp_min, temp_max, cell.g) + 0.5);
	float snow = floor(cell.b * snow_max + 0.5);
	// State order: snow, then ice, then puddle, then damp, then dry.
	float is_snow = step(snow_cover, snow);
	float is_ice = step(ice_wet, wet) * step(temp, ice_temp);
	float is_puddle = step(puddle_wet, wet) * (1.0 - step(wet, puddle_wet));
	float snow_mask = is_snow;
	float ice_mask = (1.0 - snow_mask) * is_ice;
	float puddle_mask = (1.0 - snow_mask) * (1.0 - ice_mask) * is_puddle;
	float damp_mask = (1.0 - snow_mask) * (1.0 - ice_mask) * (1.0 - puddle_mask) * step(damp_wet, wet);
	// The six states must read by luminance alone: dry is the mesh's vertex
	// colour (mid tone), damp is darker, puddle is darkest, ice is light and
	// snow is lightest. A live puddle is the puddle tone under bright cracks.
	vec3 base = pow(COLOR.rgb, vec3(2.2)); // vertex colours are authored in sRGB
	vec3 color = mix(base, base * vec3(0.60, 0.64, 0.72), damp_mask);
	color = mix(color, base * vec3(0.25, 0.30, 0.42), puddle_mask);
	color = mix(color, vec3(0.42, 0.60, 0.74), ice_mask);
	color = mix(color, vec3(0.96, 0.97, 1.0), snow_mask);
	// A is 255 (1.0) on a live puddle and 0 elsewhere; 0.75 sits above the
	// linear filter's midpoint, so the live mask stays inside the cell.
	float live = step(0.75, cell.a);
	vec2 p = world_pos.xz;
	float crack_a = 1.0 - smoothstep(0.0, 0.16, abs(sin(p.x * 1.4 + sin(p.y * 1.3) * 0.9)));
	float crack_b = 1.0 - smoothstep(0.0, 0.16, abs(sin(p.y * 1.5 + sin(p.x * 1.1) * 0.8)));
	float crackle = max(crack_a, crack_b) * live;
	color = mix(color, vec3(0.93, 0.96, 1.0), crackle);
	ALBEDO = color;
	float shine = max(max(puddle_mask, ice_mask), live);
	ROUGHNESS = mix(0.95, 0.22, shine);
	SPECULAR = mix(0.2, 0.6, shine);
}
