extends GutTest
## P2.8b: the stray storm. A scripted bot plays the second shift from the
## board to the results through the player's own input actions only, twice from
## the same seed: the second shift pins the Harbour Steps Collection ticket, a
## stray M Thunder cloud appears at the edge of town and wanders in on its own,
## the bot hooks it, hauls it to the Depot and moors it there, the Collection
## ticket finishes, the shift runs to the bell and the results screen shows
## what the shift model computed line for line. Headless with --fixed-fps 60.

const RUN_SEED: int = 2027
const RUN1_FOLDER: String = "res://reports/test_stray_storm_run1"
const RUN2_FOLDER: String = "res://reports/test_stray_storm_run2"
const SECOND_SHIFT: int = 1
const COLLECTION_LINE: String = "harbour_steps_collection"
const COLLECTION_ADDRESS: String = "harbour_steps"
const STRAY_ELEMENT: String = "thunder"
const STRAY_SIZE: String = "m"
const DEPOT_ADDRESS: String = "depot"
const STREET_LANE_X: float = -1.5
const WALK_SPEED_MPS: float = 4.0
const WALK_GAIN: float = 4.0
## Stand this far east of the bollard, on the street side, when mooring.
const BOLLARD_STAND_M: float = 0.9
const BELL_GUARD_FRAMES: int = 60000
## Hook from at most this surface gap, well inside the 5 m reach, so a stray
## that drifts during the key press still hooks.
const HOOK_GAP_MARGIN_M: float = 2.0
const SLOPE_EDGE_M: float = 6.0
const WANDER_IDLE_FRAMES: int = 60 * 30
const HOME_WAIT_FRAMES: int = 60 * 3
const DROP_WAIT_FRAMES: int = 60 * 4

var _content: Content = null
var _tracked: StrayCloud = null
var _stray_max_mood: float = 0.0
var _stray_went_off: bool = false


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content


func before_each() -> void:
	InputActions.register()
	_clear_input()
	_tracked = null
	_stray_max_mood = 0.0
	_stray_went_off = false


func after_each() -> void:
	_clear_input()
	_tracked = null


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame
		_sample_stray()


## Samples the tracked stray every frame so the test can say its mood never
## reached going off.
func _sample_stray() -> void:
	if _tracked == null or not is_instance_valid(_tracked) or _tracked.model == null:
		return
	_stray_max_mood = maxf(_stray_max_mood, _tracked.model.mood)
	if _tracked.model.is_going_off():
		_stray_went_off = true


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


## Presses the move actions toward a world x/z at a speed that drops as the
## target nears; returns true when already within arrive_radius.
func _press_toward(scene: ShiftScene, at: Vector2, arrive_radius: float) -> bool:
	var pos: Vector3 = scene.player.global_position
	var dx: float = at.x - pos.x
	var dz: float = at.y - pos.z
	var dist: float = Vector2(dx, dz).length()
	if dist <= arrive_radius:
		_release_move()
		return true
	var speed: float = minf(WALK_SPEED_MPS, dist * WALK_GAIN)
	var scale: float = speed / maxf(dist, 0.0001)
	_press_axis(InputActions.MOVE_RIGHT, InputActions.MOVE_LEFT, dx * scale / WALK_SPEED_MPS)
	_press_axis(InputActions.MOVE_BACK, InputActions.MOVE_FORWARD, dz * scale / WALK_SPEED_MPS)
	return false


func _walk_to(scene: ShiftScene, at: Vector2, tolerance: float, max_frames: int) -> void:
	var frames: int = 0
	while frames < max_frames:
		if _press_toward(scene, at, tolerance):
			break
		await _frames(1)
		frames += 1
	_release_move()
	await _frames(2)


## One frame of walking straight at the stray, through the move actions.
func _chase_step(scene: ShiftScene, stray: StrayCloud) -> void:
	var at: Vector3 = stray.global_position
	_press_toward(scene, Vector2(at.x, at.z), 0.0)
	await _frames(1)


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


func _player_holds(scene: ShiftScene, stray: StrayCloud) -> bool:
	for rope: Rope in stray.ropes:
		if rope.has_handler(scene.player):
			return true
	return false


func _stray_moored(stray: StrayCloud) -> bool:
	for rope: Rope in stray.ropes:
		if rope.is_moored():
			return true
	return false


## The stray is close enough to hook with the closed umbrella, with margin.
func _ready_to_hook(scene: ShiftScene, stray: StrayCloud) -> bool:
	if scene.player.is_sitting():
		return false
	if not scene.player.can_hook(stray):
		return false
	return scene.player.hook_gap_m(stray) <= HOOK_GAP_MARGIN_M


func _wait_until_standing(scene: ShiftScene) -> void:
	var guard: int = 0
	while scene.player.is_sitting() and guard < 600:
		await _frames(1)
		guard += 1


## Chases the wandering stray and hooks it with the closed umbrella. Returns
## true once the player holds its rope. Every frame is sampled by _frames.
func _chase_and_hook(scene: ShiftScene, stray: StrayCloud) -> bool:
	var rounds: int = 0
	while not _player_holds(scene, stray) and rounds < 8:
		var wait_guard: int = 0
		while not _ready_to_hook(scene, stray) and wait_guard < 60 * 120:
			await _chase_step(scene, stray)
			wait_guard += 1
		_release_move()
		await _frames(1)
		if _ready_to_hook(scene, stray):
			await _tap_key(KEY_E)
		rounds += 1
	return _player_holds(scene, stray)


func _height_above_ground(scene: ShiftScene, at: Vector3) -> float:
	return at.y - scene.town.height_at(at.x, at.z)


func _inside_slope(at: Vector3, radius_m: float) -> bool:
	var limit: float = Town.HILL_HALF_M - radius_m
	return absf(at.x) <= limit and absf(at.z) <= limit


func _in_any_plot_cell(scene: ShiftScene, cell: int) -> bool:
	if cell < 0:
		return false
	for address_id: String in scene.town.PLOT_ORDER:
		if scene.town.plot_cells(address_id).has(cell):
			return true
	return false


func _near_slope_edge(at: Vector3) -> bool:
	var edge_distance: float = Town.HILL_HALF_M - maxf(absf(at.x), absf(at.z))
	return edge_distance >= 0.0 and edge_distance <= SLOPE_EDGE_M


## The horizontal length of the closed umbrella's gap to the cloud if the
## player stood on the ground directly below it.
func _hook_gap_from_below(stray: StrayCloud, height_m: float) -> float:
	var hand_m: float = _content.tuning.rope.hand_height_m + _content.tuning.umbrella.length_m
	var radius_m: float = stray.size_def.radius_m
	return absf(height_m - hand_m) - radius_m


func _play_run(folder: String, label: String) -> Dictionary:
	var payload: Dictionary = {}
	_clear_folder(folder)
	_tracked = null
	_stray_max_mood = 0.0
	_stray_went_off = false
	var scene: ShiftScene = Boot.build_shift(_content, RUN_SEED, folder)
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return payload
	scene.settings_folder = folder.path_join("settings")
	# Reaching the second shift by setting the public shift_index before the
	# scene enters the tree (P2.8b ruling 5).
	scene.shift_index = SECOND_SHIFT
	add_child(scene)
	await _frames(5)
	var money_before: int = scene.company.money
	assert_eq(scene.shift_index, SECOND_SHIFT, "the scene plays the second shift")
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the second shift starts on the board")
	assert_true(scene.hud.board_visible(), "the board panel shows")
	assert_false(scene.hud.hud_visible(), "the shift HUD is hidden on the board")
	assert_false(scene.company.owns_permit(STRAY_ELEMENT), "the company has no Thunder permit")
	assert_eq(scene.stray, null, "no stray cloud on the board")
	assert_eq(_clouds().size(), 0, "no clouds on the board")
	assert_eq(scene.shift.tickets.size(), 1, "the second shift's board holds the pinned Collection ticket")
	if scene.shift.tickets.size() != 1:
		_dispose(scene)
		return payload
	var ticket: TicketBook.Ticket = scene.shift.tickets[0]
	assert_eq(ticket.line_id, COLLECTION_LINE, "the board ticket is the Harbour Steps Collection line")
	assert_eq(ticket.address_id, COLLECTION_ADDRESS, "the Collection ticket is at Harbour Steps")
	assert_eq(ticket.template_id, "collection", "the board ticket is the Collection template")
	assert_eq(ticket.stray_size, STRAY_SIZE, "a solo stray is size M")
	var expected_board_line: String = _content.text("shift.board.ticket") % [_address_name(COLLECTION_ADDRESS), _content.text(ticket.text_key), _ticket_kind_name(ticket)]
	assert_true(scene.hud.board_texts().has(expected_board_line), "the board lists the Collection ticket: %s" % expected_board_line)

	# --- board: walk to the gate and ready up with CONFIRM.
	await _walk_to(scene, Vector2(scene.gate_position.x, scene.gate_position.z), 0.4, 600)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "CONFIRM within 2 m of the gate starts the second shift")
	assert_true(scene.hud.hud_visible(), "the shift HUD shows once the shift starts")
	var stray: StrayCloud = scene.stray
	assert_not_null(stray, "the shift start spawns the stray thundercloud")
	if stray == null:
		_dispose(scene)
		return payload
	_tracked = stray
	assert_eq(stray.model.element_id, STRAY_ELEMENT, "the stray is Thunder")
	assert_eq(stray.model.size_id, STRAY_SIZE, "the stray is size M")
	assert_eq(stray.get_parent(), scene, "the stray belongs to the shift scene")
	assert_true(stray.is_in_group(CloudBody.GROUP), "the stray is in the clouds group")
	assert_false(stray.is_home(), "the stray is not home yet")
	assert_almost_eq(stray.model.mood, float(_content.weather.mood.min_value), 0.0001, "the stray starts calm")
	var stray_size_def: TuningDef.CloudSize = _content.tuning.cloud_size(STRAY_SIZE)
	assert_not_null(stray_size_def, "content has the M cloud size")
	if stray_size_def != null:
		assert_almost_eq(stray.model.volume, stray_size_def.rain_s, 0.0001, "the stray holds a full M cloud of rain")
	var appeared_time_s: float = scene.shift.time_s
	var appeared_pos: Vector3 = stray.spawn_position()
	var appeared_cell: int = scene.town.world_to_cell(appeared_pos)
	assert_false(_in_any_plot_cell(scene, appeared_cell), "the stray appears outside the plots")
	assert_true(_near_slope_edge(appeared_pos), "the stray appears at the edge of the town")
	assert_true(scene.hud.event_texts().has(_content.text("shift.event.stray")), "the HUD event log shows the stray appearing")
	assert_true(scene.hud.visible_hint_texts().has(_content.text("shift.hud.stray_hint")), "the HUD hint tells the player to bring the stray home")

	# --- chase the wandering stray and hook it with the closed umbrella.
	var hooked: bool = await _chase_and_hook(scene, stray)
	assert_true(hooked, "HOOK takes the stray's rope within reach")
	if not hooked:
		_dispose(scene)
		return payload
	var hooked_time_s: float = scene.shift.time_s
	var hooked_pos: Vector3 = stray.global_position
	await _wait_until_standing(scene)

	# --- haul it to the Depot: hold it inside the Depot plot until the ticket finishes.
	var depot_centre: Vector3 = scene.town.plot_center(DEPOT_ADDRESS)
	await _walk_to(scene, Vector2(depot_centre.x, depot_centre.z), 0.35, 60 * 120)
	assert_true(_player_holds(scene, stray), "the player still holds the stray at the Depot")
	var collect_guard: int = 0
	while not ticket.done and collect_guard < 60 * 20:
		await _frames(1)
		collect_guard += 1
	assert_true(ticket.done, "the Collection ticket finishes once the stray is held at the Depot")
	if not ticket.done:
		_dispose(scene)
		return payload
	var collected_time_s: float = ticket.finished_at_s
	var collected_pos: Vector3 = stray.global_position
	assert_true(scene.town.plot_cells(DEPOT_ADDRESS).has(scene.town.world_to_cell(collected_pos)), "the stray's centre is inside the Depot plot when collected")
	assert_true(stray.is_home(), "the stray is home once collected")
	assert_true(scene.hud.event_texts().has(_content.text("shift.event.finished") % _content.text(ticket.text_key)), "the HUD event log shows the Collection finished")
	assert_false(scene.hud.visible_hint_texts().has(_content.text("shift.hud.stray_hint")), "the stray hint hides once the stray is home")

	# --- once home it stays home: let go at the Depot and watch it settle.
	await _wait_until_standing(scene)
	await _tap_key(KEY_G)
	assert_true(stray.is_dropped(), "DROP lets go of the stray's rope")
	await _frames(HOME_WAIT_FRAMES)
	var home_away_max: float = 0.0
	await _frames(1)
	var home_xz: Vector2 = Vector2(depot_centre.x, depot_centre.z)
	home_away_max = Vector2(stray.global_position.x - home_xz.x, stray.global_position.z - home_xz.y).length()
	assert_true(stray.is_home(), "the stray is still home after being let go")
	assert_true(ticket.done, "the Collection ticket stays done after the stray is let go")
	assert_true(home_away_max <= 1.2, "the let-go stray stays at the Depot (%.2f m from its centre)" % home_away_max)
	assert_true(scene.town.plot_cells(DEPOT_ADDRESS).has(scene.town.world_to_cell(stray.global_position)), "the let-go stray stays inside the Depot plot")
	var home_height: float = _height_above_ground(scene, stray.global_position)
	assert_lte(home_height, 5.0, "the home stray does not rise to a brewed cloud's ceiling (%.2f m up)" % home_height)
	assert_gte(home_height, 1.0, "the home stray hovers above the ground (%.2f m up)" % home_height)

	# --- take the rope again and moor it to the Depot's bottom bollard.
	var rehooked: bool = await _chase_and_hook(scene, stray)
	assert_true(rehooked, "HOOK takes the home stray's rope again")
	if not rehooked:
		_dispose(scene)
		return payload
	var bollard_index: int = _plot_bollard_index(scene, DEPOT_ADDRESS, 1)
	assert_gte(bollard_index, 0, "the Depot has a bottom bollard")
	if bollard_index < 0:
		_dispose(scene)
		return payload
	var bollard_top: Vector3 = scene.town.bollards[bollard_index]
	await _walk_to(scene, Vector2(STREET_LANE_X, bollard_top.z), 0.35, 900)
	await _walk_to(scene, Vector2(bollard_top.x + BOLLARD_STAND_M, bollard_top.z), 0.25, 600)
	await _frames(2)
	assert_eq(scene.nearest_bollard_in_reach(), bollard_index, "the Depot's bottom bollard is the nearest in reach")
	await _wait_until_standing(scene)
	await _tap_key(KEY_R)
	assert_true(scene.held_ropes().is_empty(), "MOOR lets go of the stray's rope")
	assert_true(_stray_moored(stray), "the stray's rope is moored to the Depot bollard")
	await _frames(60)
	assert_true(scene.town.plot_cells(DEPOT_ADDRESS).has(scene.town.world_to_cell(stray.global_position)), "the moored stray stays in the Depot plot")

	# --- walk clear and let the clock run to the closing bell.
	await _walk_to(scene, Vector2(STREET_LANE_X, bollard_top.z), 0.35, 900)
	await _walk_to(scene, Vector2(scene.spawn_position.x, scene.spawn_position.z), 0.4, 1200)
	var bell_guard: int = 0
	while scene.shift.phase != ShiftModel.Phase.RESULTS and bell_guard < BELL_GUARD_FRAMES:
		await _frames(1)
		bell_guard += 1
	assert_eq(scene.shift.phase, ShiftModel.Phase.RESULTS, "the closing bell ends the shift")
	assert_false(_stray_went_off, "the stray never went off")
	assert_lte(_stray_max_mood, float(_content.weather.mood.goes_off_at) - 0.0001, "the stray's mood stayed below going off (peak %.2f)" % _stray_max_mood)

	# --- results: the model's numbers on the screen, line for line.
	assert_almost_eq(scene.shift.time_s, _content.tickets.shift.length_s, 0.0001, "the shift ends at exactly the shift length")
	assert_eq(scene.weather.step_count, 3600, "3600 ground steps over the shift")
	assert_eq(scene.missing_inputs_total, 0, "every address with a ticket was asked for at every step")
	assert_true(scene.player.are_controls_locked(), "controls are locked at the results")
	assert_true(scene.hud.results_visible(), "the results panel shows")
	assert_false(scene.hud.hud_visible(), "the shift HUD hides at results")
	var results: ShiftModel.Results = scene.shift.results()
	var shown: Array[String] = scene.hud.results_texts()
	var expected: Array[String] = _expected_results_texts(scene, results)
	assert_eq(shown.size(), expected.size(), "the results screen has the expected number of lines: %s" % str(shown))
	for index: int in mini(shown.size(), expected.size()):
		assert_eq(shown[index], expected[index], "results line %d" % index)
	var collection_line: ShiftModel.TicketLine = _result_line(results, COLLECTION_LINE)
	assert_not_null(collection_line, "the results have a line for the Harbour Steps Collection")
	if collection_line != null:
		assert_true(collection_line.done, "the Collection is paid as done")
		assert_gt(collection_line.pay_bob, 0, "the Collection earned pay")
		assert_almost_eq(collection_line.finished_at_s, collected_time_s, 0.001, "the results finish time is the step it was collected")
	assert_eq(shown.has(_content.text("shift.results.total") % results.total_bob), true, "total shown")
	assert_eq(shown.has(_content.text(results.headline_key)), true, "the Echo headline shows: %s" % results.headline_key)
	assert_eq(results.total_bob, results.pay_total_bob + results.tip_total_bob - results.fine_total_bob, "total is pay + tips - fines, overhead not deducted")
	assert_eq(results.overhead_bob, roundi(float(results.pay_total_bob + results.tip_total_bob) * _content.tuning.pay.overhead_share), "overhead is the share of pay and tips")

	# --- the HUD event log kept the stray appearing and the Collection finishing.
	var events: Array[String] = scene.hud.event_texts()
	assert_true(events.has(_content.text("shift.event.started")), "the event log shows the shift started")
	assert_true(events.has(_content.text("shift.event.stray")), "the event log shows the stray appearing")
	assert_true(events.has(_content.text("shift.event.finished") % _content.text(ticket.text_key)), "the event log shows the Collection finished")
	assert_true(events.has(_content.text("shift.event.bell")), "the event log shows the closing bell")

	# --- printed report of the run and the results screen.
	var signature: String = "seed %d | appeared %.1f s at (%.2f, %.2f, %.2f) | hooked %.1f s at (%.2f, %.2f, %.2f) | collected %.1f s at (%.2f, %.2f, %.2f) | stray volume %.2f mood peak %.2f went off %s | pay %d tips %d fines %d overhead %d total %d | headline %s" % [
		RUN_SEED, appeared_time_s, appeared_pos.x, appeared_pos.y, appeared_pos.z,
		hooked_time_s, hooked_pos.x, hooked_pos.y, hooked_pos.z,
		collected_time_s, collected_pos.x, collected_pos.y, collected_pos.z,
		stray.model.volume, _stray_max_mood, str(_stray_went_off),
		results.pay_total_bob, results.tip_total_bob, results.fine_total_bob, results.overhead_bob, results.total_bob,
		results.headline_key]
	print("stray_storm: run %s | %s" % [label, signature])
	for line_text: String in shown:
		print("stray_storm: run %s results screen | %s" % [label, line_text])
	for event_text: String in events:
		print("stray_storm: run %s event | %s" % [label, event_text])
	payload["signature"] = signature
	payload["results"] = "\n".join(PackedStringArray(shown))
	payload["events"] = "\n".join(PackedStringArray(events))
	payload["total"] = results.total_bob
	payload["pay"] = results.pay_total_bob
	payload["tips"] = results.tip_total_bob
	payload["fines"] = results.fine_total_bob
	payload["overhead"] = results.overhead_bob
	payload["headline"] = results.headline_key
	payload["appeared"] = "%.1f@(%.2f,%.2f,%.2f)" % [appeared_time_s, appeared_pos.x, appeared_pos.y, appeared_pos.z]
	payload["hooked"] = "%.1f@(%.2f,%.2f,%.2f)" % [hooked_time_s, hooked_pos.x, hooked_pos.y, hooked_pos.z]
	payload["collected"] = "%.1f@(%.2f,%.2f,%.2f)" % [collected_time_s, collected_pos.x, collected_pos.y, collected_pos.z]
	payload["stray_went_off"] = _stray_went_off
	payload["stray_max_mood"] = _stray_max_mood

	# --- CONFIRM on the results banks the total, saves and clears the stray.
	await _tap_key(KEY_ENTER)
	await _frames(5)
	assert_eq(scene.shift_index, SECOND_SHIFT + 1, "CONFIRM on the results starts the next shift")
	assert_eq(scene.shift.phase, ShiftModel.Phase.BOARD, "the next shift starts on the board")
	assert_true(scene.hud.board_visible(), "the board panel shows again")
	assert_false(scene.hud.results_visible(), "the results panel hides")
	assert_false(scene.player.are_controls_locked(), "controls unlock for the next shift")
	assert_eq(scene.company.money, maxi(0, money_before + results.total_bob), "the shift total is banked in bob")
	assert_eq(scene.company.shifts_worked, 1, "the shift is counted")
	assert_eq(scene.stray, null, "the stray is cleared with the other clouds")
	assert_eq(_clouds().size(), 0, "the clouds are cleared for the next shift")
	assert_eq(scene.weather.step_count, 0, "the weather clock resets for the next shift")
	assert_eq(scene.missing_inputs_total, 0, "missing_inputs_total resets for the next shift")
	var new_board: Array[String] = scene.hud.board_texts()
	assert_true(new_board.has(_content.text("shift.board.title")), "the board shows its title again")
	assert_gt(scene.shift.tickets.size(), 0, "the next shift drew a board ticket")
	if not scene.shift.tickets.is_empty():
		var new_ticket: TicketBook.Ticket = scene.shift.tickets[0]
		payload["next_board_ticket"] = new_ticket.line_id
		payload["next_board_joined"] = "\n".join(PackedStringArray(new_board))
	var reloaded: CompanyStore.LoadResult = CompanyStore.new(folder).load_company(_content)
	assert_true(reloaded.is_ok(), "the saved company reads back from the folder")
	assert_false(reloaded.is_new, "the save is a real save, not a new company")
	if reloaded.is_ok():
		assert_eq(reloaded.company.money, scene.company.money, "the saved money matches what was banked")
		assert_eq(reloaded.company.shifts_worked, 1, "the saved shifts_worked matches")
		payload["saved_money"] = reloaded.company.money
	payload["banked_money"] = scene.company.money
	print("stray_storm: run %s again | next board ticket %s | money %d -> %d | shifts_worked %d" % [label, str(payload.get("next_board_ticket", "")), money_before, scene.company.money, scene.company.shifts_worked])
	_dispose(scene)
	await _frames(3)
	return payload


func test_the_bot_brings_the_stray_home_on_the_second_shift_twice_with_the_same_numbers() -> void:
	var started_usec: int = Time.get_ticks_usec()
	var run1: Dictionary = await _play_run(RUN1_FOLDER, "1")
	var run2: Dictionary = await _play_run(RUN2_FOLDER, "2")
	var elapsed_s: float = float(Time.get_ticks_usec() - started_usec) / 1000000.0
	assert_eq(str(run1.get("signature", "")), str(run2.get("signature", "")), "two runs from the same seed give the same numbers")
	assert_eq(str(run1.get("results", "")), str(run2.get("results", "")), "the results screen reads the same in both runs")
	assert_eq(str(run1.get("events", "")), str(run2.get("events", "")), "the HUD event log is the same in both runs")
	assert_eq(str(run1.get("next_board_joined", "")), str(run2.get("next_board_joined", "")), "the board of the third shift lists the same ticket in both runs")
	assert_eq(str(run1.get("appeared", "")), str(run2.get("appeared", "")), "the stray appears at the same place and time in both runs")
	assert_eq(str(run1.get("hooked", "")), str(run2.get("hooked", "")), "the stray is hooked at the same place and time in both runs")
	assert_eq(str(run1.get("collected", "")), str(run2.get("collected", "")), "the stray is collected at the same place and time in both runs")
	assert_false(bool(run1.get("stray_went_off", true)), "the stray never went off in the first run")
	assert_false(bool(run2.get("stray_went_off", true)), "the stray never went off in the second run")
	assert_gt(int(run1.get("total", 0)), 0, "the second shift paid a positive total")
	assert_eq(int(run1.get("banked_money", -1)), int(run1.get("saved_money", -2)), "the banked total is what the save holds")
	print("stray_storm: two runs in %.1f s wall | appeared %s | hooked %s | collected %s | pay %d tips %d fines %d overhead %d total %d | headline %s | next board ticket %s" % [
		elapsed_s, str(run1.get("appeared", "")), str(run1.get("hooked", "")), str(run1.get("collected", "")),
		int(run1.get("pay", 0)), int(run1.get("tips", 0)), int(run1.get("fines", 0)), int(run1.get("overhead", 0)), int(run1.get("total", 0)),
		str(run1.get("headline", "")), str(run1.get("next_board_ticket", ""))])


## The stray appears at the edge of town, outside the plots, and wanders into
## town on its own. Every frame it stays on the slope and low enough that the
## closed umbrella's hook, with the player standing under it, can take it.
func test_the_stray_wanders_in_from_the_edge_and_stays_catchable() -> void:
	var folder: String = "res://reports/test_stray_storm_wander"
	_clear_folder(folder)
	var scene: ShiftScene = Boot.build_shift(_content, RUN_SEED, folder)
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return
	scene.settings_folder = folder.path_join("settings")
	scene.shift_index = SECOND_SHIFT
	add_child_autofree(scene)
	await _frames(5)
	await _walk_to(scene, Vector2(scene.gate_position.x, scene.gate_position.z), 0.4, 600)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "CONFIRM at the gate starts the second shift")
	var stray: StrayCloud = scene.stray
	assert_not_null(stray, "the shift start spawns the stray")
	if stray == null:
		return
	_tracked = stray
	var spawn_at: Vector3 = stray.spawn_position()
	var spawn_cell: int = scene.town.world_to_cell(spawn_at)
	assert_false(_in_any_plot_cell(scene, spawn_cell), "the stray appears outside the plots")
	assert_true(_near_slope_edge(spawn_at), "the stray appears at the edge of the town")
	var size_def: TuningDef.CloudSize = _content.tuning.cloud_size(STRAY_SIZE)
	assert_not_null(size_def, "content has the M cloud size")
	if size_def == null:
		return
	var hook_reach_m: float = _content.tuning.umbrella.hook_reach_m
	_release_move()
	var max_height: float = 0.0
	var max_hook_gap: float = -INF
	var min_z: float = spawn_at.z
	var left_slope_frames: int = 0
	for _frame: int in WANDER_IDLE_FRAMES:
		await _frames(1)
		var at: Vector3 = stray.global_position
		if not _inside_slope(at, size_def.radius_m):
			left_slope_frames += 1
		var height_m: float = _height_above_ground(scene, at)
		max_height = maxf(max_height, height_m)
		max_hook_gap = maxf(max_hook_gap, _hook_gap_from_below(stray, height_m))
		min_z = minf(min_z, at.z)
	var end_at: Vector3 = stray.global_position
	var moved_m: float = Vector2(end_at.x - spawn_at.x, end_at.z - spawn_at.z).length()
	assert_eq(left_slope_frames, 0, "the stray never leaves the slope")
	assert_lte(max_hook_gap, hook_reach_m, "the closed umbrella's hook can take the stray every frame (worst gap %.2f m, reach %.1f m)" % [max_hook_gap, hook_reach_m])
	assert_true(moved_m >= 10.0, "the stray wanders on its own with no player input (moved %.2f m in 30 s)" % moved_m)
	assert_lte(min_z, spawn_at.z - 15.0, "the stray wanders into town from the bottom edge (z %.2f -> %.2f)" % [spawn_at.z, min_z])
	assert_false(_stray_went_off, "the idle stray never went off")
	print("stray_storm: wander | spawn (%.2f, %.2f, %.2f) outside plots %s near edge %s | after 30 s at (%.2f, %.2f, %.2f) moved %.2f m, min z %.2f | height max %.2f m, worst hook gap %.2f m (reach %.2f m), left slope %d frames" % [
		spawn_at.x, spawn_at.y, spawn_at.z, str(not _in_any_plot_cell(scene, spawn_cell)), str(_near_slope_edge(spawn_at)),
		end_at.x, end_at.y, end_at.z, moved_m, min_z, max_height, max_hook_gap, hook_reach_m, left_slope_frames])


## The stray needs no permit (the company owns only the two starting permits)
## and never appears in the brew menu.
func test_the_brew_menu_never_offers_the_stray() -> void:
	var folder: String = "res://reports/test_stray_storm_brew"
	_clear_folder(folder)
	var scene: ShiftScene = Boot.build_shift(_content, RUN_SEED, folder)
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return
	scene.settings_folder = folder.path_join("settings")
	scene.shift_index = SECOND_SHIFT
	add_child_autofree(scene)
	await _frames(5)
	assert_false(scene.company.owns_permit(STRAY_ELEMENT), "the company owns no Thunder permit")
	await _walk_to(scene, Vector2(scene.gate_position.x, scene.gate_position.z), 0.4, 600)
	await _tap_key(KEY_ENTER)
	assert_not_null(scene.stray, "the stray appears without a Thunder permit")
	await _walk_to(scene, Vector2(scene.brew_spot.x, scene.brew_spot.z), 0.4, 600)
	await _frames(2)
	assert_true(scene.near_brew_spot(), "the player stands at the brew spot")
	await _tap_key(KEY_B)
	assert_true(scene.is_brew_menu_open(), "BREW opens the brew menu")
	var elements: Array[String] = scene.brew_menu_element_ids()
	var sizes: Array[String] = scene.brew_menu_size_ids()
	assert_false(elements.has(STRAY_ELEMENT), "the brew menu never offers Thunder: %s" % str(elements))
	assert_eq(elements, ["drizzle", "breeze"], "only the licensed starting elements are offered")
	assert_eq(sizes, ["s", "m"], "one solo player brews S and M only")
	await _tap_key(KEY_B)
	assert_false(scene.is_brew_menu_open(), "BREW closes the brew menu")
	assert_not_null(scene.stray, "the stray is still there")
	print("stray_storm: brew menu | elements %s | sizes %s | permit thunder %s | stray still present %s" % [str(elements), str(sizes), str(scene.company.owns_permit(STRAY_ELEMENT)), str(scene.stray != null)])


## Let go before it is home, the stray resumes wandering where it is instead of
## rising to the ceiling like a dropped brewed cloud.
func test_a_let_go_stray_resumes_wandering_and_does_not_rise_to_the_ceiling() -> void:
	var folder: String = "res://reports/test_stray_storm_drop"
	_clear_folder(folder)
	var scene: ShiftScene = Boot.build_shift(_content, RUN_SEED, folder)
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return
	scene.settings_folder = folder.path_join("settings")
	scene.shift_index = SECOND_SHIFT
	add_child_autofree(scene)
	await _frames(5)
	await _walk_to(scene, Vector2(scene.gate_position.x, scene.gate_position.z), 0.4, 600)
	await _tap_key(KEY_ENTER)
	assert_eq(scene.shift.phase, ShiftModel.Phase.SHIFT, "CONFIRM at the gate starts the second shift")
	var stray: StrayCloud = scene.stray
	assert_not_null(stray, "the shift start spawns the stray")
	if stray == null:
		return
	_tracked = stray
	var ticket: TicketBook.Ticket = _ticket_by_line(scene, COLLECTION_LINE)
	assert_not_null(ticket, "the Collection ticket is on the board")
	if ticket == null:
		return
	var hooked: bool = await _chase_and_hook(scene, stray)
	assert_true(hooked, "HOOK takes the stray's rope")
	if not hooked:
		return
	# Walk a little way toward the Depot, away from it, then let go.
	var depot_centre: Vector3 = scene.town.plot_center(DEPOT_ADDRESS)
	var haul_frames: int = 120
	for _frame: int in haul_frames:
		_press_toward(scene, Vector2(depot_centre.x, depot_centre.z), 0.0)
		await _frames(1)
	_release_move()
	await _frames(2)
	await _wait_until_standing(scene)
	await _tap_key(KEY_G)
	assert_true(stray.is_dropped(), "DROP lets go of the stray's rope")
	assert_false(stray.is_home(), "the stray is not home yet")
	if stray.is_home():
		return
	var drop_at: Vector3 = stray.global_position
	var drop_height: float = _height_above_ground(scene, drop_at)
	_release_move()
	var max_away: float = 0.0
	var max_height: float = 0.0
	var left_slope_frames: int = 0
	var size_def: TuningDef.CloudSize = _content.tuning.cloud_size(STRAY_SIZE)
	for _frame: int in DROP_WAIT_FRAMES:
		await _frames(1)
		var at: Vector3 = stray.global_position
		max_away = maxf(max_away, Vector2(at.x - drop_at.x, at.z - drop_at.z).length())
		max_height = maxf(max_height, _height_above_ground(scene, at))
		if size_def != null and not _inside_slope(at, size_def.radius_m):
			left_slope_frames += 1
	var end_at: Vector3 = stray.global_position
	var end_height: float = _height_above_ground(scene, end_at)
	var ceiling_m: float = _content.tuning.rope.dropped_rise_m
	assert_true(max_away >= 0.5, "the let-go stray wanders from where it was let go (moved %.2f m)" % max_away)
	assert_lte(max_height, ceiling_m - 1.0, "the let-go stray does not rise to a brewed cloud's ceiling (highest %.2f m, ceiling %.2f m)" % [max_height, ceiling_m])
	assert_lte(end_height, 4.2, "the let-go stray settles at its wandering height (%.2f m up)" % end_height)
	assert_eq(left_slope_frames, 0, "the let-go stray stays on the slope")
	assert_false(ticket.done, "the Collection ticket is not done with the stray loose")
	assert_false(_stray_went_off, "the let-go stray never went off")
	print("stray_storm: let go | dropped at (%.2f, %.2f, %.2f) %.2f m up | 4 s later at (%.2f, %.2f, %.2f) %.2f m up | moved up to %.2f m | highest %.2f m (dropped brewed ceiling %.2f m) | ticket done %s" % [
		drop_at.x, drop_at.y, drop_at.z, drop_height, end_at.x, end_at.y, end_at.z, end_height, max_away, max_height, ceiling_m, str(ticket.done)])
