extends GutTest
## P1.7: ShiftModel. Phases, clock, bell, arrivals at 3:00 and 6:00, pay, tips,
## fines, results and the Mizzling Echo log (DESIGN 3, 6, 7, 8, 11; PLAN P1.7
## rulings 1-12). Scripted worlds drive a real GroundGrid and Reactions, and
## each worked example forces the written lines so every number on every
## result line can be worked out by hand and is written out in a comment.

const BASE_SEED: int = 20270701
## Seeds found so the seeded draw deals planted lines in the order each
## scenario lists them: seed 1 for the 1-player three-ticket scenarios, 11
## for the 2-player five-ticket one, 319 for the 3-player seven-ticket one and
## 6631 for the 4-player eight-ticket one.
const SEED_A: int = 1
const SEED_B: int = 11
const SEED_C: int = 319
const SEED_D: int = 6631
const SCRATCH: String = "res://reports/test_shift_model"
## The child-process probe that proves the assert. It lives under tests/fixtures
## because it starts an engine process (.claude/rules/sim.md).
const ShiftTimeProbe = preload("res://tests/fixtures/shift_time_probe.gd")
const PLOT_W: int = 9
const PLOT_H: int = 5
const PLOT_CELLS: int = 45

var _content: Content = null
## Addresses of lines planted into scratch content copies, for _line_address.
var _planted: Dictionary[String, String] = {}


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])


# --- helpers ---------------------------------------------------------------

func _grid() -> GroundGrid:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	return GroundGrid.new(_content, heights, BASE_SEED)


func _reactions() -> Reactions:
	return Reactions.new(_content)


## A 9 by 5 plot (45 cells) on its own strip of the 96 m hill.
func _plot_cells(slot: int) -> PackedInt32Array:
	var cells: PackedInt32Array = PackedInt32Array()
	var x0: int = 2 + slot * 10
	for y: int in PLOT_H:
		for x: int in PLOT_W:
			cells.append((4 + y) * GroundGrid.SIZE + x0 + x)
	return cells


## The plot bar the one cell a drizzle pour made wet: a keep_dry ticket fed
## these stays unbroken until the whole plot (with the wet cell) is fed.
func _dry_plot(slot: int) -> PackedInt32Array:
	var cells: PackedInt32Array = _plot_cells(slot)
	return cells.slice(1)


## One drizzle pour adds 40 wet; three pours on a dry cell give wet 120 (soaked).
func _drizzle(grid: GroundGrid, reactions: Reactions, cell: int, times: int) -> void:
	for _pour: int in times:
		reactions.apply(grid, cell, "drizzle", 40, 1)


func _permit_ids(ids: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id: String in ids:
		out.append(id)
	return out


func _starting_permits() -> Array[String]:
	var out: Array[String] = []
	for permit: PermitDef in _content.permits:
		if permit.starts_owned:
			out.append(permit.id)
	return out


func _all_permits() -> Array[String]:
	var out: Array[String] = []
	for permit: PermitDef in _content.permits:
		out.append(permit.id)
	return out


func _new_shift(content: Content, players: int, permits: Array[String], seed_value: int) -> ShiftModel:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return ShiftModel.new(content, rng, players, permits)


## A fresh load of content/ with only the named written lines, in that order.
## With one candidate left the draw always takes it, so batch slots are known.
func _content_with_lines(line_ids: Array[String]) -> Content:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	var content: Content = result.content
	var kept: Array[TicketLineDef] = []
	for line_id: String in line_ids:
		var found: TicketLineDef = null
		for line: TicketLineDef in content.tickets.lines:
			if line.id == line_id:
				found = line
				break
		assert_not_null(found, "line %s exists" % line_id)
		if found != null:
			kept.append(found)
	content.tickets.lines = kept
	return content


func _empty_lines_content() -> Content:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	var content: Content = result.content
	var none: Array[TicketLineDef] = []
	content.tickets.lines = none
	return content


func _plant(content: Content, line_id: String, address_id: String, template_id: String, keep_id: String, min_cloud: String, text_key: String) -> void:
	var line: TicketLineDef = TicketLineDef.new()
	line.id = line_id
	line.address_id = address_id
	line.template_id = template_id
	line.keep_id = keep_id
	line.min_cloud = min_cloud
	line.text_key = text_key
	content.tickets.lines.append(line)
	_planted[line_id] = address_id


func _line_address(line_id: String) -> String:
	for line: TicketLineDef in _content.tickets.lines:
		if line.id == line_id:
			return line.address_id
	return _planted.get(line_id, "")


func _open_step(shift: ShiftModel, t: float) -> bool:
	shift.begin_step(t)
	return shift.phase == ShiftModel.Phase.SHIFT


func _feed(shift: ShiftModel, address_id: String, cells: PackedInt32Array) -> TicketBook.PlotInput:
	var input: TicketBook.PlotInput = shift.input_for(address_id)
	input.cells = cells
	return input


func _assert_line(results: ShiftModel.Results, index: int, line_id: String, arrived: float, finished: float, done: bool, quality: float, speed: float, manners: int, rainbow: bool, pay: int, tip: int) -> void:
	var line: ShiftModel.TicketLine = results.lines[index]
	assert_eq(line.line_id, line_id, "line %d id" % index)
	assert_eq(line.address_id, _line_address(line_id), "line %d address" % index)
	assert_eq(line.arrived_at_s, arrived, "line %d arrived" % index)
	assert_almost_eq(line.finished_at_s, finished, 0.0001, "line %d finished" % index)
	assert_eq(line.done, done, "line %d done" % index)
	assert_almost_eq(line.quality, quality, 0.0001, "line %d quality" % index)
	assert_almost_eq(line.speed, speed, 0.0001, "line %d speed" % index)
	assert_eq(line.manners, manners, "line %d manners" % index)
	assert_eq(line.under_rainbow, rainbow, "line %d under rainbow" % index)
	assert_eq(line.pay_bob, pay, "line %d pay" % index)
	assert_eq(line.tip_bob, tip, "line %d tip" % index)


func _assert_fine(results: ShiftModel.Results, index: int, keep_id: String, address_id: String, neighbour: String, docked: String, time_s: float, amount: int) -> void:
	var fine: ShiftModel.FineLine = results.fines[index]
	assert_eq(fine.reason_key, "fine.reason.keep_broken", "fine %d reason" % index)
	assert_eq(fine.keep_id, keep_id, "fine %d keep" % index)
	assert_eq(fine.address_id, address_id, "fine %d address" % index)
	assert_eq(fine.neighbour_address_id, neighbour, "fine %d neighbour" % index)
	assert_eq(fine.docked_line_id, docked, "fine %d docked line" % index)
	assert_eq(fine.time_s, time_s, "fine %d time" % index)
	assert_eq(fine.amount_bob, amount, "fine %d amount" % index)


func _assert_echo(results: ShiftModel.Results, index: int, kind: String, time_s: float, address_id: String, line_id: String, cost: int) -> void:
	var entry: ShiftModel.EchoEntry = results.echo[index]
	assert_eq(entry.kind, kind, "echo %d kind" % index)
	assert_eq(entry.time_s, time_s, "echo %d time" % index)
	assert_eq(entry.address_id, address_id, "echo %d address" % index)
	assert_eq(entry.line_id, line_id, "echo %d line" % index)
	assert_eq(entry.cost_bob, cost, "echo %d cost" % index)


func _events_text(events: Array[ShiftModel.ShiftEvent]) -> String:
	var parts: Array[String] = []
	for event: ShiftModel.ShiftEvent in events:
		parts.append("%s@%.3f|%s|%s|%d" % [event.kind, event.time_s, event.address_id, event.line_id, event.amount])
	return "\n".join(parts)


## Every field of every result, for equality between two runs and a digest.
func _results_text(results: ShiftModel.Results) -> String:
	var parts: Array[String] = []
	parts.append("ended_early=%s end_reason=%s" % [results.ended_early, results.end_reason_key])
	for line: ShiftModel.TicketLine in results.lines:
		parts.append("line %s %s arrived=%.3f finished=%.3f done=%s q=%.9f speed=%.9f manners=%d rainbow=%s pay=%d tip=%d" % [line.line_id, line.address_id, line.arrived_at_s, line.finished_at_s, line.done, line.quality, line.speed, line.manners, line.under_rainbow, line.pay_bob, line.tip_bob])
	for fine: ShiftModel.FineLine in results.fines:
		parts.append("fine %s %s %s %s %s %.3f %d" % [fine.reason_key, fine.keep_id, fine.address_id, fine.neighbour_address_id, fine.docked_line_id, fine.time_s, fine.amount_bob])
	for entry: ShiftModel.EchoEntry in results.echo:
		parts.append("echo %s %.3f %s %s %d" % [entry.kind, entry.time_s, entry.address_id, entry.line_id, entry.cost_bob])
	parts.append("totals pay=%d tip=%d fine=%d overhead=%d total=%d" % [results.pay_total_bob, results.tip_total_bob, results.fine_total_bob, results.overhead_bob, results.total_bob])
	parts.append("worst=%.3f %s %s" % [results.worst_time_s, results.worst_address_id, results.headline_key])
	return "\n".join(parts)


# --- worked examples, one per player count (rulings 1, 5, 6, 7, 8, 10) ----

## 1 player, 3 tickets (1/1/1), two permits (drizzle, breeze): base 55, x1.5.
## Board: laundry_keep_dry. 3:00: windmill_wind. 6:00: allotments_soak.
func _run_example_a() -> ShiftModel:
	var content: Content = _content_with_lines(["laundry_keep_dry", "windmill_wind", "allotments_soak"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var laundry_dry: PackedInt32Array = _dry_plot(0)
	var laundry_wet: PackedInt32Array = _plot_cells(0)
	var wind_cells: PackedInt32Array = _plot_cells(1)
	var allot_cells: PackedInt32Array = _plot_cells(2)
	for index: int in 32:
		_drizzle(grid, reactions, allot_cells[index], 3)
	_drizzle(grid, reactions, laundry_wet[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "laundry", laundry_dry)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 10.0), "t=10 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 285.0), "t=285 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 315.0), "t=315 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 365.0), "t=365 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells).rainbow = true
	shift.end_step(grid)
	assert_true(_open_step(shift, 660.0), "t=660 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS, "the bell ends example A")
	return shift


func test_one_player_worked_example() -> void:
	var shift: ShiftModel = _run_example_a()
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.ended_early, false)
	assert_eq(results.end_reason_key, "")
	assert_eq(results.lines.size(), 3)
	# base = 55 + 22 * max(0, 2 - 2) = 55; multiplier 1.5; finished pay = roundi(55 * 1.5) = roundi(82.5) = 83
	# laundry keep-only ticket broke at 10 s: open at the bell, quality 0, pay 0, tip 0
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	# windmill_wind arrived 180, finished 315 after 30 s of wind from 285: speed = 1 - (315-180)/(720-180) = 1 - 135/540 = 0.75
	# pay = roundi(55 * 1 * 1.5) = 83; tip = roundi(83 * 0.3 * 0.75) = roundi(18.675) = 19
	_assert_line(results, 1, "windmill_wind", 180.0, 315.0, true, 1.0, 0.75, 1, false, 83, 19)
	# allotments_soak arrived 360, finished 365 (5 s wet hold, no rainbow pay): speed = 1 - 5/360 = 0.986111
	# rainbow at the finishing step doubles the tip: roundi(83 * 0.3 * 0.986111 * 2) = roundi(49.108333) = 49
	_assert_line(results, 2, "allotments_soak", 360.0, 365.0, true, 1.0, 355.0 / 360.0, 1, true, 83, 49)
	# keep_dry at the laundry broke at 10 s; neighbour St Swithin's has no ticket on the board: fine = 15, no docked line
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "", 10.0, 15)
	# pay total = 0 + 83 + 83 = 166; tips = 0 + 19 + 49 = 68; fines = 15
	assert_eq(results.pay_total_bob, 166)
	assert_eq(results.tip_total_bob, 68)
	assert_eq(results.fine_total_bob, 15)
	# overhead = roundi((166 + 68) * 0.1) = roundi(23.4) = 23 (shown, never deducted)
	assert_eq(results.overhead_bob, 23)
	# total = 166 + 68 - 15 = 219
	assert_eq(results.total_bob, 219)
	# Echo: fine at 10 s (15); open laundry ticket at 720 s (roundi(55 * 1.5 * 1) = roundi(82.5) = 83)
	assert_eq(results.echo.size(), 2)
	_assert_echo(results, 0, "echo.log.keep_broken", 10.0, "laundry", "laundry_keep_dry", 15)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry", 83)
	assert_eq(results.worst_time_s, 720.0)
	assert_eq(results.worst_address_id, "laundry")
	assert_eq(results.headline_key, "echo.headline.ticket_unfinished")
	var expected_events: String = "\n".join([
		"shift.started@0.000|||0",
		"ticket.keep_broken@10.000|laundry|laundry_keep_dry|0",
		"shift.tickets@180.000|||1",
		"ticket.finished@315.000|windmill|windmill_wind|83",
		"shift.tickets@360.000|||1",
		"ticket.finished@365.000|allotments|allotments_soak|83",
		"shift.bell_warning@660.000|||0",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||219",
	])
	assert_eq(_events_text(shift.take_events()), expected_events)
	print("shift: 1 player, 2 permits (base 55 x1.5) -> pay 83+83, tips 19+49, fine 15, overhead 23, total 219; keep 10 s, wind speed 0.75, rainbow tip 49; headline %s at %.0f s" % [results.headline_key, results.worst_time_s])


## 2 players, 5 tickets (2/2/1), two permits: base 55, x1.0.
## Board: laundry_keep_dry, windmill_wind. 3:00: allotments_soak, laundry_dry. 6:00: harbour_steps_collection.
func _run_example_b() -> ShiftModel:
	var content: Content = _content_with_lines(["laundry_keep_dry", "windmill_wind", "allotments_soak", "laundry_dry", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 2, _permit_ids(["drizzle", "breeze"]), SEED_B)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var laundry_dry: PackedInt32Array = _dry_plot(0)
	var laundry_wet: PackedInt32Array = _plot_cells(0)
	var wind_cells: PackedInt32Array = _plot_cells(1)
	var allot_cells: PackedInt32Array = _plot_cells(2)
	var harbour_cells: PackedInt32Array = _plot_cells(3)
	for index: int in 32:
		_drizzle(grid, reactions, allot_cells[index], 3)
	_drizzle(grid, reactions, laundry_wet[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "laundry", laundry_dry)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 20.0), "t=20 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 185.0), "t=185 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	shift.end_step(grid)
	assert_true(_open_step(shift, 660.0), "t=660 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 690.0), "t=690 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 705.0), "t=705 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS, "the bell ends example B")
	return shift


func test_two_player_worked_example() -> void:
	var shift: ShiftModel = _run_example_b()
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines.size(), 5)
	# base 55, multiplier 1.0: finished pay = roundi(55 * 1.0) = 55
	# laundry keep-only ticket broke at 20 s: open, quality 0, pay 0, tip 0
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	# windmill_wind arrived 0, wind on at 690 and 705 only: held 15 of 30 s at the bell -> quality 0.5, open
	# open ticket pays by quality: roundi(55 * 0.5 * 1.0) = roundi(27.5) = 28 (half away from zero); tip 0, speed 0
	_assert_line(results, 1, "windmill_wind", 0.0, -1.0, false, 0.5, 0.0, 1, false, 28, 0)
	# allotments_soak arrived 180, finished 185: speed = 1 - (185-180)/(720-180) = 1 - 5/540 = 0.990741
	# pay 55; tip = roundi(55 * 0.3 * 0.990741) = roundi(16.34722) = 16
	_assert_line(results, 2, "allotments_soak", 180.0, 185.0, true, 1.0, 535.0 / 540.0, 1, false, 55, 16)
	# laundry_dry arrived 180 on a 45-cell plot with one cell at wet 40: 44/45 dry >= 0.9, finished at 180
	# speed = 1 - (180-180)/(720-180) = 1.0; pay 55; tip = roundi(55 * 0.3 * 1.0) = roundi(16.5) = 17
	_assert_line(results, 3, "laundry_dry", 180.0, 180.0, true, 1.0, 1.0, 1, false, 55, 17)
	# harbour_steps_collection arrived 360, stray collected at 360: speed 1.0; pay 55; tip roundi(16.5) = 17
	_assert_line(results, 4, "harbour_steps_collection", 360.0, 360.0, true, 1.0, 1.0, 1, false, 55, 17)
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "", 20.0, 15)
	# pay = 0 + 28 + 55 + 55 + 55 = 193; tips = 0 + 0 + 16 + 17 + 17 = 50; fines = 15
	assert_eq(results.pay_total_bob, 193)
	assert_eq(results.tip_total_bob, 50)
	assert_eq(results.fine_total_bob, 15)
	# overhead = roundi((193 + 50) * 0.1) = roundi(24.3) = 24
	assert_eq(results.overhead_bob, 24)
	# total = 193 + 50 - 15 = 228
	assert_eq(results.total_bob, 228)
	# Echo: fine at 20 s (15); unfinished at 720 in board order: keep (roundi(55 * 1 * 1) = 55), wind (roundi(55 * 1 * 0.5) = roundi(27.5) = 28)
	assert_eq(results.echo.size(), 3)
	_assert_echo(results, 0, "echo.log.keep_broken", 20.0, "laundry", "laundry_keep_dry", 15)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry", 55)
	_assert_echo(results, 2, "echo.log.ticket_unfinished", 720.0, "windmill", "windmill_wind", 28)
	assert_eq(results.worst_time_s, 720.0)
	assert_eq(results.worst_address_id, "laundry")
	assert_eq(results.headline_key, "echo.headline.ticket_unfinished")
	var expected_events: String = "\n".join([
		"shift.started@0.000|||0",
		"ticket.keep_broken@20.000|laundry|laundry_keep_dry|0",
		"shift.tickets@180.000|||2",
		"ticket.finished@180.000|laundry|laundry_dry|55",
		"ticket.finished@185.000|allotments|allotments_soak|55",
		"shift.tickets@360.000|||1",
		"ticket.finished@360.000|harbour_steps|harbour_steps_collection|55",
		"shift.bell_warning@660.000|||0",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||228",
	])
	assert_eq(_events_text(shift.take_events()), expected_events)
	print("shift: 2 players, 2 permits (base 55 x1.0) -> pay 193, tips 50, fine 15, overhead 24, total 228; open wind quality 0.5 pays 28; dry finished at arrival tip 17" % [])


## 3 players, 7 tickets (3/2/2), four permits (drizzle, breeze, sun, thunder): base 55 + 22 * 2 = 99, x0.8.
## Board: laundry_keep_dry, st_swithins_strike, allotments_soak. 3:00: windmill_wind, green_rainbow. 6:00: laundry_dry, harbour_steps_collection.
func _run_example_c() -> ShiftModel:
	var content: Content = _content_with_lines(["laundry_keep_dry", "st_swithins_strike", "allotments_soak", "windmill_wind", "green_rainbow", "laundry_dry", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 3, _permit_ids(["drizzle", "breeze", "sun", "thunder"]), SEED_C)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var laundry_dry: PackedInt32Array = _dry_plot(0)
	var laundry_wet: PackedInt32Array = _plot_cells(0)
	var st_cells: PackedInt32Array = _plot_cells(1)
	var allot_cells: PackedInt32Array = _plot_cells(2)
	var wind_cells: PackedInt32Array = _plot_cells(3)
	var green_cells: PackedInt32Array = _plot_cells(4)
	var harbour_cells: PackedInt32Array = _plot_cells(5)
	for index: int in 32:
		_drizzle(grid, reactions, allot_cells[index], 3)
	_drizzle(grid, reactions, laundry_wet[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "laundry", laundry_dry)
	_feed(shift, "st_swithins", st_cells).strikes = 3
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 5.0), "t=5 opens")
	_feed(shift, "laundry", laundry_dry)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells).rainbow = true
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 30.0), "t=30 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "green", green_cells).rainbow = true
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 200.0), "t=200 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "green", green_cells).rainbow = true
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 240.0), "t=240 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "green", green_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 270.0), "t=270 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "green", green_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	shift.end_step(grid)
	assert_true(_open_step(shift, 660.0), "t=660 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS, "the bell ends example C")
	return shift


func test_three_player_worked_example() -> void:
	var shift: ShiftModel = _run_example_c()
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines.size(), 7)
	# base = 55 + 22 * (4 - 2) = 99; multiplier 0.8; finished pay = roundi(99 * 1 * 0.8) = roundi(79.2) = 79
	# laundry keep-only ticket broke at 30 s: open, quality 0, pay 0, tip 0
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	# st_swithins_strike finished at 0 s with 3 strikes (it asks for at most 3): speed = 1 - (0-0)/720 = 1.0
	# pay 79; tip = roundi(79 * 0.3 * 1.0) = roundi(23.7) = 24
	_assert_line(results, 1, "st_swithins_strike", 0.0, 0.0, true, 1.0, 1.0, 1, false, 79, 24)
	# allotments_soak finished at 5 s under a rainbow: speed = 1 - 5/720 = 715/720 = 0.993056
	# tip = roundi(79 * 0.3 * 0.993056 * 2) = roundi(47.070833) = 47
	_assert_line(results, 2, "allotments_soak", 0.0, 5.0, true, 1.0, 715.0 / 720.0, 1, true, 79, 47)
	# windmill_wind arrived 180, finished 270 after 30 s of wind: speed = 1 - 90/540 = 0.833333
	# tip = roundi(79 * 0.3 * 0.833333) = roundi(19.75) = 20
	_assert_line(results, 3, "windmill_wind", 180.0, 270.0, true, 1.0, 5.0 / 6.0, 1, false, 79, 20)
	# green_rainbow arrived 180, 20 s of rainbow to 200: speed = 1 - 20/540 = 520/540 = 0.962963
	# rainbow stands at the finishing step too: tip = roundi(79 * 0.3 * 0.962963 * 2) = roundi(45.644444) = 46
	_assert_line(results, 4, "green_rainbow", 180.0, 200.0, true, 1.0, 520.0 / 540.0, 1, true, 79, 46)
	# laundry_dry arrived 360 on the 44/45 dry laundry plot: finished at 360, speed 1.0; pay 79; tip roundi(23.7) = 24
	_assert_line(results, 5, "laundry_dry", 360.0, 360.0, true, 1.0, 1.0, 1, false, 79, 24)
	# harbour_steps_collection arrived 360, stray collected at 360: speed 1.0; pay 79; tip 24
	_assert_line(results, 6, "harbour_steps_collection", 360.0, 360.0, true, 1.0, 1.0, 1, false, 79, 24)
	# keep_dry broke at the laundry at 30 s: St Swithin's ticket pays 79, dock = min(79, roundi(79 * 0.5)) = min(79, roundi(39.5)) = 40
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "st_swithins_strike", 30.0, 40)
	# pay = 6 * 79 = 474; tips = 0 + 24 + 47 + 20 + 46 + 24 + 24 = 185; fines = 40
	assert_eq(results.pay_total_bob, 474)
	assert_eq(results.tip_total_bob, 185)
	assert_eq(results.fine_total_bob, 40)
	# overhead = roundi((474 + 185) * 0.1) = roundi(65.9) = 66
	assert_eq(results.overhead_bob, 66)
	# total = 474 + 185 - 40 = 619
	assert_eq(results.total_bob, 619)
	# Echo: keep at 30 s (40); unfinished at 720 s (roundi(99 * 0.8 * 1) = roundi(79.2) = 79)
	assert_eq(results.echo.size(), 2)
	_assert_echo(results, 0, "echo.log.keep_broken", 30.0, "laundry", "laundry_keep_dry", 40)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry", 79)
	assert_eq(results.worst_time_s, 720.0)
	assert_eq(results.worst_address_id, "laundry")
	assert_eq(results.headline_key, "echo.headline.ticket_unfinished")
	var expected_events: String = "\n".join([
		"shift.started@0.000|||0",
		"ticket.finished@0.000|st_swithins|st_swithins_strike|79",
		"ticket.finished@5.000|allotments|allotments_soak|79",
		"ticket.keep_broken@30.000|laundry|laundry_keep_dry|0",
		"shift.tickets@180.000|||2",
		"ticket.finished@200.000|green|green_rainbow|79",
		"ticket.finished@270.000|windmill|windmill_wind|79",
		"shift.tickets@360.000|||2",
		"ticket.finished@360.000|laundry|laundry_dry|79",
		"ticket.finished@360.000|harbour_steps|harbour_steps_collection|79",
		"shift.bell_warning@660.000|||0",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||619",
	])
	assert_eq(_events_text(shift.take_events()), expected_events)
	print("shift: 3 players, 4 permits (base 99 x0.8) -> pay 474, tips 185, fine 40 docked from st_swithins_strike, overhead 66, total 619; rainbow tips 47 and 46; headline %s" % [results.headline_key])


## 4 players, 8 tickets (3/3/2), four permits (drizzle, breeze, sun, thunder): base 99, x0.75.
## Board: laundry_keep_dry, allotments_soak, st_swithins_strike.
## 3:00: green_rainbow, windmill_wind, green_live_delivery. 6:00: laundry_dry, harbour_steps_collection.
func _run_example_d() -> ShiftModel:
	var content: Content = _content_with_lines(["laundry_keep_dry", "allotments_soak", "st_swithins_strike", "green_rainbow", "windmill_wind", "green_live_delivery", "laundry_dry", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 4, _permit_ids(["drizzle", "breeze", "sun", "thunder"]), SEED_D)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var laundry_dry: PackedInt32Array = _dry_plot(0)
	var laundry_wet: PackedInt32Array = _plot_cells(0)
	var allot_cells: PackedInt32Array = _plot_cells(1)
	var st_cells: PackedInt32Array = _plot_cells(2)
	var green_cells: PackedInt32Array = _plot_cells(3)
	var wind_cells: PackedInt32Array = _plot_cells(4)
	var harbour_cells: PackedInt32Array = _plot_cells(5)
	var cloud: CloudModel = CloudModel.new(content, "m", "drizzle")
	for index: int in 32:
		_drizzle(grid, reactions, allot_cells[index], 3)
	_drizzle(grid, reactions, laundry_wet[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "laundry", laundry_dry)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells).strikes = 3
	_feed(shift, "green", green_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 5.0), "t=5 opens")
	_feed(shift, "laundry", laundry_dry)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 12.0), "t=12 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	var green_in: TicketBook.PlotInput = _feed(shift, "green", green_cells)
	green_in.rainbow = true
	green_in.live_cloud = cloud
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 200.0), "t=200 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "green", green_cells).rainbow = true
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 225.0), "t=225 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 255.0), "t=255 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	shift.end_step(grid)
	assert_true(_open_step(shift, 660.0), "t=660 opens")
	_feed(shift, "laundry", laundry_wet)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "green", green_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS, "the bell ends example D")
	return shift


func test_four_player_worked_example() -> void:
	var shift: ShiftModel = _run_example_d()
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines.size(), 8)
	# base 99, multiplier 0.75: finished pay = roundi(99 * 1 * 0.75) = roundi(74.25) = 74
	# laundry keep-only ticket broke at 12 s: open, quality 0, pay 0, tip 0
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	# allotments_soak finished at 5 s: speed = 1 - 5/720 = 715/720 = 0.993056
	# tip = roundi(74 * 0.3 * 0.993056) = roundi(22.045833) = 22
	_assert_line(results, 1, "allotments_soak", 0.0, 5.0, true, 1.0, 715.0 / 720.0, 1, false, 74, 22)
	# st_swithins_strike finished at 0 s: speed 1.0; pay 74; tip = roundi(74 * 0.3 * 1.0) = roundi(22.2) = 22
	_assert_line(results, 2, "st_swithins_strike", 0.0, 0.0, true, 1.0, 1.0, 1, false, 74, 22)
	# green_rainbow arrived 180, 20 s of rainbow to 200: speed = 520/540 = 0.962963; rainbow at the finish
	# tip = roundi(74 * 0.3 * 0.962963 * 2) = roundi(42.755556) = 43
	_assert_line(results, 3, "green_rainbow", 180.0, 200.0, true, 1.0, 520.0 / 540.0, 1, true, 74, 43)
	# windmill_wind arrived 180, finished 255 after 30 s of wind from 225: speed = 1 - 75/540 = 465/540 = 31/36
	# tip = roundi(74 * 0.3 * 0.861111) = roundi(19.116667) = 19
	_assert_line(results, 4, "windmill_wind", 180.0, 255.0, true, 1.0, 31.0 / 36.0, 1, false, 74, 19)
	# green_live_delivery arrived 180 and a calm full cloud was handed over at 180, a step
	# where a rainbow stands at the green: speed = 1 - 0/540 = 1.0; the rainbow doubles the tip
	# pay 74; tip = roundi(74 * 0.3 * 1.0 * 2) = roundi(44.4) = 44
	_assert_line(results, 5, "green_live_delivery", 180.0, 180.0, true, 1.0, 1.0, 1, true, 74, 44)
	# laundry_dry arrived 360 on the 44/45 dry laundry plot: finished at 360, speed 1.0; pay 74; tip 22
	_assert_line(results, 6, "laundry_dry", 360.0, 360.0, true, 1.0, 1.0, 1, false, 74, 22)
	# harbour_steps_collection arrived 360, stray collected at 360: speed 1.0; pay 74; tip 22
	_assert_line(results, 7, "harbour_steps_collection", 360.0, 360.0, true, 1.0, 1.0, 1, false, 74, 22)
	# keep_dry broke at the laundry at 12 s: St Swithin's ticket pays 74, dock = min(74, roundi(74 * 0.5)) = 37
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "st_swithins_strike", 12.0, 37)
	# pay = 7 * 74 = 518; tips = 0 + 22 + 22 + 43 + 19 + 44 + 22 + 22 = 194; fines = 37
	assert_eq(results.pay_total_bob, 518)
	assert_eq(results.tip_total_bob, 194)
	assert_eq(results.fine_total_bob, 37)
	# overhead = roundi((518 + 194) * 0.1) = roundi(71.2) = 71
	assert_eq(results.overhead_bob, 71)
	# total = 518 + 194 - 37 = 675
	assert_eq(results.total_bob, 675)
	# Echo: keep at 12 s (37); unfinished at 720 s (roundi(99 * 0.75 * 1) = roundi(74.25) = 74)
	assert_eq(results.echo.size(), 2)
	_assert_echo(results, 0, "echo.log.keep_broken", 12.0, "laundry", "laundry_keep_dry", 37)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry", 74)
	assert_eq(results.worst_time_s, 720.0)
	assert_eq(results.worst_address_id, "laundry")
	assert_eq(results.headline_key, "echo.headline.ticket_unfinished")
	var expected_events: String = "\n".join([
		"shift.started@0.000|||0",
		"ticket.finished@0.000|st_swithins|st_swithins_strike|74",
		"ticket.finished@5.000|allotments|allotments_soak|74",
		"ticket.keep_broken@12.000|laundry|laundry_keep_dry|0",
		"shift.tickets@180.000|||3",
		"ticket.finished@180.000|green|green_live_delivery|74",
		"ticket.finished@200.000|green|green_rainbow|74",
		"ticket.finished@255.000|windmill|windmill_wind|74",
		"shift.tickets@360.000|||2",
		"ticket.finished@360.000|laundry|laundry_dry|74",
		"ticket.finished@360.000|harbour_steps|harbour_steps_collection|74",
		"shift.bell_warning@660.000|||0",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||675",
	])
	assert_eq(_events_text(shift.take_events()), expected_events)
	print("shift: 4 players, 4 permits (base 99 x0.75) -> pay 518, tips 194, fine 37 docked from st_swithins_strike, overhead 71, total 675; live delivery finished under the rainbow at 180, rainbow at 200; headline %s" % [results.headline_key])


# --- 2. ending early (ruling 9) ---------------------------------------------

## 1 player, two permits: board windmill_wind, 3:00 harbour_steps_collection, 6:00 allotments_soak.
func _early_end_prefix(shift: ShiftModel, grid: GroundGrid, reactions: Reactions, allot_cells: PackedInt32Array) -> void:
	var wind_cells: PackedInt32Array = _plot_cells(0)
	var harbour_cells: PackedInt32Array = _plot_cells(1)
	for index: int in 32:
		_drizzle(grid, reactions, allot_cells[index], 3)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180 opens")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 330.0), "t=330 opens")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 345.0), "t=345 opens")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)


func test_ending_early_pays_only_finished_tickets() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "harbour_steps_collection", "allotments_soak"])
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var allot_cells: PackedInt32Array = _plot_cells(2)
	# the same scripted shift, ended early at 345 s
	var early: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	_early_end_prefix(early, grid, reactions, allot_cells)
	assert_eq(early.time_s, 345.0)
	assert_true(early.end_early("shift.end_reason.host_left"))
	assert_eq(early.phase, ShiftModel.Phase.RESULTS)
	var early_results: ShiftModel.Results = early.results()
	assert_true(early_results.ended_early)
	assert_eq(early_results.end_reason_key, "shift.end_reason.host_left")
	assert_eq(early_results.lines.size(), 2, "the 6:00 ticket never arrived")
	# windmill_wind arrived 0 and stood at quality 15/30 = 0.5: open at an early end pays NOTHING (ruling 5)
	_assert_line(early_results, 0, "windmill_wind", 0.0, -1.0, false, 0.5, 0.0, 1, false, 0, 0)
	# harbour_steps_collection finished at 180: pay = roundi(55 * 1 * 1.5) = roundi(82.5) = 83
	# speed = 1 - (180-180)/(720-180) = 1.0; tip = roundi(83 * 0.3 * 1.0) = roundi(24.9) = 25
	_assert_line(early_results, 1, "harbour_steps_collection", 180.0, 180.0, true, 1.0, 1.0, 1, false, 83, 25)
	assert_eq(early_results.fines.size(), 0)
	assert_eq(early_results.pay_total_bob, 83)
	assert_eq(early_results.tip_total_bob, 25)
	assert_eq(early_results.fine_total_bob, 0)
	# overhead = roundi((83 + 25) * 0.1) = roundi(10.8) = 11; total = 83 + 25 = 108
	assert_eq(early_results.overhead_bob, 11)
	assert_eq(early_results.total_bob, 108)
	# Echo at the early end (345 s): unfinished cost = roundi(55 * 1.5 * (1 - 0.5)) = roundi(41.25) = 41
	assert_eq(early_results.echo.size(), 1)
	_assert_echo(early_results, 0, "echo.log.ticket_unfinished", 345.0, "windmill", "windmill_wind", 41)
	assert_eq(early_results.worst_time_s, 345.0)
	assert_eq(early_results.worst_address_id, "windmill")
	assert_eq(early_results.headline_key, "echo.headline.ticket_unfinished")
	assert_eq(_events_text(early.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"shift.tickets@180.000|||1",
		"ticket.finished@180.000|harbour_steps|harbour_steps_collection|83",
		"shift.ended@345.000|||108",
	]))
	# the same shift run to the bell pays the open wind ticket by the quality it stands at (0.5)
	var late: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var bell_grid: GroundGrid = _grid()
	var bell_reactions: Reactions = _reactions()
	var bell_allot: PackedInt32Array = _plot_cells(2)
	var wind_cells: PackedInt32Array = _plot_cells(0)
	var harbour_cells: PackedInt32Array = _plot_cells(1)
	var dry_allot: PackedInt32Array = _plot_cells(3)
	_early_end_prefix(late, bell_grid, bell_reactions, bell_allot)
	# wind is off at 360 (the hold resets), then on again for 15 s before the bell
	assert_true(_open_step(late, 360.0), "t=360 opens")
	_feed(late, "windmill", wind_cells)
	var harbour_in: TicketBook.PlotInput = _feed(late, "harbour_steps", harbour_cells)
	harbour_in.stray_collected = false
	_feed(late, "allotments", bell_allot)
	late.end_step(bell_grid)
	# from 690 s the allotments plot is dry again, so its soak hold drops and it
	# stands at quality 0 at the bell
	assert_true(_open_step(late, 690.0), "t=690 opens")
	_feed(late, "windmill", wind_cells).wind = true
	_feed(late, "harbour_steps", harbour_cells)
	_feed(late, "allotments", dry_allot)
	late.end_step(bell_grid)
	assert_true(_open_step(late, 695.0), "t=695 opens")
	_feed(late, "windmill", wind_cells).wind = true
	_feed(late, "harbour_steps", harbour_cells)
	_feed(late, "allotments", dry_allot)
	late.end_step(bell_grid)
	assert_true(_open_step(late, 705.0), "t=705 opens")
	_feed(late, "windmill", wind_cells).wind = true
	_feed(late, "harbour_steps", harbour_cells)
	_feed(late, "allotments", dry_allot)
	late.end_step(bell_grid)
	late.begin_step(720.0)
	assert_eq(late.phase, ShiftModel.Phase.RESULTS)
	var bell_results: ShiftModel.Results = late.results()
	assert_false(bell_results.ended_early)
	assert_eq(bell_results.end_reason_key, "")
	assert_eq(bell_results.lines.size(), 3)
	# open at the bell: quality 0.5 -> pay = roundi(55 * 0.5 * 1.5) = roundi(41.25) = 41; no tip (speed 0)
	_assert_line(bell_results, 0, "windmill_wind", 0.0, -1.0, false, 0.5, 0.0, 1, false, 41, 0)
	_assert_line(bell_results, 1, "harbour_steps_collection", 180.0, 180.0, true, 1.0, 1.0, 1, false, 83, 25)
	_assert_line(bell_results, 2, "allotments_soak", 360.0, -1.0, false, 0.0, 0.0, 1, false, 0, 0)
	# pay = 41 + 83 + 0 = 124; tips 25; overhead = roundi(149 * 0.1) = roundi(14.9) = 15; total = 149
	assert_eq(bell_results.pay_total_bob, 124)
	assert_eq(bell_results.tip_total_bob, 25)
	assert_eq(bell_results.overhead_bob, 15)
	assert_eq(bell_results.total_bob, 149)
	# Echo: wind unfinished roundi(55 * 1.5 * 0.5) = 41; soak unfinished roundi(55 * 1.5 * 1) = roundi(82.5) = 83
	assert_eq(bell_results.echo.size(), 2)
	_assert_echo(bell_results, 0, "echo.log.ticket_unfinished", 720.0, "windmill", "windmill_wind", 41)
	_assert_echo(bell_results, 1, "echo.log.ticket_unfinished", 720.0, "allotments", "allotments_soak", 83)
	assert_eq(bell_results.worst_time_s, 720.0)
	assert_eq(bell_results.worst_address_id, "allotments")
	print("shift: early end at 345 s -> wind open at quality 0.5 pays 0, collection finished pays 83 + tip 25, total 108; at the bell the same open wind ticket pays 41 by its quality, total 149" % [])


func test_ending_early_keeps_fines_and_the_echo() -> void:
	var content: Content = _content_with_lines(["laundry_keep_dry", "windmill_wind", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	var wet_cells: PackedInt32Array = _plot_cells(0)
	_drizzle(grid, reactions, wet_cells[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "laundry", dry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 10.0), "t=10 opens")
	_feed(shift, "laundry", wet_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 20.0), "t=20 opens")
	_feed(shift, "laundry", wet_cells)
	shift.end_step(grid)
	assert_true(shift.end_early("shift.end_reason.all_done"))
	var results: ShiftModel.Results = shift.results()
	assert_true(results.ended_early)
	assert_eq(results.end_reason_key, "shift.end_reason.all_done")
	assert_eq(results.lines.size(), 1, "neither 3:00 nor 6:00 had come")
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "", 10.0, 15)
	assert_eq(results.pay_total_bob, 0)
	assert_eq(results.tip_total_bob, 0)
	assert_eq(results.fine_total_bob, 15)
	assert_eq(results.overhead_bob, 0)
	assert_eq(results.total_bob, -15, "a shift with fines and no pay totals below zero; Company.pay_in clamps at 0")
	# Echo: keep broken at 10 s (15); unfinished at 20 s (roundi(55 * 1.5 * 1) = roundi(82.5) = 83)
	assert_eq(results.echo.size(), 2)
	_assert_echo(results, 0, "echo.log.keep_broken", 10.0, "laundry", "laundry_keep_dry", 15)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 20.0, "laundry", "laundry_keep_dry", 83)
	assert_eq(_events_text(shift.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"ticket.keep_broken@10.000|laundry|laundry_keep_dry|0",
		"shift.ended@20.000|||-15",
	]))
	print("shift: early end at 20 s with a broken keep -> fine 15, pay 0, total -15, echo keep 15 at 10 s then unfinished 83 at 20 s" % [])


func test_an_unbroken_keep_only_ticket_is_paid_when_the_shift_ends_early() -> void:
	var content: Content = _content_with_lines(["laundry_keep_dry", "windmill_wind", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "laundry", dry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 10.0), "t=10 opens")
	_feed(shift, "laundry", dry_cells)
	shift.end_step(grid)
	assert_true(shift.end_early("shift.end_reason.player_quit"))
	var results: ShiftModel.Results = shift.results()
	assert_true(results.ended_early)
	assert_eq(results.end_reason_key, "shift.end_reason.player_quit")
	assert_eq(results.lines.size(), 1)
	# sealed at the early end, 10 s in: pay = roundi(55 * 1 * 1.5) = roundi(82.5) = 83
	# speed 0 for a sealed keep-only ticket, exactly as at the bell, so tip = 0
	_assert_line(results, 0, "laundry_keep_dry", 0.0, 10.0, true, 1.0, 0.0, 1, false, 83, 0)
	assert_eq(results.pay_total_bob, 83)
	assert_eq(results.tip_total_bob, 0)
	assert_eq(results.fine_total_bob, 0)
	# overhead = roundi(83 * 0.1) = roundi(8.3) = 8; total = 83
	assert_eq(results.overhead_bob, 8)
	assert_eq(results.total_bob, 83)
	assert_eq(results.echo.size(), 0)
	assert_eq(results.worst_time_s, -1.0)
	assert_eq(results.worst_address_id, "")
	assert_eq(results.headline_key, "echo.headline.all_well")
	# sealed at the early end: exactly one ticket.finished at that moment
	assert_eq(_events_text(shift.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"ticket.finished@10.000|laundry|laundry_keep_dry|83",
		"shift.ended@10.000|||83",
	]))
	# the same unbroken keep-only ticket run to the bell gets speed 0 and the same tip (0)
	var late: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var late_grid: GroundGrid = _grid()
	late.start()
	assert_true(_open_step(late, 0.0), "late t=0 opens")
	_feed(late, "laundry", dry_cells)
	late.end_step(late_grid)
	assert_true(_open_step(late, 10.0), "late t=10 opens")
	_feed(late, "laundry", dry_cells)
	late.end_step(late_grid)
	assert_true(_open_step(late, 180.0), "late t=180 opens")
	_feed(late, "laundry", dry_cells)
	_feed(late, "windmill", _plot_cells(1))
	_feed(late, "harbour_steps", _plot_cells(2))
	late.end_step(late_grid)
	assert_true(_open_step(late, 360.0), "late t=360 opens")
	_feed(late, "laundry", dry_cells)
	_feed(late, "windmill", _plot_cells(1))
	_feed(late, "harbour_steps", _plot_cells(2))
	late.end_step(late_grid)
	late.begin_step(720.0)
	var late_line: ShiftModel.TicketLine = _line_of(late.results(), "laundry_keep_dry")
	assert_not_null(late_line)
	assert_eq(late_line.finished_at_s, 720.0)
	assert_eq(late_line.speed, 0.0, "keep-only speed 0 at the bell")
	assert_eq(late_line.tip_bob, 0, "keep-only tip 0 at the bell as at the early end")
	assert_eq(late_line.tip_bob, results.lines[0].tip_bob, "same tip whether the shift ends at the bell or early at 10 s")
	print("shift: early end at 10 s with an unbroken keep-only ticket -> finished at 10 s, pay 83, speed 0, tip 0, total 83; the same ticket at the bell also tips 0; headline %s" % [results.headline_key])


## Ruling A: a stand-alone keep-only ticket raises ticket.finished only when
## it is sealed, at the closing bell or at an early end, never at a clean step.
func test_keep_only_ticket_raises_finished_only_when_sealed() -> void:
	var content: Content = _content_with_lines(["laundry_keep_dry", "windmill_wind", "allotments_soak"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var dry_cells: PackedInt32Array = _plot_cells(0)
	var wind_cells: PackedInt32Array = _plot_cells(1)
	var allot_cells: PackedInt32Array = _plot_cells(2)
	var all_events: Array[ShiftModel.ShiftEvent] = []
	shift.start()
	all_events.append_array(shift.take_events())
	for t: float in [0.0, 10.0, 180.0, 360.0, 660.0]:
		assert_true(_open_step(shift, t), "t=%.0f opens" % t)
		_feed(shift, "laundry", dry_cells)
		_feed(shift, "windmill", wind_cells)
		_feed(shift, "allotments", allot_cells)
		shift.end_step(grid)
		all_events.append_array(shift.take_events())
	var before_bell: Array[String] = []
	for event: ShiftModel.ShiftEvent in all_events:
		if event.kind == "ticket.finished":
			before_bell.append("%s@%.3f" % [event.line_id, event.time_s])
	assert_eq(before_bell.size(), 0, "no ticket.finished while the keep-only ticket holds: %s" % str(before_bell))
	shift.begin_step(720.0)
	all_events.append_array(shift.take_events())
	var finished_events: int = 0
	for event: ShiftModel.ShiftEvent in all_events:
		if event.kind == "ticket.finished":
			finished_events += 1
	assert_eq(finished_events, 1, "exactly one ticket.finished, at the bell")
	assert_eq(_events_text(all_events), "\n".join([
		"shift.started@0.000|||0",
		"shift.tickets@180.000|||1",
		"shift.tickets@360.000|||1",
		"shift.bell_warning@660.000|||0",
		"ticket.finished@720.000|laundry|laundry_keep_dry|83",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||83",
	]))
	# the same keep-only ticket breaking at 200 s: ticket.keep_broken, no ticket.finished
	var broken: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var broken_grid: GroundGrid = _grid()
	var broken_reactions: Reactions = _reactions()
	var wet_cells: PackedInt32Array = _plot_cells(0)
	_drizzle(broken_grid, broken_reactions, wet_cells[0], 1)
	broken.start()
	assert_true(_open_step(broken, 0.0), "broken t=0 opens")
	_feed(broken, "laundry", _dry_plot(0))
	broken.end_step(broken_grid)
	assert_true(_open_step(broken, 180.0), "broken t=180 opens")
	_feed(broken, "laundry", _dry_plot(0))
	_feed(broken, "windmill", wind_cells)
	_feed(broken, "allotments", allot_cells)
	broken.end_step(broken_grid)
	assert_true(_open_step(broken, 200.0), "broken t=200 opens")
	_feed(broken, "laundry", wet_cells)
	_feed(broken, "windmill", wind_cells)
	_feed(broken, "allotments", allot_cells)
	broken.end_step(broken_grid)
	broken.begin_step(720.0)
	var broken_results: ShiftModel.Results = broken.results()
	_assert_line(broken_results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	assert_eq(_events_text(broken.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"shift.tickets@180.000|||1",
		"ticket.keep_broken@200.000|laundry|laundry_keep_dry|0",
		"shift.tickets@360.000|||1",
		"shift.bell_warning@660.000|||0",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||-15",
	]))
	print("shift: keep-only holds to the bell -> no ticket.finished before 720 s, exactly one ticket.finished@720 (laundry, 83) then bell and ended 83; breaks at 200 s -> ticket.keep_broken@200, no ticket.finished, total -15" % [])


# --- 3. determinism (ruling 11) --------------------------------------------

func test_same_seed_and_inputs_give_identical_results_events_and_echo() -> void:
	var first: ShiftModel = _run_example_c()
	var second: ShiftModel = _run_example_c()
	assert_true(first != second, "two separate models")
	var first_results: ShiftModel.Results = first.results()
	var second_results: ShiftModel.Results = second.results()
	var first_text: String = _results_text(first_results)
	var second_text: String = _results_text(second_results)
	assert_eq(first_text, second_text, "every result field is identical")
	var first_events: String = _events_text(first.take_events())
	var second_events: String = _events_text(second.take_events())
	assert_eq(first_events, second_events, "every event is identical")
	# not an equality over nothing: the scenario has lines, a fine, echo entries and events
	assert_eq(first_results.lines.size(), 7)
	assert_eq(first_results.fines.size(), 1)
	assert_eq(first_results.echo.size(), 2)
	assert_gt(first_events.length(), 0)
	# compare ticket objects' drawn numbers too (strike count comes from the generator)
	assert_eq(first.tickets.size(), second.tickets.size())
	for index: int in first.tickets.size():
		assert_eq(first.tickets[index].line_id, second.tickets[index].line_id)
		assert_eq(first.tickets[index].strikes_required, second.tickets[index].strikes_required)
		assert_eq(first.tickets[index].finished_at_s, second.tickets[index].finished_at_s)
		assert_eq(first.tickets[index].quality, second.tickets[index].quality)
	print("shift: determinism, seed %d run twice on the 3-player worked example -> results digest %d, events digest %d, identical=%s" % [SEED_C, first_text.hash(), first_events.hash(), first_text == second_text])


func _opening_ids(seed_value: int, permits: Array[String]) -> String:
	var shift: ShiftModel = _new_shift(_content, 3, permits, seed_value)
	var ids: Array[String] = []
	for ticket: TicketBook.Ticket in shift.tickets:
		ids.append(ticket.line_id)
	return ", ".join(ids)


func test_a_different_seed_draws_different_tickets() -> void:
	var permits: Array[String] = _all_permits()
	var base_ids: String = _opening_ids(BASE_SEED, permits)
	assert_eq(_opening_ids(BASE_SEED, permits), base_ids, "the same seed again draws the same opening tickets")
	var different: int = 0
	for offset: int in 20:
		if _opening_ids(BASE_SEED + 1 + offset, permits) != base_ids:
			different += 1
	assert_gt(different, 0, "other seeds draw different opening tickets")
	print("shift: seed %d 3 players all permits -> opening %s; %d of 20 other seeds differ" % [BASE_SEED, base_ids, different])


# --- 4. phases, clock, arrivals, bell (rulings 1, 2, 3) ---------------------

func test_phases_board_then_shift_then_results() -> void:
	var shift: ShiftModel = _new_shift(_content, 1, _starting_permits(), BASE_SEED)
	assert_eq(shift.phase, ShiftModel.Phase.BOARD)
	assert_eq(shift.time_s, 0.0)
	assert_eq(shift.tickets.size(), 1, "one player gets ceil(3 / 3) = 1 board ticket")
	assert_eq(shift.take_events().size(), 0, "no events in the untimed board phase")
	assert_false(shift.bell_warning_rung)
	shift.start()
	assert_eq(shift.phase, ShiftModel.Phase.SHIFT)
	assert_eq(_events_text(shift.take_events()), "shift.started@0.000|||0")
	var grid: GroundGrid = _grid()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, shift.tickets[0].address_id, _plot_cells(0))
	shift.end_step(grid)
	assert_eq(shift.phase, ShiftModel.Phase.SHIFT)
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS)
	assert_not_null(shift.results())
	print("shift: phase BOARD -> SHIFT on start() -> RESULTS at 720 s; opening batch of 1, events %d" % [shift.take_events().size()])


func test_batches_deal_evenly_for_each_player_count() -> void:
	var expected_tickets: Array[int] = [3, 5, 7, 8]
	var expected_batches: Array[String] = ["1/1/1", "2/2/1", "3/2/2", "3/3/2"]
	var permits: Array[String] = _all_permits()
	var lines: Array[String] = []
	for index: int in 4:
		var players: int = index + 1
		var shift: ShiftModel = _new_shift(_content, players, permits, BASE_SEED)
		var batch1: int = shift.tickets.size()
		shift.start()
		var grid: GroundGrid = _grid()
		assert_true(_open_step(shift, 0.0), "t=0")
		shift.end_step(grid)
		assert_true(_open_step(shift, 180.0), "t=180")
		shift.end_step(grid)
		var batch2: int = shift.tickets.size() - batch1
		assert_true(_open_step(shift, 360.0), "t=360")
		shift.end_step(grid)
		var batch3: int = shift.tickets.size() - batch1 - batch2
		shift.begin_step(720.0)
		assert_eq(shift.phase, ShiftModel.Phase.RESULTS, "%d players: the bell at 720 ends the shift" % players)
		var results: ShiftModel.Results = shift.results()
		var dealt: String = "%d/%d/%d" % [batch1, batch2, batch3]
		assert_eq(dealt, expected_batches[index], "%d players deal %s" % [players, expected_batches[index]])
		assert_eq(results.lines.size(), expected_tickets[index], "%d players get %d tickets" % [players, expected_tickets[index]])
		# arrivals carry the scheduled time: 0 for the board, 180 and 360 for the two arrivals
		for slot: int in batch1:
			assert_eq(results.lines[slot].arrived_at_s, 0.0, "%d players board line %d arrived at 0" % [players, slot])
		for slot: int in batch2:
			assert_eq(results.lines[batch1 + slot].arrived_at_s, 180.0, "%d players arrival 1 line %d arrived at 180" % [players, slot])
		for slot: int in batch3:
			assert_eq(results.lines[batch1 + batch2 + slot].arrived_at_s, 360.0, "%d players arrival 2 line %d arrived at 360" % [players, slot])
		lines.append("%d players %s" % [players, dealt])
	print("shift: batches %s; tickets per shift 3, 5, 7, 8; arrival times 0, 180, 360" % [", ".join(lines)])


func test_arrivals_carry_their_scheduled_times_even_when_a_step_jumps_past_them() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "allotments_soak", "harbour_steps_collection"])
	# a step at 200 s past the first arrival at 180
	var first: ShiftModel = _new_shift(content, 1, _starting_permits(), SEED_A)
	var grid: GroundGrid = _grid()
	first.start()
	assert_true(_open_step(first, 0.0), "t=0")
	_feed(first, "windmill", _plot_cells(0))
	first.end_step(grid)
	assert_eq(first.tickets.size(), 1)
	assert_true(_open_step(first, 200.0), "t=200")
	_feed(first, "windmill", _plot_cells(0))
	_feed(first, "allotments", _plot_cells(1))
	first.end_step(grid)
	assert_eq(first.tickets.size(), 2, "the 3:00 batch was drawn at the step at or after 180 s")
	assert_eq(first.tickets[1].line_id, "allotments_soak")
	assert_true(first.bell_warning_rung == false)
	first.begin_step(720.0)
	var first_results: ShiftModel.Results = first.results()
	assert_eq(first_results.lines[1].arrived_at_s, 180.0, "its arrival is 180 s, not the 200 s step")
	assert_eq(first_results.lines[2].arrived_at_s, 360.0)
	assert_eq(_events_text(first.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"shift.tickets@180.000|||1",
		"shift.tickets@360.000|||1",
		"shift.bell_warning@660.000|||0",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||0",
	]))
	# one jump past both arrivals draws both in order, at their scheduled times
	var second: ShiftModel = _new_shift(content, 1, _starting_permits(), SEED_A)
	var second_grid: GroundGrid = _grid()
	second.start()
	assert_true(_open_step(second, 0.0), "t=0")
	_feed(second, "windmill", _plot_cells(0))
	second.end_step(second_grid)
	second.begin_step(720.0)
	assert_eq(second.tickets.size(), 3, "both arrival batches drawn in one step")
	assert_eq(second.tickets[1].line_id, "allotments_soak", "the 3:00 batch first")
	assert_eq(second.tickets[2].line_id, "harbour_steps_collection", "then the 6:00 batch")
	var second_results: ShiftModel.Results = second.results()
	assert_eq(second_results.lines[1].arrived_at_s, 180.0)
	assert_eq(second_results.lines[2].arrived_at_s, 360.0)
	assert_eq(_events_text(second.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"shift.tickets@180.000|||1",
		"shift.tickets@360.000|||1",
		"shift.bell_warning@660.000|||0",
		"shift.bell@720.000|||0",
		"shift.ended@720.000|||0",
	]))
	print("shift: step at 200 s drew line %s with arrived_at_s 180.0; step at 720 s from 0 drew %s then %s at 180 and 360" % [first.tickets[1].line_id, second.tickets[1].line_id, second.tickets[2].line_id])


func test_warning_rings_once_at_660() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "allotments_soak", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 1, _starting_permits(), SEED_A)
	var grid: GroundGrid = _grid()
	shift.start()
	assert_eq(shift.take_events().size(), 1, "just shift.started")
	var warnings: Array[String] = []
	for t: float in [0.0, 659.0, 660.0, 661.0, 700.0, 719.0]:
		assert_true(_open_step(shift, t), "t=%.0f" % t)
		_feed(shift, "windmill", _plot_cells(0))
		_feed(shift, "allotments", _plot_cells(1))
		_feed(shift, "harbour_steps", _plot_cells(2))
		shift.end_step(grid)
		var rung_at: float = -1.0
		for event: ShiftModel.ShiftEvent in shift.take_events():
			if event.kind == "shift.bell_warning":
				rung_at = event.time_s
				warnings.append("warning at %.0f s (clock %.0f s, rung %s)" % [event.time_s, shift.time_s, shift.bell_warning_rung])
		if t < 660.0:
			assert_eq(rung_at, -1.0, "no warning before 660 s (at %.0f)" % t)
			assert_false(shift.bell_warning_rung)
		elif t == 660.0:
			assert_eq(rung_at, 660.0, "the warning at 660 s")
			assert_true(shift.bell_warning_rung)
		else:
			assert_eq(rung_at, -1.0, "no second warning at %.0f s" % t)
			assert_true(shift.bell_warning_rung)
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS)
	assert_eq(warnings.size(), 1, "the bell warning rings once")
	assert_eq(warnings[0], "warning at 660 s (clock 660 s, rung true)")
	var bell_events: Array[ShiftModel.ShiftEvent] = shift.take_events()
	assert_eq(_events_text(bell_events), "shift.bell@720.000|||0\nshift.ended@720.000|||0")
	print("shift: bell warning once at 660 s, rung flag false before and true after; bell at 720 s then ended; %s" % [warnings[0]])


func test_bell_closes_keep_tickets_and_leaves_open_ones() -> void:
	var content: Content = _content_with_lines(["laundry_keep_dry", "windmill_wind", "allotments_soak"])
	var shift: ShiftModel = _new_shift(content, 1, _starting_permits(), SEED_A)
	var grid: GroundGrid = _grid()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "laundry", dry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "laundry", dry_cells)
	_feed(shift, "windmill", _plot_cells(1))
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "laundry", dry_cells)
	_feed(shift, "windmill", _plot_cells(1))
	_feed(shift, "allotments", _plot_cells(2))
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines.size(), 3)
	# the unbroken keep-only ticket is sealed at 720 s: done, quality 1, pay = roundi(55 * 1.5) = 83, speed 0 so tip 0
	_assert_line(results, 0, "laundry_keep_dry", 0.0, 720.0, true, 1.0, 0.0, 1, false, 83, 0)
	# the two template tickets never met their goal: left open, quality 0, finished -1, pay 0
	_assert_line(results, 1, "windmill_wind", 180.0, -1.0, false, 0.0, 0.0, 1, false, 0, 0)
	_assert_line(results, 2, "allotments_soak", 360.0, -1.0, false, 0.0, 0.0, 1, false, 0, 0)
	assert_eq(results.pay_total_bob, 83)
	assert_eq(results.tip_total_bob, 0)
	assert_eq(results.overhead_bob, 8, "roundi(83 * 0.1) = 8")
	assert_eq(results.total_bob, 83)
	# Echo: two unfinished at 720 s, each roundi(55 * 1.5 * 1) = 83; earliest on a tie is the windmill (board order)
	assert_eq(results.echo.size(), 2)
	_assert_echo(results, 0, "echo.log.ticket_unfinished", 720.0, "windmill", "windmill_wind", 83)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 720.0, "allotments", "allotments_soak", 83)
	assert_eq(results.worst_time_s, 720.0)
	assert_eq(results.worst_address_id, "windmill")
	assert_eq(results.headline_key, "echo.headline.ticket_unfinished")
	print("shift: bell at 720 s seals the keep-only ticket (done, 720 s, pay 83, speed 0) and leaves windmill_wind and allotments_soak open (done false, quality 0, pay 0); worst moment 720 s windmill" % [])


func test_step_past_the_end_is_clamped() -> void:
	var shift: ShiftModel = _new_shift(_content, 1, _starting_permits(), BASE_SEED)
	var grid: GroundGrid = _grid()
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, shift.tickets[0].address_id, _plot_cells(0))
	shift.end_step(grid)
	shift.begin_step(5000.0)
	assert_eq(shift.time_s, 720.0, "a step past the end is clamped to length_s")
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS)
	assert_true(shift.bell_warning_rung)
	assert_eq(shift.tickets.size(), 3, "the 3:00 and 6:00 batches were drawn before the bell")
	var events: String = _events_text(shift.take_events())
	assert_true(events.ends_with("shift.bell@720.000|||0\nshift.ended@720.000|||0"), events)
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines[1].arrived_at_s, 180.0)
	assert_eq(results.lines[2].arrived_at_s, 360.0)
	print("shift: begin_step(5000) -> time_s 720.0, phase RESULTS, %d tickets, events end: %s" % [shift.tickets.size(), events.split("\n")[events.split("\n").size() - 2].replace("@", " @")])


func test_missing_inputs_counts_addresses_the_caller_never_asked_for() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "allotments_soak", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 1, _starting_permits(), SEED_A)
	var grid: GroundGrid = _grid()
	var wind_cells: PackedInt32Array = _plot_cells(0)
	var allot_cells: PackedInt32Array = _plot_cells(1)
	var harbour_cells: PackedInt32Array = _plot_cells(2)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "windmill", wind_cells)
	shift.end_step(grid)
	assert_eq(shift.missing_inputs, 0, "the only address on the board was asked for")
	# at 3:00 the allotments ticket arrives and the caller never asks for its address
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "windmill", wind_cells)
	shift.end_step(grid)
	assert_eq(shift.missing_inputs, 1, "one address on the board was never asked for")
	assert_eq(shift.tickets[1].quality, 0.0, "its empty input has no cells to score")
	assert_false(shift.tickets[1].done)
	assert_true(_open_step(shift, 185.0), "t=185")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_eq(shift.missing_inputs, 0, "the count is per step and the caller filled every address")
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_eq(shift.missing_inputs, 0)
	print("shift: missing_inputs 0 with the board address fed, 1 when the 3:00 address was skipped (its ticket stayed at quality 0), 0 again when fed" % [])


func test_an_earlier_time_is_refused_by_an_assert() -> void:
	var out: Array = []
	var code: int = ShiftTimeProbe.run(out)
	var text: String = "\n".join(PackedStringArray(out))
	var marker: String = ""
	for line: String in text.split("\n"):
		if line.begins_with("shift-time-probe:"):
			marker = line.strip_edges()
	assert_eq(code, 0, "the probe exits cleanly after the refused step")
	assert_true(text.contains("Assertion failed"), "the assert fired in the child process")
	assert_eq(marker, "shift-time-probe: time_s=100.0 phase=1 tickets=1", "the clock stayed at 100 s and the phase stayed SHIFT")
	print("shift: begin_step(50.0) after begin_step(100.0) in a child process -> %s (assert fired, state unchanged)" % [marker])


# --- 5. tips (ruling 6) -----------------------------------------------------

func test_tip_speed_at_arrival_half_way_and_the_bell() -> void:
	var content: Content = _content_with_lines(["harbour_steps_collection", "windmill_wind", "laundry_keep_dry"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var harbour_cells: PackedInt32Array = _plot_cells(0)
	var wind_cells: PackedInt32Array = _plot_cells(1)
	var laundry_cells: PackedInt32Array = _plot_cells(2)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "laundry", laundry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "laundry", laundry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 330.0), "t=330")
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "laundry", laundry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "laundry", laundry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 660.0), "t=660")
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "laundry", laundry_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	# finished at arrival (0 s): speed = 1 - (0-0)/720 = 1.0; pay 83; tip = roundi(83 * 0.3 * 1.0) = roundi(24.9) = 25
	_assert_line(results, 0, "harbour_steps_collection", 0.0, 0.0, true, 1.0, 1.0, 1, false, 83, 25)
	# arrived 180, finished 360 after 30 s of wind: speed = 1 - 180/540 = 2/3; tip = roundi(83 * 0.3 * 2/3) = roundi(16.6) = 17
	_assert_line(results, 1, "windmill_wind", 180.0, 360.0, true, 1.0, 2.0 / 3.0, 1, false, 83, 17)
	# keep-only ticket sealed at the bell (arrived 360, finished 720): speed = 1 - 360/360 = 0.0; tip 0
	_assert_line(results, 2, "laundry_keep_dry", 360.0, 720.0, true, 1.0, 0.0, 1, false, 83, 0)
	assert_eq(results.pay_total_bob, 249)
	assert_eq(results.tip_total_bob, 42)
	assert_eq(results.overhead_bob, 29, "roundi((249 + 42) * 0.1) = roundi(29.1) = 29")
	assert_eq(results.total_bob, 291)
	assert_eq(results.echo.size(), 0)
	print("shift: tip speed boundaries -> finished at arrival speed 1.0 tip 25; finished at 360 s speed 2/3 tip 17; keep-only sealed at the bell speed 0.0 tip 0" % [])


func _windmill_keep_content() -> Content:
	var content: Content = _empty_lines_content()
	_plant(content, "windmill_keep_wind", "windmill", "wind", "keep_dry", "s", "ticket.windmill_wind")
	_plant(content, "harbour_steps_collection", "harbour_steps", "collection", "", "m", "ticket.harbour_steps_collection")
	_plant(content, "allotments_soak", "allotments", "soak", "", "m", "ticket.allotments_soak")
	return content


## One scripted shift with a wind ticket that carries keep_dry at the windmill.
## cloud_time > 0 reports a cloud going off at the windmill at that time;
## break_keep_at 10 breaks the keep at 10 s; rainbow finishes the ticket under a rainbow.
func _run_windmill_keep(cloud_time: float, break_keep_at: float, rainbow: bool) -> ShiftModel:
	var content: Content = _windmill_keep_content()
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	var wet_cells: PackedInt32Array = _plot_cells(0)
	var harbour_cells: PackedInt32Array = _plot_cells(1)
	var allot_cells: PackedInt32Array = _plot_cells(2)
	for index: int in 32:
		_drizzle(grid, reactions, allot_cells[index], 3)
	_drizzle(grid, reactions, wet_cells[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "windmill", dry_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 10.0), "t=10")
	_feed(shift, "windmill", wet_cells if break_keep_at == 10.0 else dry_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 20.0), "t=20")
	_feed(shift, "windmill", wet_cells if break_keep_at == 10.0 else dry_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 30.0), "t=30")
	var last_in: TicketBook.PlotInput = _feed(shift, "windmill", wet_cells if break_keep_at == 10.0 else dry_cells)
	last_in.wind = true
	last_in.rainbow = rainbow
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	if cloud_time > 0.0 and cloud_time <= 30.0:
		shift.cloud_went_off("windmill", cloud_time)
	if cloud_time > 30.0:
		shift.cloud_went_off("windmill", cloud_time)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "windmill", dry_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "windmill", dry_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 365.0), "t=365")
	_feed(shift, "windmill", dry_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS)
	return shift


func _line_of(results: ShiftModel.Results, line_id: String) -> ShiftModel.TicketLine:
	for line: ShiftModel.TicketLine in results.lines:
		if line.line_id == line_id:
			return line
	return null


func test_manners_lost_to_a_keep_and_to_a_cloud_first_cause_wins() -> void:
	# pay = roundi(55 * 1 * 1.5) = roundi(82.5) = 83; finished at 30 s: speed = 1 - 30/720 = 690/720 = 0.958333
	# clean tip = roundi(83 * 0.3 * 0.958333) = roundi(23.8625) = 24
	var clean: ShiftModel = _run_windmill_keep(0.0, 0.0, false)
	var clean_line: ShiftModel.TicketLine = _line_of(clean.results(), "windmill_keep_wind")
	assert_not_null(clean_line)
	assert_eq(clean_line.manners, 1)
	assert_almost_eq(clean_line.speed, 690.0 / 720.0, 0.0001)
	assert_eq(clean_line.pay_bob, 83)
	assert_eq(clean_line.tip_bob, 24, "a clean tip of 24 on 83 bob pay at speed 0.958333")
	assert_eq(clean.results().echo.size(), 0)
	assert_eq(clean.results().headline_key, "echo.headline.all_well")
	# keep breaks first at 10 s, then a cloud goes off at 20 s: the first cause is the keep
	var keep_first: ShiftModel = _run_windmill_keep(20.0, 10.0, false)
	var keep_line: ShiftModel.TicketLine = _line_of(keep_first.results(), "windmill_keep_wind")
	assert_eq(keep_line.manners, 0, "a keep on that ticket broke at 10 s")
	assert_eq(keep_line.tip_bob, 0, "manners lost to the keep")
	assert_eq(keep_line.done, true, "the wind goal still finished at 30 s")
	assert_eq(keep_line.pay_bob, 83)
	assert_eq(keep_first.results().echo.size(), 2)
	_assert_echo(keep_first.results(), 0, "echo.log.keep_broken", 10.0, "windmill", "windmill_keep_wind", 15)
	_assert_echo(keep_first.results(), 1, "echo.log.cloud_went_off", 20.0, "windmill", "", 0)
	assert_eq(keep_first.results().worst_time_s, 10.0)
	assert_eq(keep_first.results().headline_key, "echo.headline.keep_broken")
	# cloud goes off first at 5 s, then the keep breaks at 10 s: the cloud is the first cause and owns the lost tips
	# lost tips = roundi(83 * 0.3 * 0.958333 * 1) = roundi(23.8625) = 24
	var cloud_first: ShiftModel = _run_windmill_keep(5.0, 10.0, false)
	var cloud_line: ShiftModel.TicketLine = _line_of(cloud_first.results(), "windmill_keep_wind")
	assert_eq(cloud_line.manners, 0, "the cloud at 5 s took manners first")
	assert_eq(cloud_line.tip_bob, 0)
	assert_eq(cloud_line.pay_bob, 83)
	assert_eq(cloud_first.results().echo.size(), 2)
	_assert_echo(cloud_first.results(), 0, "echo.log.cloud_went_off", 5.0, "windmill", "", 24)
	_assert_echo(cloud_first.results(), 1, "echo.log.keep_broken", 10.0, "windmill", "windmill_keep_wind", 15)
	assert_eq(cloud_first.results().worst_time_s, 5.0)
	assert_eq(cloud_first.results().worst_address_id, "windmill")
	assert_eq(cloud_first.results().headline_key, "echo.headline.cloud_went_off")
	# a cloud going off after the ticket finished touches nothing: manners stay 1, the log entry costs 0
	var after: ShiftModel = _run_windmill_keep(40.0, 0.0, false)
	var after_line: ShiftModel.TicketLine = _line_of(after.results(), "windmill_keep_wind")
	assert_eq(after_line.manners, 1, "the ticket was already finished at 30 s")
	assert_eq(after_line.tip_bob, 24)
	assert_eq(after.results().echo.size(), 1)
	_assert_echo(after.results(), 0, "echo.log.cloud_went_off", 40.0, "windmill", "", 0)
	assert_eq(after.results().worst_time_s, 40.0)
	assert_eq(after.results().headline_key, "echo.headline.cloud_went_off")
	# a rainbow at the finishing step doubles the tip: roundi(83 * 0.3 * 0.958333 * 2) = roundi(47.725) = 48
	var rainbow: ShiftModel = _run_windmill_keep(0.0, 0.0, true)
	var rainbow_line: ShiftModel.TicketLine = _line_of(rainbow.results(), "windmill_keep_wind")
	assert_eq(rainbow_line.under_rainbow, true)
	assert_eq(rainbow_line.manners, 1)
	assert_eq(rainbow_line.tip_bob, 48, "a rainbow at the finishing step doubles the clean tip 24 to 48")
	assert_eq(rainbow.results().echo.size(), 0)
	assert_eq(rainbow.results().headline_key, "echo.headline.all_well")
	print("shift: manners -> clean tip 24; keep at 10 s then cloud at 20 s -> tip 0, first cause keep, cloud costs 0; cloud at 5 s then keep at 10 s -> cloud costs 24, headline %s; cloud after the finish costs 0; rainbow tip 48" % [cloud_first.results().headline_key])


## A scripted wind ticket at the windmill, finished at 30 s, with a cloud
## reported at cloud_time right after the first step, then an early end at 30 s.
func _run_cloud_report(cloud_time: float) -> ShiftModel:
	var content: Content = _content_with_lines(["windmill_wind", "allotments_soak", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var wind_cells: PackedInt32Array = _plot_cells(0)
	var allot_cells: PackedInt32Array = _plot_cells(1)
	var harbour_cells: PackedInt32Array = _plot_cells(2)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0 opens")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	shift.cloud_went_off("windmill", cloud_time)
	assert_true(_open_step(shift, 30.0), "t=30 opens")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "allotments", allot_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(shift.end_early("shift.end_reason.all_done"), "early end at 30 s")
	return shift


## Ruling 2: a cloud reported with a non-finite time does nothing; a finite
## time still costs manners, the tip and logs the Echo entry.
func test_cloud_went_off_with_a_non_finite_time_does_nothing() -> void:
	var quiet: ShiftModel = _run_cloud_report(NAN)
	var quiet_results: ShiftModel.Results = quiet.results()
	var quiet_line: ShiftModel.TicketLine = _line_of(quiet_results, "windmill_wind")
	assert_not_null(quiet_line)
	assert_eq(quiet_line.manners, 1, "a NaN cloud time leaves manners at 1")
	assert_eq(quiet_line.pay_bob, 83)
	assert_eq(quiet_line.tip_bob, 24, "the clean tip is still paid")
	assert_eq(quiet_line.finished_at_s, 30.0)
	assert_eq(quiet_results.echo.size(), 0, "a NaN cloud time adds no Echo entry")
	assert_eq(quiet_results.worst_time_s, -1.0)
	assert_eq(quiet_results.headline_key, "echo.headline.all_well")
	assert_eq(_events_text(quiet.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"ticket.finished@30.000|windmill|windmill_wind|83",
		"shift.ended@30.000|||107",
	]), "a NaN cloud time raises no event and changes no total")
	var finite: ShiftModel = _run_cloud_report(5.0)
	var finite_results: ShiftModel.Results = finite.results()
	var finite_line: ShiftModel.TicketLine = _line_of(finite_results, "windmill_wind")
	assert_not_null(finite_line)
	assert_eq(finite_line.manners, 0, "a finite cloud time still takes manners")
	assert_eq(finite_line.pay_bob, 83)
	assert_eq(finite_line.tip_bob, 0)
	assert_eq(finite_results.echo.size(), 1)
	_assert_echo(finite_results, 0, "echo.log.cloud_went_off", 5.0, "windmill", "", 24)
	assert_eq(finite_results.worst_time_s, 5.0)
	assert_eq(finite_results.worst_address_id, "windmill")
	assert_eq(finite_results.headline_key, "echo.headline.cloud_went_off")
	assert_eq(_events_text(finite.take_events()), "\n".join([
		"shift.started@0.000|||0",
		"ticket.finished@30.000|windmill|windmill_wind|83",
		"shift.ended@30.000|||83",
	]))
	print("shift: cloud_went_off(\"windmill\", NAN) during SHIFT -> manners 1, tip 24, no Echo entry, clean events and total 107; cloud_went_off(\"windmill\", 5.0) -> manners 0, tip 0, one cloud_went_off Echo entry at 5 s costing 24, total 83" % [])


func test_open_ticket_at_the_bell_gets_no_tip() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "harbour_steps_collection", "allotments_soak"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var wind_cells: PackedInt32Array = _plot_cells(0)
	var harbour_cells: PackedInt32Array = _plot_cells(1)
	var allot_cells: PackedInt32Array = _plot_cells(2)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 690.0), "t=690")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 705.0), "t=705")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	# windmill_wind open at quality 0.5: pay = roundi(55 * 0.5 * 1.5) = roundi(41.25) = 41; speed 0 so tip 0
	_assert_line(results, 0, "windmill_wind", 0.0, -1.0, false, 0.5, 0.0, 1, false, 41, 0)
	_assert_line(results, 1, "harbour_steps_collection", 180.0, 180.0, true, 1.0, 1.0, 1, false, 83, 25)
	_assert_line(results, 2, "allotments_soak", 360.0, -1.0, false, 0.0, 0.0, 1, false, 0, 0)
	assert_eq(results.tip_total_bob, 25, "only the finished ticket tips")
	print("shift: an open ticket at the bell (windmill, quality 0.5) pays 41 by quality and gets no tip; the finished collection ticket tips 25" % [])


# --- 6. fines (ruling 7) ----------------------------------------------------

func test_a_broken_keep_docks_the_uphill_neighbours_ticket() -> void:
	var content: Content = _content_with_lines(["laundry_keep_dry", "st_swithins_strike", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze", "sun", "thunder"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	var wet_cells: PackedInt32Array = _plot_cells(0)
	var st_cells: PackedInt32Array = _plot_cells(1)
	var harbour_cells: PackedInt32Array = _plot_cells(2)
	_drizzle(grid, reactions, wet_cells[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "laundry", dry_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "laundry", dry_cells)
	_feed(shift, "st_swithins", st_cells).strikes = 3
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	# 4 permits: base = 55 + 22 * (4 - 2) = 99; multiplier 1.5; St Swithin's ticket pays roundi(99 * 1.5) = roundi(148.5) = 149
	# tip = roundi(149 * 0.3 * 1.0) = roundi(44.7) = 45
	assert_true(_open_step(shift, 200.0), "t=200")
	_feed(shift, "laundry", wet_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "laundry", wet_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines.size(), 3)
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	_assert_line(results, 1, "st_swithins_strike", 180.0, 180.0, true, 1.0, 1.0, 1, false, 149, 45)
	_assert_line(results, 2, "harbour_steps_collection", 360.0, 360.0, true, 1.0, 1.0, 1, false, 149, 45)
	# dock = min(149, roundi(149 * 0.5)) = min(149, roundi(74.5)) = 75 from St Swithin's ticket
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "st_swithins_strike", 200.0, 75)
	# pay = 0 + 149 + 149 = 298; tips = 0 + 45 + 45 = 90; fines = 75
	assert_eq(results.pay_total_bob, 298)
	assert_eq(results.tip_total_bob, 90)
	assert_eq(results.fine_total_bob, 75)
	# overhead = roundi((298 + 90) * 0.1) = roundi(38.8) = 39
	assert_eq(results.overhead_bob, 39)
	# total = 298 + 90 - 75 = 313
	assert_eq(results.total_bob, 313)
	assert_eq(results.echo.size(), 2)
	_assert_echo(results, 0, "echo.log.keep_broken", 200.0, "laundry", "laundry_keep_dry", 75)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry", 149)
	print("shift: keep at laundry broke at 200 s with st_swithins_strike on the board -> dock roundi(149 * 0.5) = 75; pay 298, tips 90, fines 75, total 313" % [])


func test_a_broken_keep_with_no_neighbour_ticket_is_a_fine_and_total_may_be_negative() -> void:
	var content: Content = _content_with_lines(["laundry_keep_dry", "windmill_wind", "harbour_steps_collection"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	var wet_cells: PackedInt32Array = _plot_cells(0)
	_drizzle(grid, reactions, wet_cells[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "laundry", dry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 10.0), "t=10")
	_feed(shift, "laundry", wet_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "laundry", wet_cells)
	_feed(shift, "windmill", _plot_cells(1))
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "laundry", wet_cells)
	_feed(shift, "windmill", _plot_cells(1))
	_feed(shift, "harbour_steps", _plot_cells(2))
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines.size(), 3)
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	_assert_line(results, 1, "windmill_wind", 180.0, -1.0, false, 0.0, 0.0, 1, false, 0, 0)
	_assert_line(results, 2, "harbour_steps_collection", 360.0, -1.0, false, 0.0, 0.0, 1, false, 0, 0)
	# the uphill neighbour of laundry is st_swithins and no ticket sits there: fine 15, no docked line
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "", 10.0, 15)
	assert_eq(results.pay_total_bob, 0)
	assert_eq(results.tip_total_bob, 0)
	assert_eq(results.fine_total_bob, 15)
	assert_eq(results.overhead_bob, 0)
	assert_eq(results.total_bob, -15, "0 pay + 0 tips - 15 fine")
	assert_eq(results.echo.size(), 4)
	_assert_echo(results, 0, "echo.log.keep_broken", 10.0, "laundry", "laundry_keep_dry", 15)
	_assert_echo(results, 1, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry", 83)
	_assert_echo(results, 2, "echo.log.ticket_unfinished", 720.0, "windmill", "windmill_wind", 83)
	_assert_echo(results, 3, "echo.log.ticket_unfinished", 720.0, "harbour_steps", "harbour_steps_collection", 83)
	# three unfinished tickets tie at 83: the earliest in board order (the laundry) is the worst moment
	assert_eq(results.worst_time_s, 720.0)
	assert_eq(results.worst_address_id, "laundry")
	print("shift: keep at laundry broke at 10 s with no ticket at st_swithins -> fine 15, pay 0, total_bob -15; three unfinished tickets tie at 83, earliest is %s" % [results.worst_address_id])


func test_two_breaks_dock_one_neighbour_ticket_never_below_zero_then_the_fine() -> void:
	var content: Content = _empty_lines_content()
	_plant(content, "laundry_keep_dry", "laundry", "", "keep_dry", "s", "ticket.laundry_keep_dry")
	_plant(content, "laundry_keep_dry_b", "laundry", "", "keep_dry", "s", "ticket.laundry_keep_dry")
	_plant(content, "laundry_keep_dry_c", "laundry", "", "keep_dry", "s", "ticket.laundry_keep_dry")
	_plant(content, "st_swithins_strike", "st_swithins", "strike", "", "s", "ticket.st_swithins_strike")
	_plant(content, "harbour_steps_collection", "harbour_steps", "collection", "", "m", "ticket.harbour_steps_collection")
	# 2 players, 4 permits: base 99, multiplier 1.0: St Swithin's ticket pays roundi(99 * 1.0) = 99; tip = roundi(99 * 0.3) = roundi(29.7) = 30
	var shift: ShiftModel = _new_shift(content, 2, _permit_ids(["drizzle", "breeze", "sun", "thunder"]), SEED_B)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	var wet_cells: PackedInt32Array = _plot_cells(0)
	var st_cells: PackedInt32Array = _plot_cells(1)
	var harbour_cells: PackedInt32Array = _plot_cells(2)
	_drizzle(grid, reactions, wet_cells[0], 1)
	shift.start()
	assert_eq(shift.tickets.size(), 2, "two keep tickets on the board")
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "laundry", dry_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "laundry", dry_cells)
	_feed(shift, "st_swithins", st_cells).strikes = 3
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_eq(shift.tickets.size(), 4, "the third keep ticket and the strike ticket arrive at 3:00")
	# at 200 s one laundry cell at wet 40 breaks all three keeps on the same address
	assert_true(_open_step(shift, 200.0), "t=200")
	_feed(shift, "laundry", wet_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "laundry", wet_cells)
	_feed(shift, "st_swithins", st_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.lines.size(), 5)
	# three keep-only tickets broke at 200 s: open, quality 0, pay 0, tip 0
	_assert_line(results, 0, "laundry_keep_dry", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	_assert_line(results, 1, "laundry_keep_dry_b", 0.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	_assert_line(results, 2, "laundry_keep_dry_c", 180.0, -1.0, false, 0.0, 0.0, 0, false, 0, 0)
	_assert_line(results, 3, "st_swithins_strike", 180.0, 180.0, true, 1.0, 1.0, 1, false, 99, 30)
	_assert_line(results, 4, "harbour_steps_collection", 360.0, 360.0, true, 1.0, 1.0, 1, false, 99, 30)
	# three breaks at the same time, ties by board order:
	# dock 1 = min(99, roundi(99 * 0.5)) = min(99, roundi(49.5)) = min(99, 50) = 50, 49 left
	# dock 2 = min(49, 50) = 49, 0 left (never below zero)
	# break 3 = no pay left -> fine = 15 with no docked line
	assert_eq(results.fines.size(), 3)
	_assert_fine(results, 0, "keep_dry", "laundry", "st_swithins", "st_swithins_strike", 200.0, 50)
	_assert_fine(results, 1, "keep_dry", "laundry", "st_swithins", "st_swithins_strike", 200.0, 49)
	_assert_fine(results, 2, "keep_dry", "laundry", "st_swithins", "", 200.0, 15)
	# pay = 0 + 0 + 0 + 99 + 99 = 198; tips = 0 + 0 + 0 + 30 + 30 = 60; fines = 50 + 49 + 15 = 114
	assert_eq(results.pay_total_bob, 198)
	assert_eq(results.tip_total_bob, 60)
	assert_eq(results.fine_total_bob, 114)
	# overhead = roundi((198 + 60) * 0.1) = roundi(25.8) = 26
	assert_eq(results.overhead_bob, 26)
	# total = 198 + 60 - 114 = 144
	assert_eq(results.total_bob, 144)
	assert_eq(results.echo.size(), 6)
	_assert_echo(results, 0, "echo.log.keep_broken", 200.0, "laundry", "laundry_keep_dry", 50)
	_assert_echo(results, 1, "echo.log.keep_broken", 200.0, "laundry", "laundry_keep_dry_b", 49)
	_assert_echo(results, 2, "echo.log.keep_broken", 200.0, "laundry", "laundry_keep_dry_c", 15)
	_assert_echo(results, 3, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry", 99)
	_assert_echo(results, 4, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry_b", 99)
	_assert_echo(results, 5, "echo.log.ticket_unfinished", 720.0, "laundry", "laundry_keep_dry_c", 99)
	assert_eq(results.worst_time_s, 720.0)
	assert_eq(results.headline_key, "echo.headline.ticket_unfinished")
	print("shift: three keeps break at 200 s onto one 99 bob neighbour ticket -> dock 50, dock 49 (pay exhausted), fine 15; fines 114, total 144" % [])


func test_a_keep_at_the_top_of_the_hill_has_no_neighbour() -> void:
	assert_eq(TicketBook.new(_content).uphill_neighbour("depot"), "", "the depot is the top of the hill")
	var content: Content = _empty_lines_content()
	_plant(content, "depot_keep_dry", "depot", "", "keep_dry", "s", "ticket.laundry_keep_dry")
	_plant(content, "windmill_wind", "windmill", "wind", "", "s", "ticket.windmill_wind")
	_plant(content, "harbour_steps_collection", "harbour_steps", "collection", "", "m", "ticket.harbour_steps_collection")
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var dry_cells: PackedInt32Array = _dry_plot(0)
	var wet_cells: PackedInt32Array = _plot_cells(0)
	_drizzle(grid, reactions, wet_cells[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "depot", dry_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 10.0), "t=10")
	_feed(shift, "depot", wet_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "depot", wet_cells)
	_feed(shift, "windmill", _plot_cells(1))
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "depot", wet_cells)
	_feed(shift, "windmill", _plot_cells(1))
	_feed(shift, "harbour_steps", _plot_cells(2))
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	assert_eq(results.fines.size(), 1)
	_assert_fine(results, 0, "keep_dry", "depot", "", "", 10.0, 15)
	assert_eq(results.fine_total_bob, 15)
	assert_eq(results.total_bob, -15)
	print("shift: keep at the depot broke at 10 s -> uphill neighbour is '' so fine 15 with no docked line" % [])


# --- 7. the Mizzling Echo (ruling 10) ---------------------------------------

func test_a_clean_shift_has_all_well() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "harbour_steps_collection", "allotments_soak"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var wind_cells: PackedInt32Array = _plot_cells(0)
	var harbour_cells: PackedInt32Array = _plot_cells(1)
	var allot_cells: PackedInt32Array = _plot_cells(2)
	for index: int in 32:
		_drizzle(grid, reactions, allot_cells[index], 3)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 30.0), "t=30")
	_feed(shift, "windmill", wind_cells).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 365.0), "t=365")
	_feed(shift, "windmill", wind_cells)
	_feed(shift, "harbour_steps", harbour_cells)
	_feed(shift, "allotments", allot_cells)
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	# wind finished at 30: speed 690/720; tip roundi(83 * 0.3 * 0.958333) = 24
	_assert_line(results, 0, "windmill_wind", 0.0, 30.0, true, 1.0, 690.0 / 720.0, 1, false, 83, 24)
	# collection finished at 180: speed 1.0; tip roundi(24.9) = 25
	_assert_line(results, 1, "harbour_steps_collection", 180.0, 180.0, true, 1.0, 1.0, 1, false, 83, 25)
	# soak finished at 365: speed 355/360; tip roundi(83 * 0.3 * 0.986111) = roundi(24.554167) = 25
	_assert_line(results, 2, "allotments_soak", 360.0, 365.0, true, 1.0, 355.0 / 360.0, 1, false, 83, 25)
	assert_eq(results.fines.size(), 0)
	assert_eq(results.pay_total_bob, 249)
	assert_eq(results.tip_total_bob, 74)
	assert_eq(results.fine_total_bob, 0)
	assert_eq(results.overhead_bob, 32, "roundi((249 + 74) * 0.1) = roundi(32.3) = 32")
	assert_eq(results.total_bob, 323)
	assert_eq(results.echo.size(), 0, "nothing went wrong")
	assert_eq(results.worst_time_s, -1.0)
	assert_eq(results.worst_address_id, "")
	assert_eq(results.headline_key, "echo.headline.all_well")
	print("shift: clean shift -> pay 249, tips 74, total 323, echo empty, worst_time_s -1, headline %s" % [results.headline_key])


func test_echo_is_in_time_order_and_the_worst_moment_takes_the_earliest_on_a_tie() -> void:
	var content: Content = _empty_lines_content()
	_plant(content, "pond_keep_wind", "pond", "wind", "keep_dry", "s", "ticket.windmill_wind")
	_plant(content, "green_keep_wind", "green", "wind", "keep_dry", "s", "ticket.windmill_wind")
	_plant(content, "harbour_steps_collection", "harbour_steps", "collection", "", "m", "ticket.harbour_steps_collection")
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var pond_dry: PackedInt32Array = _dry_plot(0)
	var pond_wet: PackedInt32Array = _plot_cells(0)
	var green_dry: PackedInt32Array = _dry_plot(1)
	var green_wet: PackedInt32Array = _plot_cells(1)
	var harbour_cells: PackedInt32Array = _plot_cells(2)
	_drizzle(grid, reactions, pond_wet[0], 1)
	_drizzle(grid, reactions, green_wet[0], 1)
	shift.start()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "pond", pond_dry).wind = true
	_feed(shift, "green", green_dry)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	# pond keep breaks at 10 s (neighbour workshop has no ticket -> fine 15); the wind keeps blowing
	assert_true(_open_step(shift, 10.0), "t=10")
	_feed(shift, "pond", pond_wet).wind = true
	_feed(shift, "green", green_dry)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 20.0), "t=20")
	_feed(shift, "pond", pond_wet).wind = true
	_feed(shift, "green", green_dry)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 30.0), "t=30")
	_feed(shift, "pond", pond_wet).wind = true
	_feed(shift, "green", green_dry)
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	# green_keep_wind arrives at 180 s; the wind starts on it and its keep breaks at 200 s (neighbour bandstand has no ticket -> fine 15)
	assert_true(_open_step(shift, 180.0), "t=180")
	_feed(shift, "pond", pond_wet)
	_feed(shift, "green", green_dry).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 200.0), "t=200")
	_feed(shift, "pond", pond_wet)
	_feed(shift, "green", green_wet).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 210.0), "t=210")
	_feed(shift, "pond", pond_wet)
	_feed(shift, "green", green_wet).wind = true
	_feed(shift, "harbour_steps", harbour_cells)
	shift.end_step(grid)
	assert_true(_open_step(shift, 360.0), "t=360")
	_feed(shift, "pond", pond_wet)
	_feed(shift, "green", green_wet)
	_feed(shift, "harbour_steps", harbour_cells).stray_collected = true
	shift.end_step(grid)
	shift.begin_step(720.0)
	var results: ShiftModel.Results = shift.results()
	# pond ticket arrived 0, finished at 30: speed = 1 - 30/720 = 690/720 = 0.958333; pay 83; manners 0 (keep at 10 s) -> tip 0
	_assert_line(results, 0, "pond_keep_wind", 0.0, 30.0, true, 1.0, 690.0 / 720.0, 0, false, 83, 0)
	# green ticket arrived 180, finished at 210: speed = 1 - 30/540 = 510/540 = 0.944444; pay 83; manners 0 (keep at 200 s) -> tip 0
	_assert_line(results, 1, "green_keep_wind", 180.0, 210.0, true, 1.0, 510.0 / 540.0, 0, false, 83, 0)
	_assert_line(results, 2, "harbour_steps_collection", 360.0, 360.0, true, 1.0, 1.0, 1, false, 83, 25)
	assert_eq(results.fines.size(), 2)
	_assert_fine(results, 0, "keep_dry", "pond", "workshop", "", 10.0, 15)
	_assert_fine(results, 1, "keep_dry", "green", "bandstand", "", 200.0, 15)
	# pay = 3 * 83 = 249; tips = 25; fines = 30; overhead = roundi(274 * 0.1) = roundi(27.4) = 27; total = 244
	assert_eq(results.pay_total_bob, 249)
	assert_eq(results.tip_total_bob, 25)
	assert_eq(results.fine_total_bob, 30)
	assert_eq(results.overhead_bob, 27)
	assert_eq(results.total_bob, 244)
	assert_eq(results.echo.size(), 2)
	_assert_echo(results, 0, "echo.log.keep_broken", 10.0, "pond", "pond_keep_wind", 15)
	_assert_echo(results, 1, "echo.log.keep_broken", 200.0, "green", "green_keep_wind", 15)
	# both entries cost 15: the earliest (10 s at the pond) is the worst moment
	assert_eq(results.worst_time_s, 10.0)
	assert_eq(results.worst_address_id, "pond")
	assert_eq(results.headline_key, "echo.headline.keep_broken")
	print("shift: echo in time order -> keep_broken at 10 s pond (15) then keep_broken at 200 s green (15); tie at 15 goes to the earliest: %.0f s %s; headline %s" % [results.worst_time_s, results.worst_address_id, results.headline_key])


# --- 8. keys (ruling 9) -----------------------------------------------------

const MODEL_KEYS: Array[String] = [
	"fine.reason.keep_broken",
	"echo.log.keep_broken",
	"echo.log.cloud_went_off",
	"echo.log.ticket_unfinished",
	"echo.headline.keep_broken",
	"echo.headline.cloud_went_off",
	"echo.headline.ticket_unfinished",
	"echo.headline.all_well",
	"shift.end_reason.host_left",
	"shift.end_reason.player_quit",
	"shift.end_reason.all_done",
]


func test_every_key_the_model_can_emit_exists_in_the_strings() -> void:
	for key: String in MODEL_KEYS:
		assert_true(_content.has_text(key), "content/strings/en.csv has %s" % key)
		assert_ne(_content.text(key), "", "content/strings/en.csv gives %s text" % key)
	# keys a real shift emits come from that list
	var results: ShiftModel.Results = _run_example_a().results()
	assert_eq(results.fines.size(), 1)
	assert_true(MODEL_KEYS.has(results.fines[0].reason_key), results.fines[0].reason_key)
	assert_gt(results.echo.size(), 0)
	for entry: ShiftModel.EchoEntry in results.echo:
		assert_true(MODEL_KEYS.has(entry.kind), entry.kind)
	assert_true(MODEL_KEYS.has(results.headline_key), results.headline_key)
	print("shift: %d model keys all in en.csv, e.g. fine.reason.keep_broken='%s', echo.headline.all_well='%s', shift.end_reason.host_left='%s'" % [MODEL_KEYS.size(), _content.text("fine.reason.keep_broken"), _content.text("echo.headline.all_well"), _content.text("shift.end_reason.host_left")])


func test_end_early_refuses_an_unknown_key_and_ends_on_a_valid_one() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "harbour_steps_collection", "allotments_soak"])
	var shift: ShiftModel = _new_shift(content, 1, _permit_ids(["drizzle", "breeze"]), SEED_A)
	assert_false(shift.end_early("shift.end_reason.host_left"), "cannot end early in the board phase")
	assert_eq(shift.phase, ShiftModel.Phase.BOARD)
	shift.start()
	var grid: GroundGrid = _grid()
	assert_true(_open_step(shift, 0.0), "t=0")
	_feed(shift, "windmill", _plot_cells(0))
	shift.end_step(grid)
	assert_false(shift.end_early("shift.end_reason.nobody_left"), "a key not in en.csv is refused")
	assert_false(shift.end_early(""), "an empty key is refused")
	assert_eq(shift.phase, ShiftModel.Phase.SHIFT, "still running after a refusal")
	assert_true(shift.end_early("shift.end_reason.host_left"), "a key from en.csv ends the shift")
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS)
	assert_true(shift.results().ended_early)
	assert_eq(shift.results().end_reason_key, "shift.end_reason.host_left")
	assert_false(shift.end_early("shift.end_reason.player_quit"), "already over")
	print("shift: end_early refused in BOARD, refused unknown key and empty key (still SHIFT), accepted shift.end_reason.host_left -> ended_early true; refused again in RESULTS" % [])


## Ruling B: end_early accepts only the three end-reason keys the results
## screen knows; other keys that have text, and the empty string, are refused.
func test_end_early_accepts_only_the_three_end_reason_keys() -> void:
	var content: Content = _content_with_lines(["windmill_wind", "allotments_soak", "harbour_steps_collection"])
	var good_keys: Array[String] = ["shift.end_reason.host_left", "shift.end_reason.player_quit", "shift.end_reason.all_done"]
	for key: String in good_keys:
		var shift: ShiftModel = _new_shift(content, 1, _starting_permits(), SEED_A)
		shift.start()
		assert_true(_open_step(shift, 0.0), "%s t=0 opens" % key)
		_feed(shift, "windmill", _plot_cells(0))
		shift.end_step(_grid())
		assert_true(shift.end_early(key), "%s is accepted" % key)
		assert_eq(shift.phase, ShiftModel.Phase.RESULTS, "%s ends the shift" % key)
		assert_true(shift.results().ended_early)
		assert_eq(shift.results().end_reason_key, key)
		var ended_events: int = 0
		for event: ShiftModel.ShiftEvent in shift.take_events():
			if event.kind == "shift.ended":
				ended_events += 1
		assert_eq(ended_events, 1, "%s raises one shift.ended" % key)
	# other keys with text in en.csv, and the empty string, are refused
	assert_true(_content.has_text("permit.sun.name"), "permit.sun.name has text in en.csv")
	assert_true(_content.has_text("echo.headline.all_well"), "echo.headline.all_well has text in en.csv")
	var refused: ShiftModel = _new_shift(content, 1, _starting_permits(), SEED_A)
	refused.start()
	assert_true(_open_step(refused, 0.0), "refused t=0 opens")
	_feed(refused, "windmill", _plot_cells(0))
	refused.end_step(_grid())
	assert_eq(refused.take_events().size(), 1, "only shift.started before the refusals")
	for bad: String in ["permit.sun.name", "echo.headline.all_well", ""]:
		assert_false(refused.end_early(bad), "'%s' is refused" % bad)
		assert_eq(refused.phase, ShiftModel.Phase.SHIFT, "'%s' leaves the shift in SHIFT" % bad)
		for event: ShiftModel.ShiftEvent in refused.take_events():
			assert_ne(event.kind, "shift.ended", "'%s' raises no shift.ended" % bad)
	assert_true(refused.end_early("shift.end_reason.all_done"), "a valid key still ends the shift after the refusals")
	assert_eq(refused.results().end_reason_key, "shift.end_reason.all_done", "no refused key was stored as the end reason")
	assert_eq(_events_text(refused.take_events()), "shift.ended@0.000|||0", "only the valid end raised shift.ended")
	print("shift: end_early accepts host_left, player_quit and all_done (each ends the shift and raises one shift.ended); permit.sun.name, echo.headline.all_well and '' are refused, leave phase SHIFT, raise no shift.ended and store no end reason" % [])


# --- 9. content (ruling 8) --------------------------------------------------

func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _write_text(path: String, text: String) -> void:
	var handle: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(handle, "can write %s" % path)
	if handle == null:
		return
	handle.store_string(text)
	handle.close()


## A scratch copy of content/ with one replacement in tuning.json.
func _scratch_with_tuning(old_text: String, new_text: String) -> ContentLoadResult:
	_remove_tree(SCRATCH)
	var source: String = ProjectSettings.globalize_path("res://content")
	var target: String = ProjectSettings.globalize_path(SCRATCH)
	assert_eq(DirAccess.make_dir_recursive_absolute(target.path_join("strings")), OK)
	for file_name: String in ["weather.json", "blends.json", "tickets.json", "addresses.json", "upgrades.json", "permits.json", "wearables.json", "tuning.json"]:
		assert_eq(DirAccess.copy_absolute(source.path_join(file_name), target.path_join(file_name)), OK, "copied %s" % file_name)
	assert_eq(DirAccess.copy_absolute(source.path_join("strings/en.csv"), target.path_join("strings/en.csv")), OK, "copied strings")
	var text: String = FileAccess.get_file_as_string("res://content/tuning.json")
	assert_true(text.contains(old_text), "tuning.json holds '%s'" % old_text)
	_write_text(SCRATCH.path_join("tuning.json"), text.replace(old_text, new_text))
	var result: ContentLoadResult = ContentLoader.load_all(SCRATCH)
	_remove_tree(SCRATCH)
	return result


func test_overhead_share_loads_and_bad_values_name_file_entry_and_field() -> void:
	assert_not_null(_content.tuning.pay)
	assert_almost_eq(_content.tuning.pay.overhead_share, 0.1, 0.0001, "content/tuning.json pay.overhead_share")
	var cases: Array[String] = [
		"\"overhead_share\": \"lots\"|expected a number, got string",
		"\"overhead_share\": 1.5|must be greater than 0 and at most 1, got 1.5",
		"\"overhead_share\": -0.2|must be greater than 0 and at most 1, got -0.2",
		"|missing field",
	]
	var seen: Array[String] = []
	for one: String in cases:
		var pieces: PackedStringArray = one.split("|")
		var replacement: String = pieces[0]
		var expected_message: String = pieces[1]
		var old_text: String = "\"overhead_share\": 0.1"
		if replacement == "":
			# drop the whole line, leaving the comma before it on rainbow_tip_multiplier
			old_text = ",\n    \"overhead_share\": 0.1"
		var result: ContentLoadResult = _scratch_with_tuning(old_text, replacement)
		var found: String = ""
		for error: ContentError in result.errors:
			if error.file.ends_with("tuning.json") and error.entry == "pay" and error.field == "overhead_share" and error.message == expected_message:
				found = str(error)
				break
		assert_ne(found, "", "expected '%s' naming tuning.json pay overhead_share; got %s" % [expected_message, str(result.messages())])
		seen.append(found)
	print("shift: overhead_share 0.1 loads; bad values -> %s" % [" / ".join(seen)])


func test_fixture_copies_of_tuning_are_in_step() -> void:
	var names: Array[String] = ["mistakes", "one_wearable", "missing_string"]
	for name: String in names:
		var result: ContentLoadResult = ContentLoader.load_all("res://tests/fixtures/content/" + name)
		assert_not_null(result.content.tuning, "%s tuning.json loads" % name)
		if result.content.tuning == null:
			continue
		assert_not_null(result.content.tuning.pay, "%s pay section" % name)
		if result.content.tuning.pay == null:
			continue
		assert_almost_eq(result.content.tuning.pay.overhead_share, _content.tuning.pay.overhead_share, 0.0001, "%s tuning.json pay.overhead_share matches content/" % name)
	print("shift: fixtures mistakes, one_wearable and missing_string all carry pay.overhead_share %.1f as content/ does" % [_content.tuning.pay.overhead_share])


# --- 10. house rules --------------------------------------------------------

## The source with comments and string literals blanked out.
func _code_only(source: String) -> String:
	var out: String = ""
	var index: int = 0
	var total: int = source.length()
	while index < total:
		var ch: String = source[index]
		if ch == "#":
			while index < total and source[index] != "\n":
				index += 1
		elif ch == "\"" or ch == "'":
			var quote_char: String = ch
			index += 1
			while index < total and source[index] != quote_char:
				if source[index] == "\\":
					index += 1
				index += 1
			index += 1
			out += " "
		else:
			out += ch
			index += 1
	return out


func test_shift_model_obeys_the_sim_and_house_rules() -> void:
	var source: String = FileAccess.get_file_as_string("res://src/sim/shift_model.gd")
	assert_true(source.begins_with("class_name ShiftModel\nextends RefCounted"), "class_name ShiftModel extends RefCounted")
	var code: String = _code_only(source)
	var regex: RegEx = RegEx.create_from_string("\\b(Node|SceneTree|Time|OS|Input)\\b|\\brandf\\s*\\(|\\brandi\\s*\\(")
	var hit: RegExMatch = regex.search(code)
	var found: String = ""
	if hit != null:
		found = hit.get_string()
	assert_eq(found, "", "no node, scene tree, engine clock, OS, input or global randomness in src/sim/shift_model.gd")
	# the design-number scanner accepts the new file
	var script: GDScript = load("res://tests/unit/test_no_design_numbers.gd")
	assert_not_null(script)
	var scanner: Object = script.new()
	var leaks: Array = scanner.call("_leaks_in", source)
	assert_eq(leaks.size(), 0, "gameplay numbers hard-coded in shift_model.gd: %s" % [str(leaks)])
	scanner.free()
	assert_true(FileAccess.file_exists("res://src/sim/shift_model.gd.uid"), "src/sim/shift_model.gd.uid is committed")
	assert_true(FileAccess.file_exists("res://tests/unit/test_shift_model.gd.uid"), "tests/unit/test_shift_model.gd.uid is committed")
	print("shift: house rules -> ShiftModel extends RefCounted, no forbidden names or global randomness in %d chars of code, scanner leaks 0, .uid files present" % [code.length()])

# --- P2.8a: pinned lines (ruling 2) -----------------------------------------

func test_pinned_lines_fill_the_three_batches_in_order() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2027
	var pinned: Array[String] = ["allotments_soak", "windmill_wind", "laundry_keep_dry"]
	var shift: ShiftModel = ShiftModel.new(_content, rng, 1, _starting_permits(), pinned)
	assert_eq(shift.phase, ShiftModel.Phase.BOARD)
	assert_eq(shift.tickets.size(), 1, "the board batch holds one ticket")
	assert_eq(shift.tickets[0].line_id, "allotments_soak", "the board ticket is pinned")
	assert_eq(shift.tickets[0].address_id, "allotments")
	assert_eq(shift.tickets[0].template_id, "soak")
	shift.start()
	shift.begin_step(179.0)
	assert_eq(shift.tickets.size(), 1, "nothing arrives before 3:00")
	shift.begin_step(180.0)
	assert_eq(shift.tickets.size(), 2, "batch 1 arrives at 3:00")
	assert_eq(shift.tickets[1].line_id, "windmill_wind", "the 3:00 ticket is pinned")
	assert_eq(shift.tickets[1].address_id, "windmill")
	assert_eq(shift.tickets[1].template_id, "wind")
	shift.begin_step(360.0)
	assert_eq(shift.tickets.size(), 3, "batch 2 arrives at 6:00")
	assert_eq(shift.tickets[2].line_id, "laundry_keep_dry", "the 6:00 ticket is pinned")
	assert_eq(shift.tickets[2].address_id, "laundry")
	assert_eq(shift.tickets[2].template_id, "")
	assert_eq(shift.tickets[2].keeps.size(), 1)
	assert_eq(shift.tickets[2].keeps[0], "keep_dry")
	shift.begin_step(720.0)
	assert_eq(shift.phase, ShiftModel.Phase.RESULTS)
	var ids: Array[String] = []
	for line: ShiftModel.TicketLine in shift.results().lines:
		ids.append(line.line_id)
	assert_eq(", ".join(ids), "allotments_soak, windmill_wind, laundry_keep_dry", "results carry the pinned lines in board order")
	print("pinned: board allotments_soak, 3:00 windmill_wind, 6:00 laundry_keep_dry; results lines %s" % [", ".join(ids)])


func test_empty_or_unknown_pinned_entries_draw_at_random() -> void:
	var default_tickets: Array[String] = _draw_text(_starting_permits(), 1, 2027, [])
	var blanks: Array[String] = _draw_text(_starting_permits(), 1, 2027, ["", "no_such_line", ""])
	assert_eq(", ".join(blanks), ", ".join(default_tickets), "empty and unknown pinned entries fall back to the random draw")
	var mixed: Array[String] = _draw_text(_starting_permits(), 1, 2027, ["allotments_soak", "", "no_such_line"])
	assert_eq(mixed.size(), default_tickets.size())
	assert_eq(mixed[0], "allotments_soak", "a known entry is pinned")
	assert_true(mixed[1] != "", "an empty entry still draws a ticket")
	assert_true(mixed[2] != "", "an unknown entry still draws a ticket")
	var mixed_again: Array[String] = _draw_text(_starting_permits(), 1, 2027, ["allotments_soak", "", "no_such_line"])
	assert_eq(", ".join(mixed_again), ", ".join(mixed), "the fallback draw is deterministic for a seed")
	# a batch that pins a line already on the board still uses the pin: the model
	# trusts content pinned by the caller
	var twice: ShiftModel = ShiftModel.new(_load_content(), _seeded(2027), 1, _starting_permits(), ["allotments_soak", "allotments_soak", "allotments_soak"])
	twice.start()
	twice.begin_step(180.0)
	twice.begin_step(360.0)
	assert_eq(twice.tickets.size(), 3)
	for ticket: TicketBook.Ticket in twice.tickets:
		assert_eq(ticket.line_id, "allotments_soak", "each pinned batch uses its pinned line")
	print("pinned: blanks draw at random -> %s; mixed -> %s; repeated pin -> 3x allotments_soak" % [", ".join(blanks), ", ".join(mixed)])


func _load_content() -> Content:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	return result.content


func _seeded(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _draw_text(permits: Array[String], players: int, seed_value: int, pinned: Array[String]) -> Array[String]:
	var shift: ShiftModel = ShiftModel.new(_load_content(), _seeded(seed_value), players, permits, pinned)
	shift.start()
	shift.begin_step(180.0)
	shift.begin_step(360.0)
	var out: Array[String] = []
	for ticket: TicketBook.Ticket in shift.tickets:
		out.append(ticket.line_id)
	return out


## P2.8a ruling 2: with the defaults (no pinned entry, empty pinned list) the
## model draws exactly what it drew before the parameter existed. The golden
## strings were captured from the code at fb0afc7 (commit before P2.8a).
func test_default_arguments_leave_the_existing_draws_unchanged() -> void:
	var golden: Dictionary[String, String] = {
		"1:1": "green_live_delivery/0/, harbour_steps_collection/0/m, laundry_dry/0/",
		"1:2027": "laundry_dry/0/, laundry_keep_dry/0/, allotments_soak/0/",
		"1:12345": "windmill_wind/0/, green_live_delivery/0/, laundry_dry/0/",
		"2:1": "green_live_delivery/0/, harbour_steps_collection/0/l, laundry_dry/0/, windmill_wind/0/, laundry_keep_dry/0/",
		"2:2027": "laundry_dry/0/, laundry_keep_dry/0/, allotments_soak/0/, green_live_delivery/0/, harbour_steps_collection/0/l",
		"2:12345": "windmill_wind/0/, green_live_delivery/0/, laundry_dry/0/, harbour_steps_collection/0/l, allotments_soak/0/",
		"3:1": "green_live_delivery/0/, harbour_steps_collection/0/l, laundry_dry/0/, windmill_wind/0/, laundry_keep_dry/0/, allotments_soak/0/",
		"3:2027": "laundry_dry/0/, laundry_keep_dry/0/, allotments_soak/0/, green_live_delivery/0/, harbour_steps_collection/0/l, windmill_wind/0/",
		"3:12345": "windmill_wind/0/, green_live_delivery/0/, laundry_dry/0/, harbour_steps_collection/0/l, allotments_soak/0/, laundry_keep_dry/0/",
		"4:1": "green_live_delivery/0/, harbour_steps_collection/0/l, laundry_dry/0/, windmill_wind/0/, laundry_keep_dry/0/, allotments_soak/0/",
		"4:2027": "laundry_dry/0/, laundry_keep_dry/0/, allotments_soak/0/, green_live_delivery/0/, harbour_steps_collection/0/l, windmill_wind/0/",
		"4:12345": "windmill_wind/0/, green_live_delivery/0/, laundry_dry/0/, harbour_steps_collection/0/l, allotments_soak/0/, laundry_keep_dry/0/",
	}
	var permits: Array[String] = _starting_permits()
	for players: int in [1, 2, 3, 4]:
		for seed_value: int in [1, 2027, 12345]:
			var key: String = "%d:%d" % [players, seed_value]
			var want: String = golden[key]
			var default_text: String = _draw_explicit(permits, players, seed_value, false)
			assert_eq(default_text, want, "4-argument ShiftModel.new, players %d seed %d" % [players, seed_value])
			var empty_text: String = _draw_explicit(permits, players, seed_value, true)
			assert_eq(empty_text, want, "explicit empty pinned_lines, players %d seed %d" % [players, seed_value])
	print("pinned defaults: 12 seed/player pairs match the fb0afc7 golden draws with and without an explicit empty pinned_lines")


func _draw_explicit(permits: Array[String], players: int, seed_value: int, explicit_empty: bool) -> String:
	var rng: RandomNumberGenerator = _seeded(seed_value)
	var shift: ShiftModel = null
	if explicit_empty:
		var none: Array[String] = []
		shift = ShiftModel.new(_load_content(), rng, players, permits, none)
	else:
		shift = ShiftModel.new(_load_content(), rng, players, permits)
	shift.start()
	shift.begin_step(180.0)
	shift.begin_step(360.0)
	var parts: Array[String] = []
	for ticket: TicketBook.Ticket in shift.tickets:
		parts.append("%s/%d/%s" % [ticket.line_id, ticket.strikes_required, ticket.stray_size])
	return ", ".join(parts)


## Done when (P2.8a fix, Step 5): only_addresses keeps random draws (pinned
## lines exempt) to lines at those addresses; without it some seeds draw the
## addresses this scene cannot serve (green, harbour_steps).
func test_only_addresses_keeps_random_draws_to_the_plots_the_scene_can_serve() -> void:
	var permits: Array[String] = _starting_permits()
	var allowed: Array[String] = ["windmill", "depot", "allotments", "laundry", "bandstand", "pond"]
	var seeds: int = 50
	var drawn_with_filter: int = 0
	var bad_with_filter: Array[String] = []
	var without_filter_drawn: int = 0
	var outside_without_filter: Dictionary[String, int] = {}
	for seed_value: int in range(1, seeds + 1):
		var with_filter: ShiftModel = _new_shift_with_addresses(1, permits, seed_value, allowed)
		var without_filter: ShiftModel = _new_shift_with_addresses(1, permits, seed_value, [])
		for model: ShiftModel in [with_filter, without_filter]:
			model.start()
			model.begin_step(180.0)
			model.begin_step(360.0)
		for ticket: TicketBook.Ticket in with_filter.tickets:
			drawn_with_filter += 1
			if not allowed.has(ticket.address_id):
				bad_with_filter.append("%d:%s@%s" % [seed_value, ticket.line_id, ticket.address_id])
		for ticket: TicketBook.Ticket in without_filter.tickets:
			without_filter_drawn += 1
			if not allowed.has(ticket.address_id):
				outside_without_filter[ticket.address_id] = int(outside_without_filter.get(ticket.address_id, 0)) + 1
	assert_gt(drawn_with_filter, 0, "the filtered draws still deal tickets")
	assert_eq(bad_with_filter.size(), 0, "with only_addresses every drawn ticket is at an allowed address: %s" % str(bad_with_filter))
	assert_gt(without_filter_drawn, 0, "the unfiltered draws deal tickets too")
	assert_true(outside_without_filter.has("green") or outside_without_filter.has("harbour_steps"), "without only_addresses some seeds draw green or harbour_steps: %s" % str(outside_without_filter))
	print("only_addresses: %d seeds, 1 player, starting permits -> with filter %d tickets, 0 outside %s; without filter %d tickets, outside the plots: %s" % [seeds, drawn_with_filter, str(allowed), without_filter_drawn, str(outside_without_filter)])


func _new_shift_with_addresses(players: int, permits: Array[String], seed_value: int, only_addresses: Array[String]) -> ShiftModel:
	var rng: RandomNumberGenerator = _seeded(seed_value)
	var pinned: Array[String] = []
	return ShiftModel.new(_content, rng, players, permits, pinned, only_addresses)

