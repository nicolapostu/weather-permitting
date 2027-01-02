extends GutTest
## P2.1: the greybox hillside. The collider matches height_at at 50 seeded
## points, grid down follows the real slope, runoff crosses the gaps between
## plots in the real GroundGrid, world_to_cell and cell_to_world round-trip,
## and every bollard stands 0.9 m above the ground at a plot's street-side
## corner. The cameras are built here for the parent to photograph.

const TOWN_SCENE: String = "res://src/game/town.tscn"
const CAMERA_PROBE: String = "res://tests/scene/fixtures/town_camera_probe.gd"
const SEED: int = 20270101
const HEIGHT_TOLERANCE_M: float = 0.02
const COLLIDER_POINTS: int = 50
const MAP_POINTS: int = 200
const HALF_CELL_M: float = 0.5
const RUNOFF_SECONDS: int = 60
const RUNOFF_UPPER: Array[String] = ["depot", "allotments", "laundry"]
const RUNOFF_LOWER: Array[String] = ["allotments", "laundry", "bandstand"]
const BOLLARD_HEIGHT_M: float = 0.9
const PLOT_CELL_COUNT: int = 45
## P2.8a: six plots (the Windmill preppended above the Depot), two bollards each.
const PLOT_COUNT: int = 6
const BOLLARD_COUNT: int = 12
const COLOUR_SAMPLE_STRIDE: int = 397

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	assert_not_null(_content.tuning.ground)


## A Town that is only used for its pure functions: never enters the tree.
func _town_script() -> Town:
	var town: Town = Town.new()
	autofree(town)
	return town


## The real scene, entered in the tree and ready to be asked physics questions.
func _town_scene() -> Town:
	var packed: PackedScene = load(TOWN_SCENE) as PackedScene
	assert_not_null(packed, "town scene loads")
	var town: Town = packed.instantiate() as Town
	assert_not_null(town, "town scene has the Town script")
	add_child_autofree(town)
	await get_tree().physics_frame
	await get_tree().physics_frame
	return town


func test_collider_matches_height_at_at_50_points() -> void:
	var town: Town = await _town_scene()
	var body: StaticBody3D = town.get_node_or_null("GroundBody") as StaticBody3D
	assert_not_null(body, "GroundBody is a StaticBody3D")
	var space: PhysicsDirectSpaceState3D = town.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	for child: Node in town.get_children():
		if child is StaticBody3D and child != body:
			var other_body: StaticBody3D = child as StaticBody3D
			exclude.append(other_body.get_rid())
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var max_error: float = 0.0
	var worst: Vector3 = Vector3.ZERO
	var misses: int = 0
	for i: int in COLLIDER_POINTS:
		var x: float = rng.randf_range(-47.9, 47.9)
		var z: float = rng.randf_range(-47.9, 47.9)
		var expected: float = town.height_at(x, z)
		var from: Vector3 = Vector3(x, expected + 5.0, z)
		var to: Vector3 = Vector3(x, expected - 5.0, z)
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = exclude
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			misses += 1
			continue
		var hit_position: Vector3 = hit["position"]
		if hit["collider"] != body:
			misses += 1
			continue
		var error: float = absf(hit_position.y - expected)
		if error > max_error:
			max_error = error
			worst = Vector3(x, expected, z)
		assert_lte(error, HEIGHT_TOLERANCE_M, "point %d at (%.3f, %.3f): collider %.4f, height_at %.4f" % [i, x, z, hit_position.y, expected])
	assert_eq(misses, 0, "all %d rays hit GroundBody" % COLLIDER_POINTS)
	print("town: collider vs height_at at %d points, largest error %.3f cm at (%.2f, %.2f)" % [COLLIDER_POINTS, max_error * 100.0, worst.x, worst.z])


func test_down_follows_the_real_slope() -> void:
	var town: Town = _town_script()
	var grid: GroundGrid = town.make_ground_grid(_content, SEED)
	var offsets: Array[Vector2i] = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]
	var checked: int = 0
	var with_lower: int = 0
	var wrong: int = 0
	for cz: int in GroundGrid.SIZE:
		for cx: int in GroundGrid.SIZE:
			var cell: int = cz * GroundGrid.SIZE + cx
			var centre: Vector2 = _centre(cx, cz)
			var h: float = town.height_at(centre.x, centre.y)
			var best: int = -1
			var best_h: float = h
			for offset: Vector2i in offsets:
				var nx: int = cx + offset.x
				var nz: int = cz + offset.y
				if nx < 0 or nx >= GroundGrid.SIZE or nz < 0 or nz >= GroundGrid.SIZE:
					continue
				var neighbour: int = nz * GroundGrid.SIZE + nx
				var neighbour_centre: Vector2 = _centre(nx, nz)
				var nh: float = town.height_at(neighbour_centre.x, neighbour_centre.y)
				if nh < best_h or (nh == best_h and best >= 0 and neighbour < best):
					best_h = nh
					best = neighbour
			if best < 0:
				continue
			with_lower += 1
			if best_h < h - HEIGHT_TOLERANCE_M:
				checked += 1
				if grid.down[cell] != best:
					wrong += 1
					if wrong <= 5:
						print("town: down mismatch at cell %d: grid %d, expected %d" % [cell, grid.down[cell], best])
	print("town: down checked on %d cells whose lowest neighbour is more than 2 cm lower; %d of 9216 cells have a lower neighbour; %d wrong" % [checked, with_lower, wrong])
	assert_eq(wrong, 0, "grid.down is the lowest side neighbour wherever one is more than 2 cm lower")
	assert_gt(checked, 9000, "most of the slope is checked")
	assert_gt(with_lower, 9000, "most of the slope has a lower neighbour")


func _centre(cx: int, cz: int) -> Vector2:
	return Vector2(-48.0 + float(cx) + 0.5, -48.0 + float(cz) + 0.5)


func test_runoff_crosses_each_gap_to_the_next_plot() -> void:
	var town: Town = _town_script()
	var ground: TuningDef.Ground = _content.tuning.ground
	var step_hz: int = ground.step_hz
	var steps: int = RUNOFF_SECONDS * step_hz
	for pair: int in RUNOFF_UPPER.size():
		var upper_id: String = RUNOFF_UPPER[pair]
		var lower_id: String = RUNOFF_LOWER[pair]
		var grid: GroundGrid = town.make_ground_grid(_content, SEED)
		var upper_cells: PackedInt32Array = town.plot_cells(upper_id)
		var lower_cells: PackedInt32Array = town.plot_cells(lower_id)
		assert_eq(upper_cells.size(), PLOT_CELL_COUNT, "%s has 45 cells" % upper_id)
		assert_eq(lower_cells.size(), PLOT_CELL_COUNT, "%s has 45 cells" % lower_id)
		for cell: int in upper_cells:
			assert_eq(grid.add_water(cell, ground.wet_max), ground.wet_max, "%s cell %d is flooded to wet_max" % [upper_id, cell])
		var reached_tick: int = -1
		for tick: int in range(1, steps + 1):
			grid.step(tick)
			if reached_tick < 0:
				for cell: int in lower_cells:
					if grid.wet[cell] >= ground.damp_wet:
						reached_tick = tick
						break
		var wettest_cell: int = -1
		var wettest: int = -1
		for cell: int in lower_cells:
			if grid.wet[cell] > wettest:
				wettest = grid.wet[cell]
				wettest_cell = cell
		var seconds: float = float(reached_tick) / float(step_hz) if reached_tick > 0 else -1.0
		print("runoff: %s -> %s reached damp_wet=%d at %.2f s; wettest %s cell %d at wet %d" % [upper_id, lower_id, ground.damp_wet, seconds, lower_id, wettest_cell, wettest])
		assert_gt(reached_tick, 0, "runoff from %s reaches %s within %d s" % [upper_id, lower_id, RUNOFF_SECONDS])
		assert_gte(wettest, ground.damp_wet, "the wettest cell of %s reaches damp_wet" % lower_id)


func test_world_to_cell_and_cell_to_world_round_trip() -> void:
	var town: Town = _town_script()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var max_offset: float = 0.0
	var inside: int = 0
	for i: int in MAP_POINTS:
		var x: float = rng.randf_range(-48.0, 48.0)
		var z: float = rng.randf_range(-48.0, 48.0)
		var position: Vector3 = Vector3(x, 0.0, z)
		var cell: int = town.world_to_cell(position)
		if x >= 48.0 or z >= 48.0:
			assert_eq(cell, -1, "a position at x or z = 48 is outside the slope")
			continue
		inside += 1
		assert_true(cell >= 0 and cell < GroundGrid.CELL_COUNT, "(%f, %f) maps to a cell, got %d" % [x, z, cell])
		var back: Vector3 = town.cell_to_world(cell)
		var offset: float = maxf(absf(back.x - x), absf(back.z - z))
		max_offset = maxf(max_offset, offset)
		assert_lte(offset, HALF_CELL_M, "cell centre is within half a cell of (%f, %f)" % [x, z])
		assert_eq(town.world_to_cell(back), cell, "the cell centre maps back to the same cell")
		assert_almost_eq(back.y, town.height_at(back.x, back.z), 0.0001, "cell_to_world sits on the ground")
	print("town: %d of %d seeded positions inside the slope round-trip through world_to_cell and cell_to_world, largest offset %.4f m" % [inside, MAP_POINTS, max_offset])
	var outside: Array[Vector3] = [
		Vector3(-48.01, 0.0, 0.0),
		Vector3(48.0, 0.0, 0.0),
		Vector3(48.5, 0.0, 0.0),
		Vector3(0.0, 0.0, -48.01),
		Vector3(0.0, 0.0, 48.0),
		Vector3(0.0, 0.0, 48.5),
		Vector3(-60.0, 0.0, 20.0),
		Vector3(20.0, 0.0, 60.0),
	]
	for position: Vector3 in outside:
		assert_eq(town.world_to_cell(position), -1, "%s is outside the slope" % str(position))
	assert_eq(town.world_to_cell(Vector3(-48.0, 0.0, -48.0)), 0, "the top-left corner is cell 0")
	assert_eq(town.world_to_cell(Vector3(47.99, 0.0, 47.99)), GroundGrid.CELL_COUNT - 1, "just inside the bottom-right corner is the last cell")


func test_bollards_stand_0_9_m_above_the_ground_at_each_plot() -> void:
	var town: Town = await _town_scene()
	assert_eq(town.bollards.size(), BOLLARD_COUNT, "six plots, two bollards each")
	var max_error: float = 0.0
	for top: Vector3 in town.bollards:
		var foot_ground: float = town.height_at(top.x, top.z)
		var error: float = absf(top.y - (foot_ground + BOLLARD_HEIGHT_M))
		max_error = maxf(max_error, error)
		assert_lte(error, HEIGHT_TOLERANCE_M, "bollard at (%.2f, %.2f) is 0.9 m above its foot" % [top.x, top.z])
	var counts: Dictionary[String, int] = {}
	for top: Vector3 in town.bollards:
		var cell: int = town.world_to_cell(top)
		for address_id: String in town.PLOT_ORDER:
			if town.plot_cells(address_id).has(cell):
				var previous: int = counts.get(address_id, 0)
				counts[address_id] = previous + 1
	var summary: String = ""
	assert_eq(town.PLOT_ORDER.size(), PLOT_COUNT, "six plots in PLOT_ORDER")
	for address_id: String in town.PLOT_ORDER:
		var count: int = counts.get(address_id, 0)
		summary += "%s=%d " % [address_id, count]
		assert_eq(count, 2, "%s has two bollards at its street-side corners" % address_id)
		assert_eq(town.plot_cells(address_id).size(), PLOT_CELL_COUNT, "%s has 45 cells" % address_id)
	assert_eq(counts.get("windmill", 0), 2, "the Windmill has its two bollards")
	print("town: %d bollards, largest height error %.4f cm, per plot: %s" % [town.bollards.size(), max_error * 100.0, summary])


## P2.8a ruling 1: the Windmill is prepended above the Depot and every other
## plot keeps its rows: windmill 6..10, depot 14..18, allotments 22..26,
## laundry 30..34, bandstand 38..42, pond 46..50.
func test_windmill_plot_sits_above_the_depot_and_the_others_keep_their_rows() -> void:
	var town: Town = _town_script()
	assert_eq(", ".join(PackedStringArray(town.PLOT_ORDER)), "windmill, depot, allotments, laundry, bandstand, pond", "PLOT_ORDER prepends windmill")
	var expected_rows: Array[String] = ["6", "14", "22", "30", "38", "46"]
	for index: int in town.PLOT_ORDER.size():
		var address_id: String = town.PLOT_ORDER[index]
		var cells: PackedInt32Array = town.plot_cells(address_id)
		assert_eq(cells.size(), PLOT_CELL_COUNT, "%s has 45 cells" % address_id)
		if cells.size() == PLOT_CELL_COUNT:
			assert_eq(cells[0], int(expected_rows[index]) * GroundGrid.SIZE + 36, "%s starts at row %s, column 36" % [address_id, expected_rows[index]])
			assert_eq(cells[PLOT_CELL_COUNT - 1], (int(expected_rows[index]) + 4) * GroundGrid.SIZE + 44, "%s ends at row %s + 4, column 44" % [address_id, expected_rows[index]])
	var windmill_centre: Vector3 = town.plot_center("windmill")
	var depot_centre: Vector3 = town.plot_center("depot")
	assert_lt(windmill_centre.z, depot_centre.z, "the Windmill sits uphill of the Depot")
	assert_almost_eq(windmill_centre.z, -39.5, 0.0001, "windmill centre row 8 of 6..10")
	assert_almost_eq(depot_centre.z, -31.5, 0.0001, "depot centre row 16 of 14..18")
	print("town: six plots windmill, depot, allotments, laundry, bandstand, pond start at rows 6, 14, 22, 30, 38, 46; windmill centre z %.1f, depot centre z %.1f" % [windmill_centre.z, depot_centre.z])


func test_scene_has_the_required_nodes_and_vertex_colours() -> void:
	var town: Town = await _town_scene()
	var ground: MeshInstance3D = town.get_node_or_null("Ground") as MeshInstance3D
	assert_not_null(ground, "Ground is a MeshInstance3D")
	assert_not_null(town.get_node_or_null("GroundBody") as StaticBody3D, "GroundBody is a StaticBody3D")
	var overview: Camera3D = town.get_node_or_null("CameraOverview") as Camera3D
	var street: Camera3D = town.get_node_or_null("CameraStreet") as Camera3D
	var plot: Camera3D = town.get_node_or_null("CameraPlot") as Camera3D
	assert_not_null(overview, "CameraOverview is a Camera3D")
	assert_not_null(street, "CameraStreet is a Camera3D")
	assert_not_null(plot, "CameraPlot is a Camera3D")
	assert_not_null(town.get_node_or_null("DirectionalLight3D") as DirectionalLight3D, "DirectionalLight3D exists")
	assert_not_null(town.get_node_or_null("WorldEnvironment") as WorldEnvironment, "WorldEnvironment exists")
	assert_true(overview.current, "CameraOverview is current by default")
	assert_false(street.current, "CameraStreet is not current by default")
	assert_false(plot.current, "CameraPlot is not current by default")
	assert_not_null(ground.mesh, "Ground has a mesh")
	var arrays: Array = ground.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_gt(vertices.size(), 0, "the ground mesh has vertices")
	assert_eq(colours.size(), vertices.size(), "every ground vertex carries a colour for P2.2's shader")
	var max_error: float = 0.0
	for i: int in range(0, vertices.size(), COLOUR_SAMPLE_STRIDE):
		var vertex: Vector3 = vertices[i]
		max_error = maxf(max_error, absf(vertex.y - town.height_at(vertex.x, vertex.z)))
	assert_lte(max_error, HEIGHT_TOLERANCE_M, "the ground mesh follows height_at at its vertices")
	print("town: required nodes present, CameraOverview current; ground mesh %d vertices with %d colours, largest sampled vertex height error %.4f cm" % [vertices.size(), colours.size(), max_error * 100.0])

## A fresh SubViewport, so a test's cameras never disturb another test's.
func _new_viewport() -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.name = "TownViewport"
	add_child_autofree(viewport)
	return viewport


## The town scene entered in a fresh SubViewport with no camera in it yet.
func _town_in_new_viewport() -> Town:
	var viewport: SubViewport = _new_viewport()
	var packed: PackedScene = load(TOWN_SCENE) as PackedScene
	var town: Town = packed.instantiate() as Town
	viewport.add_child(town)
	return town


## Runs the camera probe in a headless child engine with the given arguments
## after "--" and returns everything it printed.
func _run_camera_probe(user_args: PackedStringArray) -> String:
	var args: PackedStringArray = PackedStringArray([
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"-s", CAMERA_PROBE,
		"--",
	])
	for arg: String in user_args:
		args.append(arg)
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), args, out, true)
	assert_eq(code, 0, "camera probe exits cleanly with %s" % str(user_args))
	return "\n".join(PackedStringArray(out))


func test_town_keeps_an_existing_camera_current_without_the_argument() -> void:
	var viewport: SubViewport = _new_viewport()
	var player_camera: Camera3D = Camera3D.new()
	player_camera.name = "PlayerCamera"
	viewport.add_child(player_camera)
	player_camera.current = true
	var packed: PackedScene = load(TOWN_SCENE) as PackedScene
	var town: Town = packed.instantiate() as Town
	viewport.add_child(town)
	var current: Camera3D = viewport.get_camera_3d()
	assert_same(current, player_camera, "the camera that was already current stays the viewport camera")
	assert_true(player_camera.current, "PlayerCamera is still current")
	var overview: Camera3D = town.get_node("CameraOverview") as Camera3D
	assert_false(overview.current, "CameraOverview did not steal the viewport camera")
	print("town: an existing PlayerCamera stays current when the town is added without --camera=")


func test_camera_argument_is_read_from_the_real_user_arguments() -> void:
	var lower: String = _run_camera_probe(PackedStringArray(["--camera=street"]))
	assert_true(lower.contains("probe: current=CameraStreet"), "--camera=street selects CameraStreet; got: %s" % lower)
	assert_false(lower.contains("matches no camera"), "--camera=street prints no warning line")
	var mixed: String = _run_camera_probe(PackedStringArray(["--camera=StReEt"]))
	assert_true(mixed.contains("probe: current=CameraStreet"), "--camera=StReEt selects CameraStreet; got: %s" % mixed)
	assert_false(mixed.contains("matches no camera"), "--camera=StReEt prints no warning line")
	var node_name: String = _run_camera_probe(PackedStringArray(["--camera=CAMERAPLOT"]))
	assert_true(node_name.contains("probe: current=CameraPlot"), "--camera=CAMERAPLOT selects CameraPlot; got: %s" % node_name)
	assert_false(node_name.contains("matches no camera"), "--camera=CAMERAPLOT prints no warning line")
	var last_wins: String = _run_camera_probe(PackedStringArray(["--camera=street", "--camera=CAMERAPLOT"]))
	assert_true(last_wins.contains("probe: current=CameraPlot"), "the last --camera= wins; got: %s" % last_wins)
	assert_false(last_wins.contains("matches no camera"), "two known names print no warning line")
	print("town: real --camera= user arguments select any case: street, StReEt, CAMERAPLOT; the last of two wins")


func test_unknown_camera_argument_prints_one_line_and_leaves_overview_current() -> void:
	var bogus: String = _run_camera_probe(PackedStringArray(["--camera=Bogus"]))
	assert_true(bogus.contains("probe: current=CameraOverview"), "--camera=Bogus leaves CameraOverview current; got: %s" % bogus)
	assert_eq(bogus.count("matches no camera"), 1, "--camera=Bogus prints exactly one line")
	assert_true(bogus.contains("--camera=Bogus"), "the line names the argument")
	assert_true(bogus.contains("leaving CameraOverview current"), "the line names the camera left current; got: %s" % bogus)
	var bare: String = _run_camera_probe(PackedStringArray(["--camera=Camera"]))
	assert_true(bare.contains("probe: current=CameraOverview"), "--camera=Camera leaves CameraOverview current; got: %s" % bare)
	assert_eq(bare.count("matches no camera"), 1, "--camera=Camera prints exactly one line")
	assert_true(bare.contains("--camera=Camera"), "the line names the argument")
	assert_true(bare.contains("leaving CameraOverview current"), "the line names the camera left current; got: %s" % bare)
	print("town: --camera=Bogus and --camera=Camera each print one line naming the argument and CameraOverview")


func test_empty_camera_argument_prints_nothing() -> void:
	var output: String = _run_camera_probe(PackedStringArray(["--camera="]))
	assert_true(output.contains("probe: current=CameraOverview"), "--camera= leaves CameraOverview current; got: %s" % output)
	assert_false(output.contains("matches no camera"), "--camera= prints no line")
	assert_false(output.contains("town: --camera="), "--camera= prints no developer line")
	print("town: --camera= prints nothing and leaves CameraOverview current")

func test_plain_town_scene_leaves_overview_current_in_an_empty_viewport() -> void:
	var town: Town = _town_in_new_viewport()
	var viewport: Viewport = town.get_viewport()
	var current: Camera3D = viewport.get_camera_3d()
	assert_not_null(current, "the town puts a camera in an empty viewport")
	if current != null:
		assert_eq(String(current.name), "CameraOverview", "CameraOverview is current by default")
	var overview: Camera3D = town.get_node("CameraOverview") as Camera3D
	assert_true(overview.current, "CameraOverview.current is true")
	for node_name: String in ["CameraStreet", "CameraPlot"]:
		var other: Camera3D = town.get_node(node_name) as Camera3D
		assert_false(other.current, "%s is not current by default" % node_name)
	print("town: the plain town scene in an empty viewport leaves CameraOverview current")


func test_apply_camera_arguments_selects_in_any_case() -> void:
	var town: Town = _town_in_new_viewport()
	var viewport: Viewport = town.get_viewport()
	var arguments: Array[String] = [
		"--camera=street", "--camera=StReEt", "--camera=CAMERAPLOT",
		"--camera=CameraStreet", "--camera=camerastreet", "--camera=Plot",
		"--camera=overview", "--camera=CameraOverview",
	]
	var expected: Array[String] = [
		"CameraStreet", "CameraStreet", "CameraPlot",
		"CameraStreet", "CameraStreet", "CameraPlot",
		"CameraOverview", "CameraOverview",
	]
	assert_eq(arguments.size(), expected.size(), "one expected camera per argument")
	for i: int in arguments.size():
		var line: String = town.apply_camera_arguments(PackedStringArray([arguments[i]]))
		assert_eq(line, "", "%s is accepted silently" % arguments[i])
		var current: Camera3D = viewport.get_camera_3d()
		assert_not_null(current, "a camera is current after %s" % arguments[i])
		if current != null:
			assert_eq(String(current.name), expected[i], "%s selects %s" % [arguments[i], expected[i]])
	print("town: camera names matched without case: street, StReEt, CAMERAPLOT, CameraStreet, camerastreet, Plot, overview, CameraOverview")


func test_apply_camera_arguments_last_wins_and_empty_is_silent() -> void:
	var town: Town = _town_in_new_viewport()
	var viewport: Viewport = town.get_viewport()
	var chosen: String = town.apply_camera_arguments(PackedStringArray(["--camera=street", "--camera=plot"]))
	assert_eq(chosen, "", "two known names return no line")
	var current: Camera3D = viewport.get_camera_3d()
	assert_not_null(current, "a camera is current")
	if current != null:
		assert_eq(String(current.name), "CameraPlot", "the last --camera= wins")
	var reversed: String = town.apply_camera_arguments(PackedStringArray(["--camera=plot", "--camera=street"]))
	assert_eq(reversed, "", "two known names in reverse return no line")
	current = viewport.get_camera_3d()
	assert_not_null(current, "a camera is current")
	if current != null:
		assert_eq(String(current.name), "CameraStreet", "the last --camera= wins in reverse too")
	var message: String = town.apply_camera_arguments(PackedStringArray(["--camera=street", "--camera="]))
	assert_eq(message, "", "a last empty --camera= returns no line")
	current = viewport.get_camera_3d()
	assert_not_null(current, "a camera is current after a last empty argument")
	if current != null:
		assert_eq(String(current.name), "CameraStreet", "a last empty --camera= changes nothing")
	var fresh: Town = _town_in_new_viewport()
	var silent: String = fresh.apply_camera_arguments(PackedStringArray(["--camera="]))
	assert_eq(silent, "", "--camera= alone returns no line")
	var fresh_current: Camera3D = fresh.get_viewport().get_camera_3d()
	assert_not_null(fresh_current, "a camera is current with --camera=")
	if fresh_current != null:
		assert_eq(String(fresh_current.name), "CameraOverview", "--camera= alone leaves CameraOverview current")
	print("town: the last --camera= wins; --camera= alone or last is silent and changes nothing")


func test_unknown_camera_argument_returns_one_line_naming_the_current_camera() -> void:
	var town: Town = _town_in_new_viewport()
	var viewport: Viewport = town.get_viewport()
	var bogus: String = town.apply_camera_arguments(PackedStringArray(["--camera=Bogus"]))
	assert_eq(bogus, "town: --camera=Bogus matches no camera (CameraOverview, CameraStreet, CameraPlot); leaving CameraOverview current", "one line names the argument and the camera left current")
	var current: Camera3D = viewport.get_camera_3d()
	assert_not_null(current, "a camera is still current")
	if current != null:
		assert_eq(String(current.name), "CameraOverview", "CameraOverview is left current")
	var bare: String = town.apply_camera_arguments(PackedStringArray(["--camera=Camera"]))
	assert_eq(bare, "town: --camera=Camera matches no camera (CameraOverview, CameraStreet, CameraPlot); leaving CameraOverview current", "the bare prefix matches no camera")
	var accepted: String = town.apply_camera_arguments(PackedStringArray(["--camera=Bogus", "--camera=Plot"]))
	assert_eq(accepted, "", "only the last --camera= is considered")
	current = viewport.get_camera_3d()
	assert_not_null(current, "a camera is current")
	if current != null:
		assert_eq(String(current.name), "CameraPlot", "the last argument wins over an earlier bad one")
	var other_viewport: SubViewport = _new_viewport()
	var player_camera: Camera3D = Camera3D.new()
	player_camera.name = "PlayerCamera"
	other_viewport.add_child(player_camera)
	player_camera.current = true
	var packed: PackedScene = load(TOWN_SCENE) as PackedScene
	var guarded: Town = packed.instantiate() as Town
	other_viewport.add_child(guarded)
	var player_line: String = guarded.apply_camera_arguments(PackedStringArray(["--camera=Nope"]))
	assert_eq(player_line, "town: --camera=Nope matches no camera (CameraOverview, CameraStreet, CameraPlot); leaving PlayerCamera current", "the line names the camera actually left current")
	var still: Camera3D = other_viewport.get_camera_3d()
	assert_same(still, player_camera, "PlayerCamera is still the viewport camera after a bad name")
	var override_line: String = guarded.apply_camera_arguments(PackedStringArray(["--camera=street"]))
	assert_eq(override_line, "", "an explicit camera is accepted silently")
	var overridden: Camera3D = other_viewport.get_camera_3d()
	assert_not_null(overridden, "a camera is current after an explicit choice")
	if overridden != null:
		assert_eq(String(overridden.name), "CameraStreet", "an explicit --camera= becomes current even over an existing camera")
	assert_false(player_camera.current, "PlayerCamera is no longer current after the explicit choice")
	print("town: an unknown name returns one line naming the argument and the camera left current (CameraOverview, or an existing PlayerCamera)")


