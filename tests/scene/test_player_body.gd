extends GutTest
## P2.3: player body and camera. Headless, synthetic input only. Numbers come
## from content/tuning.json; tolerances are stated with each assertion.

const PLAYER_SCENE: String = "res://src/game/player.tscn"
const START: Vector3 = Vector3(10.5, 0.05, 20.5)
const FLOOR_HALF: float = 100.0
const ICE_WET: int = 140
const ICE_TEMP: int = -60
const SEED: int = 20270105
const CLOUD_TRAIL: Vector3 = Vector3(0.0, 2.5, 1.5)

var _content: Content = null
var _tuning: TuningDef = null
var _world: Node3D = null
var _player: PlayerBody = null
var _camera: PlayerCamera = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	_tuning = _content.tuning
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	assert_not_null(_tuning.player)
	assert_not_null(_tuning.ground)


func before_each() -> void:
	InputActions.register()
	_clear_input()
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(FLOOR_HALF * 2.0, 1.0, FLOOR_HALF * 2.0)
	floor_shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	_world.add_child(floor_body)
	var scene: PackedScene = load(PLAYER_SCENE) as PackedScene
	_player = scene.instantiate() as PlayerBody
	_player.configure(_content)
	_player.position = START
	_world.add_child(_player)
	_camera = _player.get_node("Camera") as PlayerCamera
	assert_not_null(_player)
	assert_not_null(_camera)
	await _settle(30)


func after_each() -> void:
	_clear_input()


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _settle(ticks: int) -> void:
	for i: int in ticks:
		await get_tree().physics_frame


func _until_stopped(max_ticks: int) -> void:
	for i: int in max_ticks:
		await get_tree().physics_frame
		if _flat_speed() < 0.01:
			return


func _flat_speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


func _key_event(physical_keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	event.keycode = physical_keycode
	event.pressed = pressed
	return event


func _axis_event(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func _button_event(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _in_rect(point: Vector2, size: Vector2, margin: float) -> bool:
	return point.x >= margin and point.x <= size.x - margin and point.y >= margin and point.y <= size.y - margin


func _peak_under_pull(newtons: float, ticks: int) -> float:
	var base_y: float = _player.global_position.y
	var peak: float = base_y
	for i: int in ticks:
		_player.apply_pull(Vector3.UP * newtons)
		await get_tree().physics_frame
		peak = maxf(peak, _player.global_position.y)
	return peak - base_y


## Done when 1: 4 m/s on the flat within 5%.
func test_walk_speed_on_the_flat_is_within_five_percent() -> void:
	Input.action_press(InputActions.MOVE_FORWARD)
	await _settle(60)
	var speed: float = _flat_speed()
	var want: float = _tuning.player.walk_mps
	Input.action_release(InputActions.MOVE_FORWARD)
	print("player: walk on the flat %.2f m/s (want %.1f, 5%%)" % [speed, want])
	assert_almost_eq(speed, want, want * 0.05)


## Done when 2: from walking speed the body stops within ground.stop_dry_m.
func test_from_walking_the_body_stops_within_the_dry_limit() -> void:
	Input.action_press(InputActions.MOVE_FORWARD)
	await _settle(60)
	Input.action_release(InputActions.MOVE_FORWARD)
	var start: Vector3 = _player.global_position
	await _until_stopped(120)
	var stop: Vector3 = _player.global_position
	var distance: float = Vector2(stop.x - start.x, stop.z - start.z).length()
	var limit: float = _tuning.ground.stop_dry_m
	print("player: stop on dry ground %.2f m (limit %.1f)" % [distance, limit])
	assert_gt(distance, 0.0, "the body moved before stopping")
	assert_lte(distance, limit, "dry stop within the content limit")


## Done when 3: on ice the body carries at least ground.stop_ice_m.
func test_on_ice_the_body_carries_at_least_the_ice_limit() -> void:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	var grid: GroundGrid = GroundGrid.new(_content, heights, SEED)
	for z: int in 40:
		for x: int in 40:
			var cell: int = z * GroundGrid.SIZE + x
			grid.wet[cell] = ICE_WET
			grid.temp[cell] = ICE_TEMP
	_player.set_ground_grid(grid)
	assert_true(_player.is_on_ice(), "the body stands on an ice cell")
	Input.action_press(InputActions.MOVE_FORWARD)
	# Ice grip is low, so it takes 2 s to reach walking speed on ice.
	await _settle(150)
	var start_speed: float = _flat_speed()
	assert_almost_eq(start_speed, _tuning.player.walk_mps, _tuning.player.walk_mps * 0.05, "walking speed before release on ice")
	Input.action_release(InputActions.MOVE_FORWARD)
	var start: Vector3 = _player.global_position
	var slide_ticks: int = 0
	while slide_ticks < 200:
		await get_tree().physics_frame
		slide_ticks += 1
		assert_true(_player.is_on_ice(), "still on ice at slide tick %d" % slide_ticks)
		if _flat_speed() < 0.01:
			break
	var stop: Vector3 = _player.global_position
	var distance: float = Vector2(stop.x - start.x, stop.z - start.z).length()
	var limit: float = _tuning.ground.stop_ice_m
	print("player: stop on ice %.2f m (at least %.1f), on ice every one of %d slide ticks" % [distance, limit, slide_ticks])
	assert_gte(distance, limit, "ice stop carries the body at least the content limit")


## Done when 4: a steady 900 N upward pull lifts the body; 600 N does not.
func test_steady_pull_of_900n_lifts_and_600n_does_not() -> void:
	var lifted_peak: float = await _peak_under_pull(900.0, 120)
	print("player: 900 N upward pull, peak %.2f m above the floor" % lifted_peak)
	assert_gt(lifted_peak, 0.5, "900 N lifts the body off the floor")
	await _settle(180)
	var rest_y: float = _player.global_position.y
	var held_peak: float = await _peak_under_pull(600.0, 120)
	print("player: 600 N upward pull, peak %.2f m above the floor" % held_peak)
	assert_lte(held_peak, 0.02, "600 N does not lift the body")
	assert_almost_eq(_player.global_position.y, rest_y, 0.02, "600 N leaves the body on the floor")


## The extra two: keyboard and joypad reach the same speeds and both turn the
## camera, then a held cloud stays in frame.
func test_keyboard_and_joypad_reach_the_same_walk_run_and_orbit() -> void:
	var want_walk: float = _tuning.player.walk_mps
	var want_run: float = _tuning.player.run_mps
	_send(_key_event(KEY_W, true))
	await _settle(60)
	var key_walk: float = _flat_speed()
	_send(_key_event(KEY_SHIFT, true))
	await _settle(60)
	var key_run: float = _flat_speed()
	_send(_key_event(KEY_SHIFT, false))
	_send(_key_event(KEY_W, false))
	await _until_stopped(120)
	_send(_axis_event(JOY_AXIS_LEFT_Y, -1.0))
	await _settle(60)
	var pad_walk: float = _flat_speed()
	_send(_button_event(JOY_BUTTON_RIGHT_SHOULDER, true))
	await _settle(60)
	var pad_run: float = _flat_speed()
	_send(_button_event(JOY_BUTTON_RIGHT_SHOULDER, false))
	_send(_axis_event(JOY_AXIS_LEFT_Y, 0.0))
	await _until_stopped(120)
	print("player: keyboard walk %.2f run %.2f m/s, joypad walk %.2f run %.2f m/s" % [
		key_walk, key_run, pad_walk, pad_run])
	assert_almost_eq(key_walk, want_walk, want_walk * 0.05, "keyboard walk within 5%")
	assert_almost_eq(pad_walk, want_walk, want_walk * 0.05, "joypad walk within 5%")
	assert_almost_eq(pad_walk, key_walk, 0.01, "keyboard and joypad reach the same walking speed")
	assert_almost_eq(key_run, want_run, want_run * 0.05, "keyboard run within 5%")
	assert_almost_eq(pad_run, want_run, want_run * 0.05, "joypad run within 5%")
	assert_almost_eq(pad_run, key_run, 0.01, "keyboard and joypad reach the same running speed")
	_camera.yaw = 0.0
	await _settle(1)
	var mouse: InputEventMouseMotion = InputEventMouseMotion.new()
	mouse.relative = Vector2(200.0, 0.0)
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()
	await get_tree().process_frame
	await _settle(2)
	var mouse_yaw: float = _camera.yaw
	_camera.yaw = 0.0
	_send(_axis_event(JOY_AXIS_RIGHT_X, 1.0))
	await _settle(10)
	_send(_axis_event(JOY_AXIS_RIGHT_X, 0.0))
	await _settle(1)
	var stick_yaw: float = _camera.yaw
	print("player: camera orbit mouse %.3f rad, right stick %.3f rad" % [mouse_yaw, stick_yaw])
	assert_gt(absf(mouse_yaw), 0.1, "mouse motion turns the camera")
	assert_lt(stick_yaw, -0.1, "right stick turns the camera")


func test_holding_a_heavy_cloud_blocks_running() -> void:
	var want_walk: float = _tuning.player.walk_mps
	var want_run: float = _tuning.player.run_mps
	assert_gte(_tuning.cloud_sizes.size(), 3, "content has S, M and L")
	var small_id: String = _tuning.cloud_sizes[0].id
	var medium_id: String = _tuning.cloud_sizes[1].id
	var large_id: String = _tuning.cloud_sizes[2].id
	_player.set_holding_size(101, small_id)
	assert_false(_player.is_holding_heavy(), "holding S is not heavy")
	Input.action_press(InputActions.MOVE_FORWARD)
	Input.action_press(InputActions.RUN)
	await _settle(60)
	var s_run: float = _flat_speed()
	_player.set_holding_size(202, medium_id)
	assert_true(_player.is_holding_heavy(), "holding M is heavy")
	await _settle(60)
	var m_run: float = _flat_speed()
	_player.set_holding_size(202, large_id)
	await _settle(30)
	var l_run: float = _flat_speed()
	_player.set_holding_size(202, "")
	assert_false(_player.is_holding_heavy(), "clearing M leaves only S")
	await _settle(60)
	var cleared_run: float = _flat_speed()
	_player.set_holding_size(303, small_id)
	_player.set_holding_size(404, large_id)
	assert_true(_player.is_holding_heavy(), "an S rope and an L rope is heavy")
	_player.set_holding_size(404, "")
	_player.set_holding_size(999, "")
	assert_false(_player.is_holding_heavy(), "clearing L (and a never-seen key) leaves only S")
	await _settle(60)
	var two_ropes_run: float = _flat_speed()
	Input.action_release(InputActions.RUN)
	Input.action_release(InputActions.MOVE_FORWARD)
	print("player: holding size S run %.2f, M %.2f, L %.2f, cleared %.2f, L of two cleared %.2f m/s (walk %.1f, run %.1f)" % [
		s_run, m_run, l_run, cleared_run, two_ropes_run, want_walk, want_run])
	assert_almost_eq(s_run, want_run, want_run * 0.05, "holding S still runs at run_mps")
	assert_almost_eq(m_run, want_walk, want_walk * 0.05, "holding M walks at walk_mps with RUN pressed")
	assert_almost_eq(l_run, want_walk, want_walk * 0.05, "holding L walks at walk_mps with RUN pressed")
	assert_almost_eq(cleared_run, want_run, want_run * 0.05, "after clearing M the body runs again")
	assert_almost_eq(two_ropes_run, want_run, want_run * 0.05, "with S and L, clearing L allows running")


func test_a_non_finite_pull_is_ignored() -> void:
	Input.action_press(InputActions.MOVE_FORWARD)
	await _settle(30)
	for i: int in 10:
		_player.apply_pull(Vector3(NAN, NAN, NAN))
		_player.apply_pull(Vector3(INF, -INF, INF))
		await get_tree().physics_frame
	var speed: float = _flat_speed()
	var finite: bool = _player.global_position.is_finite() and _player.velocity.is_finite()
	Input.action_release(InputActions.MOVE_FORWARD)
	await _settle(30)
	print("player: non-finite pull ignored, speed %.2f m/s, position and velocity finite %s" % [speed, str(finite)])
	assert_true(finite, "a non-finite pull leaves no NaN in position or velocity")
	assert_almost_eq(speed, _tuning.player.walk_mps, _tuning.player.walk_mps * 0.05, "the body still walks normally")
	assert_true(_player.global_position.is_finite() and _player.velocity.is_finite(), "still finite after stopping")


func test_a_mass_of_zero_leaves_the_body_put_and_logs_one_error() -> void:
	var suite_dir: String = Log.log_dir
	Log.log_dir = "res://reports/test_player_logs"
	var log_path: String = Log.file_path()
	DirAccess.make_dir_recursive_absolute(Log.log_dir)
	var file: FileAccess = FileAccess.open(log_path, FileAccess.WRITE)
	assert_not_null(file, "truncated " + log_path)
	if file != null:
		file.store_string("")
		file.close()
	var bad: TuningDef = TuningDef.new()
	var bad_player: TuningDef.Player = TuningDef.Player.new()
	bad_player.walk_mps = _tuning.player.walk_mps
	bad_player.run_mps = _tuning.player.run_mps
	bad_player.mass_kg = 0.0
	bad_player.grip_dry_mps2 = _tuning.player.grip_dry_mps2
	bad_player.grip_ice_mps2 = _tuning.player.grip_ice_mps2
	bad_player.grip_air_mps2 = _tuning.player.grip_air_mps2
	bad.player = bad_player
	bad.ground = _tuning.ground
	_player.tuning = bad
	_player.apply_pull(Vector3(120.0, 900.0, 0.0))
	var start: Vector3 = _player.global_position
	Input.action_press(InputActions.MOVE_FORWARD)
	await _settle(30)
	Input.action_release(InputActions.MOVE_FORWARD)
	var moved: float = start.distance_to(_player.global_position)
	var finite: bool = _player.global_position.is_finite() and _player.velocity.is_finite()
	var errors: int = 0
	for line: String in FileAccess.get_file_as_string(log_path).split("\n"):
		if line.contains("[ERROR] [player]"):
			errors += 1
	Log.log_dir = suite_dir
	print("player: mass 0 keeps the body put: moved %.3f m, finite %s, player error lines %d" % [moved, str(finite), errors])
	assert_almost_eq(moved, 0.0, 0.001, "the body did not move")
	assert_true(finite, "no NaN with a mass of zero")
	assert_eq(errors, 1, "one error logged through Log")


func test_held_cloud_stays_in_the_camera_frame_in_several_poses() -> void:
	var cloud: Node3D = Node3D.new()
	_world.add_child(cloud)
	_camera.set_held_cloud(cloud)
	var viewport_size: Vector2 = _camera.get_viewport().get_visible_rect().size
	assert_gt(viewport_size.x, 0.0, "the camera has a viewport width")
	assert_gt(viewport_size.y, 0.0, "the camera has a viewport height")
	var bodies: Array[Vector3] = [
		Vector3(10.5, 0.05, 20.5),
		Vector3(30.5, 0.05, 30.5),
		Vector3(50.5, 0.05, 15.5),
		Vector3(15.5, 0.05, 60.5),
	]
	var yaws: Array[float] = [0.0, 0.8, -1.2, 2.2]
	var offsets: Array[Vector3] = [
		Vector3(0.0, 2.5, 1.5),
		Vector3(0.0, 3.5, 2.0),
		Vector3(1.5, 4.0, 1.0),
		Vector3(0.0, 6.5, 1.0),
	]
	var margin: float = 4.0
	for index: int in bodies.size():
		_player.global_position = bodies[index]
		_player.velocity = Vector3.ZERO
		_camera.yaw = yaws[index]
		await _settle(2)
		cloud.global_position = _player.global_position + offsets[index].rotated(Vector3.UP, _camera.yaw)
		await _settle(2)
		var body_aim: Vector3 = _player.global_position + Vector3.UP * PlayerCamera.BODY_FOCUS_HEIGHT
		var cloud_px: Vector2 = _camera.unproject_position(cloud.global_position)
		var body_px: Vector2 = _camera.unproject_position(body_aim)
		var cloud_in: bool = _camera.is_position_in_frustum(cloud.global_position) and _in_rect(cloud_px, viewport_size, margin)
		var body_in: bool = _camera.is_position_in_frustum(body_aim) and _in_rect(body_px, viewport_size, margin)
		print("player: pose %d cloud at (%.0f, %.0f), body at (%.0f, %.0f) in %.0fx%.0f, cloud in %s body in %s" % [
			index, cloud_px.x, cloud_px.y, body_px.x, body_px.y, viewport_size.x, viewport_size.y, str(cloud_in), str(body_in)])
		assert_true(cloud_in, "pose %d keeps the cloud in frame" % index)
		assert_true(body_in, "pose %d keeps the body in frame" % index)
	_player.global_position = START
	_player.velocity = Vector3.ZERO
	_camera.yaw = 0.0
	_camera.pitch = PlayerCamera.PITCH_START
	cloud.global_position = _player.global_position + CLOUD_TRAIL
	await _settle(2)
	Input.action_press(InputActions.MOVE_FORWARD)
	var in_frame: int = 0
	for i: int in 45:
		await get_tree().physics_frame
		cloud.global_position = _player.global_position + CLOUD_TRAIL.rotated(Vector3.UP, _camera.yaw)
		var walk_px: Vector2 = _camera.unproject_position(cloud.global_position)
		if _camera.is_position_in_frustum(cloud.global_position) and _in_rect(walk_px, viewport_size, margin):
			in_frame += 1
	Input.action_release(InputActions.MOVE_FORWARD)
	print("player: walking with a trailing cloud, in frame %d of 45 ticks" % in_frame)
	assert_eq(in_frame, 45, "the cloud stays in frame while the body walks")
