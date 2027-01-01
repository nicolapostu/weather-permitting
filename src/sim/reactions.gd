class_name Reactions
extends RefCounted
## P1.3: the table in DESIGN 6 as data and one function. An element applied to a
## cell reads the cell's ground state, finds that state and element in the table
## and changes the GroundGrid with integers only. Time comes in as the grid step
## tick (ground.step_hz steps a second). Fog patches, a scorch mark and a crater
## are not in the grid (ARCHITECTURE 4) and come back in the Result for the game
## to draw. Liveness of struck puddles is kept here, outside the grid.
##
## The state of a cell is read in this order, so a cell that qualifies for more
## than one row takes the first that matches:
##   1. Snow:  snow >= snow_cover (a white top layer wins over ice or a puddle
##             underneath it, so snow on ice and a puddle under snow are SNOW).
##   2. Ice:   wet >= ice_wet and temp <= ice_temp.
##   3. Puddle: wet > puddle_wet.
##   4. Dry:   everything else. "Dry" in the table means no snow cover, no ice
##             and no standing puddle, so a merely damp cell (wet >= damp_wet
##             but <= puddle_wet) is DRY here. That is not the same as the
##             ticket rule "Dry" in ARCHITECTURE 4.

enum GroundState { DRY, PUDDLE, ICE, SNOW }
enum Action {
	NOTHING,
	WET,
	DRIES,
	WARMS,
	LAYS_SNOW,
	DAMP_SLOWS,
	SCORCH,
	STEAMS,
	FREEZES,
	LIVE,
	THAWS,
	THICKENS,
	CRACKS,
	SLUSH,
	DRIFTS,
	MELTS,
	DEEPENS,
	CRATER,
}

const _STATE_COUNT: int = 4
const _ELEMENT_COUNT: int = 6
const _STATE_IDS: Array[String] = ["dry", "puddle", "ice", "snow"]
const _ELEMENT_IDS: Array[String] = ["drizzle", "breeze", "sun", "frost", "fog", "thunder"]
const _ACTION_IDS: Array[String] = [
	"nothing",
	"wet",
	"dries",
	"warms",
	"lays_snow",
	"damp_slows",
	"scorch",
	"steams",
	"freezes",
	"live",
	"thaws",
	"thickens",
	"cracks",
	"slush",
	"drifts",
	"melts",
	"deepens",
	"crater",
]


## One cell of the DESIGN 6 table: a ground state, an element, and what happens
## in the words the design uses and the action that carries them out.
class Reaction:
	extends RefCounted

	var state: int = 0
	var state_id: String = ""
	var element_id: String = ""
	var action: int = 0
	var action_id: String = ""
	var text: String = ""


## A small fog patch from a steaming puddle. Fog is not in the grid: a circle
## with a cell, a radius and a density, for the game layer to drift later.
class FogPatch:
	extends RefCounted

	var cell: int = 0
	var radius_m: float = 0.0
	var density: int = 0


## What apply() did to the cell, and anything the grid cannot hold.
class Result:
	extends RefCounted

	var state: int = 0
	var action: int = 0
	var changed: bool = false
	var fog: FogPatch = null
	var scorch_cell: int = -1
	var crater_cell: int = -1
	var live_cells: PackedInt32Array = PackedInt32Array()


## The 24 cells of DESIGN 6, in state order then element order.
var table: Array[Reaction] = []

var _ground: TuningDef.Ground = null
var _rx: TuningDef.ReactionTuning = null
var _action_by: PackedInt32Array = PackedInt32Array()
var _live_until: PackedInt32Array = PackedInt32Array()
var _live_ticks: int = 0
var _seen: PackedInt32Array = PackedInt32Array()
var _stamp: int = 0


func _init(p_content: Content) -> void:
	assert(p_content != null and p_content.tuning != null, "Reactions needs the tuning from Content")
	assert(p_content.tuning.ground != null and p_content.tuning.reactions != null, "Reactions needs the ground and reactions tuning from Content")
	_ground = p_content.tuning.ground
	_rx = p_content.tuning.reactions
	_live_ticks = maxi(1, roundi(_ground.live_puddle_s * float(_ground.step_hz)))
	_live_until.resize(GroundGrid.CELL_COUNT)
	_seen.resize(GroundGrid.CELL_COUNT)
	_build_table()


## Applies one element to one cell of grid at grid step tick. amount is the
## water the caller is putting down this step (drizzle from a cloud); it is
## ignored by the other elements. Returns what happened and anything that could
## not be written into the grid.
func apply(grid: GroundGrid, cell: int, element_id: String, amount: int, tick: int) -> Result:
	var result: Result = Result.new()
	if grid == null or cell < 0 or cell >= GroundGrid.CELL_COUNT:
		return result
	var state: int = _state_at(grid, cell)
	result.state = state
	var element_index: int = _element_index(element_id)
	if element_index < 0:
		return result
	var action: int = _action_by[state * _ELEMENT_COUNT + element_index]
	result.action = action
	_perform(grid, cell, action, amount, tick, result)
	return result


## Whether cell is a live puddle at grid step tick: struck by lightning and
## still within live_puddle_s seconds of the strike.
func is_live(cell: int, tick: int) -> bool:
	if cell < 0 or cell >= GroundGrid.CELL_COUNT:
		return false
	return tick < _live_until[cell]


func _build_table() -> void:
	table.clear()
	_action_by.resize(_STATE_COUNT * _ELEMENT_COUNT)
	_action_by.fill(Action.NOTHING)
	_add_row(GroundState.DRY, "drizzle", Action.WET, "damp, then a puddle")
	_add_row(GroundState.DRY, "breeze", Action.NOTHING, "nothing")
	_add_row(GroundState.DRY, "sun", Action.WARMS, "warm")
	_add_row(GroundState.DRY, "frost", Action.LAYS_SNOW, "snow")
	_add_row(GroundState.DRY, "fog", Action.DAMP_SLOWS, "damp, slowly")
	_add_row(GroundState.DRY, "thunder", Action.SCORCH, "scorch mark")
	_add_row(GroundState.PUDDLE, "drizzle", Action.WET, "deeper, runs downhill")
	_add_row(GroundState.PUDDLE, "breeze", Action.DRIES, "dries slowly")
	_add_row(GroundState.PUDDLE, "sun", Action.STEAMS, "steams into a small fog patch")
	_add_row(GroundState.PUDDLE, "frost", Action.FREEZES, "ice")
	_add_row(GroundState.PUDDLE, "fog", Action.NOTHING, "nothing")
	_add_row(GroundState.PUDDLE, "thunder", Action.LIVE, "live for 3 s")
	_add_row(GroundState.ICE, "drizzle", Action.WET, "wet ice, worse")
	_add_row(GroundState.ICE, "breeze", Action.NOTHING, "nothing")
	_add_row(GroundState.ICE, "sun", Action.THAWS, "puddle")
	_add_row(GroundState.ICE, "frost", Action.THICKENS, "thicker")
	_add_row(GroundState.ICE, "fog", Action.NOTHING, "nothing")
	_add_row(GroundState.ICE, "thunder", Action.CRACKS, "cracks into a puddle")
	_add_row(GroundState.SNOW, "drizzle", Action.SLUSH, "slush, then a puddle")
	_add_row(GroundState.SNOW, "breeze", Action.DRIFTS, "drifts downwind")
	_add_row(GroundState.SNOW, "sun", Action.MELTS, "melts to a puddle")
	_add_row(GroundState.SNOW, "frost", Action.DEEPENS, "deeper")
	_add_row(GroundState.SNOW, "fog", Action.NOTHING, "nothing")
	_add_row(GroundState.SNOW, "thunder", Action.CRATER, "small crater")


func _add_row(state: int, element_id: String, action: int, text: String) -> void:
	var element_index: int = _element_index(element_id)
	assert(element_index >= 0, "unknown element id in the reaction table: %s" % element_id)
	var reaction: Reaction = Reaction.new()
	reaction.state = state
	reaction.state_id = _STATE_IDS[state]
	reaction.element_id = element_id
	reaction.action = action
	reaction.action_id = _ACTION_IDS[action]
	reaction.text = text
	table.append(reaction)
	_action_by[state * _ELEMENT_COUNT + element_index] = action


func _state_at(grid: GroundGrid, cell: int) -> int:
	if grid.snow[cell] >= _ground.snow_cover:
		return GroundState.SNOW
	if grid.wet[cell] >= _ground.ice_wet and grid.temp[cell] <= _ground.ice_temp:
		return GroundState.ICE
	if grid.wet[cell] > _ground.puddle_wet:
		return GroundState.PUDDLE
	return GroundState.DRY


func _element_index(element_id: String) -> int:
	for index: int in _ELEMENT_IDS.size():
		if _ELEMENT_IDS[index] == element_id:
			return index
	return -1


func _perform(grid: GroundGrid, cell: int, action: int, amount: int, tick: int, result: Result) -> void:
	match action:
		Action.WET:
			result.changed = _add_wet(grid, cell, amount)
		Action.DRIES:
			if _due(tick, _rx.breeze_dry_every_steps):
				result.changed = _remove_wet(grid, cell, _rx.breeze_dry_wet) > 0
		Action.WARMS:
			result.changed = _warm(grid, cell, _rx.sun_warm_temp)
		Action.LAYS_SNOW, Action.DEEPENS:
			result.changed = _add_snow(grid, cell, _rx.frost_snow)
		Action.DAMP_SLOWS:
			if _due(tick, _rx.fog_damp_every_steps):
				result.changed = _damp(grid, cell, _rx.fog_damp_wet)
		Action.SCORCH:
			result.scorch_cell = cell
		Action.STEAMS:
			_steam(grid, cell, result)
		Action.FREEZES:
			if grid.temp[cell] != _ground.ice_temp:
				grid.temp[cell] = _ground.ice_temp
				result.changed = true
		Action.LIVE:
			_flood(grid, cell, tick, result)
		Action.THAWS, Action.CRACKS:
			_thaw(grid, cell, result)
		Action.THICKENS:
			result.changed = _add_wet(grid, cell, _rx.frost_thicken_wet)
		Action.SLUSH:
			result.changed = _melt_snow(grid, cell, amount) > 0
		Action.DRIFTS:
			result.changed = _drift(grid, cell, _rx.breeze_drift_snow) > 0
		Action.MELTS:
			_sun_melt(grid, cell, result)
		Action.CRATER:
			_crater(grid, cell, result)
		_:
			pass


## Drizzle and thicker ice add water through the grid's own cap.
func _add_wet(grid: GroundGrid, cell: int, amount: int) -> bool:
	return grid.add_water(cell, amount) > 0


## Fog wets ground up to the puddle line and no further: "damp, slowly" in
## DESIGN 6 means fog alone never makes a puddle.
func _damp(grid: GroundGrid, cell: int, amount: int) -> bool:
	var room: int = mini(_ground.puddle_wet, _ground.wet_max) - grid.wet[cell]
	var added: int = mini(amount, room)
	if added <= 0:
		return false
	grid.wet[cell] += added
	return true


## Drying and steaming take water out of the grid; it is counted in evaporated,
## the grid's only tally of water that has left.
func _remove_wet(grid: GroundGrid, cell: int, amount: int) -> int:
	if amount <= 0:
		return 0
	var removed: int = mini(grid.wet[cell], amount)
	if removed <= 0:
		return 0
	grid.wet[cell] -= removed
	grid.evaporated += removed
	return removed


func _warm(grid: GroundGrid, cell: int, amount: int) -> bool:
	if amount <= 0:
		return false
	var before: int = grid.temp[cell]
	var after: int = clampi(before + amount, _ground.temp_min, _ground.temp_max)
	if after == before:
		return false
	grid.temp[cell] = after
	return true


func _add_snow(grid: GroundGrid, cell: int, amount: int) -> bool:
	if amount <= 0:
		return false
	var added: int = mini(amount, _ground.snow_max - grid.snow[cell])
	if added <= 0:
		return false
	grid.snow[cell] += added
	return true


## Melts up to amount snow into the same amount of wet, as far as wet has room.
func _melt_snow(grid: GroundGrid, cell: int, amount: int) -> int:
	if amount <= 0:
		return 0
	var room: int = _ground.wet_max - grid.wet[cell]
	var melt: int = mini(mini(grid.snow[cell], amount), room)
	if melt <= 0:
		return 0
	grid.snow[cell] -= melt
	grid.wet[cell] += melt
	return melt


func _steam(grid: GroundGrid, cell: int, result: Result) -> void:
	if _remove_wet(grid, cell, _rx.sun_steam_wet) <= 0:
		return
	result.changed = true
	var patch: FogPatch = FogPatch.new()
	patch.cell = cell
	patch.radius_m = _rx.fog_patch_radius_m
	patch.density = _rx.fog_patch_density
	result.fog = patch


## Ice thaws to ice_temp + 1: a frozen puddle (wet above puddle_wet) is a puddle
## again; thin ice is merely wet ground.
func _thaw(grid: GroundGrid, cell: int, result: Result) -> void:
	var target: int = mini(_ground.ice_temp + 1, _ground.temp_max)
	if grid.temp[cell] < target:
		grid.temp[cell] = target
		result.changed = true


## Sun melts snow into water. Once the snow cover is gone, the meltwater is
## lifted just above ice_temp so a freezing cell becomes a puddle, not ice.
func _sun_melt(grid: GroundGrid, cell: int, result: Result) -> void:
	if _melt_snow(grid, cell, _rx.sun_melt_snow) <= 0:
		return
	result.changed = true
	if grid.snow[cell] < _ground.snow_cover and grid.temp[cell] <= _ground.ice_temp:
		grid.temp[cell] = mini(_ground.ice_temp + 1, _ground.temp_max)


## Breeze drifts snow to the cell's down neighbour, the one direction the grid
## has. With no lower neighbour (down == -1) the snow stays where it is.
func _drift(grid: GroundGrid, cell: int, amount: int) -> int:
	var to: int = grid.down[cell]
	if to < 0 or amount <= 0:
		return 0
	var moved: int = mini(mini(grid.snow[cell], amount), _ground.snow_max - grid.snow[to])
	if moved <= 0:
		return 0
	grid.snow[cell] -= moved
	grid.snow[to] += moved
	return moved


func _crater(grid: GroundGrid, cell: int, result: Result) -> void:
	var removed: int = mini(grid.snow[cell], _rx.thunder_crater_snow)
	if removed > 0:
		grid.snow[cell] -= removed
		result.changed = true
	result.crater_cell = cell


func _due(tick: int, every_steps: int) -> bool:
	if every_steps <= 1:
		return true
	return posmod(tick, every_steps) == 0


## Floods from start through connected puddle cells, north, west, east, south
## (the grid's neighbour order), at most thunder_flood_max_cells of them, and
## marks each live for live_puddle_s seconds. Ice and dry cells do not conduct:
## they are not puddles, so the flood never enters them.
func _flood(grid: GroundGrid, start: int, tick: int, result: Result) -> void:
	var limit: int = mini(_rx.thunder_flood_max_cells, GroundGrid.CELL_COUNT)
	if limit <= 0:
		return
	_stamp += 1
	var stamp: int = _stamp
	var queue: PackedInt32Array = PackedInt32Array()
	queue.resize(limit)
	queue[0] = start
	_seen[start] = stamp
	var head: int = 0
	var tail: int = 1
	var until: int = tick + _live_ticks
	while head < tail:
		var cell: int = queue[head]
		head += 1
		_live_until[cell] = until
		result.live_cells.append(cell)
		if tail >= limit:
			continue
		var x: int = cell % GroundGrid.SIZE
		var y: int = cell / GroundGrid.SIZE
		if y > 0 and tail < limit and _can_flood(grid, cell - GroundGrid.SIZE, stamp):
			_seen[cell - GroundGrid.SIZE] = stamp
			queue[tail] = cell - GroundGrid.SIZE
			tail += 1
		if x > 0 and tail < limit and _can_flood(grid, cell - 1, stamp):
			_seen[cell - 1] = stamp
			queue[tail] = cell - 1
			tail += 1
		if x + 1 < GroundGrid.SIZE and tail < limit and _can_flood(grid, cell + 1, stamp):
			_seen[cell + 1] = stamp
			queue[tail] = cell + 1
			tail += 1
		if y + 1 < GroundGrid.SIZE and tail < limit and _can_flood(grid, cell + GroundGrid.SIZE, stamp):
			_seen[cell + GroundGrid.SIZE] = stamp
			queue[tail] = cell + GroundGrid.SIZE
			tail += 1


func _can_flood(grid: GroundGrid, cell: int, stamp: int) -> bool:
	if _seen[cell] == stamp:
		return false
	return _state_at(grid, cell) == GroundState.PUDDLE
