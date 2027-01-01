class_name GroundView
extends Node3D
## P2.2: shows a GroundGrid on the ground. Owns one 96 by 96 RGBA8 ImageTexture
## read by src/game/ground.gdshader: R = wet / wet_max, G = (temp - temp_min) /
## (temp_max - temp_min), B = snow / snow_max, each clamped to 0..1, and A is
## the byte LIVE_ALPHA (255, which is 1.0 in 0..1) while the cell is a live
## puddle and 0 otherwise, so it clears the shader's live threshold. While a
## grid is set it refreshes itself at ground.step_hz, counted in whole physics
## ticks so the count is exact. The material is applied to the ground mesh it is given: a
## child named Ground or a mesh passed to set_ground_mesh().

const SHADER_PATH: String = "res://src/game/ground.gdshader"
## The A byte of a live puddle: 255, or 1.0 in 0..1. The shader's live mask is
## step(0.75, cell.a), so the byte has to be the full range, not 1. 0 elsewhere.
const LIVE_ALPHA: int = 255

## The 96 by 96 RGBA8 image refresh() fills; read its bytes from a test.
var grid_image: Image = null
## The texture the shader reads, made from grid_image and updated with it.
var grid_texture: ImageTexture = null
## The ShaderMaterial applied to the ground mesh; its uniforms come from content.
var ground_material: ShaderMaterial = null
## How many times refresh() has copied the grid into the texture, manual and
## automatic alike.
var refresh_count: int = 0

var _ground: TuningDef.Ground = null
var _grid: GroundGrid = null
var _mesh: MeshInstance3D = null
var _bytes: PackedByteArray = PackedByteArray()
var _live: PackedByteArray = PackedByteArray()
var _ticks_per_refresh: int = 0
var _ticks_since_refresh: int = 0


func _init() -> void:
	_bytes.resize(GroundGrid.CELL_COUNT * 4)
	_live.resize(GroundGrid.CELL_COUNT)
	grid_image = Image.create_empty(GroundGrid.SIZE, GroundGrid.SIZE, false, Image.FORMAT_RGBA8)
	grid_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	grid_texture = ImageTexture.create_from_image(grid_image)


func _ready() -> void:
	_ensure_material()
	_apply_material()


## Reads the ground keys from content, sets the shader uniforms and the refresh
## rate. Call before set_grid() or refresh().
func configure(content: Content) -> void:
	assert(content != null and content.tuning != null and content.tuning.ground != null, "GroundView needs the ground tuning from Content")
	if content == null or content.tuning == null or content.tuning.ground == null:
		return
	_ground = content.tuning.ground
	_ensure_material()
	ground_material.set_shader_parameter("grid_tex", grid_texture)
	ground_material.set_shader_parameter("grid_size", float(GroundGrid.SIZE))
	ground_material.set_shader_parameter("wet_max", float(_ground.wet_max))
	ground_material.set_shader_parameter("temp_min", float(_ground.temp_min))
	ground_material.set_shader_parameter("temp_max", float(_ground.temp_max))
	ground_material.set_shader_parameter("snow_max", float(_ground.snow_max))
	ground_material.set_shader_parameter("damp_wet", float(_ground.damp_wet))
	ground_material.set_shader_parameter("puddle_wet", float(_ground.puddle_wet))
	ground_material.set_shader_parameter("ice_wet", float(_ground.ice_wet))
	ground_material.set_shader_parameter("ice_temp", float(_ground.ice_temp))
	ground_material.set_shader_parameter("snow_cover", float(_ground.snow_cover))
	_ticks_per_refresh = maxi(1, roundi(float(Engine.physics_ticks_per_second) / float(_ground.step_hz)))
	_ticks_since_refresh = 0
	_apply_material()


## The grid to show, or null to stop refreshing. Resets the physics-tick count
## only; refresh_count keeps counting.
func set_grid(grid: GroundGrid) -> void:
	_grid = grid
	_ticks_since_refresh = 0


## The cells to draw as live puddles (A byte LIVE_ALPHA, 255 = 1.0): take them
## from Reactions (is_live() or a thunder Result.live_cells). Replaces any
## earlier set. A byte is LIVE_ALPHA only while a marked cell is still a puddle
## in the grid.
func set_live_cells(cells: PackedInt32Array) -> void:
	_live.fill(0)
	for cell: int in cells:
		if cell >= 0 and cell < GroundGrid.CELL_COUNT:
			_live[cell] = 1


## Copies the grid into the image and the texture. Callable directly from a
## test; also called by the physics step at ground.step_hz while a grid is set.
func refresh() -> void:
	if _grid == null or _ground == null:
		return
	refresh_count += 1
	var wet_max: float = float(_ground.wet_max)
	var temp_min: int = _ground.temp_min
	var temp_span: float = float(_ground.temp_max - _ground.temp_min)
	var snow_max: float = float(_ground.snow_max)
	var puddle_wet: int = _ground.puddle_wet
	var ice_wet: int = _ground.ice_wet
	var ice_temp: int = _ground.ice_temp
	var snow_cover: int = _ground.snow_cover
	for i: int in GroundGrid.CELL_COUNT:
		var offset: int = i * 4
		var wet: int = _grid.wet[i]
		var temp: int = _grid.temp[i]
		var snow: int = _grid.snow[i]
		# Ground state order snow, ice, puddle: live only on a puddle cell.
		var puddle: bool = snow < snow_cover and not (wet >= ice_wet and temp <= ice_temp) and wet > puddle_wet
		_bytes[offset] = roundi(255.0 * clampf(float(wet) / wet_max, 0.0, 1.0))
		_bytes[offset + 1] = roundi(255.0 * clampf(float(temp - temp_min) / temp_span, 0.0, 1.0))
		_bytes[offset + 2] = roundi(255.0 * clampf(float(snow) / snow_max, 0.0, 1.0))
		_bytes[offset + 3] = LIVE_ALPHA if _live[i] != 0 and puddle else 0
	grid_image = Image.create_from_data(GroundGrid.SIZE, GroundGrid.SIZE, false, Image.FORMAT_RGBA8, _bytes)
	grid_texture.update(grid_image)


## Applies the ground material to this mesh, and keeps it for later configure().
func set_ground_mesh(mesh: MeshInstance3D) -> void:
	_mesh = mesh
	_ensure_material()
	_apply_material()


func _physics_process(_delta: float) -> void:
	if _grid == null or _ground == null or _ticks_per_refresh <= 0:
		return
	_ticks_since_refresh += 1
	if _ticks_since_refresh >= _ticks_per_refresh:
		_ticks_since_refresh = 0
		refresh()


func _ensure_material() -> void:
	if ground_material != null:
		return
	ground_material = ShaderMaterial.new()
	ground_material.shader = load(SHADER_PATH) as Shader


func _apply_material() -> void:
	if ground_material == null:
		return
	var mesh: MeshInstance3D = _mesh
	if mesh == null:
		mesh = get_node_or_null("Ground") as MeshInstance3D
	if mesh == null:
		return
	mesh.material_override = ground_material
