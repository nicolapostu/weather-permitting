class_name ShiftModel
extends RefCounted
## P1.7: the shift (DESIGN 3, 6, 7, 8, 11). Phases, clock, closing bell, ticket
## arrivals at 3:00 and 6:00, pay, tips, fines, results, and the log of what
## went wrong that the Mizzling Echo is built from.
##
## Pure sim: no nodes, no engine clock and no global randomness. The caller
## passes a seeded generator at construction (it draws every ticket), the
## shift time step by step, and one TicketBook.PlotInput per address each
## step. TicketBook owns scoring a ticket; this class owns the shift around it.
##
## How the rulings in PLAN P1.7 are kept here:
## - Batches: the board batch is drawn at construction; the two arrival batches
##   (ticket_arrivals_s) are drawn at the first step at or after their time and
##   carry the scheduled time, not the step time. Sizes go to the earliest
##   batches: ceil(n / 3), then ceil(rest / 2), then the rest.
## - Pay per ticket (ruling 5): base = pay.base + pay.per_permit_beyond *
##   max(0, owned_permits - pay.free_permits); a finished ticket pays
##   roundi(base * quality * multiplier); an open ticket at the bell pays the
##   same with the quality it stands at; an open ticket at an early end pays
##   0; an unbroken keep-only ticket counts as finished.
## - Tips (ruling 6): roundi(pay * max_tip_share * speed * manners * rainbow),
##   rainbow being rainbow_tip_multiplier at the finishing step. An open
##   ticket has speed 0 and so no tip.
## - Fines (ruling 7): broken keeps in time order (ties by board order). The
##   neighbour is uphill_neighbour(address); the first ticket in board order
##   at that address with pay left is docked min(left, roundi(pay * share));
##   otherwise the fine is pay.broken_keep_fine. Ticket lines keep the pay of
##   ruling 5 and fines are lines of their own, so total = pay + tips - fines.
## - Overhead (ruling 8) is roundi((pay + tips) * overhead_share): shown and
##   never deducted.
## - The Echo (ruling 10) is every broken keep (its dock or fine), every
##   cloud_went_off report (the tips lost because of it, computed once the
##   shift has paid out) and every open ticket at the end
##   (roundi(base * multiplier * (1 - quality))), in time order. The worst
##   moment is the largest cost, earliest on a tie.
## - Events (ruling 4) are queued and drained with take_events().

enum Phase { BOARD, SHIFT, RESULTS }

const REASON_FINE: String = "fine.reason.keep_broken"
const LOG_KEEP_BROKEN: String = "echo.log.keep_broken"
const LOG_CLOUD_WENT_OFF: String = "echo.log.cloud_went_off"
const LOG_TICKET_UNFINISHED: String = "echo.log.ticket_unfinished"
const HEADLINE_KEEP_BROKEN: String = "echo.headline.keep_broken"
const HEADLINE_CLOUD_WENT_OFF: String = "echo.headline.cloud_went_off"
const HEADLINE_TICKET_UNFINISHED: String = "echo.headline.ticket_unfinished"
const HEADLINE_ALL_WELL: String = "echo.headline.all_well"
const END_REASON_HOST_LEFT: String = "shift.end_reason.host_left"
const END_REASON_PLAYER_QUIT: String = "shift.end_reason.player_quit"
const END_REASON_ALL_DONE: String = "shift.end_reason.all_done"
const EVENT_STARTED: String = "shift.started"
const EVENT_TICKETS: String = "shift.tickets"
const EVENT_BELL_WARNING: String = "shift.bell_warning"
const EVENT_BELL: String = "shift.bell"
const EVENT_FINISHED: String = "ticket.finished"
const EVENT_KEEP_BROKEN: String = "ticket.keep_broken"
const EVENT_ENDED: String = "shift.ended"
const CAUSE_KEEP: String = "keep"
const CAUSE_CLOUD: String = "cloud"


## One queued event. kind is a shift.* or ticket.* name; address_id and
## line_id say where and for which ticket; amount is an int where one applies
## (tickets drawn, pay at a finish, the shift total at the end).
class ShiftEvent:
	extends RefCounted

	var kind: String = ""
	var time_s: float = 0.0
	var address_id: String = ""
	var line_id: String = ""
	var amount: int = 0


## One result line per ticket on the board.
class TicketLine:
	extends RefCounted

	var line_id: String = ""
	var address_id: String = ""
	var arrived_at_s: float = 0.0
	## Shift time the ticket finished, or -1 while it never finished.
	var finished_at_s: float = -1.0
	var done: bool = false
	var quality: float = 0.0
	## Speed share of the tip: 1 at arrival, 0 at the bell; 0 for an open ticket and for a sealed keep-only ticket.
	var speed: float = 0.0
	## 1, or 0 when a keep broke or a cloud went off at its address first.
	var manners: int = 1
	var under_rainbow: bool = false
	var pay_bob: int = 0
	var tip_bob: int = 0


## One fine line per broken keep: a dock from the uphill neighbour's ticket
## (docked_line_id names it) or the flat fine (docked_line_id is empty).
class FineLine:
	extends RefCounted

	var reason_key: String = ""
	var keep_id: String = ""
	var address_id: String = ""
	var neighbour_address_id: String = ""
	var docked_line_id: String = ""
	var time_s: float = 0.0
	var amount_bob: int = 0


## One entry of the log of what went wrong.
class EchoEntry:
	extends RefCounted

	var kind: String = ""
	var time_s: float = 0.0
	var address_id: String = ""
	var line_id: String = ""
	var cost_bob: int = 0


## Everything the results screen and the Mizzling Echo read.
class Results:
	extends RefCounted

	var lines: Array[TicketLine] = []
	var fines: Array[FineLine] = []
	var pay_total_bob: int = 0
	var tip_total_bob: int = 0
	var fine_total_bob: int = 0
	var overhead_bob: int = 0
	var total_bob: int = 0
	var ended_early: bool = false
	var end_reason_key: String = ""
	var echo: Array[EchoEntry] = []
	var worst_time_s: float = -1.0
	var worst_address_id: String = ""
	var headline_key: String = HEADLINE_ALL_WELL


## One cloud_went_off report, kept until the tips are known at the end.
class CloudReport:
	extends RefCounted

	var time_s: float = 0.0
	var address_id: String = ""
	var seq: int = 0


## One broken keep with the board position it came from (for ordering).
class BreakRecord:
	extends RefCounted

	var record: TicketBook.BrokenKeep = null
	var ticket_index: int = 0
	var keep_index: int = 0
	var seq: int = 0


## One Echo entry before it is sorted and costed.
class EchoDraft:
	extends RefCounted

	var kind: String = ""
	var time_s: float = 0.0
	var address_id: String = ""
	var line_id: String = ""
	var cost_bob: int = 0
	var seq: int = 0


## BOARD is untimed; start() moves to SHIFT; the closing bell or end_early()
## moves to RESULTS.
var phase: Phase = Phase.BOARD
## Shift time in seconds, 0 at start(), clamped to the shift length.
var time_s: float = 0.0
## Every ticket drawn so far, in board order (board batch first, then arrivals).
var tickets: Array[TicketBook.Ticket] = []
var bell_warning_rung: bool = false
## Addresses on the board with a ticket that the caller never asked for in the
## last step (they were stepped with an empty input). Reset each begin_step.
var missing_inputs: int = 0

var _content: Content = null
var _rng: RandomNumberGenerator = null
var _player_count: int = 0
var _owned_permits: Array[String] = []
## P2.8a ruling 2: pinned_lines[i] names the written line for arrival batch i.
## Empty or unknown entries draw at random, as they always did.
var _pinned_lines: Array[String] = []
## P2.8a fix: a non-empty only_addresses keeps random draws (pinned lines are
## exempt) to written lines at those addresses; empty allows every address.
var _only_addresses: Array[String] = []
var _book: TicketBook = null
var _rules: TicketDefs.PlayerRules = null
var _shift: TicketDefs.Shift = null
var _pay: TuningDef.Pay = null
var _multiplier: float = 0.0
var _base_bob: int = 0

var _batch_sizes: Array[int] = []
var _next_arrival: int = 0
## Parallel to tickets: when each ticket arrived, the rainbow at its finishing
## step and the first manners cause (time, kind and cloud report index).
var _arrived_at_s: Array[float] = []
var _rainbow_at_finish: Array[bool] = []
var _cause_time_s: Array[float] = []
var _cause_kind: Array[String] = []
var _cause_cloud: Array[int] = []
var _break_seq: Dictionary[String, int] = {}

var _cloud_reports: Array[CloudReport] = []
var _pending_time_s: float = 0.0
var _pending_inputs: Dictionary[String, TicketBook.PlotInput] = {}
var _events: Array[ShiftEvent] = []
var _seq: int = 0
var _results: Results = null


func _init(content: Content, rng: RandomNumberGenerator, player_count: int, owned_permits: Array[String], pinned_lines: Array[String] = [], only_addresses: Array[String] = []) -> void:
	assert(content != null, "ShiftModel needs Content")
	assert(content.tickets != null, "ShiftModel needs tickets content")
	assert(rng != null, "ShiftModel needs a seeded RandomNumberGenerator")
	_content = content
	_rng = rng
	_player_count = player_count
	_owned_permits = owned_permits.duplicate()
	_pinned_lines = pinned_lines.duplicate()
	_only_addresses = only_addresses.duplicate()
	_book = TicketBook.new(content)
	_rules = content.tickets.rules_for(player_count)
	assert(_rules != null, "no ticket rules for %d players" % player_count)
	_shift = content.tickets.shift
	assert(_shift != null, "tickets.json needs a shift section")
	_pay = content.tuning.pay if content.tuning != null else null
	assert(_pay != null, "tuning.json needs a pay section")
	_multiplier = _rules.pay_multiplier
	_base_bob = _pay.base + _pay.per_permit_beyond * maxi(0, _owned_permits.size() - _pay.free_permits)
	_plan_batches()
	_draw_batch(0, 0.0)


## Moves from the untimed board phase to the shift. Time starts at 0.
func start() -> void:
	assert(phase == Phase.BOARD, "start() only from the board phase")
	if phase != Phase.BOARD:
		return
	phase = Phase.SHIFT
	time_s = 0.0
	missing_inputs = 0
	_push_event(EVENT_STARTED, 0.0, "", "", 0)


## Moves the clock forward to time_s (clamped to the shift length). Draws any
## arrival now due, rings the bell warning at length_s - closing_bell_s and the
## closing bell at length_s. An earlier time is a caller error (assert) and
## moves nothing.
func begin_step(p_time_s: float) -> void:
	assert(phase == Phase.SHIFT, "begin_step needs the shift phase: call start() first")
	assert(p_time_s >= time_s, "the clock cannot go backwards: %.3f is earlier than %.3f" % [p_time_s, time_s])
	if phase != Phase.SHIFT or p_time_s < time_s:
		return
	time_s = minf(p_time_s, _shift.length_s)
	_pending_time_s = time_s
	_pending_inputs.clear()
	missing_inputs = 0
	_draw_due_arrivals()
	var warning_at: float = _shift.length_s - _shift.closing_bell_s
	if not bell_warning_rung and time_s >= warning_at:
		bell_warning_rung = true
		_push_event(EVENT_BELL_WARNING, warning_at, "", "", 0)
	if time_s >= _shift.length_s:
		_finish_shift(false, "")


## The PlotInput for one address this step. Fill it, then call end_step(). An
## address the caller never asks for is stepped with an empty input and is
## counted in missing_inputs.
func input_for(address_id: String) -> TicketBook.PlotInput:
	var input: TicketBook.PlotInput = _pending_inputs.get(address_id)
	if input == null:
		input = TicketBook.PlotInput.new()
		_pending_inputs[address_id] = input
	return input


## Steps every ticket on the board at the clock time and records what changed:
## finished template tickets (with the rainbow at that step) and broken keeps.
## A keep-only ticket raises ticket.finished only when sealed (see
## _finish_shift). Does nothing once the shift is over.
func end_step(grid: GroundGrid) -> void:
	if phase != Phase.SHIFT:
		return
	var step_time: float = _pending_time_s
	var missing_seen: Dictionary[String, bool] = {}
	for index: int in tickets.size():
		var ticket: TicketBook.Ticket = tickets[index]
		var address_id: String = ticket.address_id
		var input: TicketBook.PlotInput = _pending_inputs.get(address_id)
		if input == null:
			if not missing_seen.has(address_id):
				missing_seen[address_id] = true
				missing_inputs += 1
			input = TicketBook.PlotInput.new()
		var was_done: bool = ticket.done
		var breaks_before: int = ticket.broken_keeps.size()
		_book.step(ticket, grid, input, step_time)
		for keep_index: int in range(breaks_before, ticket.broken_keeps.size()):
			var record: TicketBook.BrokenKeep = ticket.broken_keeps[keep_index]
			_break_seq["%d:%d" % [index, keep_index]] = _next_seq()
			_push_event(EVENT_KEEP_BROKEN, record.time_s, record.address_id, ticket.line_id, 0)
			_note_cause(index, record.time_s, CAUSE_KEEP, -1)
		# a stand-alone keep-only ticket is only holding until it is sealed at the
		# bell or an early end: it raises ticket.finished there, never at a step
		if not was_done and ticket.done and ticket.template_id != "":
			_rainbow_at_finish[index] = input.rainbow
			_push_event(EVENT_FINISHED, step_time, address_id, ticket.line_id, roundi(float(_base_bob) * ticket.quality * _multiplier))
	_pending_inputs.clear()


## Reports that a cloud went off at an address at time_s. A ticket at that
## address on the board at that time loses its manners unless an earlier cause
## was already recorded; the Echo entry's cost is the tips lost, settled once
## the shift has paid out. Ignored outside the shift phase, and a time that is
## not finite (NaN or an infinity) does nothing, as a TicketBook step with such
## a time does.
func cloud_went_off(address_id: String, p_time_s: float) -> void:
	if phase != Phase.SHIFT or not is_finite(p_time_s):
		return
	var report: CloudReport = CloudReport.new()
	report.time_s = p_time_s
	report.address_id = address_id
	report.seq = _next_seq()
	var report_index: int = _cloud_reports.size()
	_cloud_reports.append(report)
	for index: int in tickets.size():
		if tickets[index].address_id != address_id:
			continue
		if not _on_board_at(index, p_time_s):
			continue
		_note_cause(index, p_time_s, CAUSE_CLOUD, report_index)


## Whether reason_key is one of the three end reasons the results screen knows.
static func is_end_reason_key(reason_key: String) -> bool:
	return reason_key == END_REASON_HOST_LEFT or reason_key == END_REASON_PLAYER_QUIT or reason_key == END_REASON_ALL_DONE


## Ends the shift from SHIFT at the current time: only finished tickets are
## paid and tipped, and fines and the Echo are worked out the same way as at
## the bell. Refuses anything but the three end-reason keys (host_left,
## player_quit, all_done) that have text in content/strings/en.csv; returns
## false and leaves the shift running.
func end_early(reason_key: String) -> bool:
	if phase != Phase.SHIFT:
		return false
	if not is_end_reason_key(reason_key) or not _content.has_text(reason_key):
		return false
	_finish_shift(true, reason_key)
	return true


## Drains the event queue.
func take_events() -> Array[ShiftEvent]:
	var out: Array[ShiftEvent] = []
	out.assign(_events)
	_events.clear()
	return out


## Only valid in RESULTS.
func results() -> Results:
	assert(phase == Phase.RESULTS, "results() is only valid in the results phase")
	return _results


# --- internals -------------------------------------------------------------

func _next_seq() -> int:
	_seq += 1
	return _seq


## Three batches (the board and one per arrival), dealt as evenly as they go,
## any extra to the earliest: ceil(n / 3), ceil(rest / 2), then the rest.
func _plan_batches() -> void:
	var batches: int = 1 + _shift.ticket_arrivals_s.size()
	var remaining: int = _rules.tickets
	for index: int in batches:
		var left: int = batches - index
		var size: int = ceili(float(remaining) / float(left))
		_batch_sizes.append(size)
		remaining -= size


func _draw_due_arrivals() -> void:
	var arrivals: Array[float] = _shift.ticket_arrivals_s
	while _next_arrival < arrivals.size() and time_s >= arrivals[_next_arrival]:
		var arrived_at: float = arrivals[_next_arrival]
		var drawn: int = _draw_batch(_next_arrival + 1, arrived_at)
		_push_event(EVENT_TICKETS, arrived_at, "", "", drawn)
		_next_arrival += 1


## Draws one batch; a draw that returns null leaves the batch with fewer
## tickets. Returns how many tickets were drawn.
func _draw_batch(batch_index: int, arrived_at: float) -> int:
	var wanted: int = 0
	if batch_index < _batch_sizes.size():
		wanted = _batch_sizes[batch_index]
	var drawn: int = 0
	for _slot: int in wanted:
		var ticket: TicketBook.Ticket = null
		if batch_index < _pinned_lines.size():
			ticket = _pinned_ticket(_pinned_lines[batch_index])
		if ticket == null:
			ticket = TicketBook.draw_ticket(_rng, _content, _owned_permits, _player_count, tickets, _only_addresses)
		if ticket == null:
			break
		tickets.append(ticket)
		_arrived_at_s.append(arrived_at)
		_rainbow_at_finish.append(false)
		_cause_time_s.append(-1.0)
		_cause_kind.append("")
		_cause_cloud.append(-1)
		drawn += 1
	return drawn


## The ticket for one pinned line id, or null when the id is empty or names
## no written line (the batch then draws at random). The model trusts content
## pinned by the caller: a repeated pin is not filtered against the board.
func _pinned_ticket(line_id: String) -> TicketBook.Ticket:
	if line_id == "":
		return null
	for line: TicketLineDef in _content.tickets.lines:
		if line.id == line_id:
			return TicketBook.make_ticket(_rng, _content, line, _player_count)
	return null


func _note_cause(index: int, t: float, kind: String, cloud_index: int) -> void:
	if _cause_time_s[index] < 0.0 or t < _cause_time_s[index]:
		_cause_time_s[index] = t
		_cause_kind[index] = kind
		_cause_cloud[index] = cloud_index


## Whether ticket index was on the board at time t: from its arrival until it
## finished or the end of the shift.
func _on_board_at(index: int, t: float) -> bool:
	if t < _arrived_at_s[index]:
		return false
	var ticket: TicketBook.Ticket = tickets[index]
	if ticket.done and ticket.finished_at_s >= 0.0 and t > ticket.finished_at_s:
		return false
	return true


func _push_event(kind: String, event_time_s: float, address_id: String, line_id: String, amount: int) -> void:
	var event: ShiftEvent = ShiftEvent.new()
	event.kind = kind
	event.time_s = event_time_s
	event.address_id = address_id
	event.line_id = line_id
	event.amount = amount
	_events.append(event)


## Closes the tickets at the end time, builds the results and moves to RESULTS.
## An unbroken keep-only ticket is sealed here and raises its one ticket.finished.
func _finish_shift(ended_early: bool, reason_key: String) -> void:
	var end_time: float = time_s
	for ticket: TicketBook.Ticket in tickets:
		_book.close(ticket, end_time)
		if ticket.template_id == "" and ticket.done:
			_push_event(EVENT_FINISHED, end_time, ticket.address_id, ticket.line_id, roundi(float(_base_bob) * ticket.quality * _multiplier))
	var built: Results = _build_results(ended_early, reason_key, end_time)
	if ended_early:
		_push_event(EVENT_ENDED, end_time, "", "", built.total_bob)
	else:
		_push_event(EVENT_BELL, end_time, "", "", 0)
		_push_event(EVENT_ENDED, end_time, "", "", built.total_bob)
	_results = built
	phase = Phase.RESULTS
	_pending_inputs.clear()


func _build_results(ended_early: bool, reason_key: String, end_time: float) -> Results:
	var built: Results = Results.new()
	built.ended_early = ended_early
	built.end_reason_key = reason_key

	# 1. pay and tips, one line per ticket.
	var lines: Array[TicketLine] = []
	var tip_with_manners: Array[int] = []
	for index: int in tickets.size():
		var ticket: TicketBook.Ticket = tickets[index]
		var arrived: float = _arrived_at_s[index]
		var line: TicketLine = TicketLine.new()
		line.line_id = ticket.line_id
		line.address_id = ticket.address_id
		line.arrived_at_s = arrived
		line.finished_at_s = ticket.finished_at_s
		line.done = ticket.done
		line.quality = clampf(ticket.quality, 0.0, 1.0)
		line.manners = 1 if _cause_time_s[index] < 0.0 else 0
		var pay_bob: int = roundi(float(_base_bob) * line.quality * _multiplier)
		if ticket.done:
			line.pay_bob = pay_bob
			var finish_time: float = ticket.finished_at_s
			if finish_time < 0.0:
				finish_time = end_time
			# a sealed keep-only ticket has no speed: 0 at the bell and 0 at an
			# early end, so it earns no speed tip either way
			var speed: float = 0.0
			if ticket.template_id != "":
				var window: float = _shift.length_s - arrived
				if window > 0.0:
					speed = clampf(1.0 - (finish_time - arrived) / window, 0.0, 1.0)
			line.speed = speed
			line.under_rainbow = _rainbow_at_finish[index]
			var rainbow_mult: float = _pay.rainbow_tip_multiplier if line.under_rainbow else 1.0
			line.tip_bob = roundi(float(pay_bob) * _pay.max_tip_share * speed * float(line.manners) * rainbow_mult)
			tip_with_manners.append(roundi(float(pay_bob) * _pay.max_tip_share * speed * rainbow_mult))
		else:
			line.speed = 0.0
			line.under_rainbow = false
			line.tip_bob = 0
			line.pay_bob = 0 if ended_early else pay_bob
			tip_with_manners.append(0)
		lines.append(line)
	built.lines = lines

	# 2. fines: broken keeps in time order, ties by board order.
	var breaks: Array[BreakRecord] = _collect_breaks()
	var remaining_pay: Array[int] = []
	for line: TicketLine in lines:
		remaining_pay.append(line.pay_bob)
	var fines: Array[FineLine] = []
	for entry: BreakRecord in breaks:
		var record: TicketBook.BrokenKeep = entry.record
		var neighbour: String = _book.uphill_neighbour(record.address_id)
		var fine: FineLine = FineLine.new()
		fine.reason_key = REASON_FINE
		fine.keep_id = record.keep_id
		fine.address_id = record.address_id
		fine.neighbour_address_id = neighbour
		fine.time_s = record.time_s
		var target: int = -1
		if neighbour != "":
			for index: int in tickets.size():
				if tickets[index].address_id == neighbour:
					target = index
					break
		if target >= 0 and remaining_pay[target] > 0:
			var dock: int = mini(remaining_pay[target], roundi(float(lines[target].pay_bob) * _pay.broken_keep_ticket_share))
			remaining_pay[target] -= dock
			fine.docked_line_id = lines[target].line_id
			fine.amount_bob = dock
		else:
			fine.docked_line_id = ""
			fine.amount_bob = _pay.broken_keep_fine
		fines.append(fine)
	built.fines = fines

	# 3. totals. Ticket lines keep their pay; fines are deducted once, in total.
	var pay_total: int = 0
	var tip_total: int = 0
	for line: TicketLine in lines:
		pay_total += line.pay_bob
		tip_total += line.tip_bob
	var fine_total: int = 0
	for fine: FineLine in fines:
		fine_total += fine.amount_bob
	built.pay_total_bob = pay_total
	built.tip_total_bob = tip_total
	built.fine_total_bob = fine_total
	built.overhead_bob = roundi(float(pay_total + tip_total) * _pay.overhead_share)
	built.total_bob = pay_total + tip_total - fine_total

	# 4. the Echo: keeps, clouds, unfinished tickets, in time order.
	var cloud_costs: Array[int] = []
	for _report: CloudReport in _cloud_reports:
		cloud_costs.append(0)
	for index: int in tickets.size():
		if _cause_kind[index] == CAUSE_CLOUD:
			var report_index: int = _cause_cloud[index]
			if report_index >= 0 and report_index < cloud_costs.size():
				cloud_costs[report_index] += tip_with_manners[index]
	var drafts: Array[EchoDraft] = []
	for index: int in breaks.size():
		var entry: BreakRecord = breaks[index]
		var fine: FineLine = fines[index]
		var draft: EchoDraft = EchoDraft.new()
		draft.kind = LOG_KEEP_BROKEN
		draft.time_s = fine.time_s
		draft.address_id = fine.address_id
		draft.line_id = lines[entry.ticket_index].line_id
		draft.cost_bob = fine.amount_bob
		draft.seq = entry.seq
		drafts.append(draft)
	for report_index: int in _cloud_reports.size():
		var report: CloudReport = _cloud_reports[report_index]
		var draft: EchoDraft = EchoDraft.new()
		draft.kind = LOG_CLOUD_WENT_OFF
		draft.time_s = report.time_s
		draft.address_id = report.address_id
		draft.line_id = ""
		draft.cost_bob = cloud_costs[report_index]
		draft.seq = report.seq
		drafts.append(draft)
	var seq_cursor: int = _seq
	for index: int in lines.size():
		if lines[index].done:
			continue
		seq_cursor += 1
		var draft: EchoDraft = EchoDraft.new()
		draft.kind = LOG_TICKET_UNFINISHED
		draft.time_s = end_time
		draft.address_id = lines[index].address_id
		draft.line_id = lines[index].line_id
		draft.cost_bob = roundi(float(_base_bob) * _multiplier * (1.0 - lines[index].quality))
		draft.seq = seq_cursor
		drafts.append(draft)
	drafts.sort_custom(_echo_before)
	var echo: Array[EchoEntry] = []
	var worst: EchoDraft = null
	for draft: EchoDraft in drafts:
		var item: EchoEntry = EchoEntry.new()
		item.kind = draft.kind
		item.time_s = draft.time_s
		item.address_id = draft.address_id
		item.line_id = draft.line_id
		item.cost_bob = draft.cost_bob
		echo.append(item)
		if worst == null or draft.cost_bob > worst.cost_bob:
			worst = draft
	built.echo = echo
	if worst == null:
		built.worst_time_s = -1.0
		built.worst_address_id = ""
		built.headline_key = HEADLINE_ALL_WELL
	else:
		built.worst_time_s = worst.time_s
		built.worst_address_id = worst.address_id
		built.headline_key = _headline_for(worst.kind)
	return built


func _collect_breaks() -> Array[BreakRecord]:
	var out: Array[BreakRecord] = []
	for index: int in tickets.size():
		var ticket: TicketBook.Ticket = tickets[index]
		for keep_index: int in ticket.broken_keeps.size():
			var entry: BreakRecord = BreakRecord.new()
			entry.record = ticket.broken_keeps[keep_index]
			entry.ticket_index = index
			entry.keep_index = keep_index
			entry.seq = _break_seq.get("%d:%d" % [index, keep_index], 0)
			out.append(entry)
	out.sort_custom(_break_before)
	return out


func _break_before(a: BreakRecord, b: BreakRecord) -> bool:
	if a.record.time_s < b.record.time_s:
		return true
	if a.record.time_s > b.record.time_s:
		return false
	if a.ticket_index != b.ticket_index:
		return a.ticket_index < b.ticket_index
	return a.keep_index < b.keep_index


func _echo_before(a: EchoDraft, b: EchoDraft) -> bool:
	if a.time_s < b.time_s:
		return true
	if a.time_s > b.time_s:
		return false
	return a.seq < b.seq


func _headline_for(kind: String) -> String:
	match kind:
		LOG_KEEP_BROKEN:
			return HEADLINE_KEEP_BROKEN
		LOG_CLOUD_WENT_OFF:
			return HEADLINE_CLOUD_WENT_OFF
		LOG_TICKET_UNFINISHED:
			return HEADLINE_TICKET_UNFINISHED
	return HEADLINE_ALL_WELL
