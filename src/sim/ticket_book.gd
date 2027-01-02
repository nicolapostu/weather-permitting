class_name TicketBook
extends RefCounted
## P1.6: tickets (DESIGN 7). Turns the written lines in content/tickets.json
## into tickets, keeps the conditions that ride on them and scores each one
## from the ground under its plot and the events at its address. Pure sim: no
## nodes, no clock and no global randomness; the caller passes a seeded
## generator to draw and the shift time to score.
##
## Drawing never picks a line whose template needs an element the company has
## no permit for (Collection needs none), a line that needs a bigger cloud
## than the team's largest, or a line that contradicts a ticket already on the
## board at the same address. A written line is drawn at most once in a shift.
##
## Keeps are a state, not a transition: a keep holds only while its plot
## satisfies it at every step the ticket is on the board, the first included.
##
## Goal thresholds come from ARCHITECTURE 4: a cell is Wet for a Soak ticket at
## wet >= soaked_wet (the Soaked (tickets) row, not any dampness), Ice at
## wet >= ice_wet and temp <= ice_temp, Snow at snow >= snow_cover, and Dry at
## wet < dry_wet_below and snow < dry_snow_below (the Dry (tickets) row, not
## merely "not a puddle"). Fog coverage is the share of plot cells inside a
## fog patch.
##
## Quality runs from 0 to 1. A share goal with hold_s 0 is done the step its
## share is reached and its quality is share / required until then. A held goal
## (share or event) is done once it has been met continuously for hold_s; while
## open its quality is held_s / hold_s. Strike is strikes_hit / strikes_asked.
## Live delivery and Collection are all or nothing. A stand-alone keep ticket
## is done while its keep holds. An open ticket at the closing bell is scored
## as it stands: close() seals a keep ticket that held and leaves the others.
## A closed ticket ignores every later step.

const CALM_BAND_ID: String = "calm"
const SHARE_EPSILON: float = 0.000001
const HOLD_EPSILON: float = 0.000001


## What the caller knows about one ticket's plot this step that the ticket
## cannot see for itself. Small and typed.
class PlotInput:
	extends RefCounted

	## The plot's cells, 1 m GroundGrid cell indices.
	var cells: PackedInt32Array = PackedInt32Array()
	## Steady wind is on the plot this step (Wind).
	var wind: bool = false
	## A rainbow stands over the plot this step (Rainbow).
	var rainbow: bool = false
	## Lightning strikes on the rod at this address this step (Strike, no lightning).
	var strikes: int = 0
	## Fog patches present this step (Fog in). A plot cell is covered when its
	## centre lies within radius_m of a patch whose density is above 0.
	var fog_patches: Array[Reactions.FogPatch] = []
	## A cloud delivered to this address this step, or null (Live delivery).
	var live_cloud: CloudModel = null
	## A stray cloud was brought back to the depot this step (Collection).
	var stray_collected: bool = false
	## Distance in metres from the address to the nearest shouting player this
	## step, negative when nobody is shouting (keep quiet). The keep breaks at
	## or inside mood.shout_in_m.
	var shout_distance_m: float = -1.0


## One keep condition that broke: which keep, at which address, when, and the
## neighbour whose ticket pays for it (DESIGN 7: half that neighbour's ticket,
## or a fine if they had none). The neighbour is the address just uphill in
## content/addresses.json hill order, or "" at the top of the hill.
class BrokenKeep:
	extends RefCounted

	var keep_id: String = ""
	var address_id: String = ""
	var neighbour_address_id: String = ""
	var time_s: float = 0.0


## One ticket on the board: the written line it came from, what it wants,
## what it avoids, and how it is scoring.
class Ticket:
	extends RefCounted

	var line_id: String = ""
	var address_id: String = ""
	## Template id and goal (wet, dry, ice, ...); empty for a keep-only ticket.
	var template_id: String = ""
	var goal: String = ""
	## Keep conditions on this ticket. A line carries a template or a keep,
	## never both (the loader keeps that rule): a keep that rides on a template
	## ticket protects the downhill neighbour's plot (DESIGN 7: "mind Mrs
	## Pell"), so allowing one needs the keep's own address and its own plot
	## input first.
	var keeps: Array[String] = []
	var text_key: String = ""

	## Template numbers copied when the ticket was drawn.
	var share: float = 0.0
	var hold_s: float = 0.0
	## Strike tickets: how many hits on the rod this ticket asks for.
	var strikes_required: int = 0
	## Collection tickets: the stray size for this team (solo or co-op).
	var stray_size: String = ""

	## What P1.7 needs: done or not, quality 0 to 1, shift time it finished,
	## hits so far, and the keeps that broke.
	var done: bool = false
	var quality: float = 0.0
	var finished_at_s: float = -1.0
	var strikes_done: int = 0
	var broken_keeps: Array[BrokenKeep] = []

	## Time the current held goal has been met since.
	var _holding: bool = false
	var _held_since_s: float = 0.0
	## Set by close(): a sealed ticket ignores every later step.
	var _closed: bool = false


var _content: Content = null


func _init(p_content: Content) -> void:
	assert(p_content != null, "TicketBook needs Content")
	_content = p_content


## Draws one ticket from the written lines, or null when no line can be drawn.
## The same generator state (seed), content, permits, player count and board
## always give the same ticket. A line already on the board is never drawn
## again in the same shift. A non-empty only_addresses keeps the draw to lines
## at those addresses; an empty list allows every address (P2.8a ruling 2).
static func draw_ticket(rng: RandomNumberGenerator, content: Content, owned_permits: Array[String], player_count: int, board: Array[Ticket], only_addresses: Array[String] = []) -> Ticket:
	if rng == null or content == null or content.tickets == null:
		return null
	var rules: TicketDefs.PlayerRules = content.tickets.rules_for(player_count)
	if rules == null:
		return null
	var taken: Dictionary[String, bool] = {}
	for ticket: Ticket in board:
		taken[ticket.line_id] = true
	var candidates: Array[TicketLineDef] = []
	for line: TicketLineDef in content.tickets.lines:
		if taken.has(line.id):
			continue
		if not only_addresses.is_empty() and not only_addresses.has(line.address_id):
			continue
		if not line_licensed(content, line, owned_permits):
			continue
		if not line_fits_cloud(content, line, rules.largest_cloud):
			continue
		if line_contradicts_board(content, line, board):
			continue
		candidates.append(line)
	if candidates.is_empty():
		return null
	var pick: int = rng.randi_range(0, candidates.size() - 1)
	return make_ticket(rng, content, candidates[pick], player_count)


## Builds the ticket for one written line. Strike tickets draw their count of
## hits from the generator; Collection tickets take the stray size for the team.
static func make_ticket(rng: RandomNumberGenerator, content: Content, line: TicketLineDef, player_count: int) -> Ticket:
	if rng == null:
		return null
	var ticket: Ticket = Ticket.new()
	ticket.line_id = line.id
	ticket.address_id = line.address_id
	ticket.text_key = line.text_key
	ticket.template_id = line.template_id
	if line.keep_id != "":
		ticket.keeps.append(line.keep_id)
	if line.template_id == "" or content == null or content.tickets == null:
		return ticket
	var template: TicketTemplateDef = content.tickets.template(line.template_id)
	if template == null:
		return ticket
	ticket.goal = template.goal
	ticket.share = template.share
	ticket.hold_s = template.hold_s
	if template.goal == "strike":
		ticket.strikes_required = rng.randi_range(template.strikes_min, template.strikes_max)
	elif template.goal == "collection":
		ticket.stray_size = template.stray_solo if player_count == 1 else template.stray_coop
	return ticket


## Whether a written line has the elements it needs: a keep line needs no
## element, so it is always licensed; a template line needs one alternative in
## its needs whose elements are all licensed. The line's min_cloud is checked
## separately by line_fits_cloud, for keep lines too.
static func line_licensed(content: Content, line: TicketLineDef, owned_permits: Array[String]) -> bool:
	if line.template_id == "":
		return true
	if content == null or content.tickets == null:
		return false
	var template: TicketTemplateDef = content.tickets.template(line.template_id)
	if template == null:
		return false
	return template_licensed(content, template, owned_permits)


## Whether the company owns a permit for an element, by permit element id.
static func element_licensed(content: Content, element_id: String, owned_permits: Array[String]) -> bool:
	if content == null:
		return false
	for permit: PermitDef in content.permits:
		if permit.element_id == element_id and owned_permits.has(permit.id):
			return true
	return false


## Whether any alternative in the template's needs is fully licensed. An empty
## needs list (Collection) needs no element and is always licensed.
static func template_licensed(content: Content, template: TicketTemplateDef, owned_permits: Array[String]) -> bool:
	if template == null or template.needs.is_empty():
		return true
	for alternative: PackedStringArray in template.needs:
		var all_owned: bool = true
		for element_id: String in alternative:
			if not element_licensed(content, element_id, owned_permits):
				all_owned = false
				break
		if all_owned:
			return true
	return false


## A cloud size's rank in tuning.cloud_sizes order (s, then m, then l), or -1.
static func size_rank(content: Content, size_id: String) -> int:
	if content == null or content.tuning == null:
		return -1
	for index: int in content.tuning.cloud_sizes.size():
		if content.tuning.cloud_sizes[index].id == size_id:
			return index
	return -1


## Whether a written line's smallest workable cloud fits the team's largest.
## Applied to every written line, keep lines included.
static func line_fits_cloud(content: Content, line: TicketLineDef, largest_cloud: String) -> bool:
	var need: int = size_rank(content, line.min_cloud)
	var have: int = size_rank(content, largest_cloud)
	return need >= 0 and have >= 0 and need <= have


## Whether a written line contradicts a ticket already on the board at the
## same address.
static func line_contradicts_board(content: Content, line: TicketLineDef, board: Array[Ticket]) -> bool:
	var line_goal: String = ""
	if line.template_id != "" and content != null and content.tickets != null:
		var template: TicketTemplateDef = content.tickets.template(line.template_id)
		if template != null:
			line_goal = template.goal
	var line_keeps: Array[String] = []
	if line.keep_id != "":
		line_keeps.append(line.keep_id)
	for ticket: Ticket in board:
		if ticket.address_id != line.address_id:
			continue
		if _conflict(line_goal, line_keeps, ticket.goal, ticket.keeps):
			return true
	return false


## Whether two tickets contradict each other at the same address (DESIGN 7).
## The one definition, used by the draw and by the tests: one ticket's goal
## necessarily breaks the other's keep, or the two goals cannot both stand on
## one plot at the same moment.
static func contradicts(first: Ticket, second: Ticket) -> bool:
	if first == null or second == null:
		return false
	if first.address_id != second.address_id:
		return false
	return _conflict(first.goal, first.keeps, second.goal, second.keeps)


## Goals that cannot both stand on one plot at the same moment: Dry against
## Wet, Ice or Snow (a cell cannot be Dry and any of the three, and 0.9 + 0.7
## exceeds one plot). Wet with Ice or Snow and Ice with Snow can stand
## together by the scoring predicates, and non-ground goals never oppose one
## another.
static func wants_conflict(first: String, second: String) -> bool:
	if first == second:
		return false
	if first == "dry":
		return second == "wet" or second == "ice" or second == "snow"
	if second == "dry":
		return first == "wet" or first == "ice" or first == "snow"
	return false


## What one keep condition avoids on the plot; a goal in this list necessarily
## breaks the keep: keep_dry is broken by wet, ice and snow (each takes a cell
## out of the Dry (tickets) state); no_frost by ice and snow; no_lightning by
## strike; keep_quiet by no goal.
static func avoided_by(keep_id: String) -> Array[String]:
	var out: Array[String] = []
	match keep_id:
		"keep_dry":
			out.append("wet")
			out.append("ice")
			out.append("snow")
		"no_frost":
			out.append("ice")
			out.append("snow")
		"no_lightning":
			out.append("strike")
		"keep_quiet":
			out.append("shout")
	return out


static func _conflict(goal_a: String, keeps_a: Array[String], goal_b: String, keeps_b: Array[String]) -> bool:
	if goal_a != "":
		for keep_id: String in keeps_b:
			if avoided_by(keep_id).has(goal_a):
				return true
	if goal_b != "":
		for keep_id: String in keeps_a:
			if avoided_by(keep_id).has(goal_b):
				return true
	return wants_conflict(goal_a, goal_b)


## Scores one step of a ticket from the ground under the plot (grid and
## input.cells) and the events at its address (input), at shift time time_s.
func step(ticket: Ticket, grid: GroundGrid, input: PlotInput, time_s: float) -> void:
	if ticket == null or input == null or ticket._closed or not is_finite(time_s):
		return
	_step_keeps(ticket, grid, input, time_s)
	if ticket.template_id == "":
		ticket.done = ticket.broken_keeps.is_empty()
		ticket.quality = 1.0 if ticket.done else 0.0
		return
	if ticket.done:
		return
	match ticket.goal:
		"wet":
			_step_share(ticket, time_s, _count_goal("wet", grid, input.cells), _valid_cells(input.cells))
		"dry":
			_step_share(ticket, time_s, _count_goal("dry", grid, input.cells), _valid_cells(input.cells))
		"ice":
			_step_share(ticket, time_s, _count_goal("ice", grid, input.cells), _valid_cells(input.cells))
		"snow":
			_step_share(ticket, time_s, _count_goal("snow", grid, input.cells), _valid_cells(input.cells))
		"fog":
			_step_share(ticket, time_s, _count_fog(input), _valid_cells(input.cells))
		"wind":
			_step_held(ticket, input.wind, time_s)
		"rainbow":
			_step_held(ticket, input.rainbow, time_s)
		"strike":
			_step_strike(ticket, input, time_s)
		"live":
			_step_live(ticket, input, time_s)
		"collection":
			_step_collection(ticket, input, time_s)
		_:
			pass


## The closing bell: an open ticket is scored as it stands. A stand-alone keep
## ticket that kept every condition finishes now at time_s. The ticket is
## sealed: later steps leave it unchanged. A time that is not finite closes
## nothing, as a step with such a time changes nothing.
func close(ticket: Ticket, time_s: float) -> void:
	if ticket == null or not is_finite(time_s):
		return
	if ticket.template_id == "":
		if ticket.broken_keeps.is_empty():
			ticket.done = true
			ticket.quality = 1.0
			if ticket.finished_at_s < 0.0:
				ticket.finished_at_s = time_s
		else:
			ticket.done = false
			ticket.quality = 0.0
	ticket._closed = true


## The address just uphill of address_id in hill order, or "" at the top of
## the hill. A broken keep costs half this neighbour's ticket, or a fine if
## they had none (DESIGN 7).
func uphill_neighbour(address_id: String) -> String:
	for index: int in _content.addresses.size():
		if _content.addresses[index].id == address_id:
			if index == 0:
				return ""
			return _content.addresses[index - 1].id
	return ""


func _step_share(ticket: Ticket, time_s: float, met: int, total: int) -> void:
	var share_now: float = 0.0
	if total > 0:
		share_now = float(met) / float(total)
	var reached: bool = ticket.share > 0.0 and share_now >= ticket.share - SHARE_EPSILON
	if ticket.hold_s > 0.0:
		_step_held(ticket, reached, time_s)
		return
	if reached:
		_finish(ticket, time_s)
		return
	var ratio: float = 0.0
	if ticket.share > 0.0:
		ratio = clampf(share_now / ticket.share, 0.0, 1.0)
	ticket.quality = ratio


## A held goal: met continuously for hold_s seconds. Dropping below resets the
## hold; while open the quality is the fraction of the hold achieved.
func _step_held(ticket: Ticket, met: bool, time_s: float) -> void:
	if not met:
		ticket._holding = false
		ticket.quality = 0.0
		return
	if not ticket._holding:
		ticket._holding = true
		ticket._held_since_s = time_s
	var held: float = time_s - ticket._held_since_s
	if held < 0.0:
		held = 0.0
	if ticket.hold_s > 0.0 and held >= ticket.hold_s - HOLD_EPSILON:
		_finish(ticket, time_s)
		return
	var ratio: float = 1.0
	if ticket.hold_s > 0.0:
		ratio = clampf(held / ticket.hold_s, 0.0, 1.0)
	ticket.quality = ratio


func _finish(ticket: Ticket, time_s: float) -> void:
	ticket.done = true
	ticket.quality = 1.0
	ticket.finished_at_s = time_s


func _step_strike(ticket: Ticket, input: PlotInput, time_s: float) -> void:
	if input.strikes > 0:
		ticket.strikes_done += input.strikes
	var needed: int = maxi(ticket.strikes_required, 1)
	if ticket.strikes_done >= needed:
		_finish(ticket, time_s)
		return
	ticket.quality = clampf(float(ticket.strikes_done) / float(needed), 0.0, 1.0)


func _step_live(ticket: Ticket, input: PlotInput, time_s: float) -> void:
	if _is_live(input.live_cloud):
		_finish(ticket, time_s)
		return
	ticket.quality = 0.0


## A live delivery is a calm cloud, not going off, with its full rain still in
## it: volume has not dropped below the size's rain_s.
func _is_live(cloud: CloudModel) -> bool:
	if cloud == null or cloud.is_going_off():
		return false
	var band: MoodBandDef = cloud.band()
	if band == null or band.id != CALM_BAND_ID:
		return false
	var size: TuningDef.CloudSize = _content.tuning.cloud_size(cloud.size_id)
	if size == null:
		return false
	return cloud.volume >= size.rain_s


func _step_collection(ticket: Ticket, input: PlotInput, time_s: float) -> void:
	if input.stray_collected:
		_finish(ticket, time_s)
		return
	ticket.quality = 0.0


func _step_keeps(ticket: Ticket, grid: GroundGrid, input: PlotInput, time_s: float) -> void:
	for keep_id: String in ticket.keeps:
		if _keep_broken(ticket, keep_id):
			continue
		var broke: bool = false
		match keep_id:
			"keep_dry":
				broke = _keep_dry_broke(grid, input.cells)
			"no_frost":
				broke = _no_frost_broke(grid, input.cells)
			"no_lightning":
				broke = input.strikes > 0
			"keep_quiet":
				broke = input.shout_distance_m >= 0.0 and input.shout_distance_m <= _content.tuning.mood.shout_in_m
			_:
				pass
		if broke:
			var record: BrokenKeep = BrokenKeep.new()
			record.keep_id = keep_id
			record.address_id = ticket.address_id
			record.neighbour_address_id = uphill_neighbour(ticket.address_id)
			record.time_s = time_s
			ticket.broken_keeps.append(record)


func _keep_broken(ticket: Ticket, keep_id: String) -> bool:
	for record: BrokenKeep in ticket.broken_keeps:
		if record.keep_id == keep_id:
			return true
	return false


## keep_dry holds only while every plot cell is Dry (tickets): it breaks at the
## first step at which a cell has wet >= dry_wet_below or snow >= dry_snow_below.
func _keep_dry_broke(grid: GroundGrid, cells: PackedInt32Array) -> bool:
	if grid == null or _content.tuning.ground == null:
		return false
	var ground: TuningDef.Ground = _content.tuning.ground
	for cell: int in cells:
		if not _valid_cell(cell):
			continue
		if not _is_dry(ground, grid, cell):
			return true
	return false


## no_frost holds only while no plot cell is frozen ground: it breaks at the
## first step at which a cell is Ice or Snow.
func _no_frost_broke(grid: GroundGrid, cells: PackedInt32Array) -> bool:
	if grid == null or _content.tuning.ground == null:
		return false
	var ground: TuningDef.Ground = _content.tuning.ground
	for cell: int in cells:
		if not _valid_cell(cell):
			continue
		if _is_ice(ground, grid, cell) or _is_snow(ground, grid, cell):
			return true
	return false


func _count_goal(goal: String, grid: GroundGrid, cells: PackedInt32Array) -> int:
	if grid == null or _content.tuning.ground == null:
		return 0
	var ground: TuningDef.Ground = _content.tuning.ground
	var count: int = 0
	for cell: int in cells:
		if not _valid_cell(cell):
			continue
		var matched: bool = false
		match goal:
			"wet":
				matched = _is_wet(ground, grid, cell)
			"dry":
				matched = _is_dry(ground, grid, cell)
			"ice":
				matched = _is_ice(ground, grid, cell)
			"snow":
				matched = _is_snow(ground, grid, cell)
			_:
				pass
		if matched:
			count += 1
	return count


func _count_fog(input: PlotInput) -> int:
	var count: int = 0
	for cell: int in input.cells:
		if not _valid_cell(cell):
			continue
		var cx: int = cell % GroundGrid.SIZE
		var cy: int = cell / GroundGrid.SIZE
		for patch: Reactions.FogPatch in input.fog_patches:
			if patch == null or patch.density <= 0:
				continue
			if not _valid_cell(patch.cell):
				continue
			var px: int = patch.cell % GroundGrid.SIZE
			var py: int = patch.cell / GroundGrid.SIZE
			var dx: float = float(cx - px)
			var dy: float = float(cy - py)
			if patch.radius_m >= 0.0 and dx * dx + dy * dy <= patch.radius_m * patch.radius_m:
				count += 1
				break
	return count


func _valid_cells(cells: PackedInt32Array) -> int:
	var total: int = 0
	for cell: int in cells:
		if _valid_cell(cell):
			total += 1
	return total


static func _valid_cell(cell: int) -> bool:
	return cell >= 0 and cell < GroundGrid.CELL_COUNT


func _is_wet(ground: TuningDef.Ground, grid: GroundGrid, cell: int) -> bool:
	return grid.wet[cell] >= ground.soaked_wet


func _is_dry(ground: TuningDef.Ground, grid: GroundGrid, cell: int) -> bool:
	return grid.wet[cell] < ground.dry_wet_below and grid.snow[cell] < ground.dry_snow_below


func _is_ice(ground: TuningDef.Ground, grid: GroundGrid, cell: int) -> bool:
	return grid.wet[cell] >= ground.ice_wet and grid.temp[cell] <= ground.ice_temp


func _is_snow(ground: TuningDef.Ground, grid: GroundGrid, cell: int) -> bool:
	return grid.snow[cell] >= ground.snow_cover
