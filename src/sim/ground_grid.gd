class_name GroundGrid
extends RefCounted
## ARCHITECTURE 4: the ground as a 96 by 96 grid of 1 m cells. Wet, temperature
## and snow are integers in packed arrays; no floats and no dictionaries in the
## step. Time comes in as tick (ARCHITECTURE: 5 steps a second), and the seed
## sets the drying phases. The step itself has no randomness.

const SIZE: int = 96
const CELL_COUNT: int = SIZE * SIZE
const FNV_OFFSET: int = -3750763034362895579
const FNV_PRIME: int = 1099511628211

## wet is 0 to wet_max, temp is temp_min to temp_max, snow is 0 to snow_max.
var wet: PackedInt32Array = PackedInt32Array()
var temp: PackedInt32Array = PackedInt32Array()
var snow: PackedInt32Array = PackedInt32Array()
## down[i] is the lowest neighbour of cell i (north, west, east, south, ties by
## lower index), or -1 when no neighbour is strictly lower.
var down: PackedInt32Array = PackedInt32Array()
## Cells lowest first, ties by lower index: the order step() visits them in.
var order: PackedInt32Array = PackedInt32Array()
## Wet units removed by evaporation since the grid was made. The only way
## water leaves the grid; snow melt moves water from snow to wet.
var evaporated: int = 0

var _puddle_wet: int = 0
var _ice_temp: int = 0
var _wet_max: int = 0
## Per-cell phases for the 1-in-16 evaporation and 1-in-8 cooling. Drawn once
## from the seed, so the same seed dries the same cells at the same ticks.
var _phase16: PackedInt32Array = PackedInt32Array()
var _phase8: PackedInt32Array = PackedInt32Array()
## The state as the last take_delta left it; a new grid starts at all zeros.
var _sent_wet: PackedInt32Array = PackedInt32Array()
var _sent_temp: PackedInt32Array = PackedInt32Array()
var _sent_snow: PackedInt32Array = PackedInt32Array()


## heights holds one integer height per cell, higher is higher ground.
## p_seed seeds the evaporation and cooling phases only.
func _init(p_content: Content, heights: PackedInt32Array, p_seed: int) -> void:
	assert(p_content != null and p_content.tuning != null and p_content.tuning.ground != null, "GroundGrid needs the ground tuning from Content")
	assert(heights.size() == CELL_COUNT, "GroundGrid needs one height per cell (%d)" % CELL_COUNT)
	var ground: TuningDef.Ground = p_content.tuning.ground
	_puddle_wet = ground.puddle_wet
	_ice_temp = ground.ice_temp
	_wet_max = ground.wet_max
	wet.resize(CELL_COUNT)
	temp.resize(CELL_COUNT)
	snow.resize(CELL_COUNT)
	down.resize(CELL_COUNT)
	order.resize(CELL_COUNT)
	_sent_wet.resize(CELL_COUNT)
	_sent_temp.resize(CELL_COUNT)
	_sent_snow.resize(CELL_COUNT)
	_phase16.resize(CELL_COUNT)
	_phase8.resize(CELL_COUNT)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = p_seed
	for i: int in CELL_COUNT:
		_phase16[i] = rng.randi() % 16
		_phase8[i] = rng.randi() & 7
	for y: int in SIZE:
		for x: int in SIZE:
			var i: int = y * SIZE + x
			var best: int = -1
			var best_height: int = heights[i]
			if y > 0 and heights[i - SIZE] < best_height:
				best = i - SIZE
				best_height = heights[i - SIZE]
			if x > 0 and heights[i - 1] < best_height:
				best = i - 1
				best_height = heights[i - 1]
			if x + 1 < SIZE and heights[i + 1] < best_height:
				best = i + 1
				best_height = heights[i + 1]
			if y + 1 < SIZE and heights[i + SIZE] < best_height:
				best = i + SIZE
				best_height = heights[i + SIZE]
			down[i] = best
	var indices: Array[int] = []
	for i: int in CELL_COUNT:
		indices.append(i)
	indices.sort_custom(func(a: int, b: int) -> bool:
		if heights[a] != heights[b]:
			return heights[a] < heights[b]
		return a < b
	)
	for k: int in CELL_COUNT:
		order[k] = indices[k]


## One of the five steps in a second, at the host's step number, starting at 1
## or any other integer: the phases only depend on tick plus the cell's phase.
## Steps only the cells that hold something, lowest first, so water moves one
## cell per step whatever the map.
func step(tick: int) -> void:
	var active: PackedInt32Array = PackedInt32Array()
	for k: int in CELL_COUNT:
		var i: int = order[k]
		if wet[i] != 0 or temp[i] != 0 or snow[i] != 0:
			active.append(i)
	for k: int in active.size():
		_step_cell(active[k], tick)


func _step_cell(i: int, tick: int) -> void:
	var w: int = wet[i]
	var t: int = temp[i]
	if w > _puddle_wet and t > _ice_temp:
		var d: int = down[i]
		if d >= 0:
			var room: int = _wet_max - wet[d]
			var move: int = ((w - _puddle_wet) >> 1) + 4
			if move > room:
				move = room
			if move > 0:
				w -= move
				wet[d] += move
	if snow[i] > 0 and t > 0 and w < _wet_max:
		snow[i] -= 1
		w += 1
	if w > 0 and t >= 0 and ((tick + _phase16[i]) % 16) == 0:
		w -= 1
		evaporated += 1
	if t != 0 and ((tick + _phase8[i]) & 7) == 0:
		temp[i] = t - signi(t)
	wet[i] = w


## Adds wet units to one cell, up to wet_max. Returns how many were stored, so
## a caller can tell what the ground took from a cloud's output.
func add_water(cell: int, amount: int) -> int:
	if amount <= 0 or cell < 0 or cell >= CELL_COUNT:
		return 0
	var added: int = amount
	var room: int = _wet_max - wet[cell]
	if added > room:
		added = room
	if added > 0:
		wet[cell] += added
	return added


## Every wet and snow unit on the grid.
func water_total() -> int:
	var total: int = 0
	for i: int in CELL_COUNT:
		total += wet[i] + snow[i]
	return total


## 64-bit FNV-1a over wet, temp and snow of every cell, in that order. The same
## integer for the same state on every run and every machine.
func state_hash() -> int:
	var h: int = FNV_OFFSET
	for i: int in CELL_COUNT:
		h = _mix(h, wet[i])
		h = _mix(h, temp[i])
		h = _mix(h, snow[i])
	return h


static func _mix(h: int, value: int) -> int:
	return (h ^ (value & 0xFFFFFFFF)) * FNV_PRIME


## The cells whose wet, temp or snow differs from what the last take_delta
## returned, with their current values. A new grid's last state is all zeros.
## Every change counts, whether it came from add_water, step or a direct write.
func take_delta() -> GroundDelta:
	var delta: GroundDelta = GroundDelta.new()
	for i: int in CELL_COUNT:
		var w: int = wet[i]
		var t: int = temp[i]
		var s: int = snow[i]
		if w != _sent_wet[i] or t != _sent_temp[i] or s != _sent_snow[i]:
			delta.cells.append(i)
			delta.wet.append(w)
			delta.temp.append(t)
			delta.snow.append(s)
			_sent_wet[i] = w
			_sent_temp[i] = t
			_sent_snow[i] = s
	return delta


## Copies the delta's cells and their values into this grid. Applying every
## delta in order to an older copy makes it exactly equal to the newer grid.
## The grid's own evaporated count is not touched: a copy does not step.
func apply_delta(delta: GroundDelta) -> void:
	var count: int = delta.cells.size()
	for k: int in count:
		var i: int = delta.cells[k]
		if i < 0 or i >= CELL_COUNT:
			continue
		wet[i] = delta.wet[k]
		temp[i] = delta.temp[k]
		snow[i] = delta.snow[k]
