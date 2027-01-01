extends GutTest
## P1.2: GroundGrid, ARCHITECTURE 4. Wet, temperature and snow on a 96 by 96
## grid of 1 m cells, stepped 5 times a second.

const SEED: int = 20270101
const BOTTOM_ROW: int = GroundGrid.SIZE * (GroundGrid.SIZE - 1)

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	assert_not_null(_content.tuning.ground)


func _plain_slope() -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	for y: int in GroundGrid.SIZE:
		for x: int in GroundGrid.SIZE:
			heights[_cell(x, y)] = (GroundGrid.SIZE - 1 - y) * 10
	return heights


func _flat() -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	return heights


func _bowl(center: Vector2i) -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	for y: int in GroundGrid.SIZE:
		for x: int in GroundGrid.SIZE:
			var dx: int = x - center.x
			var dy: int = y - center.y
			heights[_cell(x, y)] = dx * dx + dy * dy
	return heights


func _cell(x: int, y: int) -> int:
	return y * GroundGrid.SIZE + x


func _grid(heights: PackedInt32Array, seed_value: int = SEED) -> GroundGrid:
	return GroundGrid.new(_content, heights, seed_value)


func _cells_within(center: Vector2i, radius_sq: int) -> PackedInt32Array:
	var cells: PackedInt32Array = PackedInt32Array()
	for y: int in GroundGrid.SIZE:
		for x: int in GroundGrid.SIZE:
			if Vector2i(x, y).distance_squared_to(center) <= radius_sq:
				cells.append(_cell(x, y))
	return cells


func _storm_cells(center: Vector2i) -> PackedInt32Array:
	return _cells_within(center, 6)


func _diff(first: PackedInt32Array, second: PackedInt32Array, label: String) -> String:
	for i: int in GroundGrid.CELL_COUNT:
		if first[i] != second[i]:
			return "%s cell %d: %d != %d" % [label, i, first[i], second[i]]
	return ""


func _assert_same_state(first: GroundGrid, second: GroundGrid) -> void:
	assert_eq(_diff(first.wet, second.wet, "wet"), "", "wet arrays differ")
	assert_eq(_diff(first.temp, second.temp, "temp"), "", "temp arrays differ")
	assert_eq(_diff(first.snow, second.snow, "snow"), "", "snow arrays differ")
	assert_eq(first.state_hash(), second.state_hash(), "state hashes differ")


func test_plain_slope_down_and_lowest_first_order() -> void:
	var grid: GroundGrid = _grid(_plain_slope())
	var wrong: int = 0
	for y: int in GroundGrid.SIZE:
		for x: int in GroundGrid.SIZE:
			var i: int = _cell(x, y)
			var expected: int = i + GroundGrid.SIZE if y + 1 < GroundGrid.SIZE else -1
			if grid.down[i] != expected:
				wrong += 1
	assert_eq(wrong, 0, "down is the cell below on a plain slope, or -1 on the last row")
	assert_eq(grid.down[0], GroundGrid.SIZE)
	assert_eq(grid.down[BOTTOM_ROW + 5], -1)
	assert_eq(grid.order.size(), GroundGrid.CELL_COUNT)
	assert_eq(grid.order[0], BOTTOM_ROW)
	assert_eq(grid.order[GroundGrid.SIZE - 1], BOTTOM_ROW + GroundGrid.SIZE - 1)
	assert_eq(grid.order[GroundGrid.SIZE], BOTTOM_ROW - GroundGrid.SIZE)
	assert_eq(grid.order[GroundGrid.CELL_COUNT - 1], GroundGrid.SIZE - 1)


func test_flat_ground_has_no_downhill_and_holds_water() -> void:
	var grid: GroundGrid = _grid(_flat())
	var downhill: int = 0
	for i: int in GroundGrid.CELL_COUNT:
		if grid.down[i] != -1:
			downhill += 1
	assert_eq(downhill, 0, "flat ground has no lower neighbour anywhere")
	assert_eq(grid.order[0], 0)
	assert_eq(grid.order[GroundGrid.CELL_COUNT - 1], GroundGrid.CELL_COUNT - 1)
	var cell: int = _cell(30, 30)
	grid.temp[cell] = -10
	assert_eq(grid.add_water(cell, 200), 200)
	for tick: int in range(1, 11):
		grid.step(tick)
	assert_eq(grid.wet[cell], 200, "water stays where there is nowhere lower to go")
	assert_eq(grid.water_total(), 200)
	assert_eq(grid.evaporated, 0)


func test_bowl_down_follows_the_height_map() -> void:
	var center: Vector2i = Vector2i(40, 70)
	var heights: PackedInt32Array = _bowl(center)
	var grid: GroundGrid = _grid(heights)
	var sinks: int = 0
	var wrong: int = 0
	for i: int in GroundGrid.CELL_COUNT:
		var d: int = grid.down[i]
		if d == -1:
			sinks += 1
		elif heights[d] >= heights[i]:
			wrong += 1
	assert_eq(wrong, 0, "every down must be strictly lower")
	assert_eq(sinks, 1, "a bowl has one sink")
	assert_eq(grid.down[_cell(center.x, center.y)], -1)
	assert_eq(grid.down[_cell(center.x, center.y - 1)], _cell(center.x, center.y))
	assert_eq(grid.down[_cell(41, 71)], _cell(41, 70), "equal low neighbours go to the lower index")
	assert_eq(grid.order[0], _cell(center.x, center.y), "the sink is stepped first")


func test_bowl_water_collects_at_the_sink() -> void:
	var center: Vector2i = Vector2i(40, 70)
	var heights: PackedInt32Array = _bowl(center)
	var grid: GroundGrid = _grid(heights)
	for y: int in range(50, 72):
		grid.temp[_cell(40, y)] = -39
	var source: int = _cell(40, 55)
	var added: int = 0
	for tick: int in range(1, 101):
		added += grid.add_water(source, 255)
		grid.step(tick)
	var outside: int = 0
	var uphill: int = 0
	var below: int = 0
	for i: int in GroundGrid.CELL_COUNT:
		if grid.wet[i] == 0:
			continue
		var x: int = i % GroundGrid.SIZE
		var y: int = i / GroundGrid.SIZE
		if x != 40:
			outside += grid.wet[i]
		elif y < 55:
			uphill += grid.wet[i]
		elif y > 70:
			below += grid.wet[i]
	assert_eq(outside, 0, "no water leaves the column")
	assert_eq(uphill, 0, "no water climbs uphill")
	assert_eq(below, 0, "no water passes the sink")
	assert_eq(grid.wet[_cell(40, 70)], 255, "the sink fills to the top")
	var filled: int = 0
	for y: int in range(55, 71):
		if grid.wet[_cell(40, y)] == 255:
			filled += 1
	assert_eq(filled, 16, "the 16 cells from the source down to the sink fill to the top")
	assert_eq(added, 16 * 255)
	assert_eq(grid.evaporated, 0)
	assert_eq(grid.water_total(), added)


func test_puddle_water_moves_one_cell_per_step() -> void:
	var grid: GroundGrid = _grid(_plain_slope())
	var x: int = 10
	var source: int = _cell(x, 5)
	var below_cell: int = _cell(x, 6)
	var further: int = _cell(x, 7)
	grid.temp[source] = -10
	grid.temp[below_cell] = -10
	grid.temp[further] = -10
	grid.wet[source] = 255
	grid.wet[below_cell] = 100
	grid.step(1)
	assert_eq(grid.wet[source], 184, "source moves ((255 - 120) >> 1) + 4 = 71")
	assert_eq(grid.wet[below_cell], 171, "the lower cell is stepped first, so it keeps the 71 it gets")
	assert_eq(grid.wet[further], 0, "water does not move two cells in one step")
	grid.step(2)
	assert_eq(grid.wet[source], 148)
	assert_eq(grid.wet[below_cell], 178)
	assert_eq(grid.wet[further], 29)
	assert_eq(grid.wet[_cell(x - 1, 6)], 0)
	assert_eq(grid.wet[_cell(x + 1, 6)], 0)


func test_runoff_threshold_is_puddle_wet_from_content() -> void:
	var puddle: int = _content.tuning.ground.puddle_wet
	assert_eq(puddle, 120, "ARCHITECTURE 4: the grid reads this from content")
	var held: GroundGrid = _grid(_plain_slope())
	held.temp[_cell(10, 5)] = -10
	held.wet[_cell(10, 5)] = puddle
	held.step(1)
	assert_eq(held.wet[_cell(10, 5)], puddle, "wet exactly at the puddle line does not move")
	assert_eq(held.wet[_cell(10, 6)], 0)
	var moved: GroundGrid = _grid(_plain_slope())
	moved.temp[_cell(10, 5)] = -10
	moved.wet[_cell(10, 5)] = puddle + 1
	moved.step(1)
	assert_eq(moved.wet[_cell(10, 5)], puddle + 1 - 4)
	assert_eq(moved.wet[_cell(10, 6)], 4)
	assert_eq(moved.wet[_cell(10, 7)], 0)


func test_ice_blocks_runoff_at_ice_temp_from_content() -> void:
	var ice_temp: int = _content.tuning.ground.ice_temp
	assert_eq(ice_temp, -40, "ARCHITECTURE 4: the grid reads this from content")
	var frozen: GroundGrid = _grid(_plain_slope())
	frozen.temp[_cell(10, 5)] = ice_temp
	frozen.wet[_cell(10, 5)] = 255
	frozen.step(1)
	assert_eq(frozen.wet[_cell(10, 5)], 255, "at ice_temp a puddle does not run off")
	assert_eq(frozen.wet[_cell(10, 6)], 0)
	var thawed: GroundGrid = _grid(_plain_slope())
	thawed.temp[_cell(10, 5)] = ice_temp + 1
	thawed.wet[_cell(10, 5)] = 255
	thawed.step(1)
	assert_eq(thawed.wet[_cell(10, 5)], 184, "one degree above ice_temp it runs")
	assert_eq(thawed.wet[_cell(10, 6)], 71)


func test_runoff_is_capped_by_room_downstream() -> void:
	var top: int = _cell(10, 94)
	var bottom: int = _cell(10, 95)
	var full: GroundGrid = _grid(_plain_slope())
	full.temp[top] = -10
	full.temp[bottom] = -10
	full.wet[top] = 255
	full.wet[bottom] = 255
	full.step(1)
	assert_eq(full.wet[top], 255, "a full downstream cell has no room, so nothing moves")
	assert_eq(full.wet[bottom], 255)
	var partly: GroundGrid = _grid(_plain_slope())
	partly.temp[top] = -10
	partly.temp[bottom] = -10
	partly.wet[top] = 255
	partly.wet[bottom] = 200
	partly.step(1)
	assert_eq(partly.wet[top], 200, "71 would move, but only 55 fits")
	assert_eq(partly.wet[bottom], 255)


func test_snow_melts_into_water() -> void:
	var grid: GroundGrid = _grid(_flat())
	var cell: int = _cell(20, 20)
	grid.snow[cell] = 10
	grid.temp[cell] = 5
	for tick: int in range(1, 6):
		grid.step(tick)
	assert_eq(grid.snow[cell], 5, "one snow unit melts each step")
	assert_eq(grid.wet[cell] + grid.evaporated, 5, "melted snow became wet or evaporated")
	for tick: int in range(6, 17):
		grid.step(tick)
	assert_eq(grid.snow[cell], 0)
	assert_eq(grid.wet[cell], 9, "10 melted, and one of the 16 steps evaporated one")
	assert_eq(grid.evaporated, 1)
	assert_eq(grid.temp[cell], 3, "two cooling steps in 16: 5 to 3")
	assert_eq(grid.water_total(), 9)


func test_snow_does_not_melt_when_cold_or_cell_is_full() -> void:
	var cold: GroundGrid = _grid(_flat())
	var cold_cell: int = _cell(20, 20)
	cold.snow[cold_cell] = 5
	cold.temp[cold_cell] = 0
	for tick: int in range(1, 11):
		cold.step(tick)
	assert_eq(cold.snow[cold_cell], 5, "snow needs temp above zero to melt")
	assert_eq(cold.wet[cold_cell], 0)
	assert_eq(cold.evaporated, 0)
	var full: GroundGrid = _grid(_flat())
	var full_cell: int = _cell(20, 20)
	full.snow[full_cell] = 5
	full.temp[full_cell] = 5
	full.wet[full_cell] = 255
	full.step(1)
	assert_eq(full.snow[full_cell], 5, "a full cell has no room for melt water")
	assert_true(full.wet[full_cell] >= 254, "the full cell is still full after one step")
	assert_eq(full.wet[full_cell] + full.evaporated, 255)


func test_evaporation_is_one_step_in_sixteen_when_wet_and_above_zero() -> void:
	var grid: GroundGrid = _grid(_flat())
	var warm: int = _cell(10, 10)
	var cold: int = _cell(12, 10)
	var empty: int = _cell(14, 10)
	var hot: int = _cell(16, 10)
	grid.wet[warm] = 10
	grid.temp[warm] = 0
	grid.wet[cold] = 10
	grid.temp[cold] = -20
	grid.temp[empty] = 0
	grid.wet[hot] = 10
	grid.temp[hot] = 10
	for tick: int in range(1, 17):
		grid.step(tick)
	assert_eq(grid.wet[warm], 9, "one step in sixteen evaporates one unit at temp 0")
	assert_eq(grid.temp[warm], 0)
	assert_eq(grid.wet[cold], 10, "below zero nothing evaporates")
	assert_eq(grid.temp[cold], -18, "two cooling steps in sixteen")
	assert_eq(grid.wet[empty], 0, "a dry cell evaporates nothing")
	assert_eq(grid.wet[hot], 9)
	assert_eq(grid.temp[hot], 8)
	assert_eq(grid.evaporated, 2)


func test_temperature_moves_one_step_in_eight_toward_zero() -> void:
	var grid: GroundGrid = _grid(_flat())
	var hot: int = _cell(5, 5)
	var freezing: int = _cell(6, 5)
	var still: int = _cell(7, 5)
	grid.temp[hot] = 100
	grid.temp[freezing] = -100
	grid.temp[still] = 0
	for tick: int in range(1, 9):
		grid.step(tick)
	assert_eq(grid.temp[hot], 99, "one degree in eight steps from 100")
	assert_eq(grid.temp[freezing], -99, "one degree in eight steps from -100")
	for tick: int in range(9, 17):
		grid.step(tick)
	assert_eq(grid.temp[hot], 98)
	assert_eq(grid.temp[freezing], -98)
	assert_eq(grid.temp[still], 0)


func test_add_water_clamps_to_the_content_maximum_and_returns_what_it_stored() -> void:
	var grid: GroundGrid = _grid(_flat())
	var wet_max: int = _content.tuning.ground.wet_max
	assert_eq(wet_max, 255)
	var cell: int = _cell(20, 20)
	assert_eq(grid.add_water(cell, 100), 100)
	assert_eq(grid.wet[cell], 100)
	assert_eq(grid.add_water(cell, 200), wet_max - 100)
	assert_eq(grid.wet[cell], wet_max)
	assert_eq(grid.add_water(cell, 10), 0)
	assert_eq(grid.add_water(cell, 0), 0)
	assert_eq(grid.add_water(cell, -5), 0)
	assert_eq(grid.add_water(-1, 5), 0)
	assert_eq(grid.add_water(GroundGrid.CELL_COUNT, 5), 0)
	assert_eq(grid.wet[cell], wet_max)
	assert_eq(grid.water_total(), wet_max)


func test_water_is_conserved_apart_from_what_is_added_and_evaporated() -> void:
	var grid: GroundGrid = _grid(_plain_slope())
	for x: int in range(40, 50):
		for y: int in range(0, 3):
			var snowy: int = _cell(x, y)
			grid.snow[snowy] = 50
			grid.temp[snowy] = 30
	var initial: int = grid.water_total()
	assert_eq(initial, 10 * 3 * 50, "the grid starts with the snow")
	var storm: PackedInt32Array = _storm_cells(Vector2i(48, 8))
	var added: int = 0
	for tick: int in range(1, 101):
		for cell: int in storm:
			added += grid.add_water(cell, 8)
		grid.step(tick)
	var total: int = grid.water_total()
	assert_gt(added, 0)
	assert_gt(grid.evaporated, 0, "some water evaporated, so the test is not trivial")
	assert_eq(grid.evaporated, initial + added - total)
	assert_eq(total + grid.evaporated, initial + added, "water is conserved apart from what is added and evaporated")


func test_large_storm_runoff_is_twelve_to_twentyfive_metres_after_20_s() -> void:
	var grid: GroundGrid = _grid(_plain_slope())
	var center: Vector2i = Vector2i(48, 8)
	var storm: PackedInt32Array = _storm_cells(center)
	assert_eq(storm.size(), 21, "a 2.5 m storm covers 21 cells")
	for second: int in range(1, 21):
		for _s: int in 5:
			for cell: int in storm:
				grid.add_water(cell, 8)
			grid.step((second - 1) * 5 + _s + 1)
		if second == 10 or second == 20:
			var far: int = 0
			for y: int in GroundGrid.SIZE:
				if grid.wet[_cell(center.x, y)] >= 64:
					far = y
			var across: int = 0
			for x: int in GroundGrid.SIZE:
				if grid.wet[_cell(x, 14)] >= 64:
					across += 1
			print("grid: after %d s of storm, runoff reaches %d m below its edge, %d m wide" % [second, far - 10, across])
			if second == 20:
				assert_true(far - 10 >= 12 and far - 10 <= 25, "after 20 s runoff is %d m below the storm's edge (expected 12 to 25)" % (far - 10))


func _determinism_setup(grid: GroundGrid) -> void:
	for y: int in range(4, 8):
		for x: int in range(45, 49):
			var cell: int = _cell(x, y)
			grid.wet[cell] = 130 + ((x * 7 + y * 13) % 120)
			grid.temp[cell] = ((x * 11 + y * 5) % 201) - 100
			grid.snow[cell] = (x * 3 + y * 7) % 50


func _run_2000(grid: GroundGrid) -> void:
	var rain: PackedInt32Array = _cells_within(Vector2i(46, 6), 3)
	assert_eq(rain.size(), 9, "the rain covers a 2 m patch")
	for tick: int in range(1, 2001):
		for cell: int in rain:
			grid.add_water(cell, 2)
		grid.step(tick)


func test_two_runs_of_2000_steps_from_one_seed_have_equal_hashes() -> void:
	var first: GroundGrid = _grid(_plain_slope(), 7)
	_determinism_setup(first)
	_run_2000(first)
	var second: GroundGrid = _grid(_plain_slope(), 7)
	_determinism_setup(second)
	_run_2000(second)
	print("grid: hash after 2,000 steps from seed 7: first %d, second %d" % [first.state_hash(), second.state_hash()])
	assert_eq(first.state_hash(), second.state_hash(), "the same seed and the same steps give the same state")
	assert_eq(first.water_total(), second.water_total())
	assert_eq(first.evaporated, second.evaporated)
	assert_ne(first.state_hash(), 0)
	assert_gt(first.evaporated, 0, "2,000 steps dried something")
	assert_gt(first.water_total(), 0, "water is still on the grid")


func test_different_seeds_change_the_state() -> void:
	var first: GroundGrid = _grid(_plain_slope(), 7)
	_determinism_setup(first)
	_run_2000(first)
	var other: GroundGrid = _grid(_plain_slope(), 8)
	_determinism_setup(other)
	_run_2000(other)
	print("grid: hash after 2,000 steps from seed 8: %d" % other.state_hash())
	assert_ne(first.state_hash(), other.state_hash(), "the seed sets the drying phases, so another seed dries differently")


func test_state_hash_matches_golden_and_notices_each_array() -> void:
	var grid: GroundGrid = _grid(_flat())
	assert_eq(grid.state_hash(), 1164413893687939877, "FNV-1a of an empty grid, fixed for every run")
	var first: int = 0
	var last: int = GroundGrid.CELL_COUNT - 1
	grid.wet[first] = 7
	grid.temp[first] = -3
	grid.snow[first] = 5
	grid.wet[last] = 255
	grid.temp[last] = 100
	grid.snow[last] = 1
	assert_eq(grid.state_hash(), 6193740857482851458, "FNV-1a of the same two cells, fixed for every run")
	grid.wet[first] = 8
	assert_ne(grid.state_hash(), 6193740857482851458, "wet is in the hash")
	grid.wet[first] = 7
	grid.temp[first] = -2
	assert_ne(grid.state_hash(), 6193740857482851458, "temp is in the hash")
	grid.temp[first] = -3
	grid.snow[first] = 6
	assert_ne(grid.state_hash(), 6193740857482851458, "snow is in the hash")
	grid.snow[first] = 5
	assert_eq(grid.state_hash(), 6193740857482851458)


func test_a_step_delta_reports_only_the_cells_it_changed() -> void:
	var grid: GroundGrid = _grid(_flat())
	var cell: int = BOTTOM_ROW + 50
	grid.wet[cell] = 200
	for tick: int in range(1, 17):
		grid.step(tick)
	var delta: GroundDelta = grid.take_delta()
	assert_eq(delta.size(), 1, "only one cell changed, once in sixteen steps it evaporated")
	assert_eq(delta.cells[0], cell)
	assert_eq(delta.wet[0], 199)
	assert_eq(delta.temp[0], 0)
	assert_eq(delta.snow[0], 0)
	assert_true(grid.take_delta().is_empty(), "taking the delta clears it")


func _shared_initial(grid: GroundGrid) -> void:
	for y: int in range(0, 3):
		var cell: int = _cell(48, y)
		grid.snow[cell] = 20
		grid.temp[cell] = 20


func test_applying_deltas_to_an_old_copy_gives_the_new_state() -> void:
	var heights: PackedInt32Array = _plain_slope()
	var live: GroundGrid = _grid(heights, 11)
	var older: GroundGrid = _grid(heights, 11)
	_shared_initial(live)
	_shared_initial(older)
	var discard: GroundDelta = live.take_delta()
	assert_gt(discard.size(), 0, "the shared start differs from an empty grid")
	var storm: PackedInt32Array = _storm_cells(Vector2i(48, 8))
	var changed: int = 0
	for tick: int in range(1, 121):
		for cell: int in storm:
			live.add_water(cell, 8)
		if tick % 20 == 0:
			# Direct writes to all three arrays must reach the delta as well.
			live.wet[4000 + tick] = 44
			live.temp[5000 + tick] = 33
			live.snow[6000 + tick] = 7
		live.step(tick)
		var delta: GroundDelta = live.take_delta()
		changed += delta.size()
		older.apply_delta(delta)
		if tick == 1:
			_assert_same_state(live, older)
	_assert_same_state(live, older)
	assert_gt(changed, 100)


func _ms_per_step(grid: GroundGrid, steps: int) -> float:
	var before: int = Time.get_ticks_usec()
	for tick: int in range(1, steps + 1):
		grid.step(tick)
	return float(Time.get_ticks_usec() - before) / float(steps) / 1000.0


func test_step_cost_is_printed_and_fits_the_5_hz_budget() -> void:
	var patch: GroundGrid = _grid(_plain_slope())
	var patch_cells: PackedInt32Array = _cells_within(Vector2i(48, 4), 100)
	assert_eq(patch_cells.size(), 245, "a 10 cell radius patch at row 4 touches the top edge")
	for cell: int in patch_cells:
		patch.wet[cell] = 255
	var patch_initial: int = patch.water_total()
	var patch_ms: float = _ms_per_step(patch, 60)
	print("grid: 96x96 one soaked patch, active cells only      %.2f ms per step" % patch_ms)
	assert_gt(patch_ms, 0.0)
	assert_lt(patch_ms, 200.0, "one step must fit the 5 Hz budget of 200 ms")
	assert_gt(patch.evaporated, 0)
	assert_eq(patch.water_total() + patch.evaporated, patch_initial)

	var every: GroundGrid = _grid(_plain_slope())
	for cell: int in GroundGrid.CELL_COUNT:
		every.wet[cell] = 200
		every.temp[cell] = 30
		every.snow[cell] = 20
	var every_initial: int = every.water_total()
	var every_ms: float = _ms_per_step(every, 60)
	print("grid: 96x96 every cell wet                          %.2f ms per step" % every_ms)
	assert_gt(every_ms, 0.0)
	assert_lt(every_ms, 200.0, "one step must fit the 5 Hz budget of 200 ms")
	assert_gt(every.evaporated, 0)
	assert_eq(every.water_total() + every.evaporated, every_initial)
