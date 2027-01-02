extends GutTest
## P1.6: TicketBook. Tickets drawn from the written lines, keep conditions and
## scoring from the ground and events (DESIGN 7). The ground templates are
## driven through a real GroundGrid and Reactions.

const BASE_SEED: int = 20270601
const SCRATCH: String = "res://reports/test_ticket_book"
const PLOT_X: int = 20
const PLOT_Y: int = 20
const PLOT_W: int = 9
const PLOT_H: int = 5

var _content: Content = null
var _book: TicketBook = null


## A cloud that reports going off while its mood band and rain read calm and
## full: CloudModel.band() is already null while going off, so only a cloud
## like this pins TicketBook's own going-off check.
class GoingOffCloud:
	extends CloudModel

	func is_going_off() -> bool:
		return true


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_book = TicketBook.new(_content)


# --- helpers ---------------------------------------------------------------

func _flat_heights() -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	return heights


func _grid() -> GroundGrid:
	return GroundGrid.new(_content, _flat_heights(), BASE_SEED)


func _reactions() -> Reactions:
	return Reactions.new(_content)


func _cell(x: int, y: int) -> int:
	return y * GroundGrid.SIZE + x


func _plot_cells() -> PackedInt32Array:
	var cells: PackedInt32Array = PackedInt32Array()
	for y: int in PLOT_H:
		for x: int in PLOT_W:
			cells.append(_cell(PLOT_X + x, PLOT_Y + y))
	return cells


func _first_cells(count: int) -> PackedInt32Array:
	var all: PackedInt32Array = _plot_cells()
	var cells: PackedInt32Array = PackedInt32Array()
	for index: int in mini(count, all.size()):
		cells.append(all[index])
	return cells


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


func _line(line_id: String) -> TicketLineDef:
	for line: TicketLineDef in _content.tickets.lines:
		if line.id == line_id:
			return line
	return null


func _line_with_template(template_id: String) -> TicketLineDef:
	for line: TicketLineDef in _content.tickets.lines:
		if line.template_id == template_id:
			return line
	return null


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _ticket(template_id: String, player_count: int = 1) -> TicketBook.Ticket:
	var line: TicketLineDef = _line_with_template(template_id)
	assert_not_null(line, "a written line for template %s" % template_id)
	return TicketBook.make_ticket(_rng(BASE_SEED), _content, line, player_count)


func _ticket_from_line(line_id: String, player_count: int = 1) -> TicketBook.Ticket:
	var line: TicketLineDef = _line(line_id)
	assert_not_null(line, "line %s exists" % line_id)
	return TicketBook.make_ticket(_rng(BASE_SEED), _content, line, player_count)


func _plot_input(cells: PackedInt32Array) -> TicketBook.PlotInput:
	var input: TicketBook.PlotInput = TicketBook.PlotInput.new()
	input.cells = cells
	return input


func _fog_over(cells: PackedInt32Array, count: int) -> Array[Reactions.FogPatch]:
	var patches: Array[Reactions.FogPatch] = []
	for index: int in mini(count, cells.size()):
		var patch: Reactions.FogPatch = Reactions.FogPatch.new()
		patch.cell = cells[index]
		patch.radius_m = 0.5
		patch.density = _content.tuning.reactions.fog_patch_density
		patches.append(patch)
	return patches


func _keep_ticket(address_id: String, keep_id: String) -> TicketBook.Ticket:
	var ticket: TicketBook.Ticket = TicketBook.Ticket.new()
	ticket.line_id = "test_%s" % keep_id
	ticket.address_id = address_id
	ticket.keeps.append(keep_id)
	return ticket


func _ticket_for_line(content: Content, line: TicketLineDef) -> TicketBook.Ticket:
	var ticket: TicketBook.Ticket = TicketBook.Ticket.new()
	ticket.line_id = line.id
	ticket.address_id = line.address_id
	ticket.template_id = line.template_id
	if line.template_id != "":
		var template: TicketTemplateDef = content.tickets.template(line.template_id)
		if template != null:
			ticket.goal = template.goal
	if line.keep_id != "":
		ticket.keeps.append(line.keep_id)
	return ticket


func _line_in(content: Content, line_id: String) -> TicketLineDef:
	for line: TicketLineDef in content.tickets.lines:
		if line.id == line_id:
			return line
	return null


func _plant_line(content: Content, line_id: String, address_id: String, template_id: String, min_cloud: String, text_key: String) -> void:
	var line: TicketLineDef = TicketLineDef.new()
	line.id = line_id
	line.address_id = address_id
	line.template_id = template_id
	line.min_cloud = min_cloud
	line.text_key = text_key
	content.tickets.lines.append(line)


func _ticket_name(ticket: TicketBook.Ticket) -> String:
	if ticket.line_id != "":
		return ticket.line_id
	if ticket.goal != "":
		return ticket.goal
	if not ticket.keeps.is_empty():
		return ticket.keeps[0]
	return "?"


func _pair_key(first: TicketBook.Ticket, second: TicketBook.Ticket) -> String:
	var names: Array[String] = [_ticket_name(first), _ticket_name(second)]
	names.sort()
	return "%s+%s" % [names[0], names[1]]


func _contradicting_pair_names(content: Content, lines: Array[TicketLineDef]) -> Array[String]:
	var tickets: Array[TicketBook.Ticket] = []
	for line: TicketLineDef in lines:
		tickets.append(_ticket_for_line(content, line))
	var names: Array[String] = []
	for first: int in tickets.size():
		for second: int in range(first + 1, tickets.size()):
			if TicketBook.contradicts(tickets[first], tickets[second]):
				names.append(_pair_key(tickets[first], tickets[second]))
	names.sort()
	return names


func _licensed_independent(template: TicketTemplateDef, permits: Array[String]) -> bool:
	if template.needs.is_empty():
		return true
	var elements: Array[String] = []
	for permit: PermitDef in _content.permits:
		if permits.has(permit.id):
			elements.append(permit.element_id)
	for alternative: PackedStringArray in template.needs:
		var ok: bool = true
		for element_id: String in alternative:
			if not elements.has(element_id):
				ok = false
				break
		if ok:
			return true
	return false


func _size_rank(size_id: String) -> int:
	for index: int in _content.tuning.cloud_sizes.size():
		if _content.tuning.cloud_sizes[index].id == size_id:
			return index
	return -1


func _needs_text(template_id: String) -> String:
	var template: TicketTemplateDef = _content.tickets.template(template_id)
	if template == null:
		return "<missing>"
	var alternatives: Array[String] = []
	for alternative: PackedStringArray in template.needs:
		alternatives.append("+".join(alternative))
	return "|".join(PackedStringArray(alternatives))


func _shift_line_ids(seed_value: int, permits: Array[String], player_count: int) -> Array[String]:
	var rng: RandomNumberGenerator = _rng(seed_value)
	var rules: TicketDefs.PlayerRules = _content.tickets.rules_for(player_count)
	var board: Array[TicketBook.Ticket] = []
	var ids: Array[String] = []
	for _slot: int in rules.tickets:
		var ticket: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, permits, player_count, board)
		if ticket == null:
			break
		board.append(ticket)
		ids.append(ticket.line_id)
	return ids


# --- content ---------------------------------------------------------------

func test_content_templates_carry_their_needed_elements() -> void:
	assert_eq(_needs_text("soak"), "drizzle")
	assert_eq(_needs_text("dry"), "sun|breeze")
	assert_eq(_needs_text("freeze"), "drizzle+frost", "Frost on dry ground lays snow; ice needs a puddle and only Drizzle makes one")
	assert_eq(_needs_text("snow"), "frost")
	assert_eq(_needs_text("fog_in"), "fog")
	assert_eq(_needs_text("wind"), "breeze")
	assert_eq(_needs_text("strike"), "thunder")
	assert_eq(_needs_text("rainbow"), "drizzle+sun")
	assert_eq(_needs_text("live_delivery"), "drizzle|breeze|sun|frost|fog|thunder")
	assert_eq(_needs_text("collection"), "", "a stray cloud is unlicensed by definition")
	print("tickets: template needs -> soak %s, dry %s, freeze %s, snow %s, fog_in %s, wind %s, strike %s, rainbow %s, live_delivery %s, collection %s" % [_needs_text("soak"), _needs_text("dry"), _needs_text("freeze"), _needs_text("snow"), _needs_text("fog_in"), _needs_text("wind"), _needs_text("strike"), _needs_text("rainbow"), _needs_text("live_delivery"), _needs_text("collection")])


func test_content_lines_carry_min_cloud_and_one_needs_l() -> void:
	var expected: Dictionary = {
		"allotments_soak": "m",
		"laundry_dry": "m",
		"pond_freeze": "m",
		"school_snow": "l",
		"bandstand_fog_in": "m",
		"windmill_wind": "s",
		"st_swithins_strike": "s",
		"green_rainbow": "m",
		"green_live_delivery": "s",
		"harbour_steps_collection": "m",
		"laundry_keep_dry": "s",
	}
	var needs_l: Array[String] = []
	for line: TicketLineDef in _content.tickets.lines:
		assert_true(expected.has(line.id), "unexpected line %s" % line.id)
		if expected.has(line.id):
			assert_eq(line.min_cloud, expected[line.id], "min_cloud for %s" % line.id)
		assert_true(line.min_cloud == "s" or line.min_cloud == "m" or line.min_cloud == "l")
		if _size_rank(line.min_cloud) > _size_rank("m"):
			needs_l.append(line.id)
	assert_eq(", ".join(needs_l), "school_snow", "one written line needs L, so the largest-cloud rule is not vacuous")
	assert_eq(_line("allotments_soak").min_cloud, "m", "P2.6: one M Drizzle cloud is enough for the Allotments")
	print("tickets: min_cloud -> allotments_soak %s, laundry_dry %s, pond_freeze %s, school_snow %s, bandstand_fog_in %s, windmill_wind %s, st_swithins_strike %s, green_rainbow %s, green_live_delivery %s, harbour_steps_collection %s, laundry_keep_dry %s" % [_line("allotments_soak").min_cloud, _line("laundry_dry").min_cloud, _line("pond_freeze").min_cloud, _line("school_snow").min_cloud, _line("bandstand_fog_in").min_cloud, _line("windmill_wind").min_cloud, _line("st_swithins_strike").min_cloud, _line("green_rainbow").min_cloud, _line("green_live_delivery").min_cloud, _line("harbour_steps_collection").min_cloud, _line("laundry_keep_dry").min_cloud])


# --- Soak ------------------------------------------------------------------

func test_soak_passes_at_70_percent_soaked_for_5_s() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(32):
		for _pour: int in 3:
			reactions.apply(grid, cell, "drizzle", 40, 1)
		assert_eq(grid.wet[cell], 120, "drizzle fills the cell well past soaked_wet")
	var ticket: TicketBook.Ticket = _ticket("soak")
	var input: TicketBook.PlotInput = _plot_input(cells)
	_book.step(ticket, grid, input, 0.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	_book.step(ticket, grid, input, 4.0)
	var done_at_four: bool = ticket.done
	var quality_at_four: float = ticket.quality
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.8, 0.0001)
	_book.step(ticket, grid, input, 5.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, 5.0, 0.0001)
	print("soak: 32 of 45 cells wet 120 (%.4f >= 0.7), held 4 s -> done %s quality %.2f; at 5 s -> done %s at %.1f s quality %.2f" % [32.0 / 45.0, done_at_four, quality_at_four, ticket.done, ticket.finished_at_s, ticket.quality])


func test_soak_fails_below_70_percent_or_before_5_s() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(31):
		reactions.apply(grid, cell, "drizzle", 300, 1)
		assert_eq(grid.wet[cell], 255)
	var ticket: TicketBook.Ticket = _ticket("soak")
	var input: TicketBook.PlotInput = _plot_input(cells)
	_book.step(ticket, grid, input, 0.0)
	_book.step(ticket, grid, input, 60.0)
	var low_done: bool = ticket.done
	var low_quality: float = ticket.quality
	assert_false(ticket.done, "31 of 45 is 0.689 below 0.7")
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	reactions.apply(grid, cells[31], "drizzle", 300, 1)
	assert_eq(grid.wet[cells[31]], 255)
	_book.step(ticket, grid, input, 61.0)
	_book.step(ticket, grid, input, 65.0)
	_book.close(ticket, 66.0)
	assert_false(ticket.done, "32 of 45 wet for only 4 s is not 5 s")
	assert_almost_eq(ticket.quality, 0.8, 0.0001)
	assert_almost_eq(ticket.finished_at_s, -1.0, 0.0001)
	print("soak fail: 31 of 45 wet (%.4f) for 60 s -> done %s quality %.2f; then 32 of 45 held 4 s at the bell -> done %s quality %.2f finished %.1f" % [31.0 / 45.0, low_done, low_quality, ticket.done, ticket.quality, ticket.finished_at_s])


func test_soak_boundary_is_wet_100_inclusive() -> void:
	var grid: GroundGrid = _grid()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	for cell: int in _first_cells(32):
		grid.wet[cell] = _content.tuning.ground.soaked_wet - 1
	assert_eq(grid.wet[cells[0]], 99)
	var not_soaked: TicketBook.Ticket = _ticket("soak")
	_book.step(not_soaked, grid, input, 0.0)
	_book.step(not_soaked, grid, input, 60.0)
	assert_false(not_soaked.done, "wet 99 is below soaked_wet 100")
	assert_almost_eq(not_soaked.quality, 0.0, 0.0001)
	for cell: int in _first_cells(32):
		grid.wet[cell] = _content.tuning.ground.soaked_wet
	assert_eq(grid.wet[cells[0]], 100)
	var soaked: TicketBook.Ticket = _ticket("soak")
	_book.step(soaked, grid, input, 0.0)
	assert_false(soaked.done)
	_book.step(soaked, grid, input, 4.0)
	assert_false(soaked.done)
	assert_almost_eq(soaked.quality, 0.8, 0.0001)
	_book.step(soaked, grid, input, 5.0)
	assert_true(soaked.done, "wet 100 is soaked and 32 of 45 held 5 s finishes")
	assert_almost_eq(soaked.quality, 1.0, 0.0001)
	assert_almost_eq(soaked.finished_at_s, 5.0, 0.0001)
	print("soak boundary: wet 99 done %s, wet 100 done %s at %.1f s" % [not_soaked.done, soaked.done, soaked.finished_at_s])


# --- Dry -------------------------------------------------------------------

func test_dry_passes_at_90_percent_dry() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(4):
		reactions.apply(grid, cell, "drizzle", 40, 1)
		assert_eq(grid.wet[cell], 40, "wet 40 is damp, not Dry")
	var ticket: TicketBook.Ticket = _ticket("dry")
	var input: TicketBook.PlotInput = _plot_input(cells)
	_book.step(ticket, grid, input, 0.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, 0.0, 0.0001)
	print("dry: 4 of 45 cells at wet 40 -> 41 dry (%.4f >= 0.9), done %s quality %.2f" % [41.0 / 45.0, ticket.done, ticket.quality])


func test_dry_fails_below_90_percent_dry() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(5):
		reactions.apply(grid, cell, "drizzle", 40, 1)
		assert_eq(grid.wet[cell], 40)
	var ticket: TicketBook.Ticket = _ticket("dry")
	_book.step(ticket, grid, _plot_input(cells), 0.0)
	assert_false(ticket.done, "40 of 45 is 0.888 below 0.9")
	assert_almost_eq(ticket.quality, (40.0 / 45.0) / 0.9, 0.0001)
	print("dry fail: 5 of 45 cells at wet 40 -> 40 dry (%.4f < 0.9), done %s quality %.4f" % [40.0 / 45.0, ticket.done, ticket.quality])


func test_dry_boundaries_are_wet_below_40_and_snow_below_20() -> void:
	var grid: GroundGrid = _grid()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	for cell: int in _first_cells(5):
		grid.wet[cell] = _content.tuning.ground.dry_wet_below
	assert_eq(grid.wet[cells[0]], 40)
	var wet_40: TicketBook.Ticket = _ticket("dry")
	_book.step(wet_40, grid, input, 0.0)
	assert_false(wet_40.done, "five cells at wet 40 leave 40 of 45 dry, below 0.9")
	assert_almost_eq(wet_40.quality, (40.0 / 45.0) / 0.9, 0.0001)
	for cell: int in _first_cells(5):
		grid.wet[cell] = _content.tuning.ground.dry_wet_below - 1
	assert_eq(grid.wet[cells[0]], 39)
	var wet_39: TicketBook.Ticket = _ticket("dry")
	_book.step(wet_39, grid, input, 0.0)
	assert_true(wet_39.done, "wet 39 with snow 0 is Dry")
	assert_almost_eq(wet_39.quality, 1.0, 0.0001)
	var snow_grid: GroundGrid = _grid()
	for cell: int in _first_cells(5):
		snow_grid.snow[cell] = _content.tuning.ground.dry_snow_below
	assert_eq(snow_grid.snow[cells[0]], 20)
	var snow_20: TicketBook.Ticket = _ticket("dry")
	_book.step(snow_20, snow_grid, input, 0.0)
	assert_false(snow_20.done, "five cells at snow 20 leave 40 of 45 dry, below 0.9")
	assert_almost_eq(snow_20.quality, (40.0 / 45.0) / 0.9, 0.0001)
	for cell: int in _first_cells(5):
		snow_grid.snow[cell] = _content.tuning.ground.dry_snow_below - 1
	assert_eq(snow_grid.snow[cells[0]], 19)
	var snow_19: TicketBook.Ticket = _ticket("dry")
	_book.step(snow_19, snow_grid, input, 0.0)
	assert_true(snow_19.done, "snow 19 with wet 0 is Dry")
	assert_almost_eq(snow_19.quality, 1.0, 0.0001)
	print("dry boundary: wet 40 done %s, wet 39 done %s; snow 20 done %s, snow 19 done %s" % [wet_40.done, wet_39.done, snow_20.done, snow_19.done])


# --- Freeze ----------------------------------------------------------------

func test_freeze_passes_at_70_percent_ice() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(32):
		reactions.apply(grid, cell, "drizzle", 300, 1)
		var frozen: Reactions.Result = reactions.apply(grid, cell, "frost", 0, 2)
		assert_eq(frozen.action, Reactions.Action.FREEZES)
		assert_eq(grid.temp[cell], -40)
		assert_eq(grid.wet[cell], 255)
	var dry_cell: int = cells[32]
	var snowy: Reactions.Result = reactions.apply(grid, dry_cell, "frost", 0, 2)
	assert_eq(snowy.action, Reactions.Action.LAYS_SNOW, "frost on dry ground makes snow, not ice")
	assert_false(grid.wet[dry_cell] >= _content.tuning.ground.ice_wet and grid.temp[dry_cell] <= _content.tuning.ground.ice_temp)
	var ticket: TicketBook.Ticket = _ticket("freeze")
	_book.step(ticket, grid, _plot_input(cells), 0.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	print("freeze: 32 of 45 cells frozen from puddles (%.4f >= 0.7) -> done %s quality %.2f; frost on a dry cell is snow, temperature %d" % [32.0 / 45.0, ticket.done, ticket.quality, grid.temp[dry_cell]])


func test_freeze_fails_below_70_percent_ice() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(31):
		reactions.apply(grid, cell, "drizzle", 300, 1)
		reactions.apply(grid, cell, "frost", 0, 2)
	reactions.apply(grid, cells[31], "frost", 0, 2)
	var ticket: TicketBook.Ticket = _ticket("freeze")
	_book.step(ticket, grid, _plot_input(cells), 0.0)
	assert_false(ticket.done, "31 of 45 is 0.689 below 0.7; a snowy cell is not ice")
	assert_almost_eq(ticket.quality, (31.0 / 45.0) / 0.7, 0.0001)
	print("freeze fail: 31 of 45 ice (%.4f < 0.7) -> done %s quality %.4f" % [31.0 / 45.0, ticket.done, ticket.quality])


func test_freeze_boundary_is_wet_60_and_temp_minus_40_inclusive() -> void:
	var grid: GroundGrid = _grid()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	for cell: int in _first_cells(32):
		grid.wet[cell] = _content.tuning.ground.ice_wet - 1
		grid.temp[cell] = _content.tuning.ground.ice_temp
	assert_eq(grid.wet[cells[0]], 59)
	assert_eq(grid.temp[cells[0]], -40)
	var wet_low: TicketBook.Ticket = _ticket("freeze")
	_book.step(wet_low, grid, input, 0.0)
	assert_false(wet_low.done, "wet 59 is below ice_wet 60 even at temp -40")
	assert_almost_eq(wet_low.quality, 0.0, 0.0001)
	for cell: int in _first_cells(32):
		grid.wet[cell] = _content.tuning.ground.ice_wet
		grid.temp[cell] = _content.tuning.ground.ice_temp + 1
	assert_eq(grid.wet[cells[0]], 60)
	assert_eq(grid.temp[cells[0]], -39)
	var warm: TicketBook.Ticket = _ticket("freeze")
	_book.step(warm, grid, input, 0.0)
	assert_false(warm.done, "temp -39 is above ice_temp -40 even at wet 60")
	assert_almost_eq(warm.quality, 0.0, 0.0001)
	for cell: int in _first_cells(32):
		grid.wet[cell] = _content.tuning.ground.ice_wet
		grid.temp[cell] = _content.tuning.ground.ice_temp
	var edge: TicketBook.Ticket = _ticket("freeze")
	_book.step(edge, grid, input, 0.0)
	assert_true(edge.done, "wet 60 and temp -40 are both inclusive")
	assert_almost_eq(edge.quality, 1.0, 0.0001)
	assert_almost_eq(edge.finished_at_s, 0.0, 0.0001)
	print("freeze boundary: wet 59 at temp -40 done %s, wet 60 at temp -39 done %s, wet 60 at temp -40 done %s at %.1f s" % [wet_low.done, warm.done, edge.done, edge.finished_at_s])


# --- Snow ------------------------------------------------------------------

func test_snow_passes_at_70_percent_snow() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(32):
		for _lay: int in 5:
			reactions.apply(grid, cell, "frost", 0, 1)
		assert_eq(grid.snow[cell], 60, "five frost applications reach snow_cover")
	var ticket: TicketBook.Ticket = _ticket("snow")
	_book.step(ticket, grid, _plot_input(cells), 0.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	print("snow: 32 of 45 cells at snow 60 (%.4f >= 0.7) -> done %s quality %.2f" % [32.0 / 45.0, ticket.done, ticket.quality])


func test_snow_fails_below_70_percent_snow() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(31):
		for _lay: int in 5:
			reactions.apply(grid, cell, "frost", 0, 1)
	for _lay: int in 4:
		reactions.apply(grid, cells[31], "frost", 0, 1)
	assert_eq(grid.snow[cells[31]], 48, "four applications stay below snow_cover")
	var ticket: TicketBook.Ticket = _ticket("snow")
	_book.step(ticket, grid, _plot_input(cells), 0.0)
	assert_false(ticket.done, "31 of 45 is 0.689 below 0.7")
	assert_almost_eq(ticket.quality, (31.0 / 45.0) / 0.7, 0.0001)
	print("snow fail: 31 of 45 snow-covered and 1 at snow 48 (%.4f < 0.7) -> done %s quality %.4f" % [31.0 / 45.0, ticket.done, ticket.quality])


# --- Fog in ----------------------------------------------------------------

func test_fog_in_passes_at_70_percent_covered_for_30_s() -> void:
	var grid: GroundGrid = _grid()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	input.fog_patches = _fog_over(cells, 32)
	var ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(ticket, grid, input, 0.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	_book.step(ticket, grid, input, 29.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 29.0 / 30.0, 0.0001)
	_book.step(ticket, grid, input, 30.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, 30.0, 0.0001)
	print("fog_in: 32 of 45 cells covered (%.4f >= 0.7): at 29 s quality %.4f, at 30 s done %s at %.1f s" % [32.0 / 45.0, 29.0 / 30.0, ticket.done, ticket.finished_at_s])


func test_fog_in_fails_below_70_percent_or_less_than_30_s() -> void:
	var grid: GroundGrid = _grid()
	var cells: PackedInt32Array = _plot_cells()
	var short: TicketBook.PlotInput = _plot_input(cells)
	short.fog_patches = _fog_over(cells, 31)
	var ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(ticket, grid, short, 0.0)
	_book.step(ticket, grid, short, 100.0)
	assert_false(ticket.done, "31 of 45 is 0.689 below 0.7")
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	var thin: TicketBook.PlotInput = _plot_input(cells)
	thin.fog_patches = _fog_over(cells, 32)
	thin.fog_patches[0].density = 0
	var thin_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(thin_ticket, grid, thin, 0.0)
	assert_almost_eq(thin_ticket.quality, 0.0, 0.0001, "a patch with no density covers nothing")
	var late: TicketBook.PlotInput = _plot_input(cells)
	late.fog_patches = _fog_over(cells, 32)
	var late_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(late_ticket, grid, late, 10.0)
	_book.step(late_ticket, grid, late, 39.0)
	assert_false(late_ticket.done)
	assert_almost_eq(late_ticket.quality, 29.0 / 30.0, 0.0001)
	_book.close(late_ticket, 40.0)
	assert_false(late_ticket.done)
	assert_almost_eq(late_ticket.quality, 29.0 / 30.0, 0.0001)
	print("fog_in fail: 31 of 45 covered for 100 s -> done %s quality %.2f; zero density -> quality %.2f; 32 of 45 for 29 s at the bell -> done %s quality %.4f" % [ticket.done, ticket.quality, thin_ticket.quality, late_ticket.done, late_ticket.quality])


func test_fog_in_density_above_zero_is_needed_and_density_one_counts() -> void:
	var grid: GroundGrid = _grid()
	var cells: PackedInt32Array = _plot_cells()
	var no_density: TicketBook.PlotInput = _plot_input(cells)
	no_density.fog_patches = _fog_over(cells, 32)
	no_density.fog_patches[0].density = 0
	var none_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(none_ticket, grid, no_density, 0.0)
	_book.step(none_ticket, grid, no_density, 30.0)
	_book.step(none_ticket, grid, no_density, 60.0)
	assert_false(none_ticket.done, "one patch at density 0 leaves 31 of 45 covered, below 0.7, even at 60 s")
	assert_almost_eq(none_ticket.quality, 0.0, 0.0001)
	var thin_density: TicketBook.PlotInput = _plot_input(cells)
	thin_density.fog_patches = _fog_over(cells, 32)
	thin_density.fog_patches[0].density = 1
	var thin_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(thin_ticket, grid, thin_density, 0.0)
	_book.step(thin_ticket, grid, thin_density, 29.0)
	assert_false(thin_ticket.done)
	assert_almost_eq(thin_ticket.quality, 29.0 / 30.0, 0.0001)
	_book.step(thin_ticket, grid, thin_density, 30.0)
	assert_true(thin_ticket.done, "density 1 counts as coverage and finishes at hold_s")
	assert_almost_eq(thin_ticket.finished_at_s, 30.0, 0.0001)
	print("fog density: 31 of 45 at density 0 for 60 s -> done %s quality %.2f; 32 of 45 at density 1 -> done %s at %.1f s" % [none_ticket.done, none_ticket.quality, thin_ticket.done, thin_ticket.finished_at_s])


func test_fog_radius_is_inclusive_at_radius_and_negative_covers_nothing() -> void:
	var grid: GroundGrid = _grid()
	var centre: int = _cell(PLOT_X + 2, PLOT_Y + 2)
	var on_edge: int = _cell(PLOT_X + 3, PLOT_Y + 2)
	var beyond: int = _cell(PLOT_X + 3, PLOT_Y + 3)
	var patch: Reactions.FogPatch = Reactions.FogPatch.new()
	patch.cell = centre
	patch.radius_m = 1.0
	patch.density = _content.tuning.reactions.fog_patch_density
	var patches: Array[Reactions.FogPatch] = []
	patches.append(patch)
	var edge_cells: PackedInt32Array = PackedInt32Array()
	edge_cells.append(centre)
	edge_cells.append(on_edge)
	var edge_input: TicketBook.PlotInput = _plot_input(edge_cells)
	edge_input.fog_patches = patches
	var edge_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(edge_ticket, grid, edge_input, 0.0)
	_book.step(edge_ticket, grid, edge_input, 30.0)
	assert_true(edge_ticket.done, "a cell at exactly radius_m is covered: 2 of 2 cells held 30 s")
	var beyond_cells: PackedInt32Array = PackedInt32Array()
	beyond_cells.append(centre)
	beyond_cells.append(beyond)
	var beyond_input: TicketBook.PlotInput = _plot_input(beyond_cells)
	beyond_input.fog_patches = patches
	var beyond_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(beyond_ticket, grid, beyond_input, 0.0)
	_book.step(beyond_ticket, grid, beyond_input, 30.0)
	assert_false(beyond_ticket.done, "a cell just beyond radius_m is not covered: 1 of 2 is 0.5 below 0.7")
	assert_almost_eq(beyond_ticket.quality, 0.0, 0.0001)
	var own_cells: PackedInt32Array = PackedInt32Array()
	own_cells.append(centre)
	var zero_patch: Reactions.FogPatch = Reactions.FogPatch.new()
	zero_patch.cell = centre
	zero_patch.radius_m = 0.0
	zero_patch.density = _content.tuning.reactions.fog_patch_density
	var own_patches: Array[Reactions.FogPatch] = []
	own_patches.append(zero_patch)
	var own_input: TicketBook.PlotInput = _plot_input(own_cells)
	own_input.fog_patches = own_patches
	var own_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(own_ticket, grid, own_input, 0.0)
	_book.step(own_ticket, grid, own_input, 30.0)
	assert_true(own_ticket.done, "radius 0 covers the patch's own cell")
	var negative_patch: Reactions.FogPatch = Reactions.FogPatch.new()
	negative_patch.cell = centre
	negative_patch.radius_m = -1.0
	negative_patch.density = _content.tuning.reactions.fog_patch_density
	var negative_patches: Array[Reactions.FogPatch] = []
	negative_patches.append(negative_patch)
	var negative_input: TicketBook.PlotInput = _plot_input(own_cells)
	negative_input.fog_patches = negative_patches
	var negative_ticket: TicketBook.Ticket = _ticket("fog_in")
	_book.step(negative_ticket, grid, negative_input, 0.0)
	_book.step(negative_ticket, grid, negative_input, 30.0)
	assert_false(negative_ticket.done, "a negative radius covers nothing")
	assert_almost_eq(negative_ticket.quality, 0.0, 0.0001)
	print("fog radius: exactly 1.0 m done %s; 1.414 m done %s; radius 0 done %s; radius -1 done %s" % [edge_ticket.done, beyond_ticket.done, own_ticket.done, negative_ticket.done])


# --- Wind ------------------------------------------------------------------

func test_wind_passes_after_30_s_of_steady_wind() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.wind = true
	var ticket: TicketBook.Ticket = _ticket("wind")
	_book.step(ticket, grid, input, 0.0)
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	_book.step(ticket, grid, input, 20.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 20.0 / 30.0, 0.0001)
	_book.step(ticket, grid, input, 30.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, 30.0, 0.0001)
	print("wind: steady for 20 s quality %.4f, 30 s -> done %s at %.1f s" % [20.0 / 30.0, ticket.done, ticket.finished_at_s])


func test_wind_fails_when_the_wind_drops_before_30_s() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.wind = true
	var ticket: TicketBook.Ticket = _ticket("wind")
	_book.step(ticket, grid, input, 0.0)
	_book.step(ticket, grid, input, 20.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 20.0 / 30.0, 0.0001)
	input.wind = false
	_book.step(ticket, grid, input, 21.0)
	var after_gap: float = ticket.quality
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.0, 0.0001, "a gap resets the hold")
	input.wind = true
	_book.step(ticket, grid, input, 22.0)
	_book.step(ticket, grid, input, 30.0)
	_book.close(ticket, 31.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 8.0 / 30.0, 0.0001)
	print("wind fail: 20 s then a gap -> quality %.2f; restarted for 8 s at the bell -> done %s quality %.4f" % [after_gap, ticket.done, ticket.quality])


# --- Strike ----------------------------------------------------------------

func test_strike_passes_when_the_rod_is_hit_the_drawn_number_of_times() -> void:
	var grid: GroundGrid = _grid()
	var ticket: TicketBook.Ticket = _ticket("strike")
	var needed: int = ticket.strikes_required
	assert_true(needed >= 1 and needed <= 3, "strike tickets ask for 1 to 3 hits, got %d" % needed)
	assert_eq(needed, _ticket("strike").strikes_required, "the same seed draws the same count")
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	for hit: int in needed - 1:
		input.strikes = 1
		_book.step(ticket, grid, input, float(hit + 1))
	if needed > 1:
		assert_false(ticket.done)
		assert_almost_eq(ticket.quality, float(needed - 1) / float(needed), 0.0001)
	input.strikes = 1
	_book.step(ticket, grid, input, float(needed))
	assert_true(ticket.done)
	assert_eq(ticket.strikes_done, needed)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, float(needed), 0.0001)
	print("strike: ticket drew %d hits; %d hit(s) not done quality %.4f, hit %d -> done %s at %.1f s" % [needed, needed - 1, float(needed - 1) / float(needed), needed, ticket.done, ticket.finished_at_s])


func test_strike_fails_when_the_rod_is_hit_too_few_times() -> void:
	var grid: GroundGrid = _grid()
	var ticket: TicketBook.Ticket = _ticket("strike")
	var needed: int = ticket.strikes_required
	var hits: int = maxi(needed - 1, 0)
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	for hit: int in hits:
		input.strikes = 1
		_book.step(ticket, grid, input, float(hit + 1))
	input.strikes = 0
	_book.step(ticket, grid, input, 60.0)
	assert_false(ticket.done, "one strike fewer than asked is not done")
	assert_almost_eq(ticket.quality, float(hits) / float(needed), 0.0001)
	_book.close(ticket, 720.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.finished_at_s, -1.0, 0.0001)
	print("strike fail: asks for %d, got %d -> done %s quality %.4f" % [needed, hits, ticket.done, ticket.quality])


func test_strike_tickets_draw_a_count_from_one_to_three() -> void:
	var line: TicketLineDef = _line_with_template("strike")
	var one: int = 0
	var two: int = 0
	var three: int = 0
	var other: int = 0
	for offset: int in 300:
		var ticket: TicketBook.Ticket = TicketBook.make_ticket(_rng(BASE_SEED + offset), _content, line, 1)
		var count: int = ticket.strikes_required
		if count == 1:
			one += 1
		elif count == 2:
			two += 1
		elif count == 3:
			three += 1
		else:
			other += 1
	assert_eq(other, 0, "nothing outside 1 to 3")
	assert_gt(one, 0)
	assert_gt(two, 0)
	assert_gt(three, 0)
	print("strike draw: 300 tickets -> 1 hit %d, 2 hits %d, 3 hits %d, outside %d" % [one, two, three, other])


# --- Rainbow ---------------------------------------------------------------

func test_rainbow_passes_after_20_s_over_the_plot() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.rainbow = true
	var ticket: TicketBook.Ticket = _ticket("rainbow")
	_book.step(ticket, grid, input, 0.0)
	_book.step(ticket, grid, input, 10.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.5, 0.0001)
	_book.step(ticket, grid, input, 20.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, 20.0, 0.0001)
	print("rainbow: 10 s quality %.2f, 20 s -> done %s at %.1f s" % [0.5, ticket.done, ticket.finished_at_s])


func test_rainbow_fails_when_it_does_not_last_20_s() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.rainbow = true
	var ticket: TicketBook.Ticket = _ticket("rainbow")
	_book.step(ticket, grid, input, 0.0)
	_book.step(ticket, grid, input, 19.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 19.0 / 20.0, 0.0001)
	_book.close(ticket, 20.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 19.0 / 20.0, 0.0001)
	var second: TicketBook.Ticket = _ticket("rainbow")
	_book.step(second, grid, input, 21.0)
	_book.step(second, grid, input, 31.0)
	input.rainbow = false
	_book.step(second, grid, input, 32.0)
	assert_false(second.done)
	assert_almost_eq(second.quality, 0.0, 0.0001, "gone before 20 s")
	print("rainbow fail: 19 s at the bell -> done %s quality %.2f; gone after 10 s -> quality %.2f" % [ticket.done, ticket.quality, second.quality])


# --- Live delivery ---------------------------------------------------------

func test_live_delivery_passes_with_a_calm_full_cloud() -> void:
	var grid: GroundGrid = _grid()
	var cloud: CloudModel = CloudModel.new(_content, "m", "drizzle")
	assert_eq(cloud.band().id, "calm")
	assert_almost_eq(cloud.volume, _content.tuning.cloud_size("m").rain_s, 0.0001)
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.live_cloud = cloud
	var ticket: TicketBook.Ticket = _ticket("live_delivery")
	_book.step(ticket, grid, input, 1.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, 1.0, 0.0001)
	print("live_delivery: calm m drizzle cloud with %.1f s of rain -> done %s at %.1f s quality %.2f" % [cloud.volume, ticket.done, ticket.finished_at_s, ticket.quality])


func test_live_delivery_fails_for_an_uneasy_spent_or_missing_cloud() -> void:
	var grid: GroundGrid = _grid()
	var uneasy: CloudModel = CloudModel.new(_content, "m", "drizzle")
	uneasy.mood = 40.0
	assert_eq(uneasy.band().id, "uneasy")
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.live_cloud = uneasy
	var first: TicketBook.Ticket = _ticket("live_delivery")
	_book.step(first, grid, input, 1.0)
	assert_false(first.done, "an uneasy cloud is not calm")
	assert_almost_eq(first.quality, 0.0, 0.0001)
	var spent: CloudModel = CloudModel.new(_content, "m", "drizzle")
	spent.volume = _content.tuning.cloud_size("m").rain_s - 1.0
	input.live_cloud = spent
	var second: TicketBook.Ticket = _ticket("live_delivery")
	_book.step(second, grid, input, 1.0)
	assert_false(second.done, "a cloud that lost rain is not full")
	assert_almost_eq(second.quality, 0.0, 0.0001)
	input.live_cloud = null
	var third: TicketBook.Ticket = _ticket("live_delivery")
	_book.step(third, grid, input, 1.0)
	assert_false(third.done)
	assert_almost_eq(third.quality, 0.0, 0.0001)
	print("live_delivery fail: uneasy (mood %.0f) done %s, spent (volume %.1f) done %s, no cloud done %s" % [uneasy.mood, first.done, spent.volume, second.done, third.done])


func test_live_delivery_fails_for_a_going_off_cloud() -> void:
	var grid: GroundGrid = _grid()
	var going_off: CloudModel = GoingOffCloud.new(_content, "m", "drizzle")
	assert_true(going_off.is_going_off())
	assert_eq(going_off.band().id, "calm", "otherwise calm and full: only the going-off check rejects it")
	assert_almost_eq(going_off.volume, _content.tuning.cloud_size("m").rain_s, 0.0001)
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.live_cloud = going_off
	var ticket: TicketBook.Ticket = _ticket("live_delivery")
	_book.step(ticket, grid, input, 1.0)
	assert_false(ticket.done, "a cloud that reports going off is not live")
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	var real: CloudModel = CloudModel.new(_content, "m", "drizzle")
	real.mood = float(_content.weather.mood.goes_off_at)
	var voices: Array[CloudModel.Voice] = []
	var events: Array[CloudModel.Event] = []
	events.append(CloudModel.Event.lightning(0.0))
	real.step(0.1, voices, events)
	assert_true(real.is_going_off(), "the real cloud went off at the top of the scale")
	assert_null(real.band())
	assert_almost_eq(real.volume, _content.tuning.cloud_size("m").rain_s, 0.0001)
	input.live_cloud = real
	var real_ticket: TicketBook.Ticket = _ticket("live_delivery")
	_book.step(real_ticket, grid, input, 1.0)
	assert_false(real_ticket.done, "a real going-off cloud with its rain still full is not live")
	assert_almost_eq(real_ticket.quality, 0.0, 0.0001)
	print("live_delivery going off: reported going off (band %s, volume %.1f) done %s; real cloud going off %s (band %s, volume %.1f) done %s" % [going_off.band().id, going_off.volume, ticket.done, real.is_going_off(), str(real.band()), real.volume, real_ticket.done])


# --- Collection ------------------------------------------------------------

func test_collection_passes_when_a_stray_is_brought_back() -> void:
	var grid: GroundGrid = _grid()
	var solo: TicketBook.Ticket = _ticket("collection", 1)
	assert_eq(solo.stray_size, "m", "a stray is M for one player")
	var coop: TicketBook.Ticket = _ticket("collection", 2)
	assert_eq(coop.stray_size, "l", "a stray is L for more players")
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.stray_collected = true
	_book.step(coop, grid, input, 3.0)
	assert_true(coop.done)
	assert_almost_eq(coop.quality, 1.0, 0.0001)
	assert_almost_eq(coop.finished_at_s, 3.0, 0.0001)
	print("collection: stray sizes solo %s coop %s; collected at 3 s -> done %s quality %.2f" % [solo.stray_size, coop.stray_size, coop.done, coop.quality])


func test_collection_fails_without_a_stray() -> void:
	var grid: GroundGrid = _grid()
	var ticket: TicketBook.Ticket = _ticket("collection")
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	input.stray_collected = false
	_book.step(ticket, grid, input, 3.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	_book.close(ticket, 720.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	print("collection fail: no stray at the bell -> done %s quality %.2f" % [ticket.done, ticket.quality])


# --- keep conditions -------------------------------------------------------

func test_keep_only_ticket_holds_while_the_keep_holds_and_closes_at_the_bell() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	var ticket: TicketBook.Ticket = _ticket_from_line("laundry_keep_dry")
	assert_eq(ticket.keeps.size(), 1)
	assert_eq(ticket.keeps[0], "keep_dry")
	assert_eq(ticket.goal, "")
	_book.step(ticket, grid, input, 0.0)
	_book.step(ticket, grid, input, 50.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_eq(ticket.broken_keeps.size(), 0)
	assert_almost_eq(ticket.finished_at_s, -1.0, 0.0001)
	_book.close(ticket, 720.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	assert_almost_eq(ticket.finished_at_s, 720.0, 0.0001)
	print("keep_dry hold: dry for 50 s -> done %s quality %.2f; bell at 720 s -> done %s finished %.1f s" % [ticket.done, ticket.quality, ticket.done, ticket.finished_at_s])


func test_close_seals_the_ticket_against_later_steps() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	var keep_ticket: TicketBook.Ticket = _ticket_from_line("laundry_keep_dry")
	_book.step(keep_ticket, grid, input, 0.0)
	_book.close(keep_ticket, 720.0)
	assert_true(keep_ticket.done)
	assert_almost_eq(keep_ticket.quality, 1.0, 0.0001)
	assert_almost_eq(keep_ticket.finished_at_s, 720.0, 0.0001)
	reactions.apply(grid, cells[0], "drizzle", 40, 1)
	assert_eq(grid.wet[cells[0]], 40)
	_book.step(keep_ticket, grid, input, 730.0)
	assert_true(keep_ticket.done, "a closed keep ticket is not undone by a later step")
	assert_almost_eq(keep_ticket.quality, 1.0, 0.0001)
	assert_almost_eq(keep_ticket.finished_at_s, 720.0, 0.0001)
	assert_eq(keep_ticket.broken_keeps.size(), 0, "a closed ticket runs no more keeps")
	var soak_grid: GroundGrid = _grid()
	var soak_reactions: Reactions = _reactions()
	for cell: int in _first_cells(32):
		for _pour: int in 3:
			soak_reactions.apply(soak_grid, cell, "drizzle", 40, 1)
		assert_eq(soak_grid.wet[cell], 120)
	var soak_ticket: TicketBook.Ticket = _ticket("soak")
	_book.step(soak_ticket, soak_grid, input, 0.0)
	_book.step(soak_ticket, soak_grid, input, 4.0)
	assert_false(soak_ticket.done)
	assert_almost_eq(soak_ticket.quality, 0.8, 0.0001)
	_book.close(soak_ticket, 4.5)
	_book.step(soak_ticket, soak_grid, input, 5.0)
	assert_false(soak_ticket.done, "a closed open ticket is not finished by a later step")
	assert_almost_eq(soak_ticket.quality, 0.8, 0.0001)
	assert_almost_eq(soak_ticket.finished_at_s, -1.0, 0.0001)
	print("close seals: keep ticket done %s finished %.1f broken %d after a wet step at 730 s; closed soak at 4 s stays done %s quality %.2f finished %.1f after a step at 5 s" % [keep_ticket.done, keep_ticket.finished_at_s, keep_ticket.broken_keeps.size(), soak_ticket.done, soak_ticket.quality, soak_ticket.finished_at_s])


func test_step_with_a_non_finite_time_leaves_the_ticket_unchanged() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	input.wind = true
	var wind_ticket: TicketBook.Ticket = _ticket("wind")
	_book.step(wind_ticket, grid, input, 0.0)
	assert_almost_eq(wind_ticket.quality, 0.0, 0.0001)
	_book.step(wind_ticket, grid, input, NAN)
	assert_false(wind_ticket.done, "a NaN step does not finish a held goal")
	assert_almost_eq(wind_ticket.quality, 0.0, 0.0001, "a NaN step does not leak NaN into quality")
	assert_almost_eq(wind_ticket.finished_at_s, -1.0, 0.0001)
	_book.step(wind_ticket, grid, input, INF)
	assert_false(wind_ticket.done, "an infinite step does not finish a held goal")
	assert_almost_eq(wind_ticket.quality, 0.0, 0.0001)
	assert_almost_eq(wind_ticket.finished_at_s, -1.0, 0.0001)
	_book.step(wind_ticket, grid, input, -INF)
	assert_false(wind_ticket.done)
	assert_almost_eq(wind_ticket.quality, 0.0, 0.0001)
	var keep_ticket: TicketBook.Ticket = _ticket_from_line("laundry_keep_dry")
	_book.step(keep_ticket, grid, input, 0.0)
	assert_eq(keep_ticket.broken_keeps.size(), 0)
	assert_true(keep_ticket.done)
	reactions.apply(grid, cells[0], "drizzle", 40, 1)
	assert_eq(grid.wet[cells[0]], 40)
	_book.step(keep_ticket, grid, input, NAN)
	assert_eq(keep_ticket.broken_keeps.size(), 0, "a NaN step runs no keeps")
	assert_true(keep_ticket.done, "a NaN step leaves done as it was")
	print("non-finite time: wind hold at 0 s then NaN, inf and -inf -> done %s quality %.2f finished %.1f; wet cell stepped at NaN -> broken %d done %s" % [wind_ticket.done, wind_ticket.quality, wind_ticket.finished_at_s, keep_ticket.broken_keeps.size(), keep_ticket.done])


func test_close_with_a_non_finite_time_leaves_the_ticket_open() -> void:
	var grid: GroundGrid = _grid()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	var keep_ticket: TicketBook.Ticket = _ticket_from_line("laundry_keep_dry")
	_book.step(keep_ticket, grid, input, 0.0)
	assert_eq(keep_ticket.broken_keeps.size(), 0)
	_book.close(keep_ticket, NAN)
	var after_nan: float = keep_ticket.finished_at_s
	assert_almost_eq(after_nan, -1.0, 0.0001, "a NaN close does not seal the ticket")
	_book.step(keep_ticket, grid, input, 1.0)
	assert_eq(keep_ticket.broken_keeps.size(), 0, "the ticket still steps after a NaN close")
	_book.close(keep_ticket, INF)
	assert_almost_eq(keep_ticket.finished_at_s, -1.0, 0.0001, "an infinite close does not seal the ticket")
	_book.close(keep_ticket, 720.0)
	assert_true(keep_ticket.done)
	assert_almost_eq(keep_ticket.finished_at_s, 720.0, 0.0001, "a finite close still seals it")
	print("non-finite close: NaN leaves the ticket open (finished %.1f, still stepped); close at 720 s -> done %s finished %.1f" % [after_nan, keep_ticket.done, keep_ticket.finished_at_s])


func test_keep_dry_breaks_when_a_dry_plot_cell_gets_damp_or_wetter() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	var ticket: TicketBook.Ticket = _ticket_from_line("laundry_keep_dry")
	_book.step(ticket, grid, input, 0.0)
	assert_eq(ticket.broken_keeps.size(), 0)
	var cell: int = cells[0]
	reactions.apply(grid, cell, "drizzle", 39, 1)
	assert_eq(grid.wet[cell], 39)
	_book.step(ticket, grid, input, 1.0)
	assert_eq(ticket.broken_keeps.size(), 0, "wet 39 is still Dry")
	reactions.apply(grid, cell, "drizzle", 1, 1)
	assert_eq(grid.wet[cell], 40)
	_book.step(ticket, grid, input, 2.0)
	assert_eq(ticket.broken_keeps.size(), 1)
	if ticket.broken_keeps.size() != 1:
		return
	var broken: TicketBook.BrokenKeep = ticket.broken_keeps[0]
	assert_eq(broken.keep_id, "keep_dry")
	assert_eq(broken.address_id, "laundry")
	assert_eq(broken.neighbour_address_id, "st_swithins", "the address just uphill pays half")
	assert_almost_eq(broken.time_s, 2.0, 0.0001)
	assert_false(ticket.done)
	assert_almost_eq(ticket.quality, 0.0, 0.0001)
	_book.close(ticket, 10.0)
	assert_false(ticket.done)
	assert_almost_eq(ticket.finished_at_s, -1.0, 0.0001)
	print("keep_dry break: cell at wet 39 held, wet 40 broke at %.1f s; keep %s address %s neighbour %s; done %s" % [broken.time_s, broken.keep_id, broken.address_id, broken.neighbour_address_id, ticket.done])


func test_no_frost_breaks_when_a_plot_cell_freezes_or_takes_snow() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	var input: TicketBook.PlotInput = _plot_input(cells)
	var ice_ticket: TicketBook.Ticket = _keep_ticket("pond", "no_frost")
	_book.step(ice_ticket, grid, input, 0.0)
	assert_eq(ice_ticket.broken_keeps.size(), 0)
	reactions.apply(grid, cells[0], "drizzle", 300, 1)
	_book.step(ice_ticket, grid, input, 1.0)
	assert_eq(ice_ticket.broken_keeps.size(), 0, "a puddle is not frozen yet")
	reactions.apply(grid, cells[0], "frost", 0, 2)
	_book.step(ice_ticket, grid, input, 3.0)
	assert_eq(ice_ticket.broken_keeps.size(), 1)
	if ice_ticket.broken_keeps.size() != 1:
		return
	assert_eq(ice_ticket.broken_keeps[0].keep_id, "no_frost")
	assert_eq(ice_ticket.broken_keeps[0].address_id, "pond")
	assert_eq(ice_ticket.broken_keeps[0].neighbour_address_id, "workshop")
	assert_almost_eq(ice_ticket.broken_keeps[0].time_s, 3.0, 0.0001)
	var snow_grid: GroundGrid = _grid()
	var snow_input: TicketBook.PlotInput = _plot_input(cells)
	var snow_ticket: TicketBook.Ticket = _keep_ticket("school", "no_frost")
	_book.step(snow_ticket, snow_grid, snow_input, 0.0)
	for _lay: int in 5:
		reactions.apply(snow_grid, cells[0], "frost", 0, 1)
	assert_eq(snow_grid.snow[cells[0]], 60)
	_book.step(snow_ticket, snow_grid, snow_input, 4.0)
	assert_eq(snow_ticket.broken_keeps.size(), 1, "snow is Frost's other result")
	if snow_ticket.broken_keeps.size() != 1:
		return
	assert_eq(snow_ticket.broken_keeps[0].address_id, "school")
	assert_eq(snow_ticket.broken_keeps[0].neighbour_address_id, "glasshouse")
	print("no_frost: ice at 3 s -> keep %s address %s neighbour %s; snow at 4 s -> address %s neighbour %s" % [ice_ticket.broken_keeps[0].keep_id, ice_ticket.broken_keeps[0].address_id, ice_ticket.broken_keeps[0].neighbour_address_id, snow_ticket.broken_keeps[0].address_id, snow_ticket.broken_keeps[0].neighbour_address_id])


func test_no_lightning_breaks_when_a_strike_hits_the_address() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	var ticket: TicketBook.Ticket = _keep_ticket("st_swithins", "no_lightning")
	input.strikes = 0
	_book.step(ticket, grid, input, 0.0)
	_book.step(ticket, grid, input, 1.0)
	assert_eq(ticket.broken_keeps.size(), 0)
	input.strikes = 1
	_book.step(ticket, grid, input, 2.0)
	assert_eq(ticket.broken_keeps.size(), 1)
	if ticket.broken_keeps.size() != 1:
		return
	assert_eq(ticket.broken_keeps[0].keep_id, "no_lightning")
	assert_eq(ticket.broken_keeps[0].address_id, "st_swithins")
	assert_eq(ticket.broken_keeps[0].neighbour_address_id, "allotments")
	assert_almost_eq(ticket.broken_keeps[0].time_s, 2.0, 0.0001)
	assert_false(ticket.done)
	print("no_lightning: strike at 2 s -> keep %s address %s neighbour %s done %s" % [ticket.broken_keeps[0].keep_id, ticket.broken_keeps[0].address_id, ticket.broken_keeps[0].neighbour_address_id, ticket.done])


func test_keep_quiet_breaks_when_a_shouting_player_is_near() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	var ticket: TicketBook.Ticket = _keep_ticket("bandstand", "keep_quiet")
	input.shout_distance_m = -1.0
	_book.step(ticket, grid, input, 0.0)
	_book.step(ticket, grid, input, 1.0)
	assert_eq(ticket.broken_keeps.size(), 0, "a negative distance means nobody is shouting")
	input.shout_distance_m = 4.0
	_book.step(ticket, grid, input, 2.0)
	assert_eq(ticket.broken_keeps.size(), 1)
	if ticket.broken_keeps.size() != 1:
		return
	assert_eq(ticket.broken_keeps[0].keep_id, "keep_quiet")
	assert_eq(ticket.broken_keeps[0].address_id, "bandstand")
	assert_eq(ticket.broken_keeps[0].neighbour_address_id, "laundry")
	assert_almost_eq(ticket.broken_keeps[0].time_s, 2.0, 0.0001)
	print("keep_quiet: shout at 4.0 m at 2 s -> keep %s address %s neighbour %s done %s" % [ticket.broken_keeps[0].keep_id, ticket.broken_keeps[0].address_id, ticket.broken_keeps[0].neighbour_address_id, ticket.done])


func test_keep_quiet_breaks_within_shout_in_m_inclusive() -> void:
	var limit: float = _content.tuning.mood.shout_in_m
	assert_almost_eq(limit, 8.0, 0.0001)
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	var ticket: TicketBook.Ticket = _keep_ticket("bandstand", "keep_quiet")
	input.shout_distance_m = limit + 0.1
	_book.step(ticket, grid, input, 0.0)
	assert_eq(ticket.broken_keeps.size(), 0, "just outside shout_in_m holds")
	_book.step(ticket, grid, input, 1.0)
	assert_eq(ticket.broken_keeps.size(), 0, "still outside at 1 s")
	input.shout_distance_m = limit - 0.1
	_book.step(ticket, grid, input, 2.0)
	assert_eq(ticket.broken_keeps.size(), 1, "just inside shout_in_m breaks")
	if ticket.broken_keeps.size() != 1:
		return
	assert_almost_eq(ticket.broken_keeps[0].time_s, 2.0, 0.0001)
	var edge: TicketBook.Ticket = _keep_ticket("bandstand", "keep_quiet")
	var edge_input: TicketBook.PlotInput = _plot_input(_plot_cells())
	edge_input.shout_distance_m = limit
	_book.step(edge, grid, edge_input, 0.0)
	assert_eq(edge.broken_keeps.size(), 1, "the shout_in_m boundary itself breaks, inclusive")
	if edge.broken_keeps.size() != 1:
		return
	assert_almost_eq(edge.broken_keeps[0].time_s, 0.0, 0.0001)
	var silent: TicketBook.Ticket = _keep_ticket("bandstand", "keep_quiet")
	var silent_input: TicketBook.PlotInput = _plot_input(_plot_cells())
	for step_time: float in [0.0, 1.0, 10.0, 60.0, 720.0]:
		silent_input.shout_distance_m = -1.0
		_book.step(silent, grid, silent_input, step_time)
	assert_eq(silent.broken_keeps.size(), 0, "nobody shouting never breaks keep_quiet")
	assert_true(silent.done)
	print("keep_quiet edge: shout_in_m %.1f; at %.1f m holds, at %.1f m breaks at %.1f s; exactly %.1f m breaks at %.1f s; distance -1.0 for 720 s -> broken %d done %s" % [limit, limit + 0.1, limit - 0.1, ticket.broken_keeps[0].time_s, limit, edge.broken_keeps[0].time_s, silent.broken_keeps.size(), silent.done])


func test_keep_dry_breaks_on_its_first_step_if_the_plot_is_already_wet() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	reactions.apply(grid, cells[0], "drizzle", 40, 1)
	assert_eq(grid.wet[cells[0]], 40)
	var input: TicketBook.PlotInput = _plot_input(cells)
	var ticket: TicketBook.Ticket = _ticket_from_line("laundry_keep_dry")
	_book.step(ticket, grid, input, 0.0)
	assert_eq(ticket.broken_keeps.size(), 1, "a keep is a state: already wet at the first step breaks it")
	if ticket.broken_keeps.size() != 1:
		return
	assert_eq(ticket.broken_keeps[0].keep_id, "keep_dry")
	assert_eq(ticket.broken_keeps[0].address_id, "laundry")
	assert_eq(ticket.broken_keeps[0].neighbour_address_id, "st_swithins")
	assert_almost_eq(ticket.broken_keeps[0].time_s, 0.0, 0.0001)
	assert_false(ticket.done)
	_book.step(ticket, grid, input, 1.0)
	assert_eq(ticket.broken_keeps.size(), 1, "the keep is recorded once")
	print("keep_dry first step: cell already wet 40 before the first step -> broken at %.1f s, keep %s address %s neighbour %s, done %s" % [ticket.broken_keeps[0].time_s, ticket.broken_keeps[0].keep_id, ticket.broken_keeps[0].address_id, ticket.broken_keeps[0].neighbour_address_id, ticket.done])


func test_keep_dry_never_breaks_on_a_plot_that_stays_dry() -> void:
	var grid: GroundGrid = _grid()
	var input: TicketBook.PlotInput = _plot_input(_plot_cells())
	var ticket: TicketBook.Ticket = _ticket_from_line("laundry_keep_dry")
	for step_time: float in [0.0, 1.0, 10.0, 60.0]:
		_book.step(ticket, grid, input, step_time)
	assert_eq(ticket.broken_keeps.size(), 0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.quality, 1.0, 0.0001)
	_book.close(ticket, 720.0)
	assert_true(ticket.done)
	assert_almost_eq(ticket.finished_at_s, 720.0, 0.0001)
	print("keep_dry hold: steps 0, 1, 10, 60 s keep dry -> broken %d, done %s; bell at 720 s -> finished %.1f s" % [ticket.broken_keeps.size(), ticket.done, ticket.finished_at_s])


func test_no_frost_breaks_on_its_first_step_if_the_plot_is_already_frozen() -> void:
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	reactions.apply(grid, cells[0], "drizzle", 300, 1)
	var frozen: Reactions.Result = reactions.apply(grid, cells[0], "frost", 0, 2)
	assert_eq(frozen.action, Reactions.Action.FREEZES)
	assert_eq(grid.temp[cells[0]], -40)
	var input: TicketBook.PlotInput = _plot_input(cells)
	var ticket: TicketBook.Ticket = _keep_ticket("pond", "no_frost")
	_book.step(ticket, grid, input, 0.0)
	assert_eq(ticket.broken_keeps.size(), 1, "already frozen at the first step breaks no_frost")
	if ticket.broken_keeps.size() != 1:
		return
	assert_eq(ticket.broken_keeps[0].keep_id, "no_frost")
	assert_eq(ticket.broken_keeps[0].address_id, "pond")
	assert_eq(ticket.broken_keeps[0].neighbour_address_id, "workshop")
	assert_almost_eq(ticket.broken_keeps[0].time_s, 0.0, 0.0001)
	var snow_grid: GroundGrid = _grid()
	for _lay: int in 5:
		reactions.apply(snow_grid, cells[0], "frost", 0, 1)
	assert_eq(snow_grid.snow[cells[0]], 60)
	var snow_ticket: TicketBook.Ticket = _keep_ticket("school", "no_frost")
	_book.step(snow_ticket, snow_grid, input, 0.0)
	assert_eq(snow_ticket.broken_keeps.size(), 1, "already snow-covered at the first step breaks no_frost")
	if snow_ticket.broken_keeps.size() != 1:
		return
	assert_eq(snow_ticket.broken_keeps[0].keep_id, "no_frost")
	assert_eq(snow_ticket.broken_keeps[0].address_id, "school")
	assert_eq(snow_ticket.broken_keeps[0].neighbour_address_id, "glasshouse")
	assert_almost_eq(snow_ticket.broken_keeps[0].time_s, 0.0, 0.0001)
	print("no_frost first step: cell already ice before the first step -> broken at %.1f s, keep %s address %s neighbour %s; already snow 60 -> broken at %.1f s, address %s neighbour %s" % [ticket.broken_keeps[0].time_s, ticket.broken_keeps[0].keep_id, ticket.broken_keeps[0].address_id, ticket.broken_keeps[0].neighbour_address_id, snow_ticket.broken_keeps[0].time_s, snow_ticket.broken_keeps[0].address_id, snow_ticket.broken_keeps[0].neighbour_address_id])


func test_uphill_neighbour_follows_hill_order() -> void:
	assert_eq(_book.uphill_neighbour("depot"), "", "the depot is the top of the hill")
	assert_eq(_book.uphill_neighbour("windmill"), "depot")
	assert_eq(_book.uphill_neighbour("allotments"), "school")
	assert_eq(_book.uphill_neighbour("st_swithins"), "allotments")
	assert_eq(_book.uphill_neighbour("laundry"), "st_swithins")
	assert_eq(_book.uphill_neighbour("pond"), "workshop")
	assert_eq(_book.uphill_neighbour("harbour_steps"), "pond")
	assert_eq(_book.uphill_neighbour("no_such_address"), "")
	print("uphill neighbour: laundry -> %s, pond -> %s, harbour_steps -> %s, depot -> '%s'" % [_book.uphill_neighbour("laundry"), _book.uphill_neighbour("pond"), _book.uphill_neighbour("harbour_steps"), _book.uphill_neighbour("depot")])


# --- contradictions --------------------------------------------------------

func _ticket_at(address_id: String, goal: String, keep_id: String) -> TicketBook.Ticket:
	var ticket: TicketBook.Ticket = TicketBook.Ticket.new()
	ticket.address_id = address_id
	ticket.goal = goal
	if keep_id != "":
		ticket.keeps.append(keep_id)
	return ticket


func test_contradiction_definition_covers_every_relation() -> void:
	var goals: Array[String] = []
	for template: TicketTemplateDef in _content.tickets.templates:
		goals.append(template.goal)
	goals.sort()
	assert_eq(", ".join(goals), "collection, dry, fog, ice, live, rainbow, snow, strike, wet, wind")
	var keeps: Array[String] = []
	for keep_def: KeepConditionDef in _content.tickets.keeps:
		keeps.append(keep_def.id)
	keeps.sort()
	assert_eq(", ".join(keeps), "keep_dry, keep_quiet, no_frost, no_lightning")
	assert_eq(goals.size(), 10)
	assert_eq(keeps.size(), 4)
	var goal_pairs: int = 0
	var goal_conflicts: Array[String] = []
	for first: int in goals.size():
		for second: int in range(first + 1, goals.size()):
			goal_pairs += 1
			var a: TicketBook.Ticket = _ticket_at("green", goals[first], "")
			var b: TicketBook.Ticket = _ticket_at("green", goals[second], "")
			var conflicts: bool = TicketBook.contradicts(a, b)
			assert_eq(TicketBook.contradicts(b, a), conflicts, "goal pair %s/%s is symmetric" % [goals[first], goals[second]])
			if conflicts:
				goal_conflicts.append(_pair_key(a, b))
	goal_conflicts.sort()
	assert_eq(goal_pairs, 45, "ten goals make 45 unordered pairs")
	assert_eq(", ".join(goal_conflicts), "dry+ice, dry+snow, dry+wet", "only Dry opposes another ground goal")
	var goal_keep_pairs: int = 0
	var goal_keep_conflicts: Array[String] = []
	for goal: String in goals:
		for keep_id: String in keeps:
			goal_keep_pairs += 1
			var goal_ticket: TicketBook.Ticket = _ticket_at("green", goal, "")
			var keep_ticket: TicketBook.Ticket = _ticket_at("green", "", keep_id)
			var conflicts: bool = TicketBook.contradicts(goal_ticket, keep_ticket)
			assert_eq(TicketBook.contradicts(keep_ticket, goal_ticket), conflicts, "goal %s against keep %s is symmetric" % [goal, keep_id])
			if conflicts:
				goal_keep_conflicts.append(_pair_key(goal_ticket, keep_ticket))
	goal_keep_conflicts.sort()
	assert_eq(goal_keep_pairs, 40, "ten goals against four keeps make 40 pairs")
	assert_eq(", ".join(goal_keep_conflicts), "ice+keep_dry, ice+no_frost, keep_dry+snow, keep_dry+wet, no_frost+snow, no_lightning+strike")
	var keep_keep_pairs: int = 0
	var keep_keep_conflicts: int = 0
	for first: int in keeps.size():
		for second: int in range(first + 1, keeps.size()):
			keep_keep_pairs += 1
			if TicketBook.contradicts(_ticket_at("green", "", keeps[first]), _ticket_at("green", "", keeps[second])):
				keep_keep_conflicts += 1
	assert_eq(keep_keep_pairs, 6, "four keeps make 6 pairs")
	assert_eq(keep_keep_conflicts, 0, "keeps never contradict one another")
	var wet_ice: bool = TicketBook.contradicts(_ticket_at("pond", "wet", ""), _ticket_at("pond", "ice", ""))
	var wet_snow: bool = TicketBook.contradicts(_ticket_at("school", "wet", ""), _ticket_at("school", "snow", ""))
	var ice_snow: bool = TicketBook.contradicts(_ticket_at("school", "ice", ""), _ticket_at("school", "snow", ""))
	var dry_wet: bool = TicketBook.contradicts(_ticket_at("allotments", "wet", ""), _ticket_at("allotments", "dry", ""))
	var dry_ice: bool = TicketBook.contradicts(_ticket_at("pond", "dry", ""), _ticket_at("pond", "ice", ""))
	var dry_snow: bool = TicketBook.contradicts(_ticket_at("school", "dry", ""), _ticket_at("school", "snow", ""))
	var far_apart: bool = TicketBook.contradicts(_ticket_at("allotments", "wet", ""), _ticket_at("laundry", "dry", ""))
	var two_same: bool = TicketBook.contradicts(_ticket_at("windmill", "wind", ""), _ticket_at("windmill", "wind", ""))
	var soak_keep_dry: bool = TicketBook.contradicts(_ticket_at("laundry", "wet", ""), _ticket_at("laundry", "", "keep_dry"))
	var dry_keep_dry: bool = TicketBook.contradicts(_ticket_at("laundry", "dry", ""), _ticket_at("laundry", "", "keep_dry"))
	var ice_no_frost: bool = TicketBook.contradicts(_ticket_at("pond", "ice", ""), _ticket_at("pond", "", "no_frost"))
	var snow_no_frost: bool = TicketBook.contradicts(_ticket_at("school", "snow", ""), _ticket_at("school", "", "no_frost"))
	var strike_no_lightning: bool = TicketBook.contradicts(_ticket_at("st_swithins", "strike", ""), _ticket_at("st_swithins", "", "no_lightning"))
	var quiet_anything: bool = TicketBook.contradicts(_ticket_at("green", "fog", ""), _ticket_at("green", "", "keep_quiet"))
	assert_false(wet_ice, "Soak and Freeze can both stand: a frozen puddle counts for Soak")
	assert_false(wet_snow, "Soak and Snow can both stand: a snowy frozen cell counts for both")
	assert_false(ice_snow, "Freeze and Snow can both stand: slushed deep snow counts for both")
	assert_true(dry_wet, "Dry and Soak")
	assert_true(dry_ice, "Dry and Freeze")
	assert_true(dry_snow, "Dry and Snow")
	assert_false(far_apart, "different addresses never contradict")
	assert_false(two_same, "two of a kind agree")
	assert_true(soak_keep_dry, "Soak and keep dry")
	assert_false(dry_keep_dry, "Dry and keep dry agree")
	assert_true(ice_no_frost, "Freeze and no frost")
	assert_true(snow_no_frost, "Snow and no frost")
	assert_true(strike_no_lightning, "Strike and no lightning")
	assert_false(quiet_anything, "nothing wants a shout")
	print("contradictions: goals %s x keeps %s -> %d goal pairs (%d conflict: %s), %d goal-keep pairs (%d conflict: %s), %d keep-keep pairs (%d conflict); wet/ice %s, wet/snow %s, ice/snow %s, dry/wet %s, different address %s" % [", ".join(goals), ", ".join(keeps), goal_pairs, goal_conflicts.size(), ", ".join(goal_conflicts), goal_keep_pairs, goal_keep_conflicts.size(), ", ".join(goal_keep_conflicts), keep_keep_pairs, keep_keep_conflicts, wet_ice, wet_snow, ice_snow, dry_wet, far_apart])


func test_the_eleven_written_lines_hold_no_contradicting_pair_and_three_planted_lines_make_five() -> void:
	var real_pairs: Array[String] = _contradicting_pair_names(_content, _content.tickets.lines)
	assert_eq(real_pairs.size(), 0, "written lines contradict: %s" % [", ".join(real_pairs)])
	var planted_result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(planted_result.errors.size(), 0, "load errors: %s" % [planted_result.messages()])
	var planted: Content = planted_result.content
	_plant_line(planted, "laundry_soak", "laundry", "soak", "m", "ticket.allotments_soak")
	_plant_line(planted, "pond_dry", "pond", "dry", "m", "ticket.laundry_dry")
	_plant_line(planted, "laundry_snow", "laundry", "snow", "m", "ticket.school_snow")
	var planted_pairs: Array[String] = _contradicting_pair_names(planted, planted.tickets.lines)
	assert_eq(", ".join(planted_pairs), "laundry_dry+laundry_snow, laundry_dry+laundry_soak, laundry_keep_dry+laundry_snow, laundry_keep_dry+laundry_soak, pond_dry+pond_freeze", "the planted lines make exactly five same-address pairs and Soak+Snow, Soak+Freeze do not contradict")
	print("contradictions in content: real %d lines -> %d same-address pairs; planted laundry_soak, pond_dry, laundry_snow -> %d pairs: %s" % [_content.tickets.lines.size(), real_pairs.size(), planted_pairs.size(), ", ".join(planted_pairs)])


func test_a_soak_and_a_freeze_line_at_one_address_can_both_be_drawn_and_finish() -> void:
	var planted_result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(planted_result.errors.size(), 0, "load errors: %s" % [planted_result.messages()])
	var planted: Content = planted_result.content
	_plant_line(planted, "pond_soak", "pond", "soak", "m", "ticket.allotments_soak")
	var soak_line: TicketLineDef = _line_in(planted, "pond_soak")
	var freeze_line: TicketLineDef = _line_in(planted, "pond_freeze")
	assert_not_null(soak_line)
	assert_not_null(freeze_line)
	assert_false(TicketBook.contradicts(_ticket_for_line(planted, soak_line), _ticket_for_line(planted, freeze_line)), "Soak and Freeze are designed to stand together at the Pond")
	assert_eq(_contradicting_pair_names(planted, planted.tickets.lines).size(), 0, "planting pond_soak makes no contradicting pair")
	var permits: Array[String] = _all_permits()
	var rules: TicketDefs.PlayerRules = planted.tickets.rules_for(1)
	assert_eq(rules.tickets, 3)
	var rng: RandomNumberGenerator = _rng(BASE_SEED)
	var found_at: int = -1
	var board_ids: Array[String] = []
	var found_board: Array[TicketBook.Ticket] = []
	for board_index: int in 500:
		var board: Array[TicketBook.Ticket] = []
		var ids: Array[String] = []
		for _slot: int in rules.tickets:
			var ticket: TicketBook.Ticket = TicketBook.draw_ticket(rng, planted, permits, 1, board)
			if ticket == null:
				break
			board.append(ticket)
			ids.append(ticket.line_id)
		if ids.has("pond_soak") and ids.has("pond_freeze"):
			found_at = board_index
			board_ids = ids
			found_board = board
			break
	assert_gt(found_at, -1, "a one-player shift drew pond_soak and pond_freeze on one board")
	var soak_ticket: TicketBook.Ticket = null
	var freeze_ticket: TicketBook.Ticket = null
	for ticket: TicketBook.Ticket in found_board:
		if ticket.line_id == "pond_soak":
			soak_ticket = ticket
		elif ticket.line_id == "pond_freeze":
			freeze_ticket = ticket
	assert_not_null(soak_ticket)
	assert_not_null(freeze_ticket)
	assert_eq(soak_ticket.goal, "wet")
	assert_almost_eq(soak_ticket.share, 0.7, 0.0001)
	assert_almost_eq(soak_ticket.hold_s, 5.0, 0.0001)
	assert_eq(freeze_ticket.goal, "ice")
	assert_almost_eq(freeze_ticket.share, 0.7, 0.0001)
	assert_almost_eq(freeze_ticket.hold_s, 0.0, 0.0001)
	var grid: GroundGrid = _grid()
	var reactions: Reactions = _reactions()
	var cells: PackedInt32Array = _plot_cells()
	for cell: int in _first_cells(32):
		reactions.apply(grid, cell, "drizzle", 300, 1)
		assert_eq(grid.wet[cell], 255)
	var input: TicketBook.PlotInput = _plot_input(cells)
	_book.step(soak_ticket, grid, input, 0.0)
	assert_false(soak_ticket.done)
	_book.step(soak_ticket, grid, input, 5.0)
	assert_true(soak_ticket.done, "Soak is done at 5 s on 32 wet cells")
	assert_almost_eq(soak_ticket.quality, 1.0, 0.0001)
	assert_almost_eq(soak_ticket.finished_at_s, 5.0, 0.0001)
	for cell: int in _first_cells(32):
		reactions.apply(grid, cell, "frost", 0, 2)
	_book.step(freeze_ticket, grid, input, 5.0)
	assert_true(freeze_ticket.done, "Freeze is done on the same soaked plot")
	assert_almost_eq(freeze_ticket.quality, 1.0, 0.0001)
	assert_almost_eq(freeze_ticket.finished_at_s, 5.0, 0.0001)
	assert_eq(soak_ticket.broken_keeps.size(), 0)
	assert_eq(freeze_ticket.broken_keeps.size(), 0)
	print("soak+freeze: draw seed %d found pond_soak and pond_freeze together on board %d (%s); soak done %s at %.1f s quality %.2f; freeze done %s at %.1f s quality %.2f" % [BASE_SEED, found_at, ", ".join(board_ids), soak_ticket.done, soak_ticket.finished_at_s, soak_ticket.quality, freeze_ticket.done, freeze_ticket.finished_at_s, freeze_ticket.quality])


# --- drawing ---------------------------------------------------------------

func test_starting_permits_license_exactly_what_the_company_can_brew() -> void:
	var starting: Array[String] = _starting_permits()
	assert_eq(starting.size(), 2)
	assert_true(starting.has("drizzle"))
	assert_true(starting.has("breeze"))
	var licensed: Array[String] = []
	var unlicensed: Array[String] = []
	for line: TicketLineDef in _content.tickets.lines:
		if line.template_id == "":
			continue
		if TicketBook.line_licensed(_content, line, starting):
			licensed.append(line.id)
		else:
			unlicensed.append(line.id)
	licensed.sort()
	unlicensed.sort()
	assert_eq(", ".join(licensed), "allotments_soak, green_live_delivery, harbour_steps_collection, laundry_dry, windmill_wind")
	assert_eq(", ".join(unlicensed), "bandstand_fog_in, green_rainbow, pond_freeze, school_snow, st_swithins_strike")
	var none: Array[String] = []
	assert_true(TicketBook.line_licensed(_content, _line("harbour_steps_collection"), none), "Collection is unlicensed by definition")
	assert_false(TicketBook.line_licensed(_content, _line("pond_freeze"), none))
	assert_true(TicketBook.line_licensed(_content, _line("laundry_keep_dry"), none), "a keep line needs no cloud")
	var all_permits: Array[String] = _all_permits()
	for line: TicketLineDef in _content.tickets.lines:
		assert_true(TicketBook.line_licensed(_content, line, all_permits), "%s licensed with every permit" % line.id)
	print("licensing: starting %s -> licensed %s; unlicensed %s; with all permits every line licensed" % [", ".join(starting), ", ".join(licensed), ", ".join(unlicensed)])


func test_largest_cloud_filter_uses_each_lines_min_cloud_and_one_line_needs_l() -> void:
	var rules_one: TicketDefs.PlayerRules = _content.tickets.rules_for(1)
	var rules_two: TicketDefs.PlayerRules = _content.tickets.rules_for(2)
	assert_eq(rules_one.largest_cloud, "m")
	assert_eq(rules_two.largest_cloud, "l")
	assert_false(TicketBook.line_fits_cloud(_content, _line("school_snow"), rules_one.largest_cloud), "school_snow needs L")
	assert_true(TicketBook.line_fits_cloud(_content, _line("school_snow"), rules_two.largest_cloud))
	assert_true(TicketBook.line_fits_cloud(_content, _line("allotments_soak"), rules_one.largest_cloud), "P2.6: an M Drizzle cloud finishes the Allotments")
	assert_false(TicketBook.line_fits_cloud(_content, _line("allotments_soak"), "s"), "an S cloud cannot soak the plot")
	var need_l: Array[String] = []
	for line: TicketLineDef in _content.tickets.lines:
		if _size_rank(line.min_cloud) > _size_rank("m"):
			need_l.append(line.id)
	assert_eq(", ".join(need_l), "school_snow")
	var rng: RandomNumberGenerator = _rng(BASE_SEED)
	var seen_one: int = 0
	for _board_index: int in 200:
		var board: Array[TicketBook.Ticket] = []
		for _slot: int in rules_one.tickets:
			var ticket: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, _all_permits(), 1, board)
			if ticket == null:
				break
			if ticket.line_id == "school_snow":
				seen_one += 1
			if _size_rank(_line(ticket.line_id).min_cloud) > _size_rank(rules_one.largest_cloud):
				seen_one += 1000
			board.append(ticket)
	assert_eq(seen_one, 0, "a one-player team never draws the L line")
	var seen_two: int = 0
	for _board_index: int in 200:
		var board: Array[TicketBook.Ticket] = []
		for _slot: int in rules_two.tickets:
			var ticket: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, _all_permits(), 2, board)
			if ticket == null:
				break
			if ticket.line_id == "school_snow":
				seen_two += 1
			board.append(ticket)
	assert_gt(seen_two, 0, "a two-player team can draw school_snow")
	print("largest cloud: 1-player m draws school_snow %d times, 2-player l draws it %d times in 200 shifts; lines needing L: %s" % [seen_one, seen_two, ", ".join(need_l)])


func test_make_ticket_with_a_null_generator_returns_null_like_draw_ticket() -> void:
	var line: TicketLineDef = _line_with_template("strike")
	assert_not_null(line)
	var permits: Array[String] = _all_permits()
	var board: Array[TicketBook.Ticket] = []
	var drawn: TicketBook.Ticket = TicketBook.draw_ticket(null, _content, permits, 1, board)
	var made: TicketBook.Ticket = TicketBook.make_ticket(null, _content, line, 1)
	assert_null(drawn, "draw_ticket with a null generator draws nothing")
	assert_null(made, "make_ticket with a null generator builds nothing")
	print("null generator: draw_ticket -> %s, make_ticket -> %s" % [str(drawn), str(made)])


func test_draw_takes_each_written_line_at_most_once_in_a_shift() -> void:
	var all_permits: Array[String] = _all_permits()
	var board: Array[TicketBook.Ticket] = []
	var rng: RandomNumberGenerator = _rng(BASE_SEED)
	for _attempt: int in 20:
		var ticket: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, all_permits, 4, board)
		if ticket == null:
			break
		for other: TicketBook.Ticket in board:
			assert_ne(other.line_id, ticket.line_id, "a line is never drawn twice")
		board.append(ticket)
	assert_eq(board.size(), _content.tickets.lines.size(), "every written line can sit on one board")
	var exhausted: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, all_permits, 4, board)
	assert_null(exhausted, "no written line is left to draw")
	print("uniqueness: 4 players all permits drew %d distinct written lines then null" % board.size())


func test_same_seed_gives_the_same_tickets_and_another_seed_can_differ() -> void:
	var permits: Array[String] = _all_permits()
	var first: Array[String] = _shift_line_ids(BASE_SEED, permits, 3)
	var second: Array[String] = _shift_line_ids(BASE_SEED, permits, 3)
	assert_eq(first.size(), _content.tickets.rules_for(3).tickets)
	assert_eq(", ".join(first), ", ".join(second), "same seed, same inputs, same tickets")
	var different: int = 0
	for offset: int in 20:
		var other: Array[String] = _shift_line_ids(BASE_SEED + 1 + offset, permits, 3)
		if ", ".join(other) != ", ".join(first):
			different += 1
	assert_gt(different, 0, "some other seeds give different tickets")
	assert_eq(_shift_line_ids(BASE_SEED, _starting_permits(), 1), _shift_line_ids(BASE_SEED, _starting_permits(), 1))
	print("determinism: seed %d 3 players -> %s; same seed again identical; %d of 20 other seeds differ" % [BASE_SEED, ", ".join(first), different])


func test_unfiltered_lines_would_break_each_property_for_the_starting_permits() -> void:
	var starting: Array[String] = _starting_permits()
	var rules: TicketDefs.PlayerRules = _content.tickets.rules_for(1)
	var lines: Array[TicketLineDef] = _content.tickets.lines
	var unlicensed_ids: Array[String] = []
	for line: TicketLineDef in lines:
		if line.template_id == "":
			continue
		if not _licensed_independent(_content.tickets.template(line.template_id), starting):
			unlicensed_ids.append(line.id)
	assert_eq(unlicensed_ids.size(), 5, "five written template lines need an unlicensed element")
	var oversize_ids: Array[String] = []
	for line: TicketLineDef in lines:
		if _size_rank(line.min_cloud) > _size_rank(rules.largest_cloud):
			oversize_ids.append(line.id)
	assert_eq(", ".join(oversize_ids), "school_snow", "one written line needs more than a one-player team's M cloud")
	var rng: RandomNumberGenerator = _rng(BASE_SEED)
	var unlicensed_drawn: int = 0
	var oversize_drawn: int = 0
	var contradicting_drawn: int = 0
	for _board_index: int in 500:
		var board: Array[TicketBook.Ticket] = []
		for _slot: int in rules.tickets:
			var line: TicketLineDef = lines[rng.randi_range(0, lines.size() - 1)]
			var ticket: TicketBook.Ticket = TicketBook.make_ticket(rng, _content, line, 1)
			if line.template_id != "" and not _licensed_independent(_content.tickets.template(line.template_id), starting):
				unlicensed_drawn += 1
			if _size_rank(line.min_cloud) > _size_rank(rules.largest_cloud):
				oversize_drawn += 1
			for other: TicketBook.Ticket in board:
				if TicketBook.contradicts(other, ticket):
					contradicting_drawn += 1
			board.append(ticket)
	assert_gt(unlicensed_drawn, 0, "unfiltered draws pick unlicensed lines")
	assert_gt(oversize_drawn, 0, "unfiltered draws pick the L line for one player")
	var planted_result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(planted_result.errors.size(), 0)
	var planted: Content = planted_result.content
	_plant_line(planted, "laundry_soak", "laundry", "soak", "m", "ticket.allotments_soak")
	_plant_line(planted, "pond_dry", "pond", "dry", "m", "ticket.laundry_dry")
	_plant_line(planted, "laundry_snow", "laundry", "snow", "m", "ticket.school_snow")
	var planted_lines: Array[TicketLineDef] = planted.tickets.lines
	var planted_rng: RandomNumberGenerator = _rng(BASE_SEED)
	var planted_drawn: int = 0
	var by_pair: Dictionary[String, int] = {}
	for _board_index: int in 1000:
		var board: Array[TicketBook.Ticket] = []
		for _slot: int in rules.tickets:
			var line: TicketLineDef = planted_lines[planted_rng.randi_range(0, planted_lines.size() - 1)]
			var ticket: TicketBook.Ticket = TicketBook.make_ticket(planted_rng, planted, line, 1)
			for other: TicketBook.Ticket in board:
				if TicketBook.contradicts(other, ticket):
					planted_drawn += 1
					var key: String = _pair_key(other, ticket)
					by_pair[key] = by_pair.get(key, 0) + 1
			board.append(ticket)
	var expected_pairs: Array[String] = ["laundry_dry+laundry_snow", "laundry_dry+laundry_soak", "laundry_keep_dry+laundry_snow", "laundry_keep_dry+laundry_soak", "pond_dry+pond_freeze"]
	assert_gt(planted_drawn, 0, "unfiltered draws contradict at the Laundry and Pond once planted lines are there")
	var planted_keys: Array[String] = []
	for key: String in by_pair.keys():
		planted_keys.append(key)
	planted_keys.sort()
	assert_eq(", ".join(planted_keys), ", ".join(expected_pairs), "the unfiltered planted draw hits exactly the five planted pairs")
	var counts: Array[String] = []
	for key: String in expected_pairs:
		assert_gt(by_pair.get(key, 0), 0, "planted pair %s drawn" % key)
		counts.append("%s %d" % [key, by_pair.get(key, 0)])
	print("honesty: starting permits, unfiltered lines -> %d unlicensed lines (drawn %d of 1500), %d oversize line (drawn %d), %d contradicting real pairs; planted laundry_soak, pond_dry, laundry_snow -> unfiltered draw contradicts %d times: %s" % [unlicensed_ids.size(), unlicensed_drawn, oversize_ids.size(), oversize_drawn, contradicting_drawn, planted_drawn, ", ".join(counts)])


# --- 10,000 tickets --------------------------------------------------------

func test_ten_thousand_tickets_keep_the_three_properties() -> void:
	var starting: Array[String] = _starting_permits()
	var middle: Array[String] = _starting_permits()
	middle.append("sun")
	middle.append("frost")
	var all_permits: Array[String] = _all_permits()
	var total: int = 10000
	var configs: int = 12
	var per_config: int = total / configs
	var extra: int = total - per_config * configs
	var drawn: int = 0
	var unlicensed: int = 0
	var contradicting: int = 0
	var oversize: int = 0
	var duplicates: int = 0
	var config_index: int = 0
	for player_count: int in range(1, 5):
		var rules: TicketDefs.PlayerRules = _content.tickets.rules_for(player_count)
		for set_index: int in 3:
			var permits: Array[String] = starting
			if set_index == 1:
				permits = middle
			elif set_index == 2:
				permits = all_permits
			var want: int = per_config + (1 if config_index < extra else 0)
			var rng: RandomNumberGenerator = _rng(BASE_SEED + config_index)
			var board: Array[TicketBook.Ticket] = []
			var got: int = 0
			while got < want:
				if board.size() >= rules.tickets:
					board.clear()
				var ticket: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, permits, player_count, board)
				if ticket == null:
					if board.is_empty():
						break
					board.clear()
					continue
				var line: TicketLineDef = _line(ticket.line_id)
				if line == null:
					oversize += 1
				else:
					if _size_rank(line.min_cloud) > _size_rank(rules.largest_cloud):
						oversize += 1
					if line.address_id != ticket.address_id or line.template_id != ticket.template_id:
						unlicensed += 1
				if ticket.template_id != "":
					var template: TicketTemplateDef = _content.tickets.template(ticket.template_id)
					if template == null or not _licensed_independent(template, permits):
						unlicensed += 1
				for other: TicketBook.Ticket in board:
					if other.line_id == ticket.line_id:
						duplicates += 1
					if TicketBook.contradicts(other, ticket):
						contradicting += 1
				board.append(ticket)
				got += 1
				drawn += 1
			assert_eq(got, want, "player %d permit set %d drew %d of %d" % [player_count, set_index, got, want])
			config_index += 1
	assert_eq(drawn, total)
	assert_eq(unlicensed, 0, "no ticket needs an unlicensed element")
	assert_eq(contradicting, 0, "no ticket contradicts another at the same address")
	assert_eq(oversize, 0, "no ticket needs a bigger cloud than the team's largest")
	assert_eq(duplicates, 0, "no written line is drawn twice in one shift")
	print("tickets 10,000: players 1-4 x 3 permit sets (starting, +sun+frost, all) -> drawn %d; unlicensed %d, contradictions %d, beyond largest cloud %d, repeated line %d" % [drawn, unlicensed, contradicting, oversize, duplicates])


# --- loader validation -----------------------------------------------------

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


func test_loader_names_an_unknown_element_in_needs_and_an_unknown_min_cloud() -> void:
	_remove_tree(SCRATCH)
	var source: String = ProjectSettings.globalize_path("res://content")
	var target: String = ProjectSettings.globalize_path(SCRATCH)
	assert_eq(DirAccess.make_dir_recursive_absolute(target.path_join("strings")), OK)
	for file_name: String in ["weather.json", "blends.json", "tickets.json", "addresses.json", "upgrades.json", "permits.json", "wearables.json", "tuning.json"]:
		assert_eq(DirAccess.copy_absolute(source.path_join(file_name), target.path_join(file_name)), OK, "copied %s" % file_name)
	assert_eq(DirAccess.copy_absolute(source.path_join("strings/en.csv"), target.path_join("strings/en.csv")), OK, "copied strings")
	var text: String = FileAccess.get_file_as_string("res://content/tickets.json")
	var old_needs: String = "[\"drizzle\"]]"
	assert_true(text.contains(old_needs))
	text = text.replace("[\"drizzle\"]]", "[\"storm\"]]")
	var old_min: String = "\"min_cloud\": \"s\""
	var at: int = text.find(old_min)
	assert_true(at >= 0)
	text = text.substr(0, at) + "\"min_cloud\": \"xl\"" + text.substr(at + old_min.length())
	_write_text(SCRATCH.path_join("tickets.json"), text)
	var result: ContentLoadResult = ContentLoader.load_all(SCRATCH)
	var ticket_errors: int = 0
	var found_element: bool = false
	var found_size: bool = false
	for error: ContentError in result.errors:
		if not error.file.ends_with("tickets.json"):
			continue
		ticket_errors += 1
		if error.entry == "soak" and error.field == "needs[0][0]" and error.message.contains("unknown element id 'storm'"):
			found_element = true
		if error.entry == "windmill_wind" and error.field == "min_cloud" and error.message.contains("unknown cloud size 'xl'"):
			found_size = true
	assert_true(found_element, "unknown element in needs: %s" % [result.messages()])
	assert_true(found_size, "unknown min_cloud: %s" % [result.messages()])
	assert_eq(ticket_errors, 2, "exactly the two planted mistakes: %s" % [result.messages()])
	print("loader: planted needs storm and min_cloud xl -> %d tickets.json errors: %s" % [ticket_errors, str(result.messages())])
	_remove_tree(SCRATCH)

# --- P2.8a: only_addresses (ruling 2) ---------------------------------------

func test_only_addresses_empty_keeps_every_address() -> void:
	var permits: Array[String] = _all_permits()
	var plain_board: Array[TicketBook.Ticket] = []
	var empty_list: Array[String] = []
	var empty_board: Array[TicketBook.Ticket] = []
	var plain_rng: RandomNumberGenerator = _rng(BASE_SEED)
	var empty_rng: RandomNumberGenerator = _rng(BASE_SEED)
	for _slot: int in 20:
		var plain: TicketBook.Ticket = TicketBook.draw_ticket(plain_rng, _content, permits, 4, plain_board)
		var with_empty: TicketBook.Ticket = TicketBook.draw_ticket(empty_rng, _content, permits, 4, empty_board, empty_list)
		if plain == null:
			assert_null(with_empty, "both run out at the same draw")
			break
		assert_not_null(with_empty, "an empty only_addresses still draws")
		if with_empty == null:
			break
		assert_eq(with_empty.line_id, plain.line_id, "draw %d line id" % plain_board.size())
		assert_eq(with_empty.strikes_required, plain.strikes_required, "draw %d strikes" % plain_board.size())
		assert_eq(with_empty.stray_size, plain.stray_size, "draw %d stray size" % plain_board.size())
		plain_board.append(plain)
		empty_board.append(with_empty)
	assert_eq(empty_board.size(), _content.tickets.lines.size(), "an empty list draws every written line with all permits")
	print("only_addresses: an empty list drew the same %d tickets as the 5-argument call from the same seed" % empty_board.size())


func test_only_addresses_restricts_the_draw() -> void:
	var starting: Array[String] = _starting_permits()
	var windmill_only: Array[String] = ["windmill"]
	var rng: RandomNumberGenerator = _rng(BASE_SEED)
	var board: Array[TicketBook.Ticket] = []
	var first: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, _all_permits(), 1, board, windmill_only)
	assert_not_null(first, "a windmill ticket is drawn")
	if first != null:
		assert_eq(first.line_id, "windmill_wind", "only windmill_wind is at the windmill")
		board.append(first)
	assert_null(TicketBook.draw_ticket(rng, _content, _all_permits(), 1, board, windmill_only), "no second windmill line is drawn")
	# the two slice addresses the first shift can serve: allotments and laundry
	var two: Array[String] = ["allotments", "laundry"]
	var got: Array[String] = []
	var board2: Array[TicketBook.Ticket] = []
	for _slot: int in 10:
		var ticket: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, starting, 1, board2, two)
		if ticket == null:
			break
		assert_true(two.has(ticket.address_id), "%s is at an allowed address" % ticket.line_id)
		board2.append(ticket)
		got.append(ticket.line_id)
	got.sort()
	assert_eq(", ".join(got), "allotments_soak, laundry_dry, laundry_keep_dry", "starting permits draw only the three licensed lines at those addresses")
	# an address with no written line draws nothing
	var depot_only: Array[String] = ["depot"]
	var no_board: Array[TicketBook.Ticket] = []
	assert_null(TicketBook.draw_ticket(rng, _content, _all_permits(), 1, no_board, depot_only), "no line is at the depot")
	assert_null(TicketBook.draw_ticket(rng, _content, _all_permits(), 1, no_board, ["no_such_address"]), "an unknown address draws nothing")
	# the filter does not let an unlicensed or oversized line through
	assert_null(TicketBook.draw_ticket(rng, _content, starting, 1, no_board, ["school"]), "school_snow is unlicensed and needs L")
	var green: Array[String] = ["green"]
	var green_line: TicketBook.Ticket = TicketBook.draw_ticket(rng, _content, starting, 1, no_board, green)
	assert_not_null(green_line, "a starting company can draw a live delivery at the green")
	if green_line != null:
		assert_eq(green_line.line_id, "green_live_delivery", "the only licensed green line is green_live_delivery")
	print("only_addresses: windmill -> windmill_wind then null; allotments+laundry -> %s; depot -> null; school with starting permits -> null; green -> green_live_delivery" % [", ".join(got)])

