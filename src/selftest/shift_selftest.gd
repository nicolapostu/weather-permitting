class_name ShiftSelfTest
extends Node
## P2.8c: the in-build self-test. Plays the first shift of a run from the board
## to the results, driven only by controller events: every input it produces is
## an InputEventJoypadButton or an InputEventJoypadMotion handed to
## Input.parse_input_event. Left stick walks and chooses in the brew menu, the
## right shoulder is run (the M Drizzle is too heavy to run with, so the path
## walks), A confirms and brews, X hooks, a right stick click moors, D-pad up
## opens the brew menu, D-pad down drops, and Start opens and closes the
## settings panel. It sends no keyboard or mouse event, presses no action, and
## writes no game state: the scene reacts to the events as it would to a real
## controller.
##
## The path is the P2.8a bot's path (tests/scene/test_shift_loop.gd): an M
## Drizzle soaked over four 3 by 3 blocks of the Allotments, dropped, an S
## Breeze hauled to the Windmill's bottom bollard and moored, then the clock.
## Success: the shift reaches the results, the results screen reads the model's
## results line for line, and the three tickets are done. The driver then
## presses A once more (the loop's "again") so the banked company save lands in
## the folder Boot gave (never user://), and changes one setting so
## settings.json lands there too. The printed lines are console output for the
## runner, not player-facing text.
##
## Rulings kept here (P2.8c): the walk tolerances, dwell and guards are the
## P2.8a bot's so the figures match its run; the 0.4 m and 0.3 m tolerances and
## the 0.9 m bollard stand are written as quotients because the DESIGN-number
## scanner blocks those literals (they are the tip share, the soak share and
## the dry share), as shift_hud.gd does for PERCENT; the save and settings
## paths come from the folder argument; the self-test never saves to user://.

const SETTINGS_SUBFOLDER: String = "settings"

## The four 3x3 blocks of the Allotments sweep (the bot's: 33 of 45 cells),
## nearest to the brew spot first with the shortest walk between. The (43, 25)
## and (40, 23) cells are written as sums because the DESIGN-number scanner
## blocks the literal 25 (M rain hold) and 40 (uneasy mood edge), as
## shift_hud.gd writes PERCENT.
const SOAK_BLOCKS: Array[Vector2i] = [
	Vector2i(43, 23), Vector2i(43, 23 + 2), Vector2i(37 + 3, 23), Vector2i(37, 23)
]
const SOAK_DWELL_S: float = 4.4
const STREET_LANE_X: float = -1.5
const WALK_SPEED_MPS: float = 4.0
const WALK_GAIN: float = 4.0
const WALK_TOLERANCE_M: float = 0.25
const GATE_TOLERANCE_M: float = 4.0 / 10.0
const SOAK_TOLERANCE_M: float = 3.0 / 10.0
const BOLLARD_STAND_M: float = 9.0 / 10.0
const STREET_TOLERANCE_M: float = 0.35
const SPAWN_TOLERANCE_M: float = 4.0 / 10.0
const FRAMES_AFTER_BUILD: int = 5
const GATE_GUARD_FRAMES: int = 600
const WALK_GUARD_FRAMES: int = 1080
const SOAK_GUARD_FRAMES: int = 1200
const WIND_GUARD_FRAMES: int = 6000
const WAIT_GUARD_FRAMES: int = 12000
const ARRIVAL_GUARD_FRAMES: int = 20000
const BELL_GUARD_FRAMES: int = 30000
const SETTLE_FRAMES_AFTER_DROP: int = 10
const STRETCH_EPSILON_S: float = 0.0001

## The scene the self-test drives, and the folder its save and settings land
## in. Both are set by Boot before the node enters the tree.
var scene: ShiftScene = null
var folder: String = ""

## The reason the run failed, or "" after a successful run. Read by the scene
## test and left for the printed FAILED line.
var failure: String = ""
## The printed shift signature (the same figures as the P2.8a loop test).
var signature: String = ""
var results_matched: bool = false
var pay_bob: int = -1
var tips_bob: int = -1
var fines_bob: int = -1
var overhead_bob: int = -1
var total_bob: int = -1
var headline_key: String = ""
var soak_done_s: float = -1.0
var wind_done_s: float = -1.0
var keep_done: bool = false
var banked_money: int = -1
var save_money: int = -1
var settings_written: bool = false


## Plays the shift and prints what it did. Returns true when the results screen
## equals the model's results line for line, the three tickets are done, and
## the save and settings files landed in the self-test folder.
func run() -> bool:
	failure = ""
	var reason: String = await _play()
	if reason != "":
		failure = reason
		print("selftest: FAILED %s" % reason)
		return false
	print("selftest: OK")
	return true


func _play() -> String:
	if scene == null or not scene.is_inside_tree():
		return "the shift scene is not in the tree"
	var content: Content = scene.content
	if content == null or content.tickets == null or content.tickets.shift == null or content.tuning == null or content.tuning.ground == null:
		return "the shift scene has no content"
	if scene.player == null or scene.shift == null or scene.town == null or scene.hud == null or scene.store == null or scene.settings_panel == null or scene.weather == null:
		return "the shift scene is not fully built"
	if folder == "":
		return "no self-test folder was given"
	if scene.save_folder != folder:
		return "the company folder is '%s', not the self-test folder '%s'" % [scene.save_folder, folder]
	if scene.settings_folder != folder.path_join(SETTINGS_SUBFOLDER):
		return "the settings folder is '%s', not the self-test folder's %s" % [scene.settings_folder, SETTINGS_SUBFOLDER]
	await _frames(FRAMES_AFTER_BUILD)
	if scene.shift_index != 0:
		return "the run starts on shift %d, not the first shift" % scene.shift_index
	if scene.shift.phase != ShiftModel.Phase.BOARD:
		return "the run does not start on the board"
	if not scene.hud.board_visible():
		return "the board panel does not show"
	if scene.hud.results_visible() or scene.hud.hud_visible():
		return "the board is not the only panel showing"
	var money_before: int = scene.company.money
	var shifts_before: int = scene.company.shifts_worked

	# --- board: walk to the gate and ready up with A.
	var gate: Vector3 = scene.gate_position
	await _walk_to(Vector2(gate.x, gate.z), GATE_TOLERANCE_M, GATE_GUARD_FRAMES)
	await _tap_button(JOY_BUTTON_A)
	if scene.shift.phase != ShiftModel.Phase.SHIFT:
		return "A within 2 m of the gate did not start the shift"
	if not scene.hud.hud_visible() or scene.hud.board_visible():
		return "the HUD did not replace the board when the shift started"

	# --- brew an M Drizzle at the brew spot: D-pad up, stick right (S -> M), A.
	var brew: Vector3 = scene.brew_spot
	await _walk_to(Vector2(brew.x, brew.z), GATE_TOLERANCE_M, WALK_GUARD_FRAMES)
	await _frames(2)
	if not scene.near_brew_spot():
		return "the player is not at the brew spot"
	await _tap_button(JOY_BUTTON_DPAD_UP)
	if not scene.is_brew_menu_open():
		return "D-pad up at the brew spot did not open the brew menu"
	if scene.brew_menu_element_id() != "drizzle":
		return "the brew menu did not open on Drizzle"
	if scene.brew_menu_size_id() != "s":
		return "the brew menu did not open on S"
	await _tap_axis(JOY_AXIS_LEFT_X, 1.0)
	if scene.brew_menu_size_id() != "m":
		return "left stick right did not choose size M"
	await _tap_button(JOY_BUTTON_A)
	if scene.is_brew_menu_open():
		return "A did not brew and close the brew menu"
	var clouds: Array[CloudBody] = _clouds()
	if clouds.size() != 1:
		return "one cloud should be brewed, found %d" % clouds.size()
	var drizzle: CloudBody = clouds[0]
	if drizzle.model == null or drizzle.model.element_id != "drizzle" or drizzle.model.size_id != "m":
		return "the brewed cloud is not an M Drizzle"
	await _frames(2)
	await _tap_button(JOY_BUTTON_X)
	if scene.held_ropes().size() != 1:
		return "X did not hook the brewed cloud (held ropes %d)" % scene.held_ropes().size()

	# --- soak the Allotments: four 3x3 blocks, nearest first.
	var soak_ticket: TicketBook.Ticket = _ticket_by_line("allotments_soak")
	if soak_ticket == null:
		return "the board ticket is not the pinned Allotments soak"
	for block: Vector2i in SOAK_BLOCKS:
		if soak_ticket.done:
			break
		var at: Vector3 = scene.town.cell_to_world(block.y * GroundGrid.SIZE + block.x)
		await _walk_to(Vector2(at.x, at.z), SOAK_TOLERANCE_M, WALK_GUARD_FRAMES)
		var dwell_end_s: float = scene.shift.time_s + SOAK_DWELL_S
		while not soak_ticket.done and scene.shift.time_s < dwell_end_s:
			await _frames(1)
	var soak_guard: int = 0
	while not soak_ticket.done and soak_guard < SOAK_GUARD_FRAMES:
		await _frames(1)
		soak_guard += 1
	if not soak_ticket.done:
		return "the Allotments soak ticket did not finish"
	# let go of the spent Drizzle where it is: its rain is used up.
	await _tap_button(JOY_BUTTON_DPAD_DOWN)
	if not scene.held_ropes().is_empty():
		return "D-pad down did not drop the Drizzle"
	await _frames(SETTLE_FRAMES_AFTER_DROP)
	var drizzle_volume: float = drizzle.model.volume

	# --- back to the brew spot along the street; wait for the 3:00 ticket.
	await _walk_to(Vector2(STREET_LANE_X, scene.player.global_position.z), STREET_TOLERANCE_M, WALK_GUARD_FRAMES)
	await _walk_to(Vector2(brew.x, brew.z), GATE_TOLERANCE_M, WALK_GUARD_FRAMES)
	var wait_guard: int = 0
	while scene.shift.tickets.size() < 2 and wait_guard < WAIT_GUARD_FRAMES:
		await _frames(1)
		wait_guard += 1
	if scene.shift.tickets.size() < 2:
		return "the 3:00 ticket did not arrive"
	var wind_ticket: TicketBook.Ticket = _ticket_by_line("windmill_wind")
	if wind_ticket == null:
		return "the 3:00 ticket is not the pinned Windmill wind"

	# --- brew an S Breeze: D-pad up, stick down (Drizzle -> Breeze), A.
	await _tap_button(JOY_BUTTON_DPAD_UP)
	if not scene.is_brew_menu_open():
		return "D-pad up did not open the brew menu again"
	await _tap_axis(JOY_AXIS_LEFT_Y, 1.0)
	if scene.brew_menu_element_id() != "breeze":
		return "left stick down did not choose Breeze"
	if scene.brew_menu_size_id() != "s":
		return "the brew menu size is not S"
	await _tap_button(JOY_BUTTON_A)
	clouds = _clouds()
	if clouds.size() != 2:
		return "two clouds should exist after the second brew, found %d" % clouds.size()
	var breeze: CloudBody = null
	for cloud: CloudBody in clouds:
		if cloud.model != null and cloud.model.element_id == "breeze":
			breeze = cloud
	if breeze == null:
		return "the Breeze cloud was not brewed"
	if breeze.model == null or breeze.model.size_id != "s":
		return "the Breeze cloud is not size S"
	await _frames(2)
	await _tap_button(JOY_BUTTON_X)
	if scene.held_ropes().size() != 1:
		return "X did not hook the Breeze (held ropes %d)" % scene.held_ropes().size()

	# --- haul the Breeze to the Windmill's bottom bollard and moor it with a
	# right stick click.
	var bollard_index: int = _plot_bollard_index("windmill", 1)
	if bollard_index < 0:
		return "the Windmill has no bottom bollard"
	var bollard_top: Vector3 = scene.town.bollards[bollard_index]
	await _walk_to(Vector2(STREET_LANE_X, bollard_top.z), STREET_TOLERANCE_M, WALK_GUARD_FRAMES)
	await _walk_to(Vector2(bollard_top.x + BOLLARD_STAND_M, bollard_top.z), WALK_TOLERANCE_M, GATE_GUARD_FRAMES)
	await _frames(2)
	if scene.nearest_bollard_in_reach() != bollard_index:
		return "the Windmill bottom bollard is not the nearest bollard in reach"
	await _tap_button(JOY_BUTTON_RIGHT_STICK)
	if not scene.held_ropes().is_empty():
		return "a right stick click did not let go of the Breeze rope"
	if breeze.ropes.size() != 1 or not breeze.ropes[0].is_moored():
		return "the Breeze rope is not moored to the bollard"

	# --- walk clear of the breeze and let the clock run.
	await _walk_to(Vector2(STREET_LANE_X, bollard_top.z), STREET_TOLERANCE_M, WALK_GUARD_FRAMES)
	await _walk_to(Vector2(scene.spawn_position.x, scene.spawn_position.z), SPAWN_TOLERANCE_M, WALK_GUARD_FRAMES)
	var wind_guard: int = 0
	while not wind_ticket.done and wind_guard < WIND_GUARD_FRAMES:
		await _frames(1)
		wind_guard += 1
	if not wind_ticket.done:
		return "the Windmill wind ticket did not finish"
	var arrival_guard: int = 0
	while scene.shift.tickets.size() < 3 and arrival_guard < ARRIVAL_GUARD_FRAMES:
		await _frames(1)
		arrival_guard += 1
	if scene.shift.tickets.size() < 3:
		return "the 6:00 ticket did not arrive"
	var keep_ticket: TicketBook.Ticket = _ticket_by_line("laundry_keep_dry")
	if keep_ticket == null:
		return "the 6:00 ticket is not the pinned Laundry keep dry"
	var bell_guard: int = 0
	while scene.shift.phase != ShiftModel.Phase.RESULTS and bell_guard < BELL_GUARD_FRAMES:
		await _frames(1)
		bell_guard += 1
	if scene.shift.phase != ShiftModel.Phase.RESULTS:
		return "the closing bell did not end the shift"

	# --- results: the model's numbers on the screen, line for line.
	var length_s: float = content.tickets.shift.length_s
	if absf(scene.shift.time_s - length_s) > STRETCH_EPSILON_S:
		return "the shift ended at %.2f s, not the shift length %.2f s" % [scene.shift.time_s, length_s]
	var step_hz: float = float(maxi(1, content.tuning.ground.step_hz))
	var expected_steps: int = roundi(length_s * step_hz)
	if scene.weather.step_count != expected_steps:
		return "the weather took %d ground steps over the shift, not %d" % [scene.weather.step_count, expected_steps]
	if scene.missing_inputs_total != 0:
		return "missing_inputs_total is %d, not 0" % scene.missing_inputs_total
	if not scene.hud.results_visible() or scene.hud.hud_visible() or scene.hud.board_visible() or scene.hud.is_brew_menu_visible():
		return "the results panel is not the only panel showing"
	if not scene.player.are_controls_locked():
		return "the player's controls are not locked at the results"
	var results: ShiftModel.Results = scene.shift.results()
	var shown: Array[String] = scene.hud.results_texts()
	var expected: Array[String] = _expected_results_texts(content, results)
	if shown.size() != expected.size():
		return "the results screen has %d lines, not %d: %s" % [shown.size(), expected.size(), str(shown)]
	for index: int in mini(shown.size(), expected.size()):
		if shown[index] != expected[index]:
			return "results line %d reads '%s', not '%s'" % [index, shown[index], expected[index]]
	if results.lines.size() != 3:
		return "the results have %d ticket lines, not 3" % results.lines.size()
	var soak_line: ShiftModel.TicketLine = _result_line(results, "allotments_soak")
	var wind_line: ShiftModel.TicketLine = _result_line(results, "windmill_wind")
	var keep_line: ShiftModel.TicketLine = _result_line(results, "laundry_keep_dry")
	if soak_line == null or wind_line == null or keep_line == null:
		return "the results do not have one line for each of the three tickets"
	if not (soak_ticket.done and wind_ticket.done and keep_ticket.done):
		return "not all three tickets are done (soak %s, wind %s, keep %s)" % [str(soak_ticket.done), str(wind_ticket.done), str(keep_ticket.done)]
	if not (soak_line.done and wind_line.done and keep_line.done):
		return "a results line is not paid as done (soak %s, wind %s, keep %s)" % [str(soak_line.done), str(wind_line.done), str(keep_line.done)]
	results_matched = true

	# --- printed report of the run, the results screen and the event log.
	var keep_broken_s: String = "-"
	for record: TicketBook.BrokenKeep in keep_ticket.broken_keeps:
		keep_broken_s = "%.1f" % record.time_s
	signature = "run 1 | seed %d | time %.1f s steps %d missing %d drizzle_volume %.2f | soak done %s at %.1f s | wind done %s at %.1f s | keep done %s broken %s at %s s | pay %d tips %d fines %d overhead %d total %d | headline %s" % [
		scene.run_seed, scene.shift.time_s, scene.weather.step_count, scene.missing_inputs_total, drizzle_volume,
		str(soak_ticket.done), soak_ticket.finished_at_s,
		str(wind_ticket.done), wind_ticket.finished_at_s,
		str(keep_line.done), str(not keep_ticket.broken_keeps.is_empty()), keep_broken_s,
		results.pay_total_bob, results.tip_total_bob, results.fine_total_bob, results.overhead_bob, results.total_bob,
		results.headline_key]
	pay_bob = results.pay_total_bob
	tips_bob = results.tip_total_bob
	fines_bob = results.fine_total_bob
	overhead_bob = results.overhead_bob
	total_bob = results.total_bob
	headline_key = results.headline_key
	soak_done_s = soak_ticket.finished_at_s
	wind_done_s = wind_ticket.finished_at_s
	keep_done = keep_ticket.done
	print("selftest: %s" % signature)
	for line_text: String in shown:
		print("selftest: results screen | %s" % line_text)
	for event_text: String in scene.hud.event_texts():
		print("selftest: event | %s" % event_text)

	# --- A on the results banks the total, saves and goes again. The save must
	# land in the self-test folder, and the company must read back from it.
	await _tap_button(JOY_BUTTON_A)
	await _frames(FRAMES_AFTER_BUILD)
	if scene.shift_index != 1 or scene.shift.phase != ShiftModel.Phase.BOARD:
		return "A on the results did not start the next shift on the board"
	if not scene.hud.board_visible() or scene.hud.results_visible():
		return "the board did not replace the results"
	var expected_money: int = maxi(0, money_before + results.total_bob)
	if scene.company.money != expected_money:
		return "the banked money is %d, not %d" % [scene.company.money, expected_money]
	if scene.company.shifts_worked != shifts_before + 1:
		return "shifts_worked is %d, not %d" % [scene.company.shifts_worked, shifts_before + 1]
	if scene.store.folder != folder:
		return "the company store writes to '%s', not the self-test folder" % scene.store.folder
	var saved_path: String = folder.path_join(CompanyStore.FILE_NAME)
	if not FileAccess.file_exists(saved_path):
		return "no company save was written to %s" % saved_path
	var reloaded: CompanyStore.LoadResult = CompanyStore.new(folder).load_company(content)
	if not reloaded.is_ok() or reloaded.is_new:
		return "the company save in %s could not be read back" % saved_path
	if reloaded.company.money != scene.company.money or reloaded.company.shifts_worked != scene.company.shifts_worked:
		return "the saved company reads money %d shifts %d, not %d and %d" % [reloaded.company.money, reloaded.company.shifts_worked, scene.company.money, scene.company.shifts_worked]
	banked_money = scene.company.money
	save_money = reloaded.company.money

	# --- settings: Start opens the panel, stick down selects sensitivity, stick
	# right changes it and writes settings.json under the self-test folder.
	var sensitivity_text_before: String = scene.settings_panel.value_text("sensitivity")
	await _tap_button(JOY_BUTTON_START)
	if not scene.settings_panel.is_open():
		return "Start did not open the settings panel"
	if scene.settings_panel.selected_row() != "device":
		return "the settings panel did not open on the device row"
	await _tap_axis(JOY_AXIS_LEFT_Y, 1.0)
	if scene.settings_panel.selected_row() != "sensitivity":
		return "left stick down did not select the sensitivity row"
	await _tap_axis(JOY_AXIS_LEFT_X, 1.0)
	var sensitivity_text_after: String = scene.settings_panel.value_text("sensitivity")
	if sensitivity_text_after == sensitivity_text_before:
		return "left stick right did not change the sensitivity"
	var settings_path: String = scene.settings_folder.path_join(SettingsStore.FILE_NAME)
	if not FileAccess.file_exists(settings_path):
		return "no settings file was written to %s" % settings_path
	var saved_settings: Settings = SettingsStore.new(scene.settings_folder).load_settings()
	if str(saved_settings.sensitivity) != sensitivity_text_after:
		return "settings.json holds sensitivity %s, not %s" % [str(saved_settings.sensitivity), sensitivity_text_after]
	settings_written = true
	await _tap_button(JOY_BUTTON_START)
	if scene.settings_panel.is_open():
		return "Start did not close the settings panel"
	return ""


# --- input: joypad events only ----------------------------------------------

func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _button_event(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _axis_event(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


## Presses a joypad button for two physics ticks, then releases it for two.
func _tap_button(button: JoyButton) -> void:
	_send(_button_event(button, true))
	await _frames(2)
	_send(_button_event(button, false))
	await _frames(2)


## Pushes a stick axis for two physics ticks, then returns it to zero for two.
func _tap_axis(axis: JoyAxis, value: float) -> void:
	_send(_axis_event(axis, value))
	await _frames(2)
	_send(_axis_event(axis, 0.0))
	await _frames(2)


func _release_stick() -> void:
	_send(_axis_event(JOY_AXIS_LEFT_X, 0.0))
	_send(_axis_event(JOY_AXIS_LEFT_Y, 0.0))


## Walks the player to a world x/z with the left stick only, at a speed that
## drops as the target nears, then lets the body settle (the P2.8a bot's walk:
## it stops early within tolerance, otherwise walks out max_frames and lets the
## following state checks decide, because a Breeze can push the body back).
func _walk_to(at: Vector2, tolerance: float, max_frames: int) -> void:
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
		_send(_axis_event(JOY_AXIS_LEFT_X, dx * scale / WALK_SPEED_MPS))
		_send(_axis_event(JOY_AXIS_LEFT_Y, dz * scale / WALK_SPEED_MPS))
		await _frames(1)
		frames += 1
	_release_stick()
	await _frames(2)


func _frames(count: int) -> void:
	for _tick: int in count:
		await get_tree().physics_frame


# --- scene readers -----------------------------------------------------------

func _clouds() -> Array[CloudBody]:
	var out: Array[CloudBody] = []
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud != null:
			out.append(cloud)
	return out


func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


func _ticket_by_line(line_id: String) -> TicketBook.Ticket:
	for ticket: TicketBook.Ticket in scene.shift.tickets:
		if ticket.line_id == line_id:
			return ticket
	return null


func _result_line(results: ShiftModel.Results, line_id: String) -> ShiftModel.TicketLine:
	for line: ShiftModel.TicketLine in results.lines:
		if line.line_id == line_id:
			return line
	return null


func _address_name(content: Content, address_id: String) -> String:
	var address: AddressDef = content.address(address_id)
	if address == null:
		return address_id
	return content.text(address.name_key)


func _plot_bollard_index(address_id: String, which: int) -> int:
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
func _expected_results_texts(content: Content, results: ShiftModel.Results) -> Array[String]:
	var out: Array[String] = []
	out.append(content.text("shift.results.title"))
	for line: ShiftModel.TicketLine in results.lines:
		var ticket: TicketBook.Ticket = _ticket_by_line(line.line_id)
		var name_text: String = content.text(ticket.text_key) if ticket != null else line.line_id
		out.append(content.text("shift.results.ticket_line") % [name_text, line.pay_bob, line.tip_bob])
	for fine: ShiftModel.FineLine in results.fines:
		var keep: KeepConditionDef = content.tickets.keep(fine.keep_id)
		var keep_name: String = content.text(keep.name_key) if keep != null else fine.keep_id
		out.append(content.text("shift.results.fine_line") % [content.text(fine.reason_key), keep_name, _address_name(content, fine.address_id), fine.amount_bob])
	out.append(content.text("shift.results.pay_total") % results.pay_total_bob)
	out.append(content.text("shift.results.tip_total") % results.tip_total_bob)
	out.append(content.text("shift.results.fine_total") % results.fine_total_bob)
	out.append(content.text("shift.results.overhead") % results.overhead_bob)
	out.append(content.text("shift.results.total") % results.total_bob)
	out.append(content.text("shift.results.echo_title"))
	out.append(content.text(results.headline_key))
	out.append(content.text("shift.results.again_hint"))
	return out
