class_name GroundStates
extends Node3D
## P2.2: the six ground states side by side on one mid-tone ground plane:
## dry, damp, puddle, ice, snow and a live puddle. tests/scene/test_ground_view.gd
## reads the middle cell of each patch; tools/shot.sh renders the scene to a
## picture for the developer.

const PATCH_SIZE: int = 13
const PATCH_COUNT: int = 6
## Top-left cell of each patch on the 96 by 96 grid, in state order: dry, damp
## and puddle on the top row, ice, snow and live on the bottom row.
const PATCH_ORIGINS: Array[Vector2i] = [
	Vector2i(16, 29), Vector2i(42, 29), Vector2i(68, 29),
	Vector2i(16, 55), Vector2i(42, 55), Vector2i(68, 55),
]
## Mid-tone sRGB vertex colour of the plane: the dry state's tone.
const GROUND_COLOR: Color = Color(0.5, 0.5, 0.5)
const SEED: int = 20270101

var content: Content = null
var grid: GroundGrid = null
var reactions: Reactions = null
var view: GroundView = null
var ground_mesh: MeshInstance3D = null
var camera: Camera3D = null
## The cells the lightning strike made live (the whole live puddle patch).
var live_cells: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	var loaded: ContentLoadResult = ContentLoader.load_all()
	assert(loaded.is_ok(), "ground states content errors: %s" % [loaded.messages()])
	content = loaded.content
	if content == null or content.tuning == null or content.tuning.ground == null:
		return
	grid = _make_grid(content)
	reactions = Reactions.new(content)
	live_cells = _strike_live_puddle()
	ground_mesh = _make_ground_mesh()
	view = GroundView.new()
	view.name = "GroundView"
	add_child(view)
	view.add_child(ground_mesh)
	view.set_ground_mesh(ground_mesh)
	view.configure(content)
	view.set_live_cells(live_cells)
	view.set_grid(grid)
	view.refresh()
	_make_camera()
	_make_lighting()


## The middle cell of one patch: 0 dry, 1 damp, 2 puddle, 3 ice, 4 snow, 5 live.
static func middle_cell(patch: int) -> Vector2i:
	return PATCH_ORIGINS[patch] + Vector2i(PATCH_SIZE / 2, PATCH_SIZE / 2)


static func cell_index(at: Vector2i) -> int:
	return at.y * GroundGrid.SIZE + at.x


static func middle_index(patch: int) -> int:
	return cell_index(middle_cell(patch))


func _make_grid(p_content: Content) -> GroundGrid:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	var made: GroundGrid = GroundGrid.new(p_content, heights, SEED)
	var ground: TuningDef.Ground = p_content.tuning.ground
	# Values well inside each state's band, taken from the content thresholds.
	var damp_wet: int = (ground.damp_wet + ground.puddle_wet) / 2
	var deep_wet: int = (ground.puddle_wet + ground.wet_max) / 2
	var cold_temp: int = (ground.temp_min + ground.ice_temp) / 2
	var deep_snow: int = (ground.snow_cover + ground.snow_max) / 2
	_fill_patch(made, 0, 0, 0, 0)
	_fill_patch(made, 1, damp_wet, 0, 0)
	_fill_patch(made, 2, deep_wet, 0, 0)
	_fill_patch(made, 3, deep_wet, cold_temp, 0)
	_fill_patch(made, 4, 0, 0, deep_snow)
	_fill_patch(made, 5, deep_wet, 0, 0)
	return made


func _fill_patch(made: GroundGrid, patch: int, wet: int, temp: int, snow: int) -> void:
	var origin: Vector2i = PATCH_ORIGINS[patch]
	for y: int in range(origin.y, origin.y + PATCH_SIZE):
		for x: int in range(origin.x, origin.x + PATCH_SIZE):
			var cell: int = cell_index(Vector2i(x, y))
			made.wet[cell] = wet
			made.temp[cell] = temp
			made.snow[cell] = snow


## Lightning strikes the middle of the live patch; every connected puddle cell
## of that patch comes back live and nothing outside it does.
func _strike_live_puddle() -> PackedInt32Array:
	var struck: int = middle_index(5)
	var result: Reactions.Result = reactions.apply(grid, struck, "thunder", 0, 0)
	return result.live_cells


func _make_ground_mesh() -> MeshInstance3D:
	var half: float = float(GroundGrid.SIZE) * 0.5
	var corners: Array[Vector3] = [
		Vector3(-half, 0.0, -half), Vector3(half, 0.0, -half),
		Vector3(half, 0.0, half), Vector3(-half, 0.0, half),
	]
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in order:
		st.set_normal(Vector3.UP)
		st.set_color(GROUND_COLOR)
		st.add_vertex(corners[index])
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "Ground"
	instance.mesh = st.commit()
	return instance


func _make_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 56.0
	add_child(camera)
	camera.look_at_from_position(Vector3(0.5, 44.0, 16.0), Vector3(0.5, 0.0, 0.5), Vector3.UP)
	camera.current = true


func _make_lighting() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c9dade")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d6ee")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-46.0, -38.0, 0.0)
	sun.light_color = Color("fff0d6")
	sun.light_energy = 0.95
	add_child(sun)
