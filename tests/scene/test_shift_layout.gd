extends GutTest
## P2.8a Step 7: the greybox UI fits the 1280x800 frame (project.godot's
## viewport: 1280 wide, 800 high, canvas_items / expand). Every visible panel,
## the notice line, the mood ring and Hearing's debug fake label stay at least
## MARGIN_PX inside the frame; no two visible rects overlap except the modal
## brew menu and settings panel over the shift HUD, which are meant to; every
## label the player can see is at least ShiftHud.FONT_SIZE (20 px).
##
## The HUD states are built directly through the public HUD methods, so the
## check does not depend on a shift being played or on a microphone existing.
## Headless; the root window is set to 1280x800 for the test and restored after.

const SETTINGS_FOLDER: String = "res://reports/test_shift_layout/settings"
const SEED_VALUE: int = 2027
const FRAME: Vector2 = Vector2(1280.0, 800.0)
const MARGIN_PX: float = 8.0
const BOARD_LINES: Array[String] = ["allotments_soak", "windmill_wind", "laundry_keep_dry"]

var _content: Content = null
var _hud: ShiftHud = null
var _ring: MoodRing = null
var _settings: SettingsPanel = null
var _hearing: Hearing = null
var _saved_window_size: Vector2i = Vector2i.ZERO


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content
	for line_id: String in BOARD_LINES:
		assert_not_null(_line(line_id), "content has the ticket line %s" % line_id)


func before_each() -> void:
	InputActions.register()
	Input.action_release(InputActions.SETTINGS)
	_clear_settings_files()
	_saved_window_size = get_window().size
	get_window().size = Vector2i(int(FRAME.x), int(FRAME.y))


func after_each() -> void:
	Input.action_release(InputActions.SETTINGS)
	get_window().size = _saved_window_size


func _clear_settings_files() -> void:
	for file_name: String in ["settings.json", "settings.json.tmp"]:
		var path: String = SETTINGS_FOLDER.path_join(file_name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


## Lets the Controls lay out after a state change.
func _settle() -> void:
	for i: int in 3:
		await get_tree().process_frame


func _key_event(physical_keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	event.keycode = physical_keycode
	event.pressed = pressed
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap_key(physical_keycode: Key) -> void:
	_send(_key_event(physical_keycode, true))
	await _frames(2)
	_send(_key_event(physical_keycode, false))
	await _frames(2)


## The HUD, the mood ring, the settings panel and Hearing's debug label, all in
## the tree at the real frame size.
func _build() -> void:
	_hud = ShiftHud.new(_content)
	add_child_autofree(_hud)
	_ring = MoodRing.new()
	_ring.name = "MoodRing"
	_ring.configure(_content)
	_hud.add_child(_ring)
	# The scene shows the ring only while the player holds a cloud; the layout
	# has to hold when it does, so it is kept on screen for the check.
	_ring.set_process(false)
	_ring.visible = true
	_hearing = Hearing.new()
	_hearing.name = "Hearing"
	_hearing.configure(_content)
	_hearing.set_debug_label_layout(ShiftScene.DEBUG_LABEL_POSITION, ShiftScene.DEBUG_LABEL_LAYER)
	add_child_autofree(_hearing)
	_settings = SettingsPanel.new()
	_settings.name = "SettingsPanel"
	_settings.configure(_content, null, SettingsStore.new(SETTINGS_FOLDER))
	add_child_autofree(_settings)
	await _settle()


func _debug_label_of(hearing: Hearing) -> Label:
	for child: Node in hearing.get_children():
		if child is CanvasLayer:
			for inner: Node in child.get_children():
				if inner is Label:
					return inner as Label
	return null


func _line(line_id: String) -> TicketLineDef:
	if _content == null or _content.tickets == null:
		return null
	for line: TicketLineDef in _content.tickets.lines:
		if line.id == line_id:
			return line
	return null


func _tickets() -> Array[TicketBook.Ticket]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED_VALUE
	var out: Array[TicketBook.Ticket] = []
	for line_id: String in BOARD_LINES:
		var line: TicketLineDef = _line(line_id)
		if line == null:
			continue
		var ticket: TicketBook.Ticket = TicketBook.make_ticket(rng, _content, line, 1)
		if ticket != null:
			out.append(ticket)
	return out


func _event(kind: String, line_id: String, amount: int = 0) -> ShiftModel.ShiftEvent:
	var event: ShiftModel.ShiftEvent = ShiftModel.ShiftEvent.new()
	event.kind = kind
	event.line_id = line_id
	event.amount = amount
	return event


## The 12 event lines of the fullest shift HUD: started, three arrivals and
## three finished tickets (the longest event text a ticket writes), a broken
## keep, one more arrival, the stray thundercloud appearing, the bell warning
## and the bell.
func _twelve_events(tickets: Array[TicketBook.Ticket]) -> Array[ShiftModel.ShiftEvent]:
	var out: Array[ShiftModel.ShiftEvent] = []
	out.append(_event(ShiftModel.EVENT_STARTED, ""))
	for ticket: TicketBook.Ticket in tickets:
		out.append(_event(ShiftModel.EVENT_TICKETS, "", 1))
		out.append(_event(ShiftModel.EVENT_FINISHED, ticket.line_id))
	var keep_line: TicketLineDef = _line("laundry_keep_dry")
	if keep_line != null:
		var broken: ShiftModel.ShiftEvent = _event(ShiftModel.EVENT_KEEP_BROKEN, keep_line.id)
		broken.address_id = keep_line.address_id
		out.append(broken)
	out.append(_event(ShiftModel.EVENT_TICKETS, "", 1))
	out.append(_event(ShiftHud.EVENT_STRAY, ""))
	out.append(_event(ShiftModel.EVENT_BELL_WARNING, ""))
	out.append(_event(ShiftModel.EVENT_BELL, ""))
	return out


## The shift HUD at its fullest: 3 tickets, 12 event lines, all three hints
## and the no-microphone notice.
func _fill_shift_hud() -> Array[TicketBook.Ticket]:
	var tickets: Array[TicketBook.Ticket] = _tickets()
	_hud.show_hud()
	_hud.set_clock(180.0)
	if tickets.size() == 3:
		tickets[0].done = true
		tickets[0].quality = 1.0
		tickets[1].quality = 0.5
		var keep_line: TicketLineDef = _line("laundry_keep_dry")
		if keep_line != null:
			var broken: TicketBook.BrokenKeep = TicketBook.BrokenKeep.new()
			broken.keep_id = keep_line.keep_id
			broken.address_id = keep_line.address_id
			broken.time_s = 120.0
			tickets[2].broken_keeps.append(broken)
	_hud.set_tickets(tickets)
	for event: ShiftModel.ShiftEvent in _twelve_events(tickets):
		_hud.push_event(event, tickets)
	_hud.set_hints(true, true, true)
	_hud.show_notice(_content.text("hearing.notice.no_microphone"))
	return tickets


func _fill_results(tickets: Array[TicketBook.Ticket]) -> void:
	var results: ShiftModel.Results = ShiftModel.Results.new()
	for index: int in tickets.size():
		var ticket: TicketBook.Ticket = tickets[index]
		var line: ShiftModel.TicketLine = ShiftModel.TicketLine.new()
		line.line_id = ticket.line_id
		line.address_id = ticket.address_id
		line.done = true
		line.quality = 1.0
		line.pay_bob = 83
		line.tip_bob = 24 - index * 12
		results.lines.append(line)
		results.pay_total_bob += line.pay_bob
		results.tip_total_bob += line.tip_bob
	var keep_line: TicketLineDef = _line("laundry_keep_dry")
	var fine: ShiftModel.FineLine = ShiftModel.FineLine.new()
	fine.reason_key = ShiftModel.REASON_FINE
	fine.keep_id = keep_line.keep_id if keep_line != null else "keep_dry"
	fine.address_id = keep_line.address_id if keep_line != null else "allotments"
	fine.amount_bob = 12
	results.fines.append(fine)
	results.fine_total_bob = fine.amount_bob
	results.overhead_bob = 30
	results.total_bob = results.pay_total_bob + results.tip_total_bob - results.fine_total_bob
	results.headline_key = ShiftModel.HEADLINE_ALL_WELL
	_hud.show_results(results, tickets)


## A Control's visible rectangle: its laid-out size, grown to its minimum size
## when it has not been sized by a container (the debug Label is one).
func _node_rect(control: Control) -> Rect2:
	var size: Vector2 = control.size
	var minimum: Vector2 = control.get_combined_minimum_size()
	size = Vector2(maxf(size.x, minimum.x), maxf(size.y, minimum.y))
	return Rect2(control.global_position, size)


func _visible_rects() -> Dictionary[String, Rect2]:
	var out: Dictionary[String, Rect2] = {}
	for panel_name: String in ["BoardPanel", "HudPanel", "BrewPanel", "ResultsPanel"]:
		var panel: Control = _hud.find_child(panel_name, true, false) as Control
		if panel != null and panel.visible:
			out[panel_name] = _node_rect(panel)
	if _hud.notice_visible():
		out["Notice"] = _node_rect(_hud.notice_label())
	if _ring.visible:
		out["MoodRing"] = _node_rect(_ring)
	var debug_label: Label = _debug_label_of(_hearing)
	if debug_label != null and debug_label.visible:
		out["DebugLabel"] = _node_rect(debug_label)
	if _settings.is_open():
		out["SettingsPanel"] = Rect2(SettingsPanel.PANEL_RECT_X, SettingsPanel.PANEL_RECT_Y, SettingsPanel.PANEL_RECT_W, SettingsPanel.PANEL_RECT_H)
	return out


func _check_case(case_name: String, allowed: Array[String]) -> Dictionary[String, Rect2]:
	var rects: Dictionary[String, Rect2] = _visible_rects()
	var problems: Array[String] = []
	for key: String in rects.keys():
		var rect: Rect2 = rects[key]
		if rect.position.x < MARGIN_PX:
			problems.append("%s left %.1f < %d" % [key, rect.position.x, int(MARGIN_PX)])
		if rect.position.y < MARGIN_PX:
			problems.append("%s top %.1f < %d" % [key, rect.position.y, int(MARGIN_PX)])
		if rect.end.x > FRAME.x - MARGIN_PX:
			problems.append("%s right %.1f > %.1f" % [key, rect.end.x, FRAME.x - MARGIN_PX])
		if rect.end.y > FRAME.y - MARGIN_PX:
			problems.append("%s bottom %.1f > %.1f" % [key, rect.end.y, FRAME.y - MARGIN_PX])
	var keys: Array[String] = []
	for key: String in rects.keys():
		keys.append(key)
	keys.sort()
	for i: int in keys.size():
		for j: int in range(i + 1, keys.size()):
			var first: String = keys[i]
			var second: String = keys[j]
			if allowed.has("%s|%s" % [first, second]) or allowed.has("%s|%s" % [second, first]):
				continue
			if rects[first].intersects(rects[second]):
				problems.append("%s overlaps %s" % [first, second])
	assert_eq(problems.size(), 0, "%s: %s" % [case_name, str(problems)])
	return rects


func _check_fonts(case_name: String) -> int:
	var smallest: int = _hud.min_font_size()
	assert_gte(smallest, ShiftHud.FONT_SIZE, "%s: every HUD label is at least %d px (smallest %d)" % [case_name, ShiftHud.FONT_SIZE, smallest])
	var debug_label: Label = _debug_label_of(_hearing)
	if debug_label != null:
		var debug_size: int = debug_label.get_theme_font_size("font_size")
		assert_gte(debug_size, ShiftHud.FONT_SIZE, "%s: the debug fake label is at least %d px (%d)" % [case_name, ShiftHud.FONT_SIZE, debug_size])
	assert_gte(SettingsPanel.FONT_SIZE, ShiftHud.FONT_SIZE, "the settings panel rows are at least %d px" % ShiftHud.FONT_SIZE)
	assert_gte(SettingsPanel.TITLE_FONT_SIZE, ShiftHud.FONT_SIZE, "the settings panel title is at least %d px" % ShiftHud.FONT_SIZE)
	return smallest


func _rects_text(rects: Dictionary[String, Rect2]) -> String:
	var parts: Array[String] = []
	var keys: Array[String] = []
	for key: String in rects.keys():
		keys.append(key)
	keys.sort()
	for key: String in keys:
		var rect: Rect2 = rects[key]
		parts.append("%s (%.0f,%.0f)-(%.0f,%.0f)" % [key, rect.position.x, rect.position.y, rect.end.x, rect.end.y])
	return ", ".join(parts)


func test_board_phase_fits_the_1280x800_frame() -> void:
	await _build()
	_hud.show_board(_tickets())
	_hud.set_clock(180.0)
	_hud.show_notice(_content.text("hearing.notice.no_microphone"))
	_hearing.fake_enabled = true
	await _settle()
	assert_eq(get_viewport().get_visible_rect().size, FRAME, "the viewport is 1280x800")
	assert_true(_hud.board_visible(), "the board panel is visible")
	var rects: Dictionary[String, Rect2] = _check_case("board", [])
	assert_true(rects.has("BoardPanel"), "the board panel was measured")
	assert_true(rects.has("Notice"), "the notice line was measured")
	assert_true(rects.has("DebugLabel"), "the debug label was measured")
	var smallest: int = _check_fonts("board")
	print("layout board: %s | board lines %d, smallest HUD label %d px" % [_rects_text(rects), _hud.board_texts().size(), smallest])


func test_shift_hud_with_three_tickets_twelve_events_and_all_hints_fits() -> void:
	await _build()
	_fill_shift_hud()
	_hearing.fake_enabled = true
	await _settle()
	assert_true(_hud.hud_visible(), "the shift HUD panel is visible")
	assert_eq(_hud.event_texts().size(), 12, "12 event lines are shown")
	assert_eq(_hud.visible_hint_texts().size(), 3, "all three hints are shown")
	assert_true(_hud.notice_visible(), "the notice line is shown")
	var rects: Dictionary[String, Rect2] = _check_case("shift hud", [])
	assert_true(rects.has("HudPanel"), "the HUD panel was measured")
	assert_true(rects.has("MoodRing"), "the mood ring was measured")
	assert_true(rects.has("Notice"), "the notice line was measured")
	assert_true(rects.has("DebugLabel"), "the debug label was measured")
	var smallest: int = _check_fonts("shift hud")
	var events: Array[String] = _hud.event_texts()
	var longest: int = 0
	for text: String in events:
		longest = maxi(longest, text.length())
	print("layout shift hud: %s | events %d (longest %d chars), hints %d, smallest HUD label %d px" % [_rects_text(rects), events.size(), longest, _hud.visible_hint_texts().size(), smallest])


func test_brew_menu_over_the_hud_fits() -> void:
	await _build()
	_fill_shift_hud()
	_hud.set_hints(false, false)
	_hud.set_brew_menu(true, ["drizzle"], ["s", "m"], 0, 1)
	_hearing.fake_enabled = true
	await _settle()
	assert_true(_hud.is_brew_menu_visible(), "the brew menu is visible")
	assert_eq(_hud.notice_visible(), true, "the notice line is still shown")
	var rects: Dictionary[String, Rect2] = _check_case("brew menu", ["BrewPanel|HudPanel"])
	assert_true(rects.has("BrewPanel"), "the brew panel was measured")
	assert_true(rects.has("HudPanel"), "the shift HUD panel was measured under it")
	var smallest: int = _check_fonts("brew menu")
	print("layout brew menu: %s | menu %s | smallest HUD label %d px" % [_rects_text(rects), str(_hud.brew_menu_texts()), smallest])


func test_results_with_three_ticket_lines_and_a_fine_fits() -> void:
	await _build()
	var tickets: Array[TicketBook.Ticket] = _tickets()
	_fill_results(tickets)
	_hearing.fake_enabled = true
	await _settle()
	assert_true(_hud.results_visible(), "the results panel is visible")
	assert_false(_hud.notice_visible(), "the notice line is hidden at the results")
	assert_eq(_hud.results_texts().size(), 13, "title, 3 ticket lines, 1 fine, 5 totals, echo title, headline and the hint")
	var rects: Dictionary[String, Rect2] = _check_case("results", [])
	assert_true(rects.has("ResultsPanel"), "the results panel was measured")
	assert_true(rects.has("MoodRing"), "the mood ring was measured")
	assert_false(rects.has("Notice"), "no notice rect at the results")
	assert_true(rects.has("DebugLabel"), "the debug label was measured")
	var smallest: int = _check_fonts("results")
	print("layout results: %s | result lines %d, smallest HUD label %d px" % [_rects_text(rects), _hud.results_texts().size(), smallest])


func test_settings_panel_over_the_hud_fits() -> void:
	await _build()
	_fill_shift_hud()
	_hearing.fake_enabled = true
	await _settle()
	await _tap_key(KEY_ESCAPE)
	assert_true(_settings.is_open(), "Escape opens the settings panel")
	await _settle()
	var rects: Dictionary[String, Rect2] = _check_case("settings over hud", ["HudPanel|SettingsPanel"])
	assert_true(rects.has("SettingsPanel"), "the settings panel was measured")
	assert_true(rects.has("HudPanel"), "the shift HUD panel was measured under it")
	assert_true(rects.has("Notice"), "the notice line was measured")
	assert_true(rects.has("MoodRing"), "the mood ring was measured")
	var smallest: int = _check_fonts("settings over hud")
	print("layout settings over hud: %s | settings rows %d px, title %d px, smallest HUD label %d px" % [_rects_text(rects), SettingsPanel.FONT_SIZE, SettingsPanel.TITLE_FONT_SIZE, smallest])


## The debug fake label at the widest text its level can make: the fake is
## clamped to the tracker's encodable range, and even its longest line stays
## inside the frame at ShiftScene.DEBUG_LABEL_POSITION.
func test_debug_label_at_extreme_fake_levels_stays_inside_the_frame() -> void:
	await _build()
	_hud.show_board(_tickets())
	_hearing.fake_enabled = true
	var seen: Array[String] = []
	for level: float in [1000.0, -1000.0]:
		_hearing.fake_db = level
		await _settle()
		var rects: Dictionary[String, Rect2] = _check_case("debug fake %.1f dB" % _hearing.fake_db, [])
		assert_true(rects.has("DebugLabel"), "the debug label was measured at %.1f dB" % _hearing.fake_db)
		_check_fonts("debug fake extreme")
		var label: Label = _debug_label_of(_hearing)
		if label != null:
			seen.append("'%s' (%.0f..%.0f)" % [label.text, rects["DebugLabel"].position.x, rects["DebugLabel"].end.x])
	assert_eq(seen.size(), 2, "two extreme fake levels were measured")
	print("layout debug extremes: %s" % ", ".join(seen))
