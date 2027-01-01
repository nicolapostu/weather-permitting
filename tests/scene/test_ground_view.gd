extends GutTest
## P2.2: the six ground states scene and GroundView. The view's RGBA8 texture is
## R = wet / wet_max, G = (temp - temp_min) / (temp_max - temp_min),
## B = snow / snow_max, A = 255 (1.0 in 0..1) on a live puddle and 0 elsewhere;
## the ground shader reads it with the content thresholds as uniforms.

const SCENE_PATH: String = "res://tests/scene/ground_states.tscn"
const SHADER_PATH: String = "res://src/game/ground.gdshader"
## Patch names, in the scene's patch order.
const PATCH_NAMES: Array[String] = ["dry", "damp", "puddle", "ice", "snow", "live"]
## The ground state each patch's middle cell must be in ("live" is a puddle).
const PATCH_STATES: Array[String] = ["dry", "damp", "puddle", "ice", "snow", "puddle"]

var _content: Content = null
var _ground: TuningDef.Ground = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content
	_ground = _content.tuning.ground


func _open_scene() -> GroundStates:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	assert_not_null(packed, "the scene loads")
	if packed == null:
		return null
	var states: GroundStates = packed.instantiate() as GroundStates
	assert_not_null(states, "the scene root is GroundStates")
	if states == null:
		return null
	add_child_autofree(states)
	return states


func _expected_bytes(grid: GroundGrid, cell: int, live: int) -> Array[int]:
	var wet: int = grid.wet[cell]
	var temp: int = grid.temp[cell]
	var snow: int = grid.snow[cell]
	return [
		roundi(255.0 * clampf(float(wet) / float(_ground.wet_max), 0.0, 1.0)),
		roundi(255.0 * clampf(float(temp - _ground.temp_min) / float(_ground.temp_max - _ground.temp_min), 0.0, 1.0)),
		roundi(255.0 * clampf(float(snow) / float(_ground.snow_max), 0.0, 1.0)),
		live,
	]


func _state_name(wet: int, temp: int, snow: int) -> String:
	if snow >= _ground.snow_cover:
		return "snow"
	if wet >= _ground.ice_wet and temp <= _ground.ice_temp:
		return "ice"
	if wet > _ground.puddle_wet:
		return "puddle"
	if wet >= _ground.damp_wet:
		return "damp"
	return "dry"


func _bytes_at(bytes: PackedByteArray, cell: int) -> Array[int]:
	var offset: int = cell * 4
	return [bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3]]


func _uniform(material: ShaderMaterial, name: String, want: float) -> void:
	var value: Variant = material.get_shader_parameter(name)
	assert_not_null(value, "uniform %s is set" % name)
	assert_almost_eq(float(value), want, 0.0001, "uniform %s equals content" % name)


func test_one_cell_in_each_patch_carries_the_state_bytes() -> void:
	var states: GroundStates = _open_scene()
	if states == null:
		return
	var image: Image = states.view.grid_image
	assert_eq(image.get_width(), GroundGrid.SIZE, "texture width")
	assert_eq(image.get_height(), GroundGrid.SIZE, "texture height")
	assert_eq(image.get_format(), Image.FORMAT_RGBA8, "texture format is RGBA8")
	var bytes: PackedByteArray = image.get_data()
	var tuples: Array[String] = []
	for patch: int in PATCH_NAMES.size():
		var cell: int = GroundStates.middle_index(patch)
		var at: Vector2i = GroundStates.middle_cell(patch)
		var got: Array[int] = _bytes_at(bytes, cell)
		var live: int = GroundView.LIVE_ALPHA if patch == 5 else 0
		var want: Array[int] = _expected_bytes(states.grid, cell, live)
		var state: String = _state_name(states.grid.wet[cell], states.grid.temp[cell], states.grid.snow[cell])
		assert_eq(state, PATCH_STATES[patch], "%s patch at cell (%d,%d) holds %s" % [PATCH_NAMES[patch], at.x, at.y, state])
		for channel: int in 4:
			assert_eq(got[channel], want[channel], "%s patch byte %d" % [PATCH_NAMES[patch], channel])
		tuples.append("%s (%d,%d,%d,%d)" % [PATCH_NAMES[patch], got[0], got[1], got[2], got[3]])
	print("ground view: middle cells RGBA: %s" % ", ".join(tuples))
	var live_bytes: int = 0
	for offset: int in range(3, bytes.size(), 4):
		if bytes[offset] != 0:
			live_bytes += 1
	assert_eq(live_bytes, states.live_cells.size(), "A is %d on every live cell and nowhere else" % GroundView.LIVE_ALPHA)
	print("ground view: live cells with A = %d: %d of %d" % [GroundView.LIVE_ALPHA, live_bytes, GroundGrid.CELL_COUNT])


func test_changing_the_grid_and_refreshing_changes_the_bytes() -> void:
	var states: GroundStates = _open_scene()
	if states == null:
		return
	var before_bytes: PackedByteArray = states.view.grid_image.get_data()
	var before: Array[String] = []
	for patch: int in PATCH_NAMES.size():
		var cell: int = GroundStates.middle_index(patch)
		var old: Array[int] = _bytes_at(before_bytes, cell)
		before.append("%d,%d,%d,%d" % [old[0], old[1], old[2], old[3]])
	for patch: int in PATCH_NAMES.size():
		var cell: int = GroundStates.middle_index(patch)
		states.grid.wet[cell] = _ground.wet_max if patch % 2 == 0 else 0
		states.grid.temp[cell] = 0 if patch % 2 == 0 else _ground.temp_min
		states.grid.snow[cell] = _ground.snow_max if patch == 4 else 0
	states.view.refresh()
	var after_bytes: PackedByteArray = states.view.grid_image.get_data()
	var changes: Array[String] = []
	for patch: int in PATCH_NAMES.size():
		var cell: int = GroundStates.middle_index(patch)
		# The changed live cell is dry now, not a puddle, so its A byte is 0.
		var got: Array[int] = _bytes_at(after_bytes, cell)
		var want: Array[int] = _expected_bytes(states.grid, cell, 0)
		var changed: String = "%d,%d,%d,%d" % [got[0], got[1], got[2], got[3]]
		assert_ne(changed, before[patch], "%s patch bytes changed after the grid changed" % PATCH_NAMES[patch])
		for channel: int in 4:
			assert_eq(got[channel], want[channel], "%s patch refreshed byte %d" % [PATCH_NAMES[patch], channel])
		changes.append("%s %s -> %s" % [PATCH_NAMES[patch], before[patch], changed])
	print("ground view: after changing the grid: %s" % "; ".join(changes))


func test_sixty_physics_ticks_make_five_refreshes() -> void:
	var states: GroundStates = _open_scene()
	if states == null:
		return
	states.view.set_grid(states.grid)
	var before: int = states.view.refresh_count
	await wait_physics_frames(60)
	var made: int = states.view.refresh_count - before
	print("ground view: 60 physics ticks at %d Hz with step_hz %d made %d refreshes" % [Engine.physics_ticks_per_second, _ground.step_hz, made])
	assert_eq(Engine.physics_ticks_per_second, 60, "physics runs at 60 Hz")
	assert_eq(made, 5, "60 physics ticks make 5 refreshes at ground.step_hz 5")


func test_live_alpha_passes_the_shaders_step_threshold() -> void:
	var source: String = FileAccess.get_file_as_string(SHADER_PATH)
	var pattern: RegEx = RegEx.create_from_string("step\\(([0-9.]+), cell\\.a\\)")
	var found: RegExMatch = pattern.search(source)
	assert_not_null(found, "the shader has step(<n>, cell.a)")
	if found == null:
		return
	var threshold: float = found.get_string(1).to_float()
	var states: GroundStates = _open_scene()
	if states == null:
		return
	var bytes: PackedByteArray = states.view.grid_image.get_data()
	var live_cell: int = GroundStates.middle_index(5)
	var puddle_cell: int = GroundStates.middle_index(2)
	var live_byte: int = bytes[live_cell * 4 + 3]
	var puddle_byte: int = bytes[puddle_cell * 4 + 3]
	var live_alpha: float = float(live_byte) / 255.0
	var puddle_alpha: float = float(puddle_byte) / 255.0
	print("ground view: shader step threshold %s; live alpha %.4f (byte %d), plain puddle alpha %.4f (byte %d)" % [str(threshold), live_alpha, live_byte, puddle_alpha, puddle_byte])
	assert_gt(live_alpha, threshold, "a live cell's alpha (byte / 255) passes step(n, cell.a)")
	assert_eq(puddle_byte, 0, "a plain puddle has alpha byte 0")
	assert_true(puddle_alpha <= threshold, "a non-live cell's alpha does not pass step(n, cell.a)")


func test_ground_material_shader_and_uniforms_come_from_content() -> void:
	var states: GroundStates = _open_scene()
	if states == null:
		return
	assert_not_null(states.ground_mesh, "the scene has a ground mesh")
	if states.ground_mesh == null:
		return
	var material: ShaderMaterial = states.ground_mesh.material_override as ShaderMaterial
	assert_not_null(material, "GroundView applied a ShaderMaterial to the ground mesh")
	if material == null:
		return
	assert_eq(material, states.view.ground_material, "the mesh carries the view's material")
	assert_not_null(material.shader, "the material has a shader")
	if material.shader == null:
		return
	assert_eq(material.shader.resource_path, SHADER_PATH, "the shader is src/game/ground.gdshader")
	_uniform(material, "grid_size", float(GroundGrid.SIZE))
	_uniform(material, "wet_max", float(_ground.wet_max))
	_uniform(material, "temp_min", float(_ground.temp_min))
	_uniform(material, "temp_max", float(_ground.temp_max))
	_uniform(material, "snow_max", float(_ground.snow_max))
	_uniform(material, "damp_wet", float(_ground.damp_wet))
	_uniform(material, "puddle_wet", float(_ground.puddle_wet))
	_uniform(material, "ice_wet", float(_ground.ice_wet))
	_uniform(material, "ice_temp", float(_ground.ice_temp))
	_uniform(material, "snow_cover", float(_ground.snow_cover))
	print("ground view: material shader %s, uniforms wet_max %s temp_min %s temp_max %s snow_max %s damp_wet %s puddle_wet %s ice_wet %s ice_temp %s snow_cover %s" % [
		material.shader.resource_path,
		str(material.get_shader_parameter("wet_max")),
		str(material.get_shader_parameter("temp_min")),
		str(material.get_shader_parameter("temp_max")),
		str(material.get_shader_parameter("snow_max")),
		str(material.get_shader_parameter("damp_wet")),
		str(material.get_shader_parameter("puddle_wet")),
		str(material.get_shader_parameter("ice_wet")),
		str(material.get_shader_parameter("ice_temp")),
		str(material.get_shader_parameter("snow_cover")),
	])
