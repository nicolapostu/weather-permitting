extends GutTest
## P2.7 wiring in the shift scene (P2.8a Step 6): the no-microphone notice on
## the HUD, the F3 debug fake label clear of the panels on its own layer, the
## settings panel pausing the loop's controls and giving them back, and the
## GroundView painting the weather grid on the town's ground.
## Headless with --fixed-fps 60.

const SHIFT_FOLDER: String = "res://reports/test_shift_wiring"
const SETTINGS_FOLDER: String = "res://reports/test_shift_wiring/settings"
const SEED_VALUE: int = 2027
const TICKS_PER_SECOND: int = 60

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content


func before_each() -> void:
	InputActions.register()
	_clear_input()
	_clear_files(SHIFT_FOLDER)
	_clear_files(SETTINGS_FOLDER)


func after_each() -> void:
	_clear_input()


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _release_move() -> void:
	for action: StringName in [InputActions.MOVE_FORWARD, InputActions.MOVE_BACK, InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.RUN]:
		Input.action_release(action)


func _clear_files(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	var dir: DirAccess = DirAccess.open(folder)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		if file_name.begins_with("company") or file_name.begins_with("settings.json"):
			DirAccess.remove_absolute(folder.path_join(file_name))


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _key_event(physical_keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	event.keycode = physical_keycode
	event.pressed = pressed
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Taps a physical key: pressed for two physics ticks, then released.
func _tap_key(physical_keycode: Key) -> void:
	_send(_key_event(physical_keycode, true))
	await _frames(2)
	_send(_key_event(physical_keycode, false))
	await _frames(2)


func _make_scene() -> ShiftScene:
	var scene: ShiftScene = Boot.build_shift(_content, SEED_VALUE, SHIFT_FOLDER)
	scene.settings_folder = SETTINGS_FOLDER
	add_child_autofree(scene)
	await _frames(3)
	return scene


func _clouds() -> Array[CloudBody]:
	var out: Array[CloudBody] = []
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud != null:
			out.append(cloud)
	return out


## Sets the player down on the ground at a world x/z, standing still.
func _place(scene: ShiftScene, at: Vector3) -> void:
	var ground: float = scene.town.height_at(at.x, at.z)
	scene.player.global_position = Vector3(at.x, ground + 0.05, at.z)
	scene.player.velocity = Vector3.ZERO
	await _frames(3)


func _start_shift(scene: ShiftScene) -> void:
	await _place(scene, scene.gate_position)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "CONFIRM at the gate starts the shift")


func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


func _microphone_condition() -> String:
	if AudioServer.get_input_device_list().is_empty():
		return "empty_device_list"
	var err: int = AudioServer.set_input_device_active(true)
	if err != OK:
		return "activation_error(%d)" % err
	AudioServer.set_input_device_active(false)
	return "no_frames"


func _debug_layer_of(hearing: Hearing) -> CanvasLayer:
	for child: Node in hearing.get_children():
		if child is CanvasLayer:
			return child as CanvasLayer
	return null


func _debug_label_of(hearing: Hearing) -> Label:
	var layer: CanvasLayer = _debug_layer_of(hearing)
	if layer == null:
		return null
	for inner: Node in layer.get_children():
		if inner is Label:
			return inner as Label
	return null


func _cells_with_red(image: Image, cells: PackedInt32Array) -> int:
	var bytes: PackedByteArray = image.get_data()
	var count: int = 0
	for cell: int in cells:
		if cell >= 0 and cell * 4 < bytes.size() and bytes[cell * 4] > 0:
			count += 1
	return count


## Done when (Step 6): the no-microphone notice from Hearing shows on the HUD
## notice line, stays through the first shift, and is hidden and cleared at
## the results so it is not repeated on the next board.
func test_no_microphone_notice_shows_on_the_hud_until_the_results() -> void:
	var scene: ShiftScene = await _make_scene()
	var condition: String = _microphone_condition()
	if condition == "empty_device_list":
		assert_true(scene.hud.notice_visible(), "with an empty device list the notice shows within the first frames")
	var timeout_s: float = _content.tuning.hearing.input_start_timeout_s
	await _frames(int(round(timeout_s * float(TICKS_PER_SECOND))) + 15)
	if scene.hearing.has_microphone:
		assert_false(scene.hud.notice_visible(), "a working microphone on this machine gives no notice")
		print("notice: microphone condition %s, a working microphone is heard -> no notice" % condition)
		return
	var expected: String = _content.text("hearing.notice.no_microphone")
	assert_false(scene.hearing.has_microphone, "no microphone is found in this environment (%s)" % condition)
	assert_true(scene.hud.board_visible(), "the board shows")
	assert_true(scene.hud.notice_visible(), "the no-microphone notice is visible on the board")
	assert_eq(scene.hud.notice_text(), expected, "the notice reads the content string")
	var label: Label = scene.hud.notice_label()
	assert_not_null(label, "the HUD has a notice Label")
	if label != null:
		assert_eq(label.get_theme_font_size("font_size"), ShiftHud.FONT_SIZE, "the notice is %d px" % ShiftHud.FONT_SIZE)
	await _start_shift(scene)
	assert_true(scene.hud.hud_visible(), "the shift HUD shows")
	assert_true(scene.hud.notice_visible(), "the notice stays on the first shift's HUD")
	assert_eq(scene.hud.notice_text(), expected, "the notice keeps its text during the first shift")
	assert_true(scene.shift.end_early("shift.end_reason.player_quit"), "end_early ends the shift")
	await _frames(4)
	assert_true(scene.hud.results_visible(), "the results show")
	assert_false(scene.hud.notice_visible(), "the notice is hidden at the results")
	assert_eq(scene.hud.notice_text(), "", "the notice text is cleared at the results")
	await _tap_key(KEY_ENTER)
	await _frames(5)
	assert_eq(scene.shift_index, 1, "CONFIRM on the results starts the next shift")
	assert_true(scene.hud.board_visible(), "the next board shows")
	assert_false(scene.hud.notice_visible(), "the notice is not repeated on the next board")
	assert_eq(scene.hud.notice_text(), "", "the notice stays empty on the next board")
	print("notice: microphone condition %s -> '%s' visible on the board and the first shift, hidden and cleared at the results, not repeated on the next board" % [condition, expected])


## Done when (Step 6): F3 (Hearing's own key) shows the debug fake label at
## ShiftScene.DEBUG_LABEL_POSITION on ShiftScene.DEBUG_LABEL_LAYER, above the
## HUD layer, with the fake level and word, and F3 again hides it.
func test_f3_debug_fake_label_sits_clear_on_its_own_layer_above_the_hud() -> void:
	var scene: ShiftScene = await _make_scene()
	var layer: CanvasLayer = _debug_layer_of(scene.hearing)
	var label: Label = _debug_label_of(scene.hearing)
	assert_not_null(layer, "Hearing has its debug CanvasLayer")
	assert_not_null(label, "the debug fake label exists")
	if layer == null or label == null:
		return
	assert_eq(layer.layer, ShiftScene.DEBUG_LABEL_LAYER, "the debug label is on layer %d" % ShiftScene.DEBUG_LABEL_LAYER)
	assert_gt(layer.layer, scene.hud.layer, "the debug label layer is above the HUD layer")
	assert_eq(label.position, ShiftScene.DEBUG_LABEL_POSITION, "the debug label sits at the scene's bottom-right spot")
	assert_false(label.visible, "the debug label is hidden while the fake is off")
	assert_false(scene.hearing.fake_enabled, "the fake starts off")
	await _tap_key(KEY_F3)
	assert_true(scene.hearing.fake_enabled, "F3 turns the fake on")
	assert_true(label.visible, "F3 shows the debug label")
	var expected: String = _content.text("hearing.debug.fake") % [scene.hearing.fake_db, _content.text("hearing.loudness.normal")]
	assert_eq(label.text, expected, "the label reads the fake level and its loudness word")
	var shown_text: String = label.text
	await _tap_key(KEY_F3)
	assert_false(scene.hearing.fake_enabled, "F3 again turns the fake off")
	assert_false(label.visible, "the debug label hides again")
	print("debug label: F3 '%s' at %s on layer %d (HUD layer %d), hidden when off; F3 again -> fake %s, visible %s" % [shown_text, str(ShiftScene.DEBUG_LABEL_POSITION), layer.layer, scene.hud.layer, str(scene.hearing.fake_enabled), str(label.visible)])


## Done when (Step 6): Escape opens the settings panel; while it is open the
## scene reads no loop input (CONFIRM at the gate, BREW and DROP do nothing)
## and the body is locked against move, run and jump; closing it gives the
## controls back; at the results the body stays locked after the panel closes.
func test_settings_panel_pauses_and_returns_the_loop_controls() -> void:
	var scene: ShiftScene = await _make_scene()
	assert_not_null(scene.settings_panel, "the scene has a SettingsPanel")
	if scene.settings_panel == null:
		return
	await _place(scene, scene.gate_position)
	await _frames(3)
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the shift starts on the board")
	assert_false(scene.player.are_controls_locked(), "the player has control on the board")
	# 1. On the board at the gate with the panel open, nothing acts.
	await _tap_key(KEY_ESCAPE)
	assert_true(scene.settings_panel.is_open(), "Escape opens the settings panel")
	await _frames(2)
	assert_true(scene.player.are_controls_locked(), "the player is locked while the settings panel is open")
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "CONFIRM at the gate does nothing while the settings panel is open")
	assert_eq(scene.shift_index, 0, "the shift has not started while the settings panel is open")
	var board_from: Vector3 = scene.player.global_position
	var board_y: float = board_from.y
	var board_peak_y: float = board_y
	Input.action_press(InputActions.MOVE_FORWARD)
	Input.action_press(InputActions.RUN)
	_send(_key_event(KEY_SPACE, true))
	await _frames(2)
	_send(_key_event(KEY_SPACE, false))
	for i: int in 20:
		await _frames(1)
		board_peak_y = maxf(board_peak_y, scene.player.global_position.y)
	_release_move()
	await _frames(2)
	var board_drift: float = _horizontal_distance(board_from, scene.player.global_position)
	var board_rise: float = board_peak_y - board_y
	assert_lte(board_drift, 0.05, "move and run do nothing while the settings panel is open (%.4f m)" % board_drift)
	assert_lte(board_rise, 0.05, "jump does nothing while the settings panel is open (rose %.4f m)" % board_rise)
	# 2. Closing it gives the controls back: CONFIRM at the gate starts the shift.
	await _tap_key(KEY_ESCAPE)
	assert_false(scene.settings_panel.is_open(), "Escape closes the settings panel")
	await _frames(2)
	assert_false(scene.player.are_controls_locked(), "the player has control back once the panel closes")
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "CONFIRM at the gate starts the shift once the panel is closed")
	# 3. During the shift at the brew spot the loop actions wait for the panel.
	await _place(scene, scene.brew_spot)
	await _frames(3)
	await _tap_key(KEY_ESCAPE)
	assert_true(scene.settings_panel.is_open(), "Escape opens the settings panel during the shift")
	await _frames(2)
	assert_true(scene.player.are_controls_locked(), "the player is locked during the shift while the panel is open")
	await _tap_key(KEY_B)
	var brew_blocked: bool = not scene.is_brew_menu_open()
	assert_true(brew_blocked, "BREW does nothing while the settings panel is open")
	await _tap_key(KEY_ESCAPE)
	assert_false(scene.settings_panel.is_open(), "Escape closes the settings panel during the shift")
	await _frames(2)
	assert_false(scene.player.are_controls_locked(), "the player has control back during the shift")
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "BREW opens the brew menu once the panel is closed")
	await _tap_key(KEY_ENTER)
	assert_false(scene.is_brew_menu_open(), "CONFIRM brews the cloud and closes the menu")
	var brewed: int = _clouds().size()
	assert_eq(brewed, 1, "one cloud was brewed once the panel was closed")
	await _frames(2)
	await _tap_key(KEY_E)
	assert_eq(scene.held_ropes().size(), 1, "HOOK takes the cloud's rope once the panel is closed")
	await _tap_key(KEY_ESCAPE)
	assert_true(scene.settings_panel.is_open(), "Escape opens the settings panel with a cloud in hand")
	await _frames(2)
	await _tap_key(KEY_G)
	var held_while_open: int = scene.held_ropes().size()
	assert_eq(held_while_open, 1, "DROP does nothing while the settings panel is open")
	await _tap_key(KEY_ESCAPE)
	assert_false(scene.settings_panel.is_open(), "Escape closes the settings panel with a cloud in hand")
	await _frames(2)
	await _tap_key(KEY_G)
	assert_true(scene.held_ropes().is_empty(), "DROP lets the cloud go once the panel is closed")
	# 4. At the results the panel opens and closes and the body stays locked.
	assert_true(scene.shift.end_early("shift.end_reason.player_quit"), "end_early ends the shift")
	await _frames(4)
	assert_true(scene.hud.results_visible(), "the results show")
	assert_true(scene.player.are_controls_locked(), "the player is locked at the results")
	await _tap_key(KEY_ESCAPE)
	assert_true(scene.settings_panel.is_open(), "Escape opens the settings panel at the results")
	await _frames(2)
	await _tap_key(KEY_ESCAPE)
	assert_false(scene.settings_panel.is_open(), "Escape closes the settings panel at the results")
	await _frames(2)
	assert_true(scene.player.are_controls_locked(), "the player stays locked at the results after the panel closes")
	await _tap_key(KEY_ENTER)
	await _frames(5)
	assert_eq(scene.shift_index, 1, "CONFIRM on the results starts the next shift")
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the next shift is on the board")
	assert_false(scene.player.are_controls_locked(), "the player has control on the next board")
	print("settings: panel open -> CONFIRM at the gate blocked, drift %.4f m, jump %.4f m, BREW blocked %s; panel closed -> shift started, BREW opened, cloud %d, HOOK gave 1 rope, DROP blocked while open (%d held) then let go; results open+close -> still locked, next board unlocked" % [board_drift, board_rise, str(brew_blocked), brewed, held_while_open])


## Done when (Step 6): the scene's GroundView sits after the Weather, wears the
## town ground mesh's material, and paints the weather grid: a Drizzle cloud
## held over the Allotments for 5 s wets the cells under it and the view
## refreshes 25 times (5 s at 5 Hz).
func test_ground_view_paints_the_weather_grid_and_takes_over_the_ground_mesh() -> void:
	var scene: ShiftScene = await _make_scene()
	assert_not_null(scene.ground_view, "the scene has a GroundView")
	assert_not_null(scene.weather, "the scene has a Weather")
	if scene.ground_view == null or scene.weather == null:
		return
	assert_eq(scene.weather.ground_view, scene.ground_view, "the weather paints the scene's GroundView")
	var order: Array[Node] = scene.get_children()
	assert_gt(order.find(scene.ground_view), order.find(scene.weather), "the GroundView is added after the Weather")
	var ground_mesh: MeshInstance3D = scene.town.get_node_or_null(Town.GROUND_NODE) as MeshInstance3D
	assert_not_null(ground_mesh, "the town has a ground mesh")
	if ground_mesh != null:
		assert_eq(ground_mesh.material_override, scene.ground_view.ground_material, "the town's ground mesh wears the GroundView material")
	await _start_shift(scene)
	await _place(scene, scene.brew_spot)
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "BREW at the brew spot opens the menu")
	await _tap_key(KEY_ENTER)
	var clouds: Array[CloudBody] = _clouds()
	assert_eq(clouds.size(), 1, "one cloud was brewed")
	if clouds.is_empty():
		return
	var cloud: CloudBody = clouds[0]
	assert_eq(cloud.model.element_id, "drizzle", "the default cloud is Drizzle")
	var centre: Vector3 = scene.town.plot_center("allotments")
	var at: Vector3 = Vector3(centre.x, scene.town.height_at(centre.x, centre.z) + 2.5, centre.z)
	cloud.global_position = at
	cloud.linear_velocity = Vector3.ZERO
	cloud.ground_y = scene.town.height_at(at.x, at.z)
	await _frames(1)
	var cells: PackedInt32Array = scene.weather.cells_under(cloud.global_position, cloud.size_def.drizzle_radius_m)
	assert_gt(cells.size(), 0, "the cloud covers cells over the Allotments")
	var red_before: int = _cells_with_red(scene.ground_view.grid_image, cells)
	var refresh_before: int = scene.ground_view.refresh_count
	await _frames(300)
	var red_after: int = _cells_with_red(scene.ground_view.grid_image, cells)
	var refresh_after: int = scene.ground_view.refresh_count
	var wet_min: int = scene.weather.grid.wet[cells[0]]
	for cell: int in cells:
		wet_min = mini(wet_min, scene.weather.grid.wet[cell])
	assert_eq(red_before, 0, "no cell under the cloud was painted before the cloud stood there")
	assert_eq(red_after, cells.size(), "every cell under the cloud has red in the GroundView image (%d of %d)" % [red_after, cells.size()])
	assert_gt(wet_min, 0, "the grid's wet under the cloud is above 0 (min %d)" % wet_min)
	assert_eq(refresh_after - refresh_before, 25, "300 physics ticks refresh the view 25 times (5 s at 5 Hz)")
	print("ground view: Drizzle held over the Allotments for 5 s -> %d of %d cells under it wet in the grid (min wet %d); image red 0 -> %d; refreshes +%d in 300 ticks; material on the town ground mesh %s" % [red_after, cells.size(), wet_min, red_after, refresh_after - refresh_before, str(ground_mesh != null and ground_mesh.material_override == scene.ground_view.ground_material)])
