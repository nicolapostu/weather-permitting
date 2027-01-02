extends GutTest
## P2.8a: the loop. A scripted bot plays the whole first shift from the board
## to the results and on again, through the player's own input actions only,
## twice from the same seed. The results screen must show what the shift model
## computed, and the two runs must give the same numbers. Headless with
## --fixed-fps 60.

const RUN_SEED: int = 2027
const RUN1_FOLDER: String = "res://reports/test_shift_loop_run1"
const RUN2_FOLDER: String = "res://reports/test_shift_loop_run2"
## The four 3x3 blocks of the Allotments sweep (P2.6's weather test: 33 of 45
## cells), nearest to the brew spot first with the shortest walk between.
const SOAK_BLOCKS: Array[Vector2i] = [
	Vector2i(43, 23), Vector2i(43, 25), Vector2i(40, 23), Vector2i(37, 23)
]
const SOAK_DWELL_S: float = 4.4
const STREET_LANE_X: float = -1.5
const WALK_SPEED_MPS: float = 4.0
const WALK_GAIN: float = 4.0
const WALK_TOLERANCE_M: float = 0.25
## Stand this far east of the bollard, on the street side, when mooring: within
## the 1.5 m moor reach and clear of the 0.56 m capsule-plus-bollard contact.
const BOLLARD_STAND_M: float = 0.9
const BELL_GUARD_FRAMES: int = 30000

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content


func before_each() -> void:
	InputActions.register()
	_clear_input()


func after_each() -> void:
	_clear_input()


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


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


func _release_move() -> void:
	for action: StringName in [InputActions.MOVE_FORWARD, InputActions.MOVE_BACK, InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.RUN]:
		Input.action_release(action)


func _press_axis(positive: StringName, negative: StringName, value: float) -> void:
	if value > 0.001:
		Input.action_press(positive, clampf(value, 0.0, 1.0))
		Input.action_release(negative)
	elif value < -0.001:
		Input.action_press(negative, clampf(-value, 0.0, 1.0))
		Input.action_release(positive)
	else:
		Input.action_release(positive)
		Input.action_release(negative)


## Walks the player to a world x/z through the move actions only, at a speed
## that drops as the target nears, then lets the body settle.
func _walk_to(scene: ShiftScene, at: Vector2, tolerance: float, max_frames: int) -> void:
	var frames: int = 0
	while frames < max_frames:
		var pos: Vector3 = scene.player.global_position
		var dx: float = at.x - pos.x
		var dz: float = at.y - pos.z
		var dist: float = Vector2(dx, dz).length()
		if dist <= tolerance:
			break
		var speed: float = minf(WALK_SPEED_MPS, dist * WALK_GAIN)
		var scale: float = speed / maxf(dist, 0.0001)
		_press_axis(InputActions.MOVE_RIGHT, InputActions.MOVE_LEFT, dx * scale / WALK_SPEED_MPS)
		_press_axis(InputActions.MOVE_BACK, InputActions.MOVE_FORWARD, dz * scale / WALK_SPEED_MPS)
		await _frames(1)
		frames += 1
	_release_move()
	await _frames(2)


func _clouds() -> Array[CloudBody]:
	var out: Array[CloudBody] = []
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud != null:
			out.append(cloud)
	return out


func _clear_folder(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	var dir: DirAccess = DirAccess.open(folder)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		if file_name.begins_with("company") and file_name.ends_with(".json"):
			DirAccess.remove_absolute(folder.path_join(file_name))
		if file_name.begins_with("settings.json"):
			DirAccess.remove_absolute(folder.path_join(file_name))


func _address_name(address_id: String) -> String:
	var address: AddressDef = _content.address(address_id)
	if address == null:
		return address_id
	return _content.text(address.name_key)


func _ticket_kind_name(ticket: TicketBook.Ticket) -> String:
	if ticket.template_id != "":
		var template: TicketTemplateDef = _content.tickets.template(ticket.template_id)
		return _content.text(template.name_key) if template != null else ticket.template_id
	if not ticket.keeps.is_empty():
		var keep: KeepConditionDef = _content.tickets.keep(ticket.keeps[0])
		return _content.text(keep.name_key) if keep != null else ticket.keeps[0]
	return ""


func _ticket_by_line(scene: ShiftScene, line_id: String) -> TicketBook.Ticket:
	for ticket: TicketBook.Ticket in scene.shift.tickets:
		if ticket.line_id == line_id:
			return ticket
	return null


func _result_line(results: ShiftModel.Results, line_id: String) -> ShiftModel.TicketLine:
	for line: ShiftModel.TicketLine in results.lines:
		if line.line_id == line_id:
			return line
	return null


func _plot_bollard_index(scene: ShiftScene, address_id: String, which: int) -> int:
	var cells: PackedInt32Array = scene.town.plot_cells(address_id)
	var seen: int = 0
	for index: int in scene.town.bollards.size():
		if cells.has(scene.town.world_to_cell(scene.town.bollards[index])):
			if seen == which:
				return index
			seen += 1
	return -1


## The results screen a reader expects, line by line, from the model's results
## and the content's format strings.
func _expected_results_texts(scene: ShiftScene, results: ShiftModel.Results) -> Array[String]:
	var out: Array[String] = []
	out.append(_content.text("shift.results.title"))
	for line: ShiftModel.TicketLine in results.lines:
		var ticket: TicketBook.Ticket = _ticket_by_line(scene, line.line_id)
		var name_text: String = _content.text(ticket.text_key) if ticket != null else line.line_id
		out.append(_content.text("shift.results.ticket_line") % [name_text, line.pay_bob, line.tip_bob])
	for fine: ShiftModel.FineLine in results.fines:
		var keep: KeepConditionDef = _content.tickets.keep(fine.keep_id)
		var keep_name: String = _content.text(keep.name_key) if keep != null else fine.keep_id
		out.append(_content.text("shift.results.fine_line") % [_content.text(fine.reason_key), keep_name, _address_name(fine.address_id), fine.amount_bob])
	out.append(_content.text("shift.results.pay_total") % results.pay_total_bob)
	out.append(_content.text("shift.results.tip_total") % results.tip_total_bob)
	out.append(_content.text("shift.results.fine_total") % results.fine_total_bob)
	out.append(_content.text("shift.results.overhead") % results.overhead_bob)
	out.append(_content.text("shift.results.total") % results.total_bob)
	out.append(_content.text("shift.results.echo_title"))
	out.append(_content.text(results.headline_key))
	out.append(_content.text("shift.results.again_hint"))
	return out


func _dispose(scene: ShiftScene) -> void:
	remove_child(scene)
	scene.free()
	_clear_input()


func _play_run(folder: String, label: String) -> Dictionary:
	var payload: Dictionary = {}
	_clear_folder(folder)
	var scene: ShiftScene = Boot.build_shift(_content, RUN_SEED, folder)
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return payload
	scene.settings_folder = folder.path_join("settings")
	add_child(scene)
	await _frames(5)
	var money_before: int = scene.company.money
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the run starts on the board")
	assert_eq(scene.shift_index, 0, "the first shift")
	assert_true(scene.hud.board_visible(), "the board panel shows")
	assert_false(scene.hud.hud_visible(), "the shift HUD is hidden on the board")
	assert_false(scene.hud.results_visible(), "the results panel is hidden on the board")
	assert_eq(scene.company.shifts_worked, 0, "a fresh company has no shifts worked")

	# --- board: walk to the gate and ready up with CONFIRM.
	await _walk_to(scene, Vector2(scene.gate_position.x, scene.gate_position.z), 0.4, 600)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "CONFIRM within 2 m of the gate starts the shift")
	assert_true(scene.hud.hud_visible(), "the shift HUD shows once the shift starts")
	assert_false(scene.hud.board_visible(), "the board panel hides once the shift starts")

	# --- brew an M Drizzle at the brew spot: BREW, Right (S -> M), CONFIRM.
	await _walk_to(scene, Vector2(scene.brew_spot.x, scene.brew_spot.z), 0.4, 600)
	await _frames(2)
	assert_true(scene.near_brew_spot(), "the player stands at the brew spot")
	var brew_hint_seen: bool = scene.hud.visible_hint_texts().has(_content.text("shift.hud.brew_hint"))
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "BREW opens the brew menu")
	assert_eq(scene.brew_menu_element_id(), "drizzle", "the menu opens on Drizzle")
	assert_eq(scene.brew_menu_size_id(), "s", "the menu opens on S")
	await _tap_key(KEY_D)
	assert_eq(scene.brew_menu_size_id(), "m", "Right chooses M")
	await _tap_key(KEY_ENTER)
	assert_false(scene.is_brew_menu_open(), "CONFIRM brews and closes the menu")
	var clouds: Array[CloudBody] = _clouds()
	assert_eq(clouds.size(), 1, "one cloud is brewed")
	if clouds.size() != 1:
		_dispose(scene)
		return payload
	var drizzle: CloudBody = clouds[0]
	assert_eq(drizzle.model.element_id, "drizzle", "the brewed cloud is Drizzle")
	assert_eq(drizzle.model.size_id, "m", "the brewed cloud is size M")
	await _frames(2)
	await _tap_key(KEY_E)
	assert_eq(scene.held_ropes().size(), 1, "HOOK takes the brewed cloud's rope")
	assert_true(drizzle.ropes.size() == 1 and drizzle.ropes[0].has_handler(scene.player), "the player holds the Drizzle rope")

	# --- soak the Allotments: four 3x3 blocks, nearest first.
	var soak_ticket: TicketBook.Ticket = scene.shift.tickets[0]
	assert_eq(soak_ticket.line_id, "allotments_soak", "the board ticket is the pinned Allotments soak")
	for block: Vector2i in SOAK_BLOCKS:
		if soak_ticket.done:
			break
		var at: Vector3 = scene.town.cell_to_world(block.y * GroundGrid.SIZE + block.x)
		await _walk_to(scene, Vector2(at.x, at.z), 0.3, 900)
		var dwell_end_s: float = scene.shift.time_s + SOAK_DWELL_S
		while not soak_ticket.done and scene.shift.time_s < dwell_end_s:
			await _frames(1)
	var soak_guard: int = 0
	while not soak_ticket.done and soak_guard < 1200:
		await _frames(1)
		soak_guard += 1
	assert_true(soak_ticket.done, "the Allotments soak ticket finishes")
	# let go of the spent Drizzle where it is: its rain is used up.
	await _tap_key(KEY_G)
	assert_true(scene.held_ropes().is_empty(), "DROP lets go of the Drizzle")
	await _frames(10)
	var drizzle_volume: float = drizzle.model.volume

	# --- back to the brew spot along the street; wait for the 3:00 ticket.
	await _walk_to(scene, Vector2(STREET_LANE_X, scene.player.global_position.z), 0.35, 900)
	await _walk_to(scene, Vector2(scene.brew_spot.x, scene.brew_spot.z), 0.4, 900)
	var wait_guard: int = 0
	while scene.shift.tickets.size() < 2 and wait_guard < 12000:
		await _frames(1)
		wait_guard += 1
	assert_eq(scene.shift.tickets.size(), 2, "the 3:00 ticket arrives")
	if scene.shift.tickets.size() < 2:
		_dispose(scene)
		return payload
	var clock_text: String = scene.hud.clock_text()
	var time_left_s: float = maxf(0.0, _content.tickets.shift.length_s - scene.shift.time_s)
	var left_whole: int = int(floor(time_left_s))
	assert_eq(clock_text, _content.text("shift.hud.clock") % [left_whole / 60, left_whole % 60], "the HUD clock shows the time left")
	var wind_ticket: TicketBook.Ticket = scene.shift.tickets[1]
	assert_eq(wind_ticket.line_id, "windmill_wind", "the 3:00 ticket is the pinned Windmill wind")

	# --- brew an S Breeze: BREW, Down (Drizzle -> Breeze), CONFIRM.
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "BREW opens the menu again")
	await _tap_key(KEY_S)
	assert_eq(scene.brew_menu_element_id(), "breeze", "Down chooses Breeze")
	assert_eq(scene.brew_menu_size_id(), "s", "the size stays S")
	await _tap_key(KEY_ENTER)
	clouds = _clouds()
	assert_eq(clouds.size(), 2, "a second cloud is brewed")
	var breeze: CloudBody = null
	for cloud: CloudBody in clouds:
		if cloud.model != null and cloud.model.element_id == "breeze":
			breeze = cloud
	assert_not_null(breeze, "the Breeze cloud was brewed")
	if breeze == null:
		_dispose(scene)
		return payload
	assert_eq(breeze.model.size_id, "s", "the Breeze cloud is size S")
	await _frames(2)
	await _tap_key(KEY_E)
	assert_eq(scene.held_ropes().size(), 1, "HOOK takes the Breeze cloud")
	assert_true(breeze.ropes.size() == 1 and breeze.ropes[0].has_handler(scene.player), "the player holds the Breeze rope")

	# --- haul the Breeze to the Windmill's bottom bollard and moor it.
	var bollard_index: int = _plot_bollard_index(scene, "windmill", 1)
	assert_gte(bollard_index, 0, "the Windmill has a bottom bollard")
	var bollard_top: Vector3 = scene.town.bollards[bollard_index]
	await _walk_to(scene, Vector2(STREET_LANE_X, bollard_top.z), 0.35, 900)
	await _walk_to(scene, Vector2(bollard_top.x + BOLLARD_STAND_M, bollard_top.z), 0.25, 600)
	await _frames(2)
	var moor_hint_seen: bool = scene.hud.visible_hint_texts().has(_content.text("shift.hud.moor_hint"))
	assert_gte(scene.nearest_bollard_in_reach(), 0, "a bollard is within 1.5 m of the player")
	assert_eq(scene.nearest_bollard_in_reach(), bollard_index, "the Windmill's bottom bollard is the nearest in reach")
	await _tap_key(KEY_R)
	assert_true(scene.held_ropes().is_empty(), "MOOR lets go of the Breeze rope")
	assert_true(breeze.ropes.size() == 1 and breeze.ropes[0].is_moored(), "the Breeze rope is moored to the bollard")

	# --- walk clear of the breeze and let the clock run.
	await _walk_to(scene, Vector2(STREET_LANE_X, bollard_top.z), 0.35, 900)
	await _walk_to(scene, Vector2(scene.spawn_position.x, scene.spawn_position.z), 0.4, 900)
	var wind_guard: int = 0
	while not wind_ticket.done and wind_guard < 6000:
		await _frames(1)
		wind_guard += 1
	assert_true(wind_ticket.done, "the Windmill wind ticket finishes")
	var arrival_guard: int = 0
	while scene.shift.tickets.size() < 3 and arrival_guard < 20000:
		await _frames(1)
		arrival_guard += 1
	assert_eq(scene.shift.tickets.size(), 3, "the 6:00 ticket arrives")
	if scene.shift.tickets.size() < 3:
		_dispose(scene)
		return payload
	var keep_ticket: TicketBook.Ticket = scene.shift.tickets[2]
	assert_eq(keep_ticket.line_id, "laundry_keep_dry", "the 6:00 ticket is the pinned Laundry keep dry")
	# play out the clock to the closing bell
	var bell_guard: int = 0
	while scene.shift.phase != ShiftModel.Phase.RESULTS and bell_guard < BELL_GUARD_FRAMES:
		await _frames(1)
		bell_guard += 1
	assert_eq(scene.shift.phase, ShiftModel.Phase.RESULTS, "the closing bell ends the shift")

	# --- results: the model's numbers on the screen.
	assert_almost_eq(scene.shift.time_s, 720.0, 0.0001, "the shift ends at exactly 720 s of shift time")
	assert_eq(scene.weather.step_count, 3600, "3600 ground steps over the shift")
	assert_eq(scene.missing_inputs_total, 0, "every address with a plot was asked for at every step")
	assert_true(scene.player.are_controls_locked(), "controls are locked at the results")
	assert_true(scene.hud.results_visible(), "the results panel shows")
	assert_false(scene.hud.hud_visible(), "the shift HUD hides at results")
	assert_false(scene.hud.board_visible(), "the board panel stays hidden at results")
	assert_false(scene.hud.is_brew_menu_visible(), "the brew panel is hidden at results")
	var first_shift: ShiftModel = scene.shift
	var results: ShiftModel.Results = scene.shift.results()
	var shown: Array[String] = scene.hud.results_texts()
	var expected: Array[String] = _expected_results_texts(scene, results)
	assert_eq(shown.size(), expected.size(), "the results screen has the expected number of lines: %s" % str(shown))
	for index: int in mini(shown.size(), expected.size()):
		assert_eq(shown[index], expected[index], "results line %d" % index)
	assert_eq(results.lines.size(), 3, "three ticket lines on the results")
	var soak_line: ShiftModel.TicketLine = _result_line(results, "allotments_soak")
	var wind_line: ShiftModel.TicketLine = _result_line(results, "windmill_wind")
	var keep_line: ShiftModel.TicketLine = _result_line(results, "laundry_keep_dry")
	assert_not_null(soak_line, "the results have a line for the Allotments soak")
	assert_not_null(wind_line, "the results have a line for the Windmill wind")
	assert_not_null(keep_line, "the results have a line for the Laundry keep dry")
	assert_true(soak_ticket.done and wind_ticket.done, "both template tickets are done in the model")
	if soak_line != null and wind_line != null and keep_line != null:
		assert_true(soak_line.done, "the soak is paid as done")
		assert_true(wind_line.done, "the wind is paid as done")
		assert_gt(soak_line.tip_bob, 0, "the soak earned a speed tip")
		assert_gt(wind_line.tip_bob, 0, "the wind earned a speed tip")
		assert_eq(shown.has(_content.text("shift.results.pay_total") % results.pay_total_bob), true, "pay total shown")
		assert_eq(shown.has(_content.text("shift.results.tip_total") % results.tip_total_bob), true, "tip total shown")
		assert_eq(shown.has(_content.text("shift.results.fine_total") % results.fine_total_bob), true, "fine total shown")
		assert_eq(shown.has(_content.text("shift.results.overhead") % results.overhead_bob), true, "overhead shown")
		assert_eq(shown.has(_content.text("shift.results.total") % results.total_bob), true, "total shown")
		assert_eq(results.overhead_bob, roundi(float(results.pay_total_bob + results.tip_total_bob) * _content.tuning.pay.overhead_share), "overhead is the share of pay and tips")
		assert_eq(results.total_bob, results.pay_total_bob + results.tip_total_bob - results.fine_total_bob, "total is pay + tips - fines, overhead not deducted")
	assert_true(shown.has(_content.text(results.headline_key)), "the Echo headline shows: %s" % results.headline_key)
	assert_true(shown.has(_content.text("shift.results.echo_title")), "the Echo title shows")
	assert_true(shown.has(_content.text("shift.results.again_hint")), "the hint to go again shows")
	var expected_echo_title: String = _content.text("shift.results.echo_title")
	assert_lt(shown.find(expected_echo_title), shown.size() - 1, "the Echo headline follows its title")

	# --- the HUD event log.
	var events: Array[String] = scene.hud.event_texts()
	var arrival_text: String = _content.text("shift.event.tickets") % 1
	var arrivals: int = 0
	for text: String in events:
		if text == arrival_text:
			arrivals += 1
	assert_true(events.has(_content.text("shift.event.started")), "the HUD event log shows the shift started")
	assert_eq(arrivals, 2, "the HUD event log shows both arrivals of one ticket")
	assert_true(events.has(_content.text("shift.event.finished") % _content.text(soak_ticket.text_key)), "the HUD event log shows the soak finished")
	assert_true(events.has(_content.text("shift.event.finished") % _content.text(wind_ticket.text_key)), "the HUD event log shows the wind finished")
	if keep_line != null and keep_line.done:
		assert_true(events.has(_content.text("shift.event.finished") % _content.text(keep_ticket.text_key)), "the HUD event log shows the keep finished at the bell")
	else:
		assert_false(keep_ticket.broken_keeps.is_empty(), "a keep that is not paid as done broke")
		assert_true(events.has(_content.text("shift.event.keep_broken") % [_address_name("laundry"), _content.text("keep.keep_dry.name")]), "the HUD event log shows the broken keep")
	assert_true(events.has(_content.text("shift.event.bell_warning")), "the HUD event log shows the bell warning")
	assert_true(events.has(_content.text("shift.event.bell")), "the HUD event log shows the closing bell")
	assert_true(brew_hint_seen, "the brew hint was shown at the brew spot")
	assert_true(moor_hint_seen, "the moor hint was shown holding a cloud by a bollard")

	# --- printed report of the run and the results screen.
	var keep_broken_s: String = "-"
	for record: TicketBook.BrokenKeep in keep_ticket.broken_keeps:
		keep_broken_s = "%.1f" % record.time_s
	var signature: String = "seed %d | time %.1f s steps %d missing %d drizzle_volume %.2f | soak done %s at %.1f s | wind done %s at %.1f s | keep done %s broken %s at %s s | pay %d tips %d fines %d overhead %d total %d | headline %s" % [
		RUN_SEED, scene.shift.time_s, scene.weather.step_count, scene.missing_inputs_total, drizzle_volume,
		str(soak_ticket.done), soak_ticket.finished_at_s,
		str(wind_ticket.done), wind_ticket.finished_at_s,
		str(keep_line != null and keep_line.done), str(not keep_ticket.broken_keeps.is_empty()), keep_broken_s,
		results.pay_total_bob, results.tip_total_bob, results.fine_total_bob, results.overhead_bob, results.total_bob,
		results.headline_key]
	print("shift_loop: run %s | %s" % [label, signature])
	var shown_joined: String = "\n".join(PackedStringArray(shown))
	for line_text: String in shown:
		print("shift_loop: run %s results screen | %s" % [label, line_text])
	var events_joined: String = "\n".join(PackedStringArray(events))
	for event_text: String in events:
		print("shift_loop: run %s event | %s" % [label, event_text])
	payload["signature"] = signature
	payload["results"] = shown_joined
	payload["events"] = events_joined
	payload["total"] = results.total_bob
	payload["pay"] = results.pay_total_bob
	payload["tips"] = results.tip_total_bob
	payload["fines"] = results.fine_total_bob
	payload["overhead"] = results.overhead_bob
	payload["headline"] = results.headline_key
	payload["keep_done"] = keep_line != null and keep_line.done
	payload["keep_broken_at"] = keep_broken_s

	# --- CONFIRM on the results banks the total, saves and goes again.
	await _tap_key(KEY_ENTER)
	await _frames(5)
	assert_eq(scene.shift_index, 1, "CONFIRM on the results starts the next shift")
	assert_ne(scene.shift, first_shift, "the next shift is a new ShiftModel")
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the next shift starts on the board")
	assert_true(scene.hud.board_visible(), "the board panel shows again")
	assert_false(scene.hud.results_visible(), "the results panel hides")
	assert_false(scene.player.are_controls_locked(), "controls unlock for the next shift")
	assert_eq(scene.company.money, maxi(0, money_before + results.total_bob), "the shift total is banked in bob")
	assert_eq(scene.company.shifts_worked, 1, "the shift is counted")
	assert_eq(_clouds().size(), 0, "the clouds are cleared for the next shift")
	assert_eq(scene.weather.step_count, 0, "the weather clock resets for the next shift")
	assert_eq(scene.missing_inputs_total, 0, "missing_inputs_total resets for the next shift")
	var new_board: Array[String] = scene.hud.board_texts()
	assert_true(new_board.has(_content.text("shift.board.title")), "the board shows its title again")
	assert_true(new_board.has(_content.text("shift.board.ready_hint")), "the board shows the ready hint again")
	assert_gt(scene.shift.tickets.size(), 0, "the next shift drew a board ticket")
	if not scene.shift.tickets.is_empty():
		var new_ticket: TicketBook.Ticket = scene.shift.tickets[0]
		var expected_board: String = _content.text("shift.board.ticket") % [_address_name(new_ticket.address_id), _content.text(new_ticket.text_key), _ticket_kind_name(new_ticket)]
		assert_true(new_board.has(expected_board), "the board lists the new ticket: %s" % expected_board)
		payload["next_board_ticket"] = new_ticket.line_id
	var reloaded: CompanyStore.LoadResult = CompanyStore.new(folder).load_company(_content)
	assert_true(reloaded.is_ok(), "the saved company reads back from the folder")
	assert_false(reloaded.is_new, "the save is a real save, not a new company")
	if reloaded.is_ok():
		assert_eq(reloaded.company.money, scene.company.money, "the saved money matches what was banked")
		assert_eq(reloaded.company.shifts_worked, 1, "the saved shifts_worked matches")
		payload["saved_money"] = reloaded.company.money
	payload["banked_money"] = scene.company.money
	payload["next_board_joined"] = "\n".join(PackedStringArray(new_board))
	print("shift_loop: run %s again | board ticket %s | money %d -> %d | shifts_worked %d | board: %s" % [label, str(payload.get("next_board_ticket", "")), money_before, scene.company.money, scene.company.shifts_worked, ", ".join(PackedStringArray(new_board))])
	_dispose(scene)
	await _frames(3)
	return payload


func test_the_bot_plays_the_first_shift_twice_with_the_same_numbers() -> void:
	var started_usec: int = Time.get_ticks_usec()
	var run1: Dictionary = await _play_run(RUN1_FOLDER, "1")
	var run2: Dictionary = await _play_run(RUN2_FOLDER, "2")
	var elapsed_s: float = float(Time.get_ticks_usec() - started_usec) / 1000000.0
	assert_eq(str(run1.get("signature", "")), str(run2.get("signature", "")), "two runs from the same seed give the same numbers")
	assert_eq(str(run1.get("results", "")), str(run2.get("results", "")), "the results screen reads the same in both runs")
	assert_eq(str(run1.get("events", "")), str(run2.get("events", "")), "the HUD event log is the same in both runs")
	assert_eq(str(run1.get("next_board_joined", "")), str(run2.get("next_board_joined", "")), "the board of the second shift lists the same ticket in both runs")
	assert_gt(int(run1.get("total", 0)), 0, "the first shift paid a positive total")
	assert_eq(int(run1.get("banked_money", -1)), int(run1.get("saved_money", -2)), "the banked total is what the save holds")
	print("shift_loop: two runs in %.1f s wall | pay %d tips %d fines %d overhead %d total %d | headline %s | keep done %s broken at %s | next board ticket %s" % [
		elapsed_s, int(run1.get("pay", 0)), int(run1.get("tips", 0)), int(run1.get("fines", 0)), int(run1.get("overhead", 0)), int(run1.get("total", 0)),
		str(run1.get("headline", "")), str(run1.get("keep_done", false)), str(run1.get("keep_broken_at", "")), str(run1.get("next_board_ticket", ""))])
