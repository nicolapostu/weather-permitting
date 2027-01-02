extends GutTest
## P2.8a: the shift scene's smaller rules. The control lock, moor and drop with
## and without a bollard in reach, the brew menu (licensed elements, sizes,
## spawning and hooking), readying up at the gate only within 2 m, the clock and
## missing_inputs, a cloud going off reported once, and the HUD's board text
## and label sizes. Headless with --fixed-fps 60.

const SHIFT_FOLDER: String = "res://reports/test_shift_controls"
const SETTINGS_FOLDER: String = "res://reports/test_shift_controls/settings"
const SEED_VALUE: int = 2027
const PLAYER_SCENE: String = "res://src/game/player.tscn"
const CLOUD_SCENE: String = "res://src/game/cloud.tscn"
const FLOOR_HALF: float = 100.0
const MIN_FONT_PX: int = 18
const GOES_OFF_TICKS: int = 300

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content


func before_each() -> void:
	InputActions.register()
	_clear_input()
	_clear_settings_files(SETTINGS_FOLDER)


func after_each() -> void:
	_clear_input()


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _pad_event(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _send_pad(button: JoyButton, pressed: bool) -> void:
	_send(_pad_event(button, pressed))


func _release_move() -> void:
	for action: StringName in [InputActions.MOVE_FORWARD, InputActions.MOVE_BACK, InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.RUN]:
		Input.action_release(action)


func _clear_company_files(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	var dir: DirAccess = DirAccess.open(folder)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		if file_name.begins_with("company") and file_name.ends_with(".json"):
			DirAccess.remove_absolute(folder.path_join(file_name))


func _clear_settings_files(folder: String) -> void:
	for file_name: String in ["settings.json", "settings.json.tmp"]:
		var path: String = folder.path_join(file_name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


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


func _brew_default(scene: ShiftScene) -> CloudBody:
	await _place(scene, scene.brew_spot)
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "BREW at the brew spot opens the menu")
	await _tap_key(KEY_ENTER)
	assert_false(scene.is_brew_menu_open(), "CONFIRM brews a cloud and closes the menu")
	var clouds: Array[CloudBody] = _clouds()
	assert_eq(clouds.size(), 1, "one cloud was brewed")
	if clouds.is_empty():
		return null
	return clouds[0]


func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


func _label_ids(box: Node) -> Array[int]:
	var out: Array[int] = []
	if box == null:
		return out
	for child: Node in box.get_children():
		out.append(child.get_instance_id())
	return out


func _plot_bollard_index(scene: ShiftScene, address_id: String) -> int:
	var cells: PackedInt32Array = scene.town.plot_cells(address_id)
	for index: int in scene.town.bollards.size():
		if cells.has(scene.town.world_to_cell(scene.town.bollards[index])):
			return index
	return -1


func _nearest_plot(scene: ShiftScene, at: Vector3, max_m: float) -> String:
	var best: String = ""
	var best_m: float = max_m
	for address_id: String in scene.town.PLOT_ORDER:
		var centre: Vector3 = scene.town.plot_center(address_id)
		var distance: float = _horizontal_distance(at, centre)
		if distance <= best_m:
			if best == "" or distance < best_m:
				best = address_id
				best_m = distance
	return best


## Done when (ruling 4): a locked body ignores move, run, jump, hook and the
## umbrella action, keeps the umbrella's state, still takes rope pulls, sits
## and drifts with wind; unlocking restores control.
func test_control_lock_ignores_actions_but_keeps_pull_wind_and_sitting() -> void:
	var world: Node3D = Node3D.new()
	add_child_autofree(world)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(FLOOR_HALF * 2.0, 1.0, FLOOR_HALF * 2.0)
	floor_shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)
	var player: PlayerBody = (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerBody
	player.configure(_content)
	player.position = Vector3(0.0, 0.05, 0.0)
	world.add_child(player)
	await _frames(30)
	var umbrella: Umbrella = player.get_node("Umbrella") as Umbrella
	assert_not_null(umbrella, "the player scene has an umbrella")
	if umbrella == null:
		return
	assert_true(player.is_on_floor(), "the player settles on the floor")

	# 1. Unlocked: move and the umbrella work.
	Input.action_press(InputActions.MOVE_FORWARD)
	Input.action_press(InputActions.UMBRELLA)
	await _frames(30)
	Input.action_release(InputActions.MOVE_FORWARD)
	var moved: float = -player.global_position.z
	assert_gt(moved, 0.5, "unlocked, MOVE_FORWARD walks the body (%.2f m)" % moved)
	assert_true(umbrella.is_open, "unlocked, UMBRELLA opens the umbrella")
	Input.action_release(InputActions.UMBRELLA)
	await _frames(5)
	assert_false(umbrella.is_open, "releasing UMBRELLA closes it again")

	# 2. Locked: move, run and jump are ignored; the umbrella keeps its state.
	Input.action_press(InputActions.UMBRELLA)
	await _frames(2)
	assert_true(umbrella.is_open, "the umbrella is open before locking")
	player.set_controls_locked(true)
	assert_true(player.are_controls_locked(), "are_controls_locked reports true")
	Input.action_release(InputActions.UMBRELLA)
	var lock_point: Vector3 = player.global_position
	var lock_y: float = lock_point.y
	var peak_y: float = lock_y
	Input.action_press(InputActions.MOVE_FORWARD)
	Input.action_press(InputActions.RUN)
	_send(_key_event(KEY_SPACE, true))
	await _frames(1)
	_send(_key_event(KEY_SPACE, false))
	for i: int in 30:
		await _frames(1)
		peak_y = maxf(peak_y, player.global_position.y)
	var drift: float = _horizontal_distance(player.global_position, lock_point)
	assert_lte(drift, 0.05, "locked, move and run do nothing (%.4f m)" % drift)
	assert_lte(peak_y - lock_y, 0.05, "locked, jump does nothing (rose %.4f m)" % (peak_y - lock_y))
	assert_true(umbrella.is_open, "locked, the umbrella keeps its open state after UMBRELLA is released")
	Input.action_release(InputActions.MOVE_FORWARD)
	Input.action_release(InputActions.RUN)

	# 3. Hook is ignored while locked and works once unlocked.
	player.set_controls_locked(false)
	await _frames(2)
	assert_false(umbrella.is_open, "unlocked with UMBRELLA released, the umbrella closes")
	var cloud: CloudBody = (load(CLOUD_SCENE) as PackedScene).instantiate() as CloudBody
	cloud.configure(_content, "s", "drizzle")
	cloud.position = player.global_position + Vector3.UP * 2.5
	cloud.ground_y = 0.0
	cloud.set_physics_process(false)
	world.add_child(cloud)
	await _frames(2)
	player.set_controls_locked(true)
	_send(_key_event(KEY_E, true))
	await _frames(1)
	_send(_key_event(KEY_E, false))
	await _frames(2)
	assert_true(cloud.ropes.is_empty(), "locked, HOOK takes no rope")
	player.set_controls_locked(false)
	_send(_key_event(KEY_E, true))
	await _frames(1)
	_send(_key_event(KEY_E, false))
	await _frames(2)
	assert_eq(cloud.ropes.size(), 1, "unlocked, HOOK takes a rope")
	if cloud.ropes.size() == 1:
		assert_true(cloud.ropes[0].has_handler(player), "the player holds the rope")
		cloud.ropes[0].drop(player)
	cloud.queue_free()
	await _frames(2)

	# 4. A rope pull still moves a locked body.
	player.set_controls_locked(true)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	await _frames(5)
	var pull_start: Vector3 = player.global_position
	for i: int in 30:
		player.apply_pull(Vector3(2800.0, 0.0, 0.0))
		await _frames(1)
	var pulled: float = player.global_position.x - pull_start.x
	assert_gt(pulled, 0.5, "locked, a rope pull still moves the body (%.2f m)" % pulled)

	# 5. Wind still drifts a locked body; sitting still runs out.
	player.global_position = Vector3(-20.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	await _frames(5)
	var wind_start: Vector3 = player.global_position
	player.wind = Vector3(3.0, 0.0, 0.0)
	await _frames(60)
	var wind_drift: float = player.global_position.x - wind_start.x
	assert_gt(wind_drift, 0.3, "locked, wind still drifts the body (%.2f m in 1 s)" % wind_drift)
	player.wind = Vector3.ZERO
	player.sit_down(0.2)
	assert_true(player.is_sitting(), "sit_down works while locked")
	await _frames(20)
	assert_false(player.is_sitting(), "the sit runs out while locked")

	# 6. Unlocking restores control.
	var unlock_start: Vector3 = player.global_position
	player.set_controls_locked(false)
	Input.action_press(InputActions.MOVE_RIGHT)
	await _frames(20)
	Input.action_release(InputActions.MOVE_RIGHT)
	var after_unlock: float = player.global_position.x - unlock_start.x
	assert_gt(after_unlock, 0.5, "unlocked, MOVE_RIGHT walks again (%.2f m)" % after_unlock)
	print("control lock: locked drifts %.4f m under move+run, rises %.4f m on jump, keeps umbrella open, takes no hook; pull moved %.2f m, wind %.2f m in 1 s, sit ran out; unlocked walked %.2f m" % [drift, peak_y - lock_y, pulled, wind_drift, after_unlock])


## Done when (ruling 5): MOOR ties every held rope to the nearest bollard within
## 1.5 m horizontally, does nothing with none in reach, and both MOOR and DROP
## are refused while sitting or control-locked.
func test_moor_and_drop_with_and_without_a_bollard_in_reach() -> void:
	var scene: ShiftScene = await _make_scene()
	await _start_shift(scene)
	var cloud: CloudBody = await _brew_default(scene)
	assert_not_null(cloud, "a cloud was brewed")
	if cloud == null:
		return
	await _tap_key(KEY_E)
	assert_eq(scene.held_ropes().size(), 1, "HOOK takes the brewed cloud's rope")
	var rope: Rope = cloud.ropes[0]

	# No bollard in reach at the middle of the Allotments plot.
	await _place(scene, scene.town.plot_center("allotments"))
	assert_eq(scene.nearest_bollard_in_reach(), -1, "no bollard within 1.5 m of the plot centre")
	assert_false(scene.hud.visible_hint_texts().has(_content.text("shift.hud.moor_hint")), "no moor hint without a bollard in reach")
	await _tap_key(KEY_R)
	assert_false(rope.is_moored(), "MOOR with no bollard in reach does nothing")
	assert_true(rope.has_handler(scene.player), "the rope is still held")

	# Next to the Allotments top bollard, 1.0 m away.
	var index: int = _plot_bollard_index(scene, "allotments")
	assert_gte(index, 0, "the Allotments has a bollard")
	var top: Vector3 = scene.town.bollards[index]
	await _place(scene, top + Vector3(1.0, 0.0, 0.0))
	assert_gte(scene.nearest_bollard_in_reach(), 0, "a bollard is in reach 1.0 m away")
	assert_true(scene.hud.visible_hint_texts().has(_content.text("shift.hud.moor_hint")), "the moor hint shows near a bollard while holding a rope")
	await _tap_key(KEY_R)
	assert_true(rope.is_moored(), "MOOR moors the held rope to the bollard")
	assert_false(rope.has_handler(scene.player), "the player no longer holds the moored rope")
	assert_true(scene.held_ropes().is_empty(), "no rope is held after mooring")
	assert_false(scene.hud.visible_hint_texts().has(_content.text("shift.hud.moor_hint")), "the moor hint hides once the rope is moored")

	# Hook the moored cloud again (unmoors it), then DROP it.
	await _frames(10)
	await _tap_key(KEY_E)
	assert_eq(scene.held_ropes().size(), 1, "HOOK takes the moored rope again")
	assert_false(rope.is_moored(), "taking a moored rope unmoor it")
	await _tap_key(KEY_G)
	assert_true(scene.held_ropes().is_empty(), "DROP lets go of the held rope")
	assert_true(cloud.is_dropped(), "the cloud is dropped")

	# Hook it again near the bollard, then check refusals with a bollard in reach.
	await _frames(2)
	await _tap_key(KEY_E)
	assert_eq(scene.held_ropes().size(), 1, "HOOK takes the dropped cloud again")

	# Control lock from the brew menu: MOOR and DROP are refused.
	await _place(scene, scene.brew_spot)
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "the brew menu opens at the brew spot")
	assert_true(scene.player.are_controls_locked(), "the brew menu locks the player")
	await _place(scene, top + Vector3(1.0, 0.0, 0.0))
	assert_gte(scene.nearest_bollard_in_reach(), 0, "a bollard is in reach while locked")
	await _tap_key(KEY_R)
	assert_false(rope.is_moored(), "MOOR is refused while controls are locked")
	await _tap_key(KEY_G)
	assert_eq(scene.held_ropes().size(), 1, "DROP is refused while controls are locked")
	await _tap_key(KEY_B)
	assert_false(scene.is_brew_menu_open(), "BREW closes the menu without brewing")
	assert_false(scene.player.are_controls_locked(), "closing the menu unlocks the player")
	assert_eq(_clouds().size(), 1, "closing the menu brewed no cloud")

	# Sitting: MOOR and DROP are refused.
	scene.player.sit_down(0.3)
	assert_true(scene.player.is_sitting(), "the player sits")
	await _tap_key(KEY_R)
	assert_false(rope.is_moored(), "MOOR is refused while sitting")
	await _tap_key(KEY_G)
	assert_eq(scene.held_ropes().size(), 1, "DROP is refused while sitting")
	await _frames(25)
	assert_false(scene.player.is_sitting(), "the sit is over")
	await _tap_key(KEY_R)
	assert_true(rope.is_moored(), "MOOR works once the player is up")
	await _frames(2)
	await _tap_key(KEY_E)
	assert_eq(scene.held_ropes().size(), 1, "HOOK takes the moored rope again")
	await _tap_key(KEY_G)
	assert_true(scene.held_ropes().is_empty(), "DROP works once the player is up")
	print("moor and drop: no bollard in reach -> no moor and no hint; 1.0 m from a bollard -> moored with hint, held ropes 0; locked and sitting refuse both; unlocked moor and drop work")


## Done when (ruling 6): the brew menu offers only licensed elements and sizes
## up to the largest cloud, chooses with the move actions, brews on CONFIRM,
## closes on BREW without brewing, spawns the cloud 2.5 m above the brew spot
## with full volume and mood 0, adds it to the weather and leaves it rope-less
## until hooked.
func test_brew_menu_choices_spawn_cloud_and_respect_permits() -> void:
	var scene: ShiftScene = await _make_scene()
	await _start_shift(scene)
	# The brew hint shows within 2.5 m of the brew spot and not farther.
	await _place(scene, scene.brew_spot)
	assert_true(scene.near_brew_spot(), "the brew spot is within 2.5 m")
	assert_true(scene.hud.visible_hint_texts().has(_content.text("shift.hud.brew_hint")), "the brew hint shows within 2.5 m")
	await _place(scene, scene.brew_spot + Vector3(3.0, 0.0, 0.0))
	assert_false(scene.near_brew_spot(), "3.0 m away is outside the brew spot")
	assert_false(scene.hud.visible_hint_texts().has(_content.text("shift.hud.brew_hint")), "no brew hint 3.0 m away")
	await _place(scene, scene.brew_spot)

	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "BREW opens the brew menu")
	assert_true(scene.player.are_controls_locked(), "the brew menu locks the player's controls")
	assert_eq(", ".join(PackedStringArray(scene.brew_menu_element_ids())), "drizzle, breeze", "only licensed elements are offered")
	assert_eq(", ".join(PackedStringArray(scene.brew_menu_size_ids())), "s, m", "sizes run up to the solo largest cloud M")
	assert_eq(scene.brew_menu_element_id(), "drizzle", "the menu opens on the first licensed element")
	assert_eq(scene.brew_menu_size_id(), "s", "the menu opens on the smallest size")
	var menu_texts: Array[String] = scene.hud.brew_menu_texts()
	assert_true(menu_texts.has(_content.text("shift.brew.element") % _content.text("element.drizzle.name")), "the menu names Drizzle")
	assert_true(menu_texts.has(_content.text("shift.brew.size") % _content.text("cloud.size.s.name")), "the menu names Small")
	assert_true(scene.hud.is_brew_menu_visible(), "the brew panel shows while the menu is open")

	# Up and Down choose the element; Left and Right choose the size.
	await _tap_key(KEY_S)
	assert_eq(scene.brew_menu_element_id(), "breeze", "Down chooses Breeze")
	assert_true(scene.hud.brew_menu_texts().has(_content.text("shift.brew.element") % _content.text("element.breeze.name")), "the menu shows Breeze")
	await _tap_key(KEY_S)
	assert_eq(scene.brew_menu_element_id(), "drizzle", "Down wraps around to Drizzle")
	await _tap_key(KEY_W)
	assert_eq(scene.brew_menu_element_id(), "breeze", "Up wraps to the last licensed element")
	await _tap_key(KEY_D)
	assert_eq(scene.brew_menu_size_id(), "m", "Right chooses M")
	await _tap_key(KEY_D)
	assert_eq(scene.brew_menu_size_id(), "s", "Right wraps back to S")
	await _tap_key(KEY_A)
	assert_eq(scene.brew_menu_size_id(), "m", "Left wraps to M")
	await _tap_key(KEY_A)
	assert_eq(scene.brew_menu_size_id(), "s", "Left wraps to S")

	# BREW closes the menu without brewing.
	await _tap_key(KEY_B)
	assert_false(scene.is_brew_menu_open(), "BREW closes the menu")
	assert_false(scene.player.are_controls_locked(), "closing the menu unlocks the player")
	assert_false(scene.hud.is_brew_menu_visible(), "the brew panel hides when closed")
	assert_eq(_clouds().size(), 0, "BREW without CONFIRM brews no cloud")

	# Brew M Breeze with CONFIRM.
	await _tap_key(KEY_B)
	await _tap_key(KEY_S)
	await _tap_key(KEY_D)
	assert_eq(scene.brew_menu_element_id(), "breeze", "Breeze chosen")
	assert_eq(scene.brew_menu_size_id(), "m", "M chosen")
	await _tap_key(KEY_ENTER)
	assert_false(scene.is_brew_menu_open(), "CONFIRM closes the menu after brewing")
	assert_false(scene.player.are_controls_locked(), "the player is unlocked after brewing")
	var clouds: Array[CloudBody] = _clouds()
	assert_eq(clouds.size(), 1, "one cloud was brewed")
	if clouds.is_empty():
		return
	var cloud: CloudBody = clouds[0]
	assert_eq(cloud.model.element_id, "breeze", "the chosen element is brewed")
	assert_eq(cloud.model.size_id, "m", "the chosen size is brewed")
	assert_almost_eq(cloud.model.volume, cloud.size_def.rain_s, 0.0001, "the cloud has full volume")
	assert_almost_eq(cloud.model.mood, 0.0, 0.0001, "the cloud has mood 0")
	var offset: Vector3 = cloud.global_position - (scene.brew_spot + Vector3.UP * 2.5)
	assert_lte(Vector2(offset.x, offset.z).length(), 0.05, "spawned above the brew spot")
	assert_almost_eq(offset.y, 0.0, 0.3, "spawned 2.5 m above the brew spot")
	assert_true(cloud.ropes.is_empty(), "no rope until hooked")
	await _tap_key(KEY_E)
	assert_eq(cloud.ropes.size(), 1, "the brewed cloud can be hooked")
	if cloud.ropes.size() == 1:
		assert_true(cloud.ropes[0].has_handler(scene.player), "the player holds the brewed cloud")
	await _tap_key(KEY_G)
	assert_true(cloud.is_dropped(), "the cloud is dropped again")

	# A brewed Drizzle is added to the weather and wets the ground under it.
	await _frames(90)
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "the menu opens again")
	await _tap_key(KEY_ENTER)
	var after: Array[CloudBody] = _clouds()
	assert_eq(after.size(), 2, "a second cloud was brewed")
	var wet_cells: int = 0
	if after.size() == 2:
		var drizzle: CloudBody = after[1]
		assert_eq(drizzle.model.element_id, "drizzle", "the default element is Drizzle")
		assert_eq(drizzle.model.size_id, "s", "the default size is S")
		var step_before: int = scene.weather.step_count
		for i: int in 20:
			await _frames(1)
			if scene.weather.step_count > step_before:
				break
		assert_gt(scene.weather.step_count, step_before, "the weather stepped")
		for cell: int in scene.weather.cells_under(drizzle.global_position, drizzle.size_def.drizzle_radius_m):
			if scene.weather.grid.wet[cell] > 0:
				wet_cells += 1
		assert_gt(wet_cells, 0, "the brewed Drizzle is in the weather and wets the ground under it")

	# A permit bought later adds its element to the menu.
	scene.company.money = 300
	var bought: Company.Purchase = scene.company.buy_permit("sun")
	assert_true(bought.ok, "the company can buy the Sun permit for 300 bob")
	await _place(scene, scene.brew_spot)
	await _tap_key(KEY_B)
	assert_eq(", ".join(PackedStringArray(scene.brew_menu_element_ids())), "drizzle, breeze, sun", "a licensed Sun permit adds Sun to the menu")
	assert_eq(", ".join(PackedStringArray(scene.brew_menu_size_ids())), "s, m", "the size list stays up to M solo")
	await _tap_key(KEY_B)
	assert_false(scene.is_brew_menu_open(), "the menu closes again")
	print("brew menu: elements drizzle, breeze (plus sun with its permit); sizes s, m; wraps; BREW closes without brewing; CONFIRM brewed M Breeze (volume %.1f, mood %.1f) 2.5 m up, hooked and dropped; brewed S Drizzle wetted %d cells under it" % [cloud.size_def.rain_s, cloud.model.mood, wet_cells])


## Done when (ruling 10): the board panel lists the board tickets and the ready
## hint, every label is at least 18 px, and CONFIRM starts the shift only
## within 2 m of the gate.
func test_ready_at_the_gate_only_within_2m_and_board_panel_texts() -> void:
	var scene: ShiftScene = await _make_scene()
	assert_true(scene.hud.board_visible(), "the board panel shows in the board phase")
	assert_false(scene.hud.hud_visible(), "the shift HUD is hidden in the board phase")
	assert_false(scene.hud.results_visible(), "the results panel is hidden in the board phase")
	var board_texts: Array[String] = scene.hud.board_texts()
	assert_true(board_texts.has(_content.text("shift.board.title")), "the board shows its title")
	var ticket: TicketBook.Ticket = scene.shift.tickets[0]
	assert_eq(ticket.line_id, "allotments_soak", "the first shift's board ticket is pinned")
	var address_name: String = _content.text(_content.address("allotments").name_key)
	var expected: String = _content.text("shift.board.ticket") % [address_name, _content.text(ticket.text_key), _content.text("template.soak.name")]
	assert_true(board_texts.has(expected), "the board lists address, ticket text and template name: %s" % expected)
	assert_true(board_texts.has(_content.text("shift.board.ready_hint")), "the board shows the hint to ready up at the gate")
	var labels: Array[Node] = scene.hud.find_children("*", "Label", true, false)
	assert_gt(labels.size(), 0, "the HUD has labels")
	var too_small: Array[String] = []
	for node: Node in labels:
		var label: Label = node as Label
		if label != null and label.get_theme_font_size("font_size") < MIN_FONT_PX:
			too_small.append(label.text)
	assert_eq(too_small.size(), 0, "labels smaller than %d px: %s" % [MIN_FONT_PX, str(too_small)])
	var spawn_distance: float = _horizontal_distance(scene.player.global_position, scene.gate_position)
	assert_gt(spawn_distance, 2.0, "the player spawns more than 2 m from the gate (%.1f m)" % spawn_distance)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "CONFIRM at the spawn does nothing")
	await _place(scene, scene.gate_position + Vector3(0.0, 0.0, 2.3))
	var far_distance: float = _horizontal_distance(scene.player.global_position, scene.gate_position)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "CONFIRM %.1f m from the gate does nothing" % far_distance)
	await _place(scene, scene.gate_position + Vector3(1.8, 0.0, 0.0))
	var near_distance: float = _horizontal_distance(scene.player.global_position, scene.gate_position)
	assert_lte(near_distance, 2.0, "%.1f m from the gate is within reach" % near_distance)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "CONFIRM %.1f m from the gate starts the shift" % near_distance)
	assert_false(scene.hud.board_visible(), "the board hides when the shift starts")
	assert_true(scene.hud.hud_visible(), "the shift HUD shows")
	assert_true(scene.hud.event_texts().has(_content.text("shift.event.started")), "shift.started is shown on the HUD")
	assert_almost_eq(scene.shift.time_s, 0.0, 0.3, "the shift clock starts at 0")
	print("gate: board panel %d lines, smallest label font %d px; CONFIRM at spawn (%.1f m) and at %.1f m does nothing, at %.1f m starts the shift" % [board_texts.size(), scene.hud.min_font_size(), spawn_distance, far_distance, near_distance])


## Done when (ruling 8): the ground steps once per 1/5 s of shift time,
## shift.time_s is step_count / step_hz, and missing_inputs stays 0.
func test_clock_steps_the_ground_and_missing_inputs_stays_zero() -> void:
	var scene: ShiftScene = await _make_scene()
	await _start_shift(scene)
	var step_hz: float = float(_content.tuning.ground.step_hz)
	assert_eq(_content.tuning.ground.step_hz, 5, "the ground steps 5 times a second")
	var window: int = 600
	var steps_seen: int = 0
	var last_step: int = scene.weather.step_count
	var start_time: float = scene.shift.time_s
	for tick: int in window:
		await _frames(1)
		var now: int = scene.weather.step_count
		if now != last_step:
			assert_eq(now - last_step, 1, "ground steps never skip or repeat")
			steps_seen += now - last_step
			last_step = now
			assert_almost_eq(scene.shift.time_s, float(now) / step_hz, 0.000001, "shift time is step_count / step_hz at step %d" % now)
		assert_eq(scene.shift.missing_inputs, 0, "missing_inputs is 0 while the shift runs")
	assert_eq(steps_seen, window / 12, "one ground step per 12 physics ticks (0.2 s) over %d ticks" % window)
	assert_eq(scene.missing_inputs_total, 0, "missing_inputs summed over every step is 0")
	assert_almost_eq(scene.shift.time_s - start_time, 10.0, 0.0001, "600 ticks advanced the clock by 10 s")
	assert_almost_eq(scene.shift.time_s, float(scene.weather.step_count) / step_hz, 0.000001, "the clock matches the weather step count")
	print("clock: %d physics ticks -> %d ground steps, time_s %.1f (from %.1f), missing_inputs %d (total %d)" % [window, steps_seen, scene.shift.time_s, start_time, scene.shift.missing_inputs, scene.missing_inputs_total])


## Done when (ruling 9): a cloud going off is reported once, at the nearest
## plot centre within 8 m horizontally.
func test_cloud_going_off_is_reported_once_at_the_nearest_plot() -> void:
	var scene: ShiftScene = await _make_scene()
	await _start_shift(scene)
	var cloud: CloudBody = await _brew_default(scene)
	assert_not_null(cloud, "a cloud was brewed")
	if cloud == null:
		return
	await _frames(2)
	assert_eq(_nearest_plot(scene, cloud.global_position, 8.0), "depot", "the brew spot is nearest the Depot plot centre")
	cloud.model.mood = float(_content.weather.mood.goes_off_at) + 1.0
	await _frames(1)
	assert_true(cloud.model.is_going_off(), "mood above goes_off_at starts the cloud going off")
	await _frames(GOES_OFF_TICKS)
	assert_false(cloud.model.is_going_off(), "the cloud finishes going off")
	assert_true(scene.shift.end_early("shift.end_reason.player_quit"), "end_early ends the shift for the test")
	await _frames(2)
	assert_eq(scene.shift.phase, ShiftModel.Phase.RESULTS, "the scene shows the results")
	var results: ShiftModel.Results = scene.shift.results()
	var reports: int = 0
	var address: String = "unset"
	var report_cost: int = -1
	for entry: ShiftModel.EchoEntry in results.echo:
		if entry.kind == ShiftModel.LOG_CLOUD_WENT_OFF:
			reports += 1
			address = entry.address_id
			report_cost = entry.cost_bob
	assert_eq(reports, 1, "one going-off cloud is reported exactly once")
	assert_eq(address, "depot", "the report names the nearest plot within 8 m")
	assert_eq(report_cost, 0, "the report costs no tip: no ticket is at the Depot")
	assert_eq(results.headline_key, ShiftModel.HEADLINE_TICKET_UNFINISHED, "the headline follows the worst-cost entry: three unfinished tickets outweigh the zero-cost cloud report")
	print("went off: 300 ticks across one going-off cloud -> %d report at '%s' (cost %d bob), headline %s" % [reports, address, report_cost, results.headline_key])


## Done when (ruling 9): with no plot centre within 8 m the report carries no
## address.
func test_cloud_going_off_far_from_any_plot_reports_no_address() -> void:
	var scene: ShiftScene = await _make_scene()
	await _start_shift(scene)
	var cloud: CloudBody = await _brew_default(scene)
	assert_not_null(cloud, "a cloud was brewed")
	if cloud == null:
		return
	var far_at: Vector3 = Vector3(-30.0, scene.town.height_at(-30.0, 20.0) + 2.5, 20.0)
	cloud.global_position = far_at
	assert_eq(_nearest_plot(scene, far_at, 8.0), "", "the far spot has no plot centre within 8 m")
	cloud.model.mood = float(_content.weather.mood.goes_off_at) + 1.0
	await _frames(1)
	assert_true(cloud.model.is_going_off(), "the cloud starts going off")
	await _frames(GOES_OFF_TICKS)
	assert_true(scene.shift.end_early("shift.end_reason.player_quit"), "end_early ends the shift for the test")
	await _frames(2)
	var results: ShiftModel.Results = scene.shift.results()
	var reports: int = 0
	var address: String = "unset"
	for entry: ShiftModel.EchoEntry in results.echo:
		if entry.kind == ShiftModel.LOG_CLOUD_WENT_OFF:
			reports += 1
			address = entry.address_id
	assert_eq(reports, 1, "reported once")
	assert_eq(address, "", "no address when every plot centre is farther than 8 m")
	print("went off: a cloud far from every plot -> %d report with address_id '%s'" % [reports, address])


## Done when (M1): a cloud still held at the bell lets go of the player when
## the next shift starts, so running is at the full run speed again on the next
## board and is_holding_heavy() is false, for an M cloud and for an S cloud.
func test_a_cloud_held_at_the_bell_releases_the_player_for_the_next_shift() -> void:
	var run_mps: float = _content.tuning.player.run_mps
	var walk_mps: float = _content.tuning.player.walk_mps
	assert_gt(run_mps, walk_mps, "running is faster than walking")
	for size_id: String in ["m", "s"]:
		var label: String = size_id.to_upper()
		var folder: String = SHIFT_FOLDER.path_join("bell_" + size_id)
		_clear_company_files(folder)
		var scene: ShiftScene = Boot.build_shift(_content, SEED_VALUE, folder)
		assert_not_null(scene, "%s: Boot.build_shift returns a ShiftScene" % label)
		if scene == null:
			continue
		scene.settings_folder = folder.path_join("settings")
		add_child(scene)
		await _frames(3)
		await _start_shift(scene)
		# Brew the cloud and take its rope, then end the shift with it still held.
		await _place(scene, scene.brew_spot)
		await _tap_key(KEY_B)
		assert_true(scene.is_brew_menu_open(), "%s: BREW opens the brew menu" % label)
		if size_id == "m":
			await _tap_key(KEY_D)
			assert_eq(scene.brew_menu_size_id(), "m", "Right chooses M")
		await _tap_key(KEY_ENTER)
		var clouds: Array[CloudBody] = _clouds()
		assert_eq(clouds.size(), 1, "%s: one cloud was brewed" % label)
		if clouds.is_empty():
			remove_child(scene)
			scene.free()
			continue
		var cloud: CloudBody = clouds[0]
		assert_eq(cloud.model.size_id, size_id, "%s: the brewed cloud has the chosen size" % label)
		await _frames(2)
		await _tap_key(KEY_E)
		assert_eq(scene.held_ropes().size(), 1, "%s: the player holds the cloud at the bell" % label)
		assert_eq(scene.player.is_holding_heavy(), size_id == "m", "%s: is_holding_heavy while held" % label)
		assert_true(scene.shift.end_early("shift.end_reason.player_quit"), "%s: end_early ends the shift" % label)
		await _frames(3)
		assert_eq(scene.shift.phase, ShiftModel.Phase.RESULTS, "%s: the results show" % label)
		assert_true(scene.hud.results_visible(), "%s: the results panel is visible" % label)
		assert_true(scene.held_ropes().size() == 1, "%s: the rope is still in the player's hand at the results" % label)
		await _tap_key(KEY_ENTER)
		await _frames(5)
		assert_eq(scene.shift_index, 1, "%s: CONFIRM on the results starts the next shift" % label)
		assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "%s: the next shift starts on the board" % label)
		assert_eq(_clouds().size(), 0, "%s: the clouds are cleared for the next shift" % label)
		assert_true(scene.held_ropes().is_empty(), "%s: the cleared cloud's rope is no longer held" % label)
		assert_false(scene.player.is_holding_heavy(), "%s: is_holding_heavy is false on the next board" % label)
		assert_true(scene.player._held_sizes.is_empty(), "%s: the player remembers no held rope sizes on the next board" % label)
		# Run forward from the spawn: RUN and MOVE_FORWARD at the full run speed.
		await _frames(5)
		Input.action_press(InputActions.RUN)
		Input.action_press(InputActions.MOVE_FORWARD)
		await _frames(30)
		var flat_speed: float = Vector2(scene.player.velocity.x, scene.player.velocity.z).length()
		var from: Vector3 = scene.player.global_position
		await _frames(10)
		var moved: float = _horizontal_distance(from, scene.player.global_position)
		_release_move()
		await _frames(2)
		assert_almost_eq(flat_speed, run_mps, 0.4, "%s: RUN + MOVE_FORWARD runs at %.1f m/s, not the walk %.1f m/s (measured %.3f)" % [label, run_mps, walk_mps, flat_speed])
		assert_gt(flat_speed, walk_mps + 1.0, "%s: the player is faster than walking (%.3f m/s)" % [label, flat_speed])
		assert_gt(moved, 0.85, "%s: 10 physics ticks of running cover about 1.0 m (%.3f m)" % [label, moved])
		assert_lt(moved, 1.15, "%s: 10 physics ticks of running cover about 1.0 m (%.3f m)" % [label, moved])
		print("bell release: %s cloud held at the bell -> next board holding_heavy %s, run speed %.3f m/s (walk %.1f, run %.1f), %.3f m in 10 ticks" % [label, str(scene.player.is_holding_heavy()), flat_speed, walk_mps, run_mps, moved])
		remove_child(scene)
		scene.free()
		_clear_input()
		await _frames(2)


## Done when (M2): set_tickets keeps the same Labels and does not raise
## ticket_rebuild_count when nothing it shows has changed; a changed quality,
## done flag or ticket count rebuilds and the text changes.
func test_set_tickets_rebuilds_only_when_a_line_would_read_differently() -> void:
	var scene: ShiftScene = await _make_scene()
	await _start_shift(scene)
	var tickets: Array[TicketBook.Ticket] = scene.shift.tickets
	assert_gte(tickets.size(), 1, "the board has at least one ticket")
	if tickets.is_empty():
		return
	var box: Node = scene.hud.find_child("TicketBox", true, false)
	assert_not_null(box, "the HUD has a TicketBox")
	if box == null:
		return
	var ticket: TicketBook.Ticket = tickets[0]
	var address_name: String = _content.text(_content.address(ticket.address_id).name_key)
	scene.hud.set_tickets(tickets)
	var count_before: int = scene.hud.ticket_rebuild_count
	var ids_before: Array[int] = _label_ids(box)
	assert_eq(ids_before.size(), tickets.size(), "one label per ticket")
	scene.hud.set_tickets(tickets)
	scene.hud.set_tickets(tickets)
	assert_eq(scene.hud.ticket_rebuild_count, count_before, "two set_tickets calls with no change do not rebuild")
	assert_eq(_label_ids(box), ids_before, "two set_tickets calls with no change keep the same Label instances")
	ticket.quality = 0.5
	scene.hud.set_tickets(tickets)
	assert_eq(scene.hud.ticket_rebuild_count, count_before + 1, "a changed quality rebuilds once")
	assert_ne(_label_ids(box), ids_before, "the rebuilt line is a new Label instance")
	var quality_text: String = _content.text("shift.hud.ticket_line") % [address_name, _content.text("shift.hud.quality") % 50]
	assert_eq((box.get_child(0) as Label).text, quality_text, "the line reads 50%% quality")
	ticket.done = true
	ticket.quality = 1.0
	scene.hud.set_tickets(tickets)
	assert_eq(scene.hud.ticket_rebuild_count, count_before + 2, "a changed done flag rebuilds once")
	var done_text: String = _content.text("shift.hud.ticket_line") % [address_name, _content.text("shift.hud.done")]
	assert_eq((box.get_child(0) as Label).text, done_text, "the line reads done")
	var empty: Array[TicketBook.Ticket] = []
	var count_two: int = scene.hud.ticket_rebuild_count
	scene.hud.set_tickets(empty)
	assert_eq(scene.hud.ticket_rebuild_count, count_two + 1, "a changed ticket count rebuilds")
	assert_eq(box.get_child_count(), 0, "no labels for no tickets")
	scene.hud.set_tickets(tickets)
	assert_eq(scene.hud.ticket_rebuild_count, count_two + 2, "the ticket coming back rebuilds")
	assert_eq((box.get_child(0) as Label).text, done_text, "the line reads done again")
	print("set_tickets: unchanged calls keep %d label(s) and counter %d; quality 0.5 -> rebuild, done -> rebuild, count change -> rebuild" % [ids_before.size(), count_before])


## Done when (M2): through the real scene, 120 physics ticks with nothing
## changing rebuild no ticket label, and a finished ticket rebuilds once.
func test_tickets_rebuild_through_the_scene_zero_times_unchanged_and_once_when_finished() -> void:
	var scene: ShiftScene = await _make_scene()
	await _start_shift(scene)
	await _frames(2)
	var before: int = scene.hud.ticket_rebuild_count
	var box: Node = scene.hud.find_child("TicketBox", true, false)
	assert_not_null(box, "the HUD has a TicketBox")
	var ids_before: Array[int] = _label_ids(box)
	await _frames(120)
	assert_eq(scene.hud.ticket_rebuild_count, before, "120 physics ticks with nothing changing raise the counter by 0")
	assert_eq(_label_ids(box), ids_before, "the ticket labels are the same instances after 120 ticks")
	var ticket: TicketBook.Ticket = scene.shift.tickets[0]
	ticket.done = true
	ticket.quality = 1.0
	await _frames(2)
	assert_eq(scene.hud.ticket_rebuild_count, before + 1, "a finished ticket raises the counter by 1")
	await _frames(30)
	assert_eq(scene.hud.ticket_rebuild_count, before + 1, "and the counter stays there while nothing else changes")
	print("set_tickets scene: 120 unchanged ticks -> +0 rebuilds (counter %d); one ticket finished -> +%d rebuild (counter %d)" % [before, scene.hud.ticket_rebuild_count - before, scene.hud.ticket_rebuild_count])


## Done when (L2): joypad A is both JUMP and CONFIRM on purpose; a CONFIRM press
## that acts (at the gate on the board, on the results) starts the shift or the
## next shift without jumping on the same press, while A during the shift
## jumps as usual.
func test_joypad_a_confirm_consumes_jump_only_when_confirm_acts() -> void:
	var scene: ShiftScene = await _make_scene()
	# 1. At the gate on the board: A starts the shift and does not jump.
	await _place(scene, scene.gate_position)
	await _frames(15)
	var gate_y: float = scene.player.global_position.y
	assert_true(scene.player.is_on_floor(), "the player stands on the floor at the gate")
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the shift starts on the board")
	_send_pad(JOY_BUTTON_A, true)
	await _frames(2)
	_send_pad(JOY_BUTTON_A, false)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "joypad A within 2 m of the gate starts the shift")
	var gate_peak_y: float = gate_y
	for i: int in 30:
		await _frames(1)
		gate_peak_y = maxf(gate_peak_y, scene.player.global_position.y)
	assert_lte(gate_peak_y - gate_y, 0.05, "A at the gate does not jump: rose %.3f m" % (gate_peak_y - gate_y))
	# 2. During the shift, far from the gate: A jumps as usual.
	await _place(scene, scene.brew_spot)
	await _frames(15)
	var shift_y: float = scene.player.global_position.y
	assert_false(scene.player.are_controls_locked(), "controls are unlocked during the shift")
	_send_pad(JOY_BUTTON_A, true)
	await _frames(2)
	_send_pad(JOY_BUTTON_A, false)
	var jump_peak_y: float = shift_y
	for i: int in 30:
		await _frames(1)
		jump_peak_y = maxf(jump_peak_y, scene.player.global_position.y)
	assert_gt(jump_peak_y - shift_y, 0.2, "during the shift joypad A jumps as usual: rose %.3f m" % (jump_peak_y - shift_y))
	# 3. On the results: A starts the next shift on the board and does not jump.
	assert_true(scene.shift.end_early("shift.end_reason.player_quit"), "end_early ends the shift")
	await _frames(4)
	assert_true(scene.hud.results_visible(), "the results show")
	var land_guard: int = 0
	while not scene.player.is_on_floor() and land_guard < 120:
		await _frames(1)
		land_guard += 1
	assert_true(scene.player.is_on_floor(), "the player has landed on the floor at the results")
	var board_peak_y: float = scene.spawn_position.y
	_send_pad(JOY_BUTTON_A, true)
	await _frames(2)
	_send_pad(JOY_BUTTON_A, false)
	assert_eq(scene.shift_index, 1, "joypad A on the results starts the next shift")
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the next shift starts on the board")
	for i: int in 30:
		await _frames(1)
		board_peak_y = maxf(board_peak_y, scene.player.global_position.y)
	assert_lte(board_peak_y - scene.spawn_position.y, 0.05, "A on the results does not jump on the next board: rose %.3f m" % (board_peak_y - scene.spawn_position.y))
	print("joypad A: at the gate starts the shift, rose %.3f m; during the shift jumps %.3f m; on the results starts the next shift, rose %.3f m above the spawn" % [gate_peak_y - gate_y, jump_peak_y - shift_y, board_peak_y - scene.spawn_position.y])


## Done when (P2.8a fix, Step 5): the scene passes its six plot addresses to
## the model, so after CONFIRM on the results every ticket on the next board is
## at an address with a plot. P2.8b exempts the second shift's one pinned
## Harbour Steps Collection ticket (its stray is brought to the Depot, not to a
## plot); every other next-board ticket is still at an address with a plot.
func test_next_shift_board_tickets_are_all_at_plot_addresses() -> void:
	var scene: ShiftScene = await _make_scene()
	var checked: int = 0
	var pinned_checked: int = 0
	var outside: Array[String] = []
	var seen: Array[String] = []
	for shift_number: int in 3:
		await _start_shift(scene)
		assert_true(scene.shift.end_early("shift.end_reason.player_quit"), "shift %d: end_early ends the shift" % shift_number)
		await _frames(3)
		assert_eq(scene.shift.phase, ShiftModel.Phase.RESULTS, "shift %d: the results show" % shift_number)
		await _tap_key(KEY_ENTER)
		await _frames(5)
		assert_eq(scene.shift_index, shift_number + 1, "CONFIRM on the results starts shift %d" % (shift_number + 1))
		assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "shift %d is on the board" % scene.shift_index)
		assert_gt(scene.shift.tickets.size(), 0, "the board of shift %d has tickets" % scene.shift_index)
		for ticket: TicketBook.Ticket in scene.shift.tickets:
			seen.append("%d:%s@%s" % [scene.shift_index, ticket.line_id, ticket.address_id])
			if scene.shift_index == 1:
				assert_eq(ticket.line_id, "harbour_steps_collection", "the second shift's board ticket is the pinned Collection line")
				assert_eq(ticket.address_id, "harbour_steps", "the pinned Collection ticket is at Harbour Steps")
				pinned_checked += 1
				continue
			checked += 1
			if scene.town.plot_cells(ticket.address_id).is_empty():
				outside.append("%d:%s@%s" % [scene.shift_index, ticket.line_id, ticket.address_id])
	assert_eq(pinned_checked, 1, "the second shift's board holds the one pinned Collection ticket")
	assert_eq(checked, 2, "one plot-filtered board ticket checked on each of shifts 1 and 3")
	assert_eq(outside.size(), 0, "every other ticket on the next boards is at an address with a plot: %s" % str(outside))
	print("scene plot filter: next boards -> %d tickets checked (%s), pinned Collection %d, %d outside the plots" % [checked, ", ".join(PackedStringArray(seen)), pinned_checked, outside.size()])
