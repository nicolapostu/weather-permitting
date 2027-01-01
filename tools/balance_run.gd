extends SceneTree
## P1.10: whole shifts on paper (PLAN P1.10). A headless runner that plays
## seeded shifts with scripted teams and writes reports/balance.csv (one row
## per player count) and reports/balance_shifts.csv (one row per shift).
## Usage: godot --headless -s res://tools/balance_run.gd -- [options]
##   --seed=N            base seed (default 2027)
##   --shifts=N          shifts for each player count (default 50 -> 200 total)
##   --team=ID           careful | ordinary | chaotic (default ordinary)
##   --permits=starting  starting | all (default starting)
##   --out=PATH          summary file (default reports/balance.csv); the shift
##                       file is written beside it as <name>_shifts.csv
##   --players=N         play only player count N (default: all of 1 to 4).
##                       Each player count is independent, so four processes
##                       with --players=1..4 merged in order give byte-identical
##                       files to one process playing all four.
##
## What is real: Content, ShiftModel (phases, clock, bell, arrivals, pay, tips,
## fines, results), TicketBook (drawing and scoring), CloudModel (volume, mood,
## voices, bumps, going off, thunder strikes, released rain), ScriptedTeam (one
## per player, its own generator seeded from the shift's generator),
## GroundGrid as the cell store, and Reactions.apply for the cells under a
## cloud.
##
## The simplifications, each one place in the code:
## 1. Layout. content/addresses.json has no positions yet. Address i in hill
##    order (depot 0, harbour_steps 11) sits 8 * i metres down the hill from
##    the depot. Each address owns a 9 by 5 plot of 45 cells in the 96 by 96
##    GroundGrid, laid down the hill in the same order: plot i covers rows
##    i * 8 .. i * 8 + 4, columns 40 .. 48. The three rows between plots are
##    the gap runoff crosses at ground.runoff_mps.
## 2. Time. The runner steps the shift once a second. Clouds and scripted
##    teams step at scripted_teams.step_s (ten substeps a second) while any
##    cloud exists.
## 3. Ground. GroundGrid.step() at 5 Hz is too slow for 200 shifts, so active
##    plots are relaxed once a second instead, following ARCHITECTURE 4 at
##    1 Hz: in a plot a cell above puddle_wet moves the water above puddle_wet
##    one cell down (capped by room in the cell below, temp above ice_temp);
##    water leaving the bottom row crosses the gap in PLOT_GAP_ROWS /
##    runoff_mps seconds and lands in the next plot's top row; snow at temp > 0
##    melts 5 a second into water; a wet cell at temp >= 0 loses 1 wet one
##    second in three; temp moves 1 toward 0 one second in two (phases from
##    the cell index and the second). Every shift starts dry and mild (all
##    zeros). Only plots holding something are relaxed.
## 4. Reactions tick. Reactions.apply is called with tick = 5 * second, a
##    multiple of breeze_dry_every_steps and fog_damp_every_steps, so a
##    once-a-second rule fires once per runner step.
## 5. Sweep. A sweep cloud walks a serpentine path over the plot in 1 m steps
##    at player.walk_mps (one step holds the cloud for 1 / walk_mps seconds).
##    Every plot cell whose centre is within the size's drizzle_radius_m of the
##    cloud's current position is affected. Drizzle earns drizzle_wet_per_s *
##    dwell per cell, banked in thousandths of a wet unit and passed to
##    Reactions.apply as whole units, so no water is lost to rounding. Breeze
##    and Frost are applied once per full second of coverage per cell.
## 6. Cloud volume. CloudModel only spends volume when a cloud goes off. On
##    paper a cloud also loses one second of its volume for every second it is
##    swept over a plot (it is raining out). Holding a cloud (wind, live
##    delivery, strike) does not spend volume.
## 7. Released rain. When a cloud goes off over a plot (or while being held
##    over one), the StepResult.rain_released seconds of steady rain are put
##    on the cells within drizzle_radius_m of the cloud's position as drizzle
##    water. Going off while hauling or carrying the stray is not reported and
##    falls on unticketed ground.
## 8. Voices. Each worker's scripted team advances once per substep. A cloud
##    hears every worker within mood.shout_fade_m of it: its own holder at
##    rope.rest_m, any other at the distance the layout gives (their hill
##    position against the cloud's). Each voiced worker gives one Voice at its
##    level; each bump one BUMP event. No town noises, pats or hums.
## 9. Workers. One per player. A free worker at the depot takes the oldest
##    open ticket no other worker has claimed that it can serve, brews the
##    cloud instantly, hauls it at player.walk_mps, works the plot, and walks
##    back when the ticket is done, the cloud is empty or the cloud can no
##    longer finish it. Keep-only and unmodelled tickets are left to the clock.
## 10. Elements and sizes. Element per template by its paper policy: Soak
##    Drizzle, Dry Breeze, Wind Breeze, Live delivery Drizzle, Snow Frost,
##    Strike Thunder, Collection the stray is Thunder at Ticket.stray_size.
##    Size: ground goals (wet, dry, ice, snow, fog) use the team's largest
##    cloud; other goals use the line's min_cloud; the Collection stray uses
##    its stray_size.
## 11. "Can no longer finish". A Soak or Snow cloud gives up when even perfect
##    coverage with its remaining volume cannot deliver the missing water (or
##    snow) for the ticket's share; a Dry cloud gives up when no plot cell is
##    a puddle for Breeze to dry.
## 12. Unmodelled templates. Freeze, Fog in and Rainbow are not played: the
##    runner prints `unmodelled: <template>` for each licensed template it
##    cannot play and the ticket stays open. Snow and Strike are played.
## 13. Deterministic. Every generator is seeded; no engine clock or OS entropy
##    reaches a shift or a file (Time is read only to print elapsed seconds).

const BASE_SEED: int = 2027
const SHIFTS_PER_COUNT: int = 50
const PLAYER_COUNTS: Array[int] = [1, 2, 3, 4]
const DEFAULT_TEAM: String = "ordinary"
const DEFAULT_OUT: String = "reports/balance.csv"

## Layout, all in one place: see simplification 1.
const PLOT_W: int = 9
const PLOT_H: int = 5
const PLOT_CELLS: int = PLOT_W * PLOT_H
const PLOT_X0: int = 40
const PLOT_ROW_STRIDE: int = 8
const PLOT_GAP_ROWS: int = PLOT_ROW_STRIDE - PLOT_H
const HILL_STRIDE_M: float = 8.0

const COLLECTION_ELEMENT: String = "thunder"
const MODELLED_TEMPLATES: Array[String] = ["soak", "dry", "wind", "live_delivery", "collection", "snow", "strike"]

enum WState { IDLE, TO_ADDRESS, WORK, TO_DEPOT, COLLECT_OUT, COLLECT_BACK }


## Parsed command line options.
class Options:
	extends RefCounted

	var base_seed: int = 0
	var shifts: int = 0
	var team_id: String = ""
	var permit_mode: String = ""
	var out_path: String = ""
	var players: int = 0


## One row of the shift file.
class ShiftRow:
	extends RefCounted

	var seed_value: int = 0
	var players: int = 0
	var drawn: int = 0
	var done: int = 0
	var pay: int = 0
	var tips: int = 0
	var fines: int = 0
	var total: int = 0
	var clouds_gone_off: int = 0
	var keeps_broken: int = 0


## What a cloud size covers at each plot-local cloud position.
class SizeCover:
	extends RefCounted

	## Per position in the serpentine path, the local plot cells within radius.
	var position_cells: Array[PackedInt32Array] = []
	var max_cells: int = 0
	## The path position over the middle of the plot, used while holding.
	var centre_index: int = 0


## One worker: position along the hill, its cloud, its sweep and its team.
class Worker:
	extends RefCounted

	var state: int = 0
	var pos_m: float = 0.0
	var target_m: float = 0.0
	var ticket_index: int = -1
	var addr_idx: int = 0
	var cloud: CloudModel = null
	var cloud_size_id: String = ""
	var cloud_rank: int = 0
	var sweep_template: String = ""
	var sweep_idx: int = 0
	var sweep_dir: int = 1
	var sweep_mm: int = 0
	var wet_milli: PackedInt32Array = PackedInt32Array()
	var dwell_ms: PackedInt32Array = PackedInt32Array()
	var team: ScriptedTeam = null
	var rng: RandomNumberGenerator = null
	var sample: ScriptedTeam.Step = null
	var voices: Array[CloudModel.Voice] = []
	var events: Array[CloudModel.Event] = []
	var voice_pool: Array[CloudModel.Voice] = []
	var bump_pool: Array[CloudModel.Event] = []


var _content: Content = null
var _tuning: TuningDef = null
var _ground: TuningDef.Ground = null
var _reactions: Reactions = null
var _grid: GroundGrid = null
var _team_id: String = DEFAULT_TEAM
var _permits: Array[String] = []

# Layout and tuning constants gathered once.
var _address_ids: Array[String] = []
var _address_index: Dictionary[String, int] = {}
var _plot_cells: Array[PackedInt32Array] = []
var _path_local: Array[Vector2i] = []
var _covers: Array[SizeCover] = []
var _line_rank: Dictionary[String, int] = {}
var _rope_rest: float = 0.0
var _shout_db: float = 0.0
var _near_m: float = 0.0
var _walk_mps: float = 0.0
var _dwell_ms: int = 0
var _sweep_mm_per_substep: int = 0
var _step_s: float = 0.0
var _substeps: int = 0
var _gap_s: int = 0
var _ring: int = 0
var _transit_flat: PackedInt32Array = PackedInt32Array()
var _plot_active: PackedByteArray = PackedByteArray()

# Per-shift state.
var _shift: ShiftModel = null
var _players: int = 0
var _rules: TicketDefs.PlayerRules = null
var _largest_rank: int = 0
var _length_s: int = 0
var _workers: Array[Worker] = []
var _step_live_cloud: Array[CloudModel] = []
var _step_stray: PackedByteArray = PackedByteArray()
var _step_strikes: PackedInt32Array = PackedInt32Array()
var _tick_second: int = 0
var _wind_at: PackedByteArray = PackedByteArray()
var _shout_at: PackedFloat64Array = PackedFloat64Array()
var _walking: Array[Worker] = []
var _sweeping: Array[Worker] = []
var _clouded: Array[Worker] = []
var _idle_scratch: Array[Worker] = []
var _ticket_addr: Array[int] = []


func _initialize() -> void:
	var started_ms: int = Time.get_ticks_msec()
	var opts: Options = _parse_options()
	var loaded: ContentLoadResult = ContentLoader.load_all()
	if not loaded.is_ok():
		for msg: String in loaded.messages():
			printerr("balance: content: " + msg)
		quit(1)
		return
	_content = loaded.content
	_tuning = _content.tuning
	if _tuning == null or _tuning.ground == null or _tuning.scripted_teams == null:
		printerr("balance: content has no tuning")
		quit(1)
		return
	_ground = _tuning.ground
	if _tuning.scripted_teams.team(opts.team_id) == null:
		printerr("balance: unknown team '%s'" % opts.team_id)
		quit(1)
		return
	if opts.permit_mode != "starting" and opts.permit_mode != "all":
		printerr("balance: --permits must be starting or all")
		quit(1)
		return
	if opts.players != 0 and not PLAYER_COUNTS.has(opts.players):
		printerr("balance: --players must be 1, 2, 3 or 4")
		quit(1)
		return
	_team_id = opts.team_id
	_permits = _permits_for(opts.permit_mode)
	_setup()
	_print_unmodelled()
	var shifts_text: String = "seed,players,drawn,done,pay,tips,fines,total,clouds_gone_off,keeps_broken\n"
	var summary_text: String = "players,shifts,mean_income,mean_drawn,mean_done,done_share,mean_clouds_gone_off,mean_tips,mean_fines\n"
	var counts: Array[int] = []
	if opts.players > 0:
		counts.append(opts.players)
	else:
		counts.append_array(PLAYER_COUNTS)
	for players: int in counts:
		var sum_total: int = 0
		var sum_drawn: int = 0
		var sum_done: int = 0
		var sum_clouds: int = 0
		var sum_tips: int = 0
		var sum_fines: int = 0
		for idx: int in opts.shifts:
			var row: ShiftRow = _run_shift(players, idx, opts.base_seed)
			shifts_text += "%d,%d,%d,%d,%d,%d,%d,%d,%d,%d\n" % [row.seed_value, row.players, row.drawn, row.done, row.pay, row.tips, row.fines, row.total, row.clouds_gone_off, row.keeps_broken]
			sum_total += row.total
			sum_drawn += row.drawn
			sum_done += row.done
			sum_clouds += row.clouds_gone_off
			sum_tips += row.tips
			sum_fines += row.fines
		var count: float = float(opts.shifts)
		var share: float = 0.0
		if sum_drawn > 0:
			share = float(sum_done) / float(sum_drawn)
		summary_text += "%d,%d,%.2f,%.2f,%.2f,%.4f,%.2f,%.2f,%.2f\n" % [players, opts.shifts, float(sum_total) / count, float(sum_drawn) / count, float(sum_done) / count, share, float(sum_clouds) / count, float(sum_tips) / count, float(sum_fines) / count]
	if not _write_and_report(opts, summary_text, shifts_text, started_ms):
		quit(1)
		return
	quit(0)


func _parse_options() -> Options:
	var opts: Options = Options.new()
	opts.base_seed = BASE_SEED
	opts.shifts = SHIFTS_PER_COUNT
	opts.team_id = DEFAULT_TEAM
	opts.permit_mode = "starting"
	opts.out_path = DEFAULT_OUT
	for raw: String in OS.get_cmdline_user_args():
		if not raw.begins_with("--"):
			continue
		var body: String = raw.substr(2)
		var eq: int = body.find("=")
		if eq < 0:
			continue
		var key: String = body.substr(0, eq)
		var value: String = body.substr(eq + 1)
		match key:
			"seed":
				opts.base_seed = value.to_int()
			"shifts":
				opts.shifts = maxi(1, value.to_int())
			"team":
				opts.team_id = value
			"permits":
				opts.permit_mode = value
			"out":
				opts.out_path = value
			"players":
				opts.players = value.to_int()
			_:
				pass
	return opts


func _permits_for(mode: String) -> Array[String]:
	var out: Array[String] = []
	for permit: PermitDef in _content.permits:
		if mode == "all" or permit.starts_owned:
			out.append(permit.id)
	return out


func _setup() -> void:
	var addr_count: int = _content.addresses.size()
	for i: int in addr_count:
		var address: AddressDef = _content.addresses[i]
		_address_ids.append(address.id)
		_address_index[address.id] = i
		var cells: PackedInt32Array = PackedInt32Array()
		var top_row: int = i * PLOT_ROW_STRIDE
		for row: int in PLOT_H:
			for col: int in PLOT_W:
				cells.append((top_row + row) * GroundGrid.SIZE + PLOT_X0 + col)
		_plot_cells.append(cells)
	# Serpentine path over the plot, row by row, consecutive steps 1 m apart.
	for row: int in PLOT_H:
		if row % 2 == 0:
			for col: int in PLOT_W:
				_path_local.append(Vector2i(col, row))
		else:
			for k: int in PLOT_W:
				_path_local.append(Vector2i(PLOT_W - 1 - k, row))
	for size: TuningDef.CloudSize in _tuning.cloud_sizes:
		var cover: SizeCover = SizeCover.new()
		var radius: float = size.drizzle_radius_m
		for pos_i: int in _path_local.size():
			var pos: Vector2i = _path_local[pos_i]
			var cov: PackedInt32Array = PackedInt32Array()
			for li: int in PLOT_CELLS:
				var col: int = li % PLOT_W
				var row: int = li / PLOT_W
				var dx: float = float(col - pos.x)
				var dy: float = float(row - pos.y)
				if dx * dx + dy * dy <= radius * radius + 0.000001:
					cov.append(li)
			cover.position_cells.append(cov)
			if cov.size() > cover.max_cells:
				cover.max_cells = cov.size()
			if pos == Vector2i(PLOT_W / 2, PLOT_H / 2):
				cover.centre_index = pos_i
		_covers.append(cover)
	for line: TicketLineDef in _content.tickets.lines:
		_line_rank[line.id] = TicketBook.size_rank(_content, line.min_cloud)
	_rope_rest = _tuning.rope.rest_m
	_shout_db = _tuning.hearing.shout_db
	_near_m = _tuning.mood.shout_fade_m
	_walk_mps = _tuning.player.walk_mps
	_step_s = _tuning.scripted_teams.step_s
	_substeps = maxi(1, roundi(1.0 / _step_s))
	_dwell_ms = maxi(1, roundi(1000.0 / _walk_mps))
	_sweep_mm_per_substep = maxi(1, roundi(_walk_mps * _step_s * 1000.0))
	_gap_s = maxi(1, int(ceil(float(PLOT_GAP_ROWS) / _ground.runoff_mps)))
	_ring = _gap_s + 1
	_transit_flat.resize(addr_count * _ring * PLOT_W)
	_plot_active.resize(addr_count)
	_step_stray.resize(addr_count)
	_step_strikes.resize(addr_count)
	_wind_at.resize(addr_count)
	_shout_at.resize(addr_count)
	for _i: int in addr_count:
		_step_live_cloud.append(null)
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	for y: int in GroundGrid.SIZE:
		for x: int in GroundGrid.SIZE:
			heights[y * GroundGrid.SIZE + x] = GroundGrid.SIZE - 1 - y
	_grid = GroundGrid.new(_content, heights, 0)


func _print_unmodelled() -> void:
	for template: TicketTemplateDef in _content.tickets.templates:
		if MODELLED_TEMPLATES.has(template.id):
			continue
		var has_line: bool = false
		for line: TicketLineDef in _content.tickets.lines:
			if line.template_id == template.id:
				has_line = true
				break
		if has_line and TicketBook.template_licensed(_content, template, _permits):
			print("unmodelled: %s" % template.id)


func _run_shift(players: int, index: int, base_seed: int) -> ShiftRow:
	_players = players
	_rules = _content.tickets.rules_for(players)
	_largest_rank = TicketBook.size_rank(_content, _rules.largest_cloud)
	var seed_value: int = base_seed * 10000 + players * 100 + index
	var shift_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	shift_rng.seed = seed_value
	var shift: ShiftModel = ShiftModel.new(_content, shift_rng, players, _permits)
	_shift = shift
	_length_s = roundi(_content.tickets.shift.length_s)
	_grid.wet.fill(0)
	_grid.temp.fill(0)
	_grid.snow.fill(0)
	_grid.evaporated = 0
	_reactions = Reactions.new(_content)
	_plot_active.fill(0)
	_transit_flat.fill(0)
	for i: int in _address_ids.size():
		_step_live_cloud[i] = null
	_step_stray.fill(0)
	_step_strikes.fill(0)
	_workers.clear()
	_ticket_addr.clear()
	for _p: int in players:
		_workers.append(_make_worker(shift_rng))
	_rebuild_active()
	shift.start()
	shift.begin_step(0.0)
	_fill_inputs(0)
	shift.end_step(_grid)
	_decide()
	for t: int in range(1, _length_s):
		_advance_second(t)
		_relax(t)
		shift.begin_step(float(t))
		_fill_inputs(t)
		shift.end_step(_grid)
		_decide()
	shift.begin_step(float(_length_s))
	var results: ShiftModel.Results = shift.results()
	var row: ShiftRow = ShiftRow.new()
	row.seed_value = seed_value
	row.players = players
	row.drawn = shift.tickets.size()
	row.pay = results.pay_total_bob
	row.tips = results.tip_total_bob
	row.fines = results.fine_total_bob
	row.total = results.total_bob
	row.keeps_broken = results.fines.size()
	for line: ShiftModel.TicketLine in results.lines:
		if line.done:
			row.done += 1
	for entry: ShiftModel.EchoEntry in results.echo:
		if entry.kind == ShiftModel.LOG_CLOUD_WENT_OFF:
			row.clouds_gone_off += 1
	return row


func _make_worker(shift_rng: RandomNumberGenerator) -> Worker:
	var w: Worker = Worker.new()
	w.rng = RandomNumberGenerator.new()
	w.rng.seed = shift_rng.randi()
	w.team = ScriptedTeam.new(_content, _team_id)
	w.wet_milli.resize(PLOT_CELLS)
	w.wet_milli.fill(0)
	w.dwell_ms.resize(PLOT_CELLS)
	w.dwell_ms.fill(0)
	for _p: int in _players:
		w.voice_pool.append(CloudModel.Voice.new())
		w.bump_pool.append(CloudModel.Event.bump(0.0))
	return w


# --- one second of the paper world -----------------------------------------

func _advance_second(second: int) -> void:
	for i: int in _address_ids.size():
		_step_live_cloud[i] = null
	_step_stray.fill(0)
	_step_strikes.fill(0)
	_tick_second = second
	for sub: int in _substeps:
		_move_workers()
		_step_clouds(second, sub)


func _move_workers() -> void:
	var walk_step_m: float = _walk_mps * _step_s
	var i: int = _walking.size() - 1
	while i >= 0:
		var w: Worker = _walking[i]
		var remaining: float = w.target_m - w.pos_m
		if absf(remaining) <= walk_step_m:
			w.pos_m = w.target_m
			_worker_arrived(w)
		else:
			w.pos_m += signf(remaining) * walk_step_m
		i -= 1
	for w2: Worker in _sweeping:
		_sweep_move(w2)


func _worker_arrived(w: Worker) -> void:
	match w.state:
		WState.TO_ADDRESS:
			_walking.erase(w)
			w.state = WState.WORK
			var ticket: TicketBook.Ticket = _shift.tickets[w.ticket_index]
			match ticket.template_id:
				"soak":
					_begin_sweep(w, "soak")
				"dry":
					_begin_sweep(w, "dry")
				"snow":
					_begin_sweep(w, "snow")
				_:
					w.sweep_template = ""
			if w.sweep_template != "":
				_sweeping.append(w)
			if ticket.template_id == "live_delivery":
				_step_live_cloud[w.addr_idx] = w.cloud
		WState.COLLECT_OUT:
			var ticket2: TicketBook.Ticket = _shift.tickets[w.ticket_index]
			w.cloud = CloudModel.new(_content, ticket2.stray_size, COLLECTION_ELEMENT)
			w.cloud_size_id = ticket2.stray_size
			w.cloud_rank = TicketBook.size_rank(_content, ticket2.stray_size)
			_clouded.append(w)
			w.state = WState.COLLECT_BACK
			w.target_m = 0.0
		WState.TO_DEPOT:
			_walking.erase(w)
			w.state = WState.IDLE
			w.pos_m = 0.0
			w.target_m = 0.0
		WState.COLLECT_BACK:
			_walking.erase(w)
			_clouded.erase(w)
			_step_stray[w.addr_idx] = 1
			w.cloud = null
			w.cloud_size_id = ""
			w.ticket_index = -1
			w.state = WState.IDLE
			w.pos_m = 0.0
			w.target_m = 0.0
		_:
			pass


func _begin_sweep(w: Worker, template_id: String) -> void:
	w.sweep_template = template_id
	w.sweep_idx = 0
	w.sweep_dir = 1
	w.sweep_mm = 0
	w.wet_milli.fill(0)
	w.dwell_ms.fill(0)


func _sweep_move(w: Worker) -> void:
	w.sweep_mm += _sweep_mm_per_substep
	while w.sweep_mm >= 1000:
		w.sweep_mm -= 1000
		w.sweep_idx += w.sweep_dir
		if w.sweep_idx >= PLOT_CELLS:
			w.sweep_idx = PLOT_CELLS - 2
			w.sweep_dir = -1
		elif w.sweep_idx < 0:
			w.sweep_idx = 1
			w.sweep_dir = 1
		_apply_sweep(w)


func _apply_sweep(w: Worker) -> void:
	var rank: int = w.cloud_rank
	var cover: PackedInt32Array = _covers[rank].position_cells[w.sweep_idx]
	var cells: PackedInt32Array = _plot_cells[w.addr_idx]
	var tick: int = 5 * _tick_second
	var reactions: Reactions = _reactions
	var grid: GroundGrid = _grid
	var addr_idx: int = w.addr_idx
	if w.sweep_template == "soak":
		var size: TuningDef.CloudSize = _tuning.cloud_sizes[rank]
		var add_milli: int = roundi(size.drizzle_wet_per_s * float(_dwell_ms))
		var wet_milli: PackedInt32Array = w.wet_milli
		for li: int in cover:
			var total: int = wet_milli[li] + add_milli
			var units: int = total / 1000
			wet_milli[li] = total % 1000
			if units > 0:
				reactions.apply(grid, cells[li], "drizzle", units, tick)
				_plot_active[addr_idx] = 1
	else:
		var elem: String = "breeze" if w.sweep_template == "dry" else "frost"
		var dwell: PackedInt32Array = w.dwell_ms
		var dwell_step: int = _dwell_ms
		for li2: int in cover:
			var total2: int = dwell[li2] + dwell_step
			if total2 >= 1000:
				dwell[li2] = total2 - 1000
				reactions.apply(grid, cells[li2], elem, 0, tick)
				_plot_active[addr_idx] = 1
			else:
				dwell[li2] = total2


func _step_clouds(second: int, sub: int) -> void:
	if _clouded.is_empty():
		return
	for w: Worker in _workers:
		w.sample = w.team.advance(w.rng)
	for w2: Worker in _clouded:
		_step_one_cloud(w2, second, sub)


func _step_one_cloud(w: Worker, second: int, sub: int) -> void:
	var cloud: CloudModel = w.cloud
	if cloud == null:
		return
	var rank: int = w.cloud_rank
	var size: TuningDef.CloudSize = _tuning.cloud_sizes[rank]
	var over_plot: bool = w.state == WState.WORK
	var cloud_hill_m: float = HILL_STRIDE_M * float(w.addr_idx) if over_plot else w.pos_m
	var rope_rest: float = _rope_rest
	var near_m: float = _near_m
	w.voices.clear()
	w.events.clear()
	var n_voice: int = 0
	var n_bump: int = 0
	for other: Worker in _workers:
		var sample: ScriptedTeam.Step = other.sample
		if sample == null:
			continue
		var other_dist: float = rope_rest if other == w else absf(other.pos_m - cloud_hill_m)
		if other_dist > near_m:
			continue
		if sample.voiced:
			var voice: CloudModel.Voice = w.voice_pool[n_voice]
			n_voice += 1
			voice.relative_db = sample.level_db
			voice.distance_m = other_dist
			w.voices.append(voice)
		if sample.bumped:
			var bump: CloudModel.Event = w.bump_pool[n_bump]
			n_bump += 1
			bump.speed_mps = sample.bump_speed_mps
			w.events.append(bump)
	var result: CloudModel.StepResult = cloud.step(_step_s, w.voices, w.events)
	var tick: int = 5 * second
	if over_plot:
		if result.went_off:
			var report_time: float = float(second - 1) + float(sub + 1) * _step_s
			_shift.cloud_went_off(_address_ids[w.addr_idx], report_time)
		if result.thunder_strikes > 0:
			_step_strikes[w.addr_idx] += result.thunder_strikes
		if result.rain_released > 0.0:
			var cover_idx: int = w.sweep_idx if w.sweep_template != "" else _covers[rank].centre_index
			var cover: PackedInt32Array = _covers[rank].position_cells[cover_idx]
			var cells: PackedInt32Array = _plot_cells[w.addr_idx]
			var add_milli: int = roundi(result.rain_released * size.drizzle_wet_per_s * 1000.0)
			if add_milli > 0:
				for li: int in cover:
					var total: int = w.wet_milli[li] + add_milli
					var units: int = total / 1000
					w.wet_milli[li] = total % 1000
					if units > 0:
						_reactions.apply(_grid, cells[li], "drizzle", units, tick)
						_plot_active[w.addr_idx] = 1
		if w.sweep_template != "" and not cloud.is_going_off():
			cloud.volume = maxf(0.0, cloud.volume - _step_s)


# --- ground, relaxed once a second -----------------------------------------

func _relax(second: int) -> void:
	var addr_count: int = _address_ids.size()
	var gw: PackedInt32Array = _grid.wet
	var gt: PackedInt32Array = _grid.temp
	var gs: PackedInt32Array = _grid.snow
	var plots: Array[PackedInt32Array] = _plot_cells
	var puddle: int = _ground.puddle_wet
	var wet_max: int = _ground.wet_max
	var ice_temp: int = _ground.ice_temp
	var gap: int = _gap_s
	var ring: int = _ring
	var transit: PackedInt32Array = _transit_flat
	var active: PackedByteArray = _plot_active
	var out_slot: int = (second + gap) % ring
	for i: int in addr_count:
		if active[i] == 0:
			continue
		var cells: PackedInt32Array = plots[i]
		var any_left: bool = false
		var has_next: bool = i + 1 < addr_count
		for row_rev: int in PLOT_H:
			var row: int = PLOT_H - 1 - row_rev
			var li_base: int = row * PLOT_W
			var can_fall: bool = row + 1 < PLOT_H
			for col: int in PLOT_W:
				var li: int = li_base + col
				var cell: int = cells[li]
				var w: int = gw[cell]
				var t: int = gt[cell]
				var s: int = gs[cell]
				if w > puddle and t > ice_temp:
					var excess: int = w - puddle
					if can_fall:
						var dest_cell: int = cells[li + PLOT_W]
						var room: int = wet_max - gw[dest_cell]
						var move: int = excess
						if move > room:
							move = room
						if move > 0:
							w -= move
							gw[dest_cell] += move
					elif has_next:
						w -= excess
						transit[(i * ring + out_slot) * PLOT_W + col] += excess
				if s > 0 and t > 0 and w < wet_max:
					var melt: int = mini(mini(s, 5), wet_max - w)
					s -= melt
					w += melt
				if w > 0 and t >= 0 and (second + cell) % 3 == 0:
					w -= 1
					_grid.evaporated += 1
				if t != 0 and (second + cell) % 2 == 0:
					if t > 0:
						t -= 1
					else:
						t += 1
				gw[cell] = w
				gt[cell] = t
				gs[cell] = s
				if w != 0 or t != 0 or s != 0:
					any_left = true
		active[i] = 1 if any_left else 0
	var in_slot: int = second % ring
	for i2: int in range(1, addr_count):
		var base: int = ((i2 - 1) * ring + in_slot) * PLOT_W
		var any_arrived: bool = false
		var top_cells: PackedInt32Array = plots[i2]
		for col2: int in PLOT_W:
			var amount: int = transit[base + col2]
			if amount <= 0:
				continue
			transit[base + col2] = 0
			var dest: int = top_cells[col2]
			var room2: int = wet_max - gw[dest]
			var add: int = mini(amount, room2)
			if add > 0:
				gw[dest] += add
				any_arrived = true
		if any_arrived:
			active[i2] = 1


# --- per-step input and worker decisions ------------------------------------

func _fill_inputs(_second: int) -> void:
	var addr_count: int = _address_ids.size()
	_wind_at.fill(0)
	_shout_at.fill(-1.0)
	for w: Worker in _workers:
		if w.state == WState.WORK and w.cloud != null and w.ticket_index >= 0:
			var wt: TicketBook.Ticket = _shift.tickets[w.ticket_index]
			if wt.template_id == "wind":
				_wind_at[w.addr_idx] = 1
		var sample: ScriptedTeam.Step = w.sample
		if sample != null and sample.voiced and sample.level_db > _shout_db:
			var w_pos: float = w.pos_m
			for i: int in addr_count:
				var d: float = absf(w_pos - HILL_STRIDE_M * float(i))
				if _shout_at[i] < 0.0 or d < _shout_at[i]:
					_shout_at[i] = d
	var tickets: Array[TicketBook.Ticket] = _shift.tickets
	var ticket_count: int = tickets.size()
	for k: int in range(_ticket_addr.size(), ticket_count):
		_ticket_addr.append(_address_index[tickets[k].address_id])
	for idx: int in ticket_count:
		var ticket: TicketBook.Ticket = tickets[idx]
		var addr_idx: int = _ticket_addr[idx]
		var input: TicketBook.PlotInput = _shift.input_for(ticket.address_id)
		input.cells = _plot_cells[addr_idx]
		input.shout_distance_m = _shout_at[addr_idx]
		input.wind = _wind_at[addr_idx] != 0
		input.live_cloud = _step_live_cloud[addr_idx]
		input.stray_collected = _step_stray[addr_idx] != 0
		input.strikes = _step_strikes[addr_idx]


func _decide() -> void:
	_idle_scratch.clear()
	for w: Worker in _workers:
		match w.state:
			WState.WORK:
				if w.ticket_index < 0:
					_begin_return(w)
					continue
				var ticket: TicketBook.Ticket = _shift.tickets[w.ticket_index]
				var abandon: bool = false
				if ticket.done or w.cloud == null:
					abandon = true
				elif w.cloud.volume <= 0.0:
					abandon = true
				elif ticket.template_id == "live_delivery":
					abandon = true
				elif ticket.template_id == "dry":
					abandon = not _plot_has_puddle(w.addr_idx)
				elif ticket.template_id == "soak":
					abandon = _share_cannot_finish(ticket, w, _ground.soaked_wet)
				elif ticket.template_id == "snow":
					abandon = _snow_cannot_finish(ticket, w)
				if abandon:
					_begin_return(w)
			WState.IDLE:
				_idle_scratch.append(w)
			_:
				pass
	if not _idle_scratch.is_empty():
		_assign_idle()


func _rebuild_active() -> void:
	_walking.clear()
	_sweeping.clear()
	_clouded.clear()
	for w: Worker in _workers:
		match w.state:
			WState.TO_ADDRESS, WState.TO_DEPOT, WState.COLLECT_OUT, WState.COLLECT_BACK:
				_walking.append(w)
			WState.WORK:
				if w.sweep_template != "":
					_sweeping.append(w)
			_:
				pass
		if w.cloud != null:
			_clouded.append(w)


func _begin_return(w: Worker) -> void:
	_walking.erase(w)
	_sweeping.erase(w)
	_clouded.erase(w)
	w.ticket_index = -1
	w.cloud = null
	w.cloud_size_id = ""
	w.sweep_template = ""
	w.state = WState.TO_DEPOT
	w.target_m = 0.0
	_walking.append(w)


## Gives the idle workers, in order, the oldest open tickets they can serve.
func _assign_idle() -> void:
	var next: int = 0
	var idle_count: int = _idle_scratch.size()
	for idx: int in _shift.tickets.size():
		if next >= idle_count:
			break
		var ticket: TicketBook.Ticket = _shift.tickets[idx]
		if ticket.done or ticket.template_id == "":
			continue
		if not MODELLED_TEMPLATES.has(ticket.template_id):
			continue
		if _is_claimed(idx):
			continue
		_give_ticket(_idle_scratch[next], idx, ticket)
		next += 1


func _give_ticket(w: Worker, idx: int, ticket: TicketBook.Ticket) -> void:
	w.ticket_index = idx
	w.addr_idx = _address_index[ticket.address_id]
	w.sweep_template = ""
	w.cloud = null
	w.cloud_size_id = ""
	w.target_m = HILL_STRIDE_M * float(w.addr_idx)
	if ticket.template_id == "collection":
		w.state = WState.COLLECT_OUT
	else:
		var elem: String = _element_for(ticket.template_id)
		var rank: int = _size_rank_for(ticket)
		var size_id: String = _tuning.cloud_sizes[rank].id
		w.cloud = CloudModel.new(_content, size_id, elem)
		w.cloud_size_id = size_id
		w.cloud_rank = rank
		w.state = WState.TO_ADDRESS
	_walking.append(w)
	if w.cloud != null:
		_clouded.append(w)


func _is_claimed(ticket_idx: int) -> bool:
	for w: Worker in _workers:
		if w.ticket_index == ticket_idx:
			return true
	return false


func _element_for(template_id: String) -> String:
	match template_id:
		"soak":
			return "drizzle"
		"dry":
			return "breeze"
		"wind":
			return "breeze"
		"live_delivery":
			return "drizzle"
		"snow":
			return "frost"
		"strike":
			return "thunder"
		_:
			return ""


func _size_rank_for(ticket: TicketBook.Ticket) -> int:
	match ticket.goal:
		"wet", "dry", "ice", "snow", "fog":
			return _largest_rank
		_:
			pass
	var rank: int = _largest_rank
	if _line_rank.has(ticket.line_id):
		rank = _line_rank[ticket.line_id]
	if rank < 0 or rank > _largest_rank:
		rank = _largest_rank
	return rank


func _plot_has_puddle(addr_idx: int) -> bool:
	var cells: PackedInt32Array = _plot_cells[addr_idx]
	var gw: PackedInt32Array = _grid.wet
	var gt: PackedInt32Array = _grid.temp
	var gs: PackedInt32Array = _grid.snow
	var puddle: int = _ground.puddle_wet
	var snow_cover: int = _ground.snow_cover
	var ice_wet: int = _ground.ice_wet
	var ice_temp: int = _ground.ice_temp
	for cell: int in cells:
		var wet: int = gw[cell]
		if wet <= puddle:
			continue
		if gs[cell] >= snow_cover:
			continue
		if wet >= ice_wet and gt[cell] <= ice_temp:
			continue
		return true
	return false


func _share_cannot_finish(ticket: TicketBook.Ticket, w: Worker, threshold: int) -> bool:
	if w.cloud == null:
		return false
	var rank: int = w.cloud_rank
	var size: TuningDef.CloudSize = _tuning.cloud_sizes[rank]
	var cells: PackedInt32Array = _plot_cells[w.addr_idx]
	var need_cells: int = ceili(ticket.share * float(PLOT_CELLS) - 0.000001)
	var have: int = 0
	var deficits: Array[int] = []
	for li: int in PLOT_CELLS:
		var wet: int = _grid.wet[cells[li]]
		if wet >= threshold:
			have += 1
		else:
			deficits.append(threshold - wet)
	var missing: int = need_cells - have
	if missing <= 0:
		return false
	deficits.sort()
	var deficit_total: int = 0
	var take: int = mini(missing, deficits.size())
	for k: int in take:
		deficit_total += deficits[k]
	var bound: float = maxf(0.0, w.cloud.volume) * size.drizzle_wet_per_s * float(_covers[rank].max_cells)
	return float(deficit_total) > bound


func _snow_cannot_finish(ticket: TicketBook.Ticket, w: Worker) -> bool:
	if w.cloud == null:
		return false
	var rank: int = w.cloud_rank
	var cells: PackedInt32Array = _plot_cells[w.addr_idx]
	var need_cells: int = ceili(ticket.share * float(PLOT_CELLS) - 0.000001)
	var have: int = 0
	var deficits: Array[int] = []
	for li: int in PLOT_CELLS:
		var snow: int = _grid.snow[cells[li]]
		if snow >= _ground.snow_cover:
			have += 1
		else:
			deficits.append(_ground.snow_cover - snow)
	var missing: int = need_cells - have
	if missing <= 0:
		return false
	deficits.sort()
	var deficit_total: int = 0
	var take: int = mini(missing, deficits.size())
	for k: int in take:
		deficit_total += deficits[k]
	var bound: float = maxf(0.0, w.cloud.volume) * float(_tuning.reactions.frost_snow) * float(_covers[rank].max_cells)
	return float(deficit_total) > bound


# --- output ---------------------------------------------------------------

func _write_and_report(opts: Options, summary_text: String, shifts_text: String, started_ms: int) -> bool:
	var out_summary: String = _resolve_path(opts.out_path)
	var out_shifts: String = out_summary.get_basename() + "_shifts.csv"
	if not _write_text(out_summary, summary_text):
		return false
	if not _write_text(out_shifts, shifts_text):
		return false
	var lines: PackedStringArray = summary_text.split("\n", false)
	for i: int in lines.size():
		print("balance: " + lines[i])
	print("balance: wrote %s sha256 %s" % [out_summary, _sha256_file(out_summary)])
	print("balance: wrote %s sha256 %s" % [out_shifts, _sha256_file(out_shifts)])
	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	print("balance: elapsed %.2f s" % [float(elapsed_ms) / 1000.0])
	return true


## A relative output path means the project directory, so the runner writes
## the same place whatever the working directory is.
func _resolve_path(path: String) -> String:
	if path.contains("://") or path.is_absolute_path():
		return path
	return "res://" + path


func _write_text(path: String, text: String) -> bool:
	var dir: String = path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var handle: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		printerr("balance: cannot write %s" % path)
		return false
	handle.store_string(text)
	handle.close()
	return true


func _sha256_file(path: String) -> String:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var ctx: HashingContext = HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	ctx.update(bytes)
	var digest: PackedByteArray = ctx.finish()
	return digest.hex_encode()
