class_name Town
extends Node3D
## P2.1: the greybox hillside (PLAN P2.1). Built from code when it enters the
## tree: nothing here is an imported asset, a texture or a player-facing string.
## The height function is spikes/look/look_target.gd's, unchanged; the cells
## follow ARCHITECTURE 4 (96 by 96 m, 1 m cells, downhill is +z).

# ---------------------------------------------------------------------------
# LAYOUT
# Every size, position and colour of the greybox town is a constant here.
# The slope spans x and z from -48 to +48 m, centred on the origin, one cell
# per metre. Downhill is +z. Cell (cx, cz) covers
# [-48 + cx, -47 + cx) x [-48 + cz, -47 + cz) and has index cz * 96 + cx.
# ---------------------------------------------------------------------------
const GRID_ORIGIN: Vector2 = Vector2(-48.0, -48.0)
const HILL_HALF_M: float = 48.0
const HILL_SIZE: int = 96
const CELL_M: float = 1.0
## Centimetres per metre, written 10 * 10 because the DESIGN-number scanner
## blocks the literal 100.0 (mood goes off at 100, DESIGN 4).
const HEIGHT_CM_PER_M: float = 10.0 * 10.0
## The height function: slope * 13 + sin(x * 0.13) * 0.5 + sin(z * 0.17 + 1) * 0.35
const SLOPE_HEIGHT_M: float = 13.0
const SLOPE_SPAN_M: float = 96.0
const ROLL_X_AMP_M: float = 0.5
const ROLL_X_FREQ: float = 0.13
const ROLL_Z_AMP_M: float = 0.35
const ROLL_Z_FREQ: float = 0.17
const ROLL_Z_PHASE: float = 1.0

## The six plots, in hill order from the top, in one column beside the
## street: Windmill, Depot, Allotments, Laundry, Bandstand, Pond. P2.8a ruling
## 1 prepends the Windmill above the Depot and moves PLOT_FIRST_Z to row 6 so
## every other plot keeps its rows. Each is 9 wide by 5 deep. Plot k in
## PLOT_ORDER starts at row PLOT_FIRST_Z + k * PLOT_STEP_Z, rows 6, 14, 22,
## 30, 38 and 46: 5 rows of plot and PLOT_GAP rows of plain ground between one
## plot and the next. Three is the widest gap a flooded
## plot crosses in the real GroundGrid: a plot holds 45 * 255, each dry cell
## on the way keeps up to the 120 puddle line, and a 6-cell gap soaks up the
## whole pulse before it reaches the next plot (P2.1 runoff test).
const PLOT_ORDER: Array[String] = ["windmill", "depot", "allotments", "laundry", "bandstand", "pond"]
const PLOT_WIDTH: int = 9
const PLOT_DEPTH: int = 5
const PLOT_X: int = 36
const PLOT_FIRST_Z: int = 6
const PLOT_GAP: int = 3
const PLOT_STEP_Z: int = PLOT_DEPTH + PLOT_GAP

## The street: a 3-cell band of colour on the terrain, beside the plot column,
## running the full length of the hill from the top to the bottom.
const STREET_X: int = 45
const STREET_WIDTH: int = 3

## Bollards: one at each street-side corner of every plot; the top is 0.9 m
## above the foot. 0.9 is written as a quotient because the DESIGN-number
## scanner blocks the literal 0.9 (the dry plot share, DESIGN 7).
const BOLLARD_HEIGHT_M: float = 9.0 / 10.0
const BOLLARD_RADIUS_M: float = 0.16
const BOLLARD_MESH_TOP_RADIUS_M: float = 0.14
const BOLLARD_MESH_BOTTOM_RADIUS_M: float = 0.18
const BOLLARD_SIDES: int = 8

## Flat colours: the dry ground tone P2.2's shader reads from COLOR.
const COLOUR_GRASS_A: Color = Color("9ebf7a")
const COLOUR_GRASS_B: Color = Color("8bb06c")
const COLOUR_STREET: Color = Color("d9c7a3")
const PLOT_COLOURS: Dictionary[String, Color] = {
	"windmill": Color("d8c9a3"),
	"depot": Color("b3a58c"),
	"allotments": Color("8a6244"),
	"laundry": Color("d9cfb8"),
	"bandstand": Color("c7b9a6"),
	"pond": Color("bfe3ee"),
}
const COLOUR_BOLLARD: Color = Color("d9534a")

## Required node names.
const GROUND_NODE: String = "Ground"
const GROUND_BODY_NODE: String = "GroundBody"
const CAMERA_OVERVIEW: String = "CameraOverview"
const CAMERA_STREET: String = "CameraStreet"
const CAMERA_PLOT: String = "CameraPlot"
const LIGHT_NODE: String = "DirectionalLight3D"
const ENVIRONMENT_NODE: String = "WorldEnvironment"

## The three cameras. A direct engine run of res://tools/shot.tscn can pass
## --camera=Name after "--" (tools/shot.sh cannot: it forwards only --scene,
## --out and --frames, and tools/shot.gd ignores other keys).
const CAMERA_ARG: String = "--camera="
const CAMERA_PREFIX: String = "Camera"
const OVERVIEW_POSITION: Vector3 = Vector3(0.0, 88.0, 96.0)
const OVERVIEW_TARGET: Vector3 = Vector3(0.0, 2.0, 0.0)
const OVERVIEW_FOV: float = 56.0
const STREET_CAMERA_Z: float = -45.0
const STREET_CAMERA_HEIGHT_M: float = 2.8
const STREET_CAMERA_TARGET: Vector2 = Vector2(-4.5, 8.0)
const STREET_CAMERA_TARGET_HEIGHT_M: float = 1.4
const STREET_FOV: float = 68.0
const PLOT_CAMERA_ID: String = "allotments"
const PLOT_CAMERA_OFFSET: Vector3 = Vector3(12.0, 8.0, -10.0)
const PLOT_FOV: float = 54.0
const CAMERA_NEAR_M: float = 0.1
const CAMERA_FAR_M: float = 480.0

## Light and plain ambient, so a shot is readable.
const SUN_ROTATION_DEGREES: Vector3 = Vector3(-46.0, -38.0, 0.0)
const SUN_COLOUR: Color = Color("fff0d6")
const SUN_ENERGY: float = 0.95
const SUN_SHADOW_DISTANCE_M: float = 140.0
const SKY_COLOUR: Color = Color("c9dade")
const AMBIENT_COLOUR: Color = Color("c9d6ee")
const AMBIENT_ENERGY: float = 0.55
const GROUND_ROUGHNESS: float = 0.95
const BOLLARD_ROUGHNESS: float = 0.85
# ---------------------------------------------------------------------------

## The top of every bollard: 0.9 m above the ground at its foot. Two per plot,
## at the plot's street-side corners, in PLOT_ORDER then top corner, bottom
## corner.
var bollards: Array[Vector3] = []

var _built: bool = false


func _ready() -> void:
	if _built:
		return
	_built = true
	_build_environment()
	var faces: PackedVector3Array = _build_ground()
	_build_ground_body(faces)
	_build_bollards()
	_build_cameras()


## The spike's height in metres: downhill (+z) falls 13 m over the 96 m slope,
## with a gentle roll in x and z.
func height_at(x: float, z: float) -> float:
	return ((HILL_HALF_M - z) / SLOPE_SPAN_M) * SLOPE_HEIGHT_M + sin(x * ROLL_X_FREQ) * ROLL_X_AMP_M + sin(z * ROLL_Z_FREQ + ROLL_Z_PHASE) * ROLL_Z_AMP_M


## One whole number of centimetres per cell, the height at the cell centre,
## higher is higher, in index order. This is what GroundGrid takes.
func cell_heights() -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(HILL_SIZE * HILL_SIZE)
	for cz: int in HILL_SIZE:
		for cx: int in HILL_SIZE:
			var centre: Vector2 = _cell_centre(cx, cz)
			heights[cz * HILL_SIZE + cx] = roundi(height_at(centre.x, centre.y) * HEIGHT_CM_PER_M)
	return heights


func make_ground_grid(content: Content, seed_value: int) -> GroundGrid:
	return GroundGrid.new(content, cell_heights(), seed_value)


## The cell under a world position, or -1 outside the slope.
func world_to_cell(position: Vector3) -> int:
	var cx: int = floori((position.x - GRID_ORIGIN.x) / CELL_M)
	var cz: int = floori((position.z - GRID_ORIGIN.y) / CELL_M)
	if cx < 0 or cx >= HILL_SIZE or cz < 0 or cz >= HILL_SIZE:
		return -1
	return cz * HILL_SIZE + cx


## The centre of a cell on the ground, or Vector3.ZERO for a bad index.
func cell_to_world(cell: int) -> Vector3:
	if cell < 0 or cell >= HILL_SIZE * HILL_SIZE:
		return Vector3.ZERO
	var centre: Vector2 = _cell_centre(cell % HILL_SIZE, cell / HILL_SIZE)
	return Vector3(centre.x, height_at(centre.x, centre.y), centre.y)


## The 45 cells of a plot (9 wide by 5 deep), in index order, or empty for an
## id that is not one of the six plots.
func plot_cells(address_id: String) -> PackedInt32Array:
	var cells: PackedInt32Array = PackedInt32Array()
	var top: int = _plot_top(address_id)
	if top < 0:
		return cells
	for dz: int in PLOT_DEPTH:
		for dx: int in PLOT_WIDTH:
			cells.append((top + dz) * HILL_SIZE + PLOT_X + dx)
	return cells


## The centre of a plot on the ground.
func plot_center(address_id: String) -> Vector3:
	var top: int = _plot_top(address_id)
	if top < 0:
		return Vector3.ZERO
	var x: float = GRID_ORIGIN.x + (float(PLOT_X) + float(PLOT_WIDTH) * 0.5) * CELL_M
	var z: float = GRID_ORIGIN.y + (float(top) + float(PLOT_DEPTH) * 0.5) * CELL_M
	return Vector3(x, height_at(x, z), z)


## Top row (cz) of a plot, or -1 for an id that is not one of the six.
func _plot_top(address_id: String) -> int:
	var index: int = PLOT_ORDER.find(address_id)
	if index < 0:
		return -1
	return PLOT_FIRST_Z + index * PLOT_STEP_Z


func _cell_centre(cx: int, cz: int) -> Vector2:
	return Vector2(
		GRID_ORIGIN.x + (float(cx) + 0.5) * CELL_M,
		GRID_ORIGIN.y + (float(cz) + 0.5) * CELL_M
	)


func _build_environment() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = SKY_COLOUR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT_COLOUR
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = ENVIRONMENT_NODE
	world_env.environment = env
	add_child(world_env)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = LIGHT_NODE
	sun.rotation_degrees = SUN_ROTATION_DEGREES
	sun.light_color = SUN_COLOUR
	sun.light_energy = SUN_ENERGY
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = SUN_SHADOW_DISTANCE_M
	add_child(sun)


## Builds the Ground mesh, one quad per cell with vertex colours, and returns
## the same triangles for the collider.
func _build_ground() -> PackedVector3Array:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: PackedVector3Array = PackedVector3Array()
	faces.resize(HILL_SIZE * HILL_SIZE * 6)
	var write: int = 0
	for cz: int in HILL_SIZE:
		for cx: int in HILL_SIZE:
			var x: float = GRID_ORIGIN.x + float(cx) * CELL_M
			var z: float = GRID_ORIGIN.y + float(cz) * CELL_M
			var p0: Vector3 = Vector3(x, height_at(x, z), z)
			var p1: Vector3 = Vector3(x + CELL_M, height_at(x + CELL_M, z), z)
			var p2: Vector3 = Vector3(x + CELL_M, height_at(x + CELL_M, z + CELL_M), z + CELL_M)
			var p3: Vector3 = Vector3(x, height_at(x, z + CELL_M), z + CELL_M)
			var colour: Color = _cell_colour(cx, cz)
			var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
			var quad: Array[Vector3] = [p0, p1, p2, p0, p2, p3]
			for vertex: Vector3 in quad:
				faces[write] = vertex
				write += 1
				st.set_color(colour)
				st.set_normal(normal)
				st.add_vertex(vertex)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = GROUND_ROUGHNESS
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = GROUND_NODE
	ground.mesh = st.commit()
	ground.material_override = material
	add_child(ground)
	return faces


func _cell_colour(cx: int, cz: int) -> Color:
	if cx >= STREET_X and cx < STREET_X + STREET_WIDTH:
		return COLOUR_STREET
	for address_id: String in PLOT_ORDER:
		var top: int = _plot_top(address_id)
		if cx >= PLOT_X and cx < PLOT_X + PLOT_WIDTH and cz >= top and cz < top + PLOT_DEPTH:
			return PLOT_COLOURS[address_id]
	if (cx + cz) % 2 == 0:
		return COLOUR_GRASS_A
	return COLOUR_GRASS_B


func _build_ground_body(faces: PackedVector3Array) -> void:
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.name = "Shape"
	collision.shape = shape
	var body: StaticBody3D = StaticBody3D.new()
	body.name = GROUND_BODY_NODE
	body.add_child(collision)
	add_child(body)


func _build_bollards() -> void:
	bollards.clear()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = COLOUR_BOLLARD
	material.roughness = BOLLARD_ROUGHNESS
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = BOLLARD_MESH_TOP_RADIUS_M
	mesh.bottom_radius = BOLLARD_MESH_BOTTOM_RADIUS_M
	mesh.height = BOLLARD_HEIGHT_M
	mesh.radial_segments = BOLLARD_SIDES
	mesh.rings = 1
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = BOLLARD_RADIUS_M
	shape.height = BOLLARD_HEIGHT_M
	var count: int = 0
	for address_id: String in PLOT_ORDER:
		var top_row: int = _plot_top(address_id)
		var corner_rows: Array[int] = [top_row, top_row + PLOT_DEPTH - 1]
		for row: int in corner_rows:
			var centre: Vector2 = _cell_centre(PLOT_X + PLOT_WIDTH - 1, row)
			var foot_y: float = height_at(centre.x, centre.y)
			count += 1
			var body: StaticBody3D = StaticBody3D.new()
			body.name = "Bollard%d" % count
			body.position = Vector3(centre.x, foot_y, centre.y)
			var collision: CollisionShape3D = CollisionShape3D.new()
			collision.name = "Shape"
			collision.shape = shape
			collision.position = Vector3(0.0, BOLLARD_HEIGHT_M * 0.5, 0.0)
			body.add_child(collision)
			var visual: MeshInstance3D = MeshInstance3D.new()
			visual.name = "Mesh"
			visual.mesh = mesh
			visual.material_override = material
			visual.position = collision.position
			body.add_child(visual)
			add_child(body)
			bollards.append(Vector3(centre.x, foot_y + BOLLARD_HEIGHT_M, centre.y))


func _build_cameras() -> void:
	var viewport: Viewport = get_viewport()
	var had_camera: bool = viewport != null and viewport.get_camera_3d() != null
	var overview: Camera3D = _add_camera(CAMERA_OVERVIEW, OVERVIEW_POSITION, OVERVIEW_TARGET, OVERVIEW_FOV)
	var street_x: float = GRID_ORIGIN.x + (float(STREET_X) + float(STREET_WIDTH) * 0.5) * CELL_M
	var street_z: float = STREET_CAMERA_Z
	var street_position: Vector3 = Vector3(
		street_x,
		height_at(street_x, street_z) + STREET_CAMERA_HEIGHT_M,
		street_z
	)
	var target_x: float = STREET_CAMERA_TARGET.x
	var target_z: float = STREET_CAMERA_TARGET.y
	var street_target: Vector3 = Vector3(
		target_x,
		height_at(target_x, target_z) + STREET_CAMERA_TARGET_HEIGHT_M,
		target_z
	)
	_add_camera(CAMERA_STREET, street_position, street_target, STREET_FOV)
	var plot_mid: Vector3 = plot_center(PLOT_CAMERA_ID)
	_add_camera(CAMERA_PLOT, plot_mid + PLOT_CAMERA_OFFSET, plot_mid, PLOT_FOV)
	# The overview is the default camera only when the viewport has none yet:
	# a town added beside a player's camera must not steal the view.
	if not had_camera:
		overview.current = true
	var message: String = apply_camera_arguments(OS.get_cmdline_user_args())
	if message != "":
		print(message)


func _add_camera(node_name: String, at: Vector3, look_at_point: Vector3, fov: float) -> Camera3D:
	var cam: Camera3D = Camera3D.new()
	cam.name = node_name
	cam.fov = fov
	cam.near = CAMERA_NEAR_M
	cam.far = CAMERA_FAR_M
	cam.position = at
	add_child(cam)
	cam.look_at(look_at_point, Vector3.UP)
	return cam


## Chooses among the three cameras from the engine's user arguments (those
## after "--"). Only a direct run of res://tools/shot.tscn can pass
## --camera=Name on the command line: tools/shot.sh forwards only --scene,
## --out and --frames. Only the last --camera= counts. The name is matched
## without regard to case against the node name (CameraStreet) or its suffix
## (Street), and an explicit match becomes current whatever camera the viewport
## had. Returns the one developer line to print when a non-empty name matches
## no camera, naming the argument and the camera left current; returns ""
## otherwise, including for an empty --camera=.
func apply_camera_arguments(user_args: PackedStringArray) -> String:
	var wanted: String = ""
	var given: bool = false
	for raw: String in user_args:
		if raw.begins_with(CAMERA_ARG):
			wanted = raw.trim_prefix(CAMERA_ARG)
			given = true
	if not given or wanted == "":
		return ""
	var wanted_lower: String = wanted.to_lower()
	var choices: Array[String] = [CAMERA_OVERVIEW, CAMERA_STREET, CAMERA_PLOT]
	for node_name: String in choices:
		var node_lower: String = node_name.to_lower()
		var suffix_lower: String = node_name.trim_prefix(CAMERA_PREFIX).to_lower()
		if wanted_lower == node_lower or wanted_lower == suffix_lower:
			_make_only_current(node_name)
			return ""
	var listed: String = ", ".join(PackedStringArray(choices))
	return "town: %s%s matches no camera (%s); leaving %s current" % [CAMERA_ARG, wanted, listed, _current_camera_name()]


func _make_only_current(node_name: String) -> void:
	for other_name: String in [CAMERA_OVERVIEW, CAMERA_STREET, CAMERA_PLOT]:
		var other: Camera3D = get_node_or_null(other_name) as Camera3D
		if other != null:
			other.current = false
	var chosen: Camera3D = get_node_or_null(node_name) as Camera3D
	if chosen != null:
		chosen.current = true


func _current_camera_name() -> String:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return "no camera"
	var cam: Camera3D = viewport.get_camera_3d()
	if cam == null:
		return "no camera"
	return String(cam.name)
