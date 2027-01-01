extends GutTest
## P1.3: the 24 cells of the DESIGN 6 table, the lightning flood and live
## puddles. Every number asserted here is a value from content/tuning.json.

const SEED: int = 20270103

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	assert_not_null(_content.tuning.ground)
	assert_not_null(_content.tuning.reactions)


func _flat() -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	return heights


func _slope() -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	for y: int in GroundGrid.SIZE:
		for x: int in GroundGrid.SIZE:
			heights[_cell(x, y)] = (GroundGrid.SIZE - 1 - y) * 10
	return heights


func _cell(x: int, y: int) -> int:
	return y * GroundGrid.SIZE + x


func _flat_grid() -> GroundGrid:
	return GroundGrid.new(_content, _flat(), SEED)


func _slope_grid() -> GroundGrid:
	return GroundGrid.new(_content, _slope(), SEED)


func _reactions() -> Reactions:
	return Reactions.new(_content)


## A cell in the given ground state, with the starting numbers the cell tests
## expect: dry is damp-ish, puddle is wet 200, ice is a frozen puddle, snow is
## deep snow above ice_temp.
func _set_state(grid: GroundGrid, cell: int, state: int) -> void:
	grid.wet[cell] = 0
	grid.temp[cell] = 0
	grid.snow[cell] = 0
	match state:
		Reactions.GroundState.DRY:
			grid.wet[cell] = 10
		Reactions.GroundState.PUDDLE:
			grid.wet[cell] = 200
		Reactions.GroundState.ICE:
			grid.wet[cell] = 140
			grid.temp[cell] = -60
		Reactions.GroundState.SNOW:
			grid.snow[cell] = 200
			grid.temp[cell] = -20


func test_tuning_reactions_numbers() -> void:
	var ground: TuningDef.Ground = _content.tuning.ground
	assert_eq(ground.step_hz, 5, "the grid steps 5 times a second")
	var rx: TuningDef.ReactionTuning = _content.tuning.reactions
	assert_eq(rx.sun_warm_temp, 2)
	assert_eq(rx.sun_melt_snow, 8)
	assert_eq(rx.sun_steam_wet, 4)
	assert_eq(rx.frost_snow, 12)
	assert_eq(rx.frost_thicken_wet, 8)
	assert_eq(rx.breeze_dry_wet, 1)
	assert_eq(rx.breeze_dry_every_steps, 5)
	assert_eq(rx.breeze_drift_snow, 8)
	assert_eq(rx.fog_damp_wet, 1)
	assert_eq(rx.fog_damp_every_steps, 5)
	assert_almost_eq(rx.fog_patch_radius_m, 1.5, 0.0001)
	assert_eq(rx.fog_patch_density, 50)
	assert_eq(rx.thunder_flood_max_cells, 200)
	assert_eq(rx.thunder_crater_snow, 30)


# --- Dry row ---------------------------------------------------------------

func test_dry_drizzle_wets_then_puddles() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 10
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "drizzle", 8, 1)
	assert_eq(result.state, Reactions.GroundState.DRY)
	assert_eq(result.action, Reactions.Action.WET)
	assert_true(result.changed)
	assert_eq(grid.wet[cell], 18, "dry ground takes the drizzle: damp, then a puddle")
	assert_eq(grid.temp[cell], 0)
	assert_eq(grid.snow[cell], 0)
	for _call: int in 20:
		reactions.apply(grid, cell, "drizzle", 8, 2)
	assert_eq(grid.wet[cell], 178, "more rain reaches a puddle (wet above 120)")
	assert_gt(grid.wet[cell], _content.tuning.ground.puddle_wet)
	var deeper: Reactions.Result = reactions.apply(grid, cell, "drizzle", 8, 3)
	assert_eq(deeper.state, Reactions.GroundState.PUDDLE)
	assert_eq(deeper.action, Reactions.Action.WET)
	assert_eq(grid.wet[cell], 186, "and then the puddle is deeper")


func test_dry_breeze_does_nothing() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 10
	grid.temp[cell] = 15
	var before: int = grid.state_hash()
	var result: Reactions.Result = _reactions().apply(grid, cell, "breeze", 8, 1)
	assert_eq(result.state, Reactions.GroundState.DRY)
	assert_eq(result.action, Reactions.Action.NOTHING)
	assert_false(result.changed)
	assert_eq(grid.wet[cell], 10)
	assert_eq(grid.temp[cell], 15)
	assert_eq(grid.snow[cell], 0)
	assert_eq(grid.evaporated, 0)
	assert_eq(grid.state_hash(), before)


func test_dry_sun_warms() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 10
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "sun", 0, 1)
	assert_eq(result.state, Reactions.GroundState.DRY)
	assert_eq(result.action, Reactions.Action.WARMS)
	assert_true(result.changed)
	assert_eq(grid.temp[cell], 2, "sun_warm_temp = 2 per step")
	assert_eq(grid.wet[cell], 10, "warming does not dry the cell")
	assert_eq(grid.snow[cell], 0)
	grid.temp[cell] = 99
	reactions.apply(grid, cell, "sun", 0, 2)
	assert_eq(grid.temp[cell], 100, "warmth stops at temp_max = 100")
	var capped: Reactions.Result = reactions.apply(grid, cell, "sun", 0, 3)
	assert_false(capped.changed)
	assert_eq(grid.temp[cell], 100)


func test_dry_frost_lays_snow() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 10
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "frost", 0, 1)
	assert_eq(result.state, Reactions.GroundState.DRY)
	assert_eq(result.action, Reactions.Action.LAYS_SNOW)
	assert_true(result.changed)
	assert_eq(grid.snow[cell], 12, "frost_snow = 12 per step")
	assert_eq(grid.wet[cell], 10)
	assert_eq(grid.temp[cell], 0, "laying snow does not chill the cell by itself")
	for _call: int in 4:
		reactions.apply(grid, cell, "frost", 0, 2)
	assert_eq(grid.snow[cell], 60, "five calls reach snow_cover = 60")
	assert_eq(grid.snow[cell], _content.tuning.ground.snow_cover)


func test_dry_fog_damps_slowly() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 10
	var reactions: Reactions = _reactions()
	var early: Reactions.Result = reactions.apply(grid, cell, "fog", 0, 1)
	assert_eq(early.state, Reactions.GroundState.DRY)
	assert_eq(early.action, Reactions.Action.DAMP_SLOWS)
	assert_false(early.changed, "fog adds nothing between its every-5-step ticks")
	assert_eq(grid.wet[cell], 10)
	var due: Reactions.Result = reactions.apply(grid, cell, "fog", 0, 5)
	assert_true(due.changed)
	assert_eq(grid.wet[cell], 11, "fog_damp_wet = 1 every fog_damp_every_steps = 5")
	reactions.apply(grid, cell, "fog", 0, 6)
	assert_eq(grid.wet[cell], 11)
	reactions.apply(grid, cell, "fog", 0, 10)
	assert_eq(grid.wet[cell], 12)
	assert_eq(grid.temp[cell], 0)
	assert_eq(grid.snow[cell], 0)
	grid.wet[cell] = 119
	var last: Reactions.Result = reactions.apply(grid, cell, "fog", 0, 15)
	assert_true(last.changed)
	assert_eq(grid.wet[cell], 120, "fog wets up to the puddle line")
	var capped: Reactions.Result = reactions.apply(grid, cell, "fog", 0, 20)
	assert_false(capped.changed, "fog alone never makes a puddle")
	assert_eq(grid.wet[cell], 120)
	assert_eq(capped.state, Reactions.GroundState.DRY)


func test_dry_thunder_leaves_a_scorch_mark() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(30, 40)
	grid.wet[cell] = 10
	grid.temp[cell] = 5
	var before: int = grid.state_hash()
	var result: Reactions.Result = _reactions().apply(grid, cell, "thunder", 0, 1)
	assert_eq(result.state, Reactions.GroundState.DRY)
	assert_eq(result.action, Reactions.Action.SCORCH)
	assert_false(result.changed, "a scorch mark is not written into the grid")
	assert_eq(result.scorch_cell, cell)
	assert_eq(result.crater_cell, -1)
	assert_null(result.fog)
	assert_eq(result.live_cells.size(), 0)
	assert_eq(grid.wet[cell], 10)
	assert_eq(grid.temp[cell], 5)
	assert_eq(grid.snow[cell], 0)
	assert_eq(grid.state_hash(), before)


# --- Puddle row ------------------------------------------------------------

func test_puddle_drizzle_deepens_and_runs_downhill() -> void:
	var grid: GroundGrid = _slope_grid()
	var cell: int = _cell(10, 5)
	grid.wet[cell] = 200
	grid.temp[cell] = -10
	var result: Reactions.Result = _reactions().apply(grid, cell, "drizzle", 8, 1)
	assert_eq(result.state, Reactions.GroundState.PUDDLE)
	assert_eq(result.action, Reactions.Action.WET)
	assert_true(result.changed)
	assert_eq(grid.wet[cell], 208, "a puddle takes the drizzle and gets deeper")
	assert_eq(grid.snow[cell], 0)
	grid.step(1)
	assert_eq(grid.wet[cell], 160, "the grid step runs it downhill: 208 - 48")
	assert_eq(grid.wet[_cell(10, 6)], 48, "((208 - 120) >> 1) + 4 = 48")


func test_puddle_breeze_dries_slowly() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 200
	var reactions: Reactions = _reactions()
	var early: Reactions.Result = reactions.apply(grid, cell, "breeze", 0, 1)
	assert_eq(early.state, Reactions.GroundState.PUDDLE)
	assert_eq(early.action, Reactions.Action.DRIES)
	assert_false(early.changed)
	assert_eq(grid.wet[cell], 200)
	var due: Reactions.Result = reactions.apply(grid, cell, "breeze", 0, 5)
	assert_true(due.changed)
	assert_eq(grid.wet[cell], 199, "one wet unit dries every 5 steps")
	assert_eq(grid.evaporated, 1, "dried water is counted as water that left the grid")
	reactions.apply(grid, cell, "breeze", 0, 10)
	assert_eq(grid.wet[cell], 198)
	assert_eq(grid.evaporated, 2)
	assert_eq(grid.water_total() + grid.evaporated, 200)


func test_puddle_sun_steams_into_a_fog_patch() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(20, 20)
	grid.wet[cell] = 200
	var result: Reactions.Result = _reactions().apply(grid, cell, "sun", 0, 1)
	assert_eq(result.state, Reactions.GroundState.PUDDLE)
	assert_eq(result.action, Reactions.Action.STEAMS)
	assert_true(result.changed)
	assert_eq(grid.wet[cell], 196, "sun_steam_wet = 4")
	assert_eq(grid.evaporated, 4)
	assert_eq(grid.temp[cell], 0)
	assert_eq(grid.snow[cell], 0)
	assert_not_null(result.fog)
	if result.fog != null:
		assert_eq(result.fog.cell, cell)
		assert_almost_eq(result.fog.radius_m, 1.5, 0.0001, "fog_patch_radius_m")
		assert_eq(result.fog.density, 50, "fog_patch_density")
	assert_eq(result.scorch_cell, -1)
	assert_eq(result.crater_cell, -1)
	assert_eq(result.live_cells.size(), 0)
	assert_eq(grid.water_total() + grid.evaporated, 200)


func test_puddle_frost_freezes_to_ice() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 200
	grid.temp[cell] = 10
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "frost", 0, 1)
	assert_eq(result.state, Reactions.GroundState.PUDDLE)
	assert_eq(result.action, Reactions.Action.FREEZES)
	assert_true(result.changed)
	assert_eq(grid.temp[cell], -40, "frost brings the puddle to ice_temp = -40")
	assert_eq(grid.wet[cell], 200, "freezing keeps the water")
	assert_eq(grid.snow[cell], 0)
	var again: Reactions.Result = reactions.apply(grid, cell, "frost", 0, 2)
	assert_eq(again.state, Reactions.GroundState.ICE)
	assert_eq(again.action, Reactions.Action.THICKENS)
	assert_eq(grid.wet[cell], 208)
	assert_eq(grid.temp[cell], -40)


func test_puddle_fog_does_nothing() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 200
	var before: int = grid.state_hash()
	var result: Reactions.Result = _reactions().apply(grid, cell, "fog", 0, 1)
	assert_eq(result.state, Reactions.GroundState.PUDDLE)
	assert_eq(result.action, Reactions.Action.NOTHING)
	assert_false(result.changed)
	assert_eq(grid.wet[cell], 200)
	assert_eq(grid.temp[cell], 0)
	assert_eq(grid.snow[cell], 0)
	assert_eq(grid.state_hash(), before)


func test_puddle_thunder_goes_live() -> void:
	var grid: GroundGrid = _flat_grid()
	var cells: Array[int] = [_cell(10, 10), _cell(11, 10), _cell(12, 10)]
	for cell: int in cells:
		grid.wet[cell] = 200
	var reactions: Reactions = _reactions()
	var struck: int = _cell(11, 10)
	var before: int = grid.state_hash()
	var result: Reactions.Result = reactions.apply(grid, struck, "thunder", 0, 7)
	assert_eq(result.state, Reactions.GroundState.PUDDLE)
	assert_eq(result.action, Reactions.Action.LIVE)
	assert_false(result.changed, "liveness is kept outside wet, temp and snow")
	assert_eq(grid.state_hash(), before)
	assert_eq(result.live_cells.size(), 3, "the struck cell and its two puddle neighbours")
	assert_eq(result.scorch_cell, -1)
	assert_eq(result.crater_cell, -1)
	assert_null(result.fog)
	for cell: int in cells:
		assert_true(reactions.is_live(cell, 7), "cell %d is live at the strike tick" % cell)
	assert_false(reactions.is_live(_cell(10, 9), 7), "a dry neighbour is not live")


# --- Ice row ---------------------------------------------------------------

func test_ice_drizzle_makes_wet_ice_worse() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 140
	grid.temp[cell] = -60
	var result: Reactions.Result = _reactions().apply(grid, cell, "drizzle", 8, 1)
	assert_eq(result.state, Reactions.GroundState.ICE)
	assert_eq(result.action, Reactions.Action.WET)
	assert_true(result.changed)
	assert_eq(grid.wet[cell], 148, "wet ice takes more water: wet ice, worse")
	assert_eq(grid.temp[cell], -60)
	assert_eq(grid.snow[cell], 0)


func test_ice_breeze_does_nothing() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 140
	grid.temp[cell] = -60
	var before: int = grid.state_hash()
	var result: Reactions.Result = _reactions().apply(grid, cell, "breeze", 0, 1)
	assert_eq(result.state, Reactions.GroundState.ICE)
	assert_eq(result.action, Reactions.Action.NOTHING)
	assert_false(result.changed)
	assert_eq(grid.wet[cell], 140)
	assert_eq(grid.temp[cell], -60)
	assert_eq(grid.snow[cell], 0)
	assert_eq(grid.state_hash(), before)


func test_ice_sun_thaws_to_puddle() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 140
	grid.temp[cell] = -60
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "sun", 0, 1)
	assert_eq(result.state, Reactions.GroundState.ICE)
	assert_eq(result.action, Reactions.Action.THAWS)
	assert_true(result.changed)
	assert_eq(grid.temp[cell], -39, "thawed to one above ice_temp = -40")
	assert_eq(grid.wet[cell], 140, "the frozen puddle's water is still there")
	assert_eq(grid.snow[cell], 0)
	var freeze: Reactions.Result = reactions.apply(grid, cell, "frost", 0, 2)
	assert_eq(freeze.state, Reactions.GroundState.PUDDLE, "the thawed puddle is now a puddle")
	assert_eq(freeze.action, Reactions.Action.FREEZES)
	assert_eq(grid.temp[cell], -40)


func test_ice_frost_grows_thicker() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 140
	grid.temp[cell] = -60
	var result: Reactions.Result = _reactions().apply(grid, cell, "frost", 0, 1)
	assert_eq(result.state, Reactions.GroundState.ICE)
	assert_eq(result.action, Reactions.Action.THICKENS)
	assert_true(result.changed)
	assert_eq(grid.wet[cell], 148, "frost_thicken_wet = 8")
	assert_eq(grid.temp[cell], -60)
	assert_eq(grid.snow[cell], 0, "thicker ice is more ice, not snow")


func test_ice_fog_does_nothing() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 140
	grid.temp[cell] = -60
	var before: int = grid.state_hash()
	var result: Reactions.Result = _reactions().apply(grid, cell, "fog", 0, 1)
	assert_eq(result.state, Reactions.GroundState.ICE)
	assert_eq(result.action, Reactions.Action.NOTHING)
	assert_false(result.changed)
	assert_eq(grid.wet[cell], 140)
	assert_eq(grid.temp[cell], -60)
	assert_eq(grid.snow[cell], 0)
	assert_eq(grid.state_hash(), before)


func test_ice_thunder_cracks_into_a_puddle() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 140
	grid.temp[cell] = -60
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "thunder", 0, 1)
	assert_eq(result.state, Reactions.GroundState.ICE)
	assert_eq(result.action, Reactions.Action.CRACKS)
	assert_true(result.changed)
	assert_eq(grid.temp[cell], -39, "cracked ice thaws to one above ice_temp = -40")
	assert_eq(grid.wet[cell], 140)
	assert_eq(grid.snow[cell], 0)
	assert_eq(result.live_cells.size(), 0, "cracked ice becomes a puddle, it is not electrified")
	assert_false(reactions.is_live(cell, 1))
	var freeze: Reactions.Result = reactions.apply(grid, cell, "frost", 0, 2)
	assert_eq(freeze.state, Reactions.GroundState.PUDDLE)
	assert_eq(freeze.action, Reactions.Action.FREEZES)
	assert_eq(grid.temp[cell], -40)


# --- Snow row --------------------------------------------------------------

func test_snow_drizzle_turns_to_slush_then_puddle() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.snow[cell] = 200
	grid.temp[cell] = -20
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "drizzle", 8, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW)
	assert_eq(result.action, Reactions.Action.SLUSH)
	assert_true(result.changed)
	assert_eq(grid.snow[cell], 192, "drizzle melts its amount of snow into water")
	assert_eq(grid.wet[cell], 8)
	assert_eq(grid.temp[cell], -20)
	for _call: int in 17:
		reactions.apply(grid, cell, "drizzle", 8, 2)
	assert_eq(grid.snow[cell], 56, "after 18 calls the snow is below snow_cover = 60")
	assert_eq(grid.wet[cell], 144, "and the meltwater is above the puddle line = 120")
	var puddle: Reactions.Result = reactions.apply(grid, cell, "drizzle", 8, 3)
	assert_eq(puddle.state, Reactions.GroundState.PUDDLE, "slush has become a puddle")
	assert_eq(puddle.action, Reactions.Action.WET)
	assert_eq(grid.wet[cell], 152)
	assert_eq(grid.snow[cell], 56)


func test_snow_breeze_drifts_downwind() -> void:
	var grid: GroundGrid = _slope_grid()
	var cell: int = _cell(10, 5)
	var below_cell: int = _cell(10, 6)
	grid.snow[cell] = 100
	grid.temp[cell] = -20
	var result: Reactions.Result = _reactions().apply(grid, cell, "breeze", 0, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW)
	assert_eq(result.action, Reactions.Action.DRIFTS)
	assert_true(result.changed)
	assert_eq(grid.snow[cell], 92, "breeze_drift_snow = 8 leaves the cell")
	assert_eq(grid.snow[below_cell], 8, "and lands on the down neighbour")
	assert_eq(grid.wet[cell], 0)
	assert_eq(grid.temp[cell], -20)
	# On flat ground there is no down neighbour, so there is nowhere to drift.
	var flat: GroundGrid = _flat_grid()
	var flat_cell: int = _cell(10, 10)
	flat.snow[flat_cell] = 100
	var still: Reactions.Result = _reactions().apply(flat, flat_cell, "breeze", 0, 1)
	assert_eq(still.action, Reactions.Action.DRIFTS)
	assert_false(still.changed)
	assert_eq(flat.snow[flat_cell], 100)


func test_snow_sun_melts_to_puddle() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.snow[cell] = 200
	grid.temp[cell] = -20
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "sun", 0, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW)
	assert_eq(result.action, Reactions.Action.MELTS)
	assert_true(result.changed)
	assert_eq(grid.snow[cell], 192, "sun_melt_snow = 8 per step")
	assert_eq(grid.wet[cell], 8)
	assert_eq(grid.temp[cell], -20)
	for _call: int in 17:
		reactions.apply(grid, cell, "sun", 0, 2)
	assert_eq(grid.snow[cell], 56)
	assert_eq(grid.wet[cell], 144)
	var puddle: Reactions.Result = reactions.apply(grid, cell, "sun", 0, 3)
	assert_eq(puddle.state, Reactions.GroundState.PUDDLE, "melted snow is a puddle")
	assert_eq(puddle.action, Reactions.Action.STEAMS, "and sun on the puddle steams")
	assert_eq(grid.wet[cell], 140)
	assert_not_null(puddle.fog)
	# Melting snow that sat below ice_temp becomes liquid when its cover goes.
	var cold: GroundGrid = _flat_grid()
	var cold_cell: int = _cell(12, 10)
	cold.snow[cold_cell] = 64
	cold.temp[cold_cell] = -60
	reactions.apply(cold, cold_cell, "sun", 0, 1)
	assert_eq(cold.snow[cold_cell], 56)
	assert_eq(cold.wet[cold_cell], 8)
	assert_eq(cold.temp[cold_cell], -39, "meltwater is lifted one above ice_temp = -40")


func test_snow_frost_grows_deeper() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.snow[cell] = 200
	grid.temp[cell] = -20
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "frost", 0, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW)
	assert_eq(result.action, Reactions.Action.DEEPENS)
	assert_true(result.changed)
	assert_eq(grid.snow[cell], 212, "frost_snow = 12 per step")
	assert_eq(grid.wet[cell], 0)
	assert_eq(grid.temp[cell], -20)
	grid.snow[cell] = 250
	reactions.apply(grid, cell, "frost", 0, 2)
	assert_eq(grid.snow[cell], 255, "snow stops at snow_max = 255")


func test_snow_fog_does_nothing() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.snow[cell] = 200
	grid.temp[cell] = -20
	var before: int = grid.state_hash()
	var result: Reactions.Result = _reactions().apply(grid, cell, "fog", 0, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW)
	assert_eq(result.action, Reactions.Action.NOTHING)
	assert_false(result.changed)
	assert_eq(grid.snow[cell], 200)
	assert_eq(grid.wet[cell], 0)
	assert_eq(grid.temp[cell], -20)
	assert_eq(grid.state_hash(), before)


func test_snow_thunder_leaves_a_small_crater() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.snow[cell] = 200
	grid.temp[cell] = -20
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "thunder", 0, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW)
	assert_eq(result.action, Reactions.Action.CRATER)
	assert_true(result.changed)
	assert_eq(grid.snow[cell], 170, "thunder_crater_snow = 30 per strike")
	assert_eq(grid.wet[cell], 0)
	assert_eq(grid.temp[cell], -20)
	assert_eq(result.crater_cell, cell)
	assert_eq(result.scorch_cell, -1)
	assert_null(result.fog)
	assert_eq(result.live_cells.size(), 0)
	assert_false(reactions.is_live(cell, 1))
	var shallow: GroundGrid = _flat_grid()
	var shallow_cell: int = _cell(12, 10)
	shallow.snow[shallow_cell] = 70
	reactions.apply(shallow, shallow_cell, "thunder", 0, 1)
	assert_eq(shallow.snow[shallow_cell], 40, "a crater eats through thin snow")
	assert_lt(shallow.snow[shallow_cell], _content.tuning.ground.snow_cover)


# --- Lightning floods and live puddles ------------------------------------

func test_two_puddles_one_dry_cell_apart_do_not_connect() -> void:
	var grid: GroundGrid = _flat_grid()
	var left: int = _cell(10, 10)
	var between: int = _cell(11, 10)
	var right: int = _cell(12, 10)
	var below: int = _cell(10, 11)
	grid.wet[left] = 200
	grid.wet[right] = 200
	grid.wet[below] = 200
	grid.wet[between] = 10
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, left, "thunder", 0, 4)
	print("reactions: two puddles one dry cell apart: live %d, between live %s, far puddle live %s" % [result.live_cells.size(), str(reactions.is_live(between, 4)), str(reactions.is_live(right, 4))])
	assert_eq(result.live_cells.size(), 2, "only the struck puddle and its puddle neighbour")
	assert_true(reactions.is_live(left, 4))
	assert_true(reactions.is_live(below, 4), "the connected puddle below is live")
	assert_false(reactions.is_live(between, 4), "the dry cell between is not live")
	assert_false(reactions.is_live(right, 4), "the puddle beyond the dry cell is not live")
	assert_eq(grid.wet[between], 10, "the dry cell is untouched")
	assert_eq(grid.wet[right], 200)


func test_ice_does_not_conduct() -> void:
	var grid: GroundGrid = _flat_grid()
	var left: int = _cell(10, 10)
	var ice: int = _cell(11, 10)
	var right: int = _cell(12, 10)
	grid.wet[left] = 200
	grid.wet[ice] = 140
	grid.temp[ice] = -60
	grid.wet[right] = 200
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, left, "thunder", 0, 2)
	print("reactions: puddle-ice-puddle: live %d, ice live %s, far puddle live %s" % [result.live_cells.size(), str(reactions.is_live(ice, 2)), str(reactions.is_live(right, 2))])
	assert_eq(result.live_cells.size(), 1, "ice between the puddles blocks the flood")
	assert_eq(result.live_cells[0], left)
	assert_true(reactions.is_live(left, 2))
	assert_false(reactions.is_live(ice, 2), "ice is not a puddle and does not conduct")
	assert_false(reactions.is_live(right, 2), "the puddle behind the ice stays dark")
	var crack: Reactions.Result = reactions.apply(grid, ice, "thunder", 0, 2)
	assert_eq(crack.state, Reactions.GroundState.ICE)
	assert_eq(crack.action, Reactions.Action.CRACKS)
	assert_eq(crack.live_cells.size(), 0)
	assert_eq(grid.temp[ice], -39)
	assert_eq(grid.wet[ice], 140)
	assert_false(reactions.is_live(ice, 2))


func test_flood_stops_at_the_content_limit() -> void:
	var limit: int = _content.tuning.reactions.thunder_flood_max_cells
	assert_eq(limit, 200, "DESIGN 6: lightning floods at most 200 connected puddle cells")
	var grid: GroundGrid = _flat_grid()
	var puddle_count: int = 0
	for y: int in range(10, 30):
		for x: int in range(10, 30):
			grid.wet[_cell(x, y)] = 200
			puddle_count += 1
	assert_eq(puddle_count, 400, "a 20 by 20 puddle is twice the limit")
	var reactions: Reactions = _reactions()
	var start: int = _cell(10, 10)
	var result: Reactions.Result = reactions.apply(grid, start, "thunder", 0, 1)
	print("reactions: 20x20 puddle of %d cells, limit %d, live returned %d" % [puddle_count, limit, result.live_cells.size()])
	assert_eq(result.live_cells.size(), 200, "the flood stops at thunder_flood_max_cells = 200")
	var seen: Dictionary[int, int] = {}
	var live: int = 0
	var duplicates: int = 0
	for cell: int in result.live_cells:
		if seen.has(cell):
			duplicates += 1
		seen[cell] = cell
		if reactions.is_live(cell, 1):
			live += 1
	assert_eq(duplicates, 0, "no cell is flooded twice")
	assert_eq(live, 200)
	var unvisited: int = 0
	for y: int in range(10, 30):
		for x: int in range(10, 30):
			if not reactions.is_live(_cell(x, y), 1):
				unvisited += 1
	print("reactions: puddle cells not live after the limit: %d, far corner live %s" % [unvisited, str(reactions.is_live(_cell(29, 29), 1))])
	assert_eq(unvisited, 200, "the other 200 puddle cells stay dark")
	assert_false(reactions.is_live(_cell(29, 29), 1), "the far corner is past the limit")
	assert_eq(result.live_cells[0], start, "the struck cell is flooded first")


func test_a_live_cell_stops_being_live_after_live_puddle_s() -> void:
	var ground: TuningDef.Ground = _content.tuning.ground
	assert_almost_eq(ground.live_puddle_s, 3.0, 0.0001)
	assert_eq(ground.step_hz, 5, "live_puddle_s = 3 s is 15 grid steps")
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(20, 20)
	grid.wet[cell] = 200
	var reactions: Reactions = _reactions()
	reactions.apply(grid, cell, "thunder", 0, 10)
	print("reactions: struck at tick 10, live_puddle_s 3 s at %d Hz = 15 ticks: live at 24 %s, live at 25 %s" % [ground.step_hz, str(reactions.is_live(cell, 24)), str(reactions.is_live(cell, 25))])
	assert_true(reactions.is_live(cell, 10), "live at the strike tick")
	assert_true(reactions.is_live(cell, 24), "still live one tick before 15 have passed")
	assert_false(reactions.is_live(cell, 25), "not live once 15 ticks (3 s) have passed")
	assert_false(reactions.is_live(cell, 26))
	assert_false(reactions.is_live(-1, 10))
	assert_false(reactions.is_live(GroundGrid.CELL_COUNT, 10))
	assert_false(reactions.is_live(_cell(20, 21), 10), "an unstruck cell is never live")


# --- The table and how a state is read ------------------------------------

func test_table_has_twentyfour_entries_each_reachable() -> void:
	var reactions: Reactions = _reactions()
	var table: Array[Reactions.Reaction] = reactions.table
	assert_eq(table.size(), 24, "4 ground states by 6 elements")
	var expected_states: Array[String] = ["dry", "puddle", "ice", "snow"]
	var expected_elements: Array[String] = ["drizzle", "breeze", "sun", "frost", "fog", "thunder"]
	var state_numbers: Array[int] = [
		Reactions.GroundState.DRY,
		Reactions.GroundState.PUDDLE,
		Reactions.GroundState.ICE,
		Reactions.GroundState.SNOW,
	]
	var seen: Dictionary[String, bool] = {}
	for entry: Reactions.Reaction in table:
		var key: String = "%s|%s" % [entry.state_id, entry.element_id]
		assert_false(seen.has(key), "duplicate cell %s" % key)
		seen[key] = true
		assert_true(expected_states.has(entry.state_id), "unexpected state %s" % entry.state_id)
		assert_true(expected_elements.has(entry.element_id), "unexpected element %s" % entry.element_id)
		assert_ne(entry.action_id, "", "every cell names its action")
		assert_ne(entry.text, "", "every cell carries its DESIGN 6 words")
	for state_id: String in expected_states:
		for element_id: String in expected_elements:
			assert_true(seen.has("%s|%s" % [state_id, element_id]), "missing cell %s|%s" % [state_id, element_id])
	var reachable: int = 0
	for entry: Reactions.Reaction in table:
		var state_index: int = expected_states.find(entry.state_id)
		assert_true(state_index >= 0, "state id %s is one of the four" % entry.state_id)
		if state_index < 0:
			continue
		var grid: GroundGrid = _flat_grid()
		var cell: int = _cell(5, 5)
		_set_state(grid, cell, state_numbers[state_index])
		var amount: int = 8 if entry.element_id == "drizzle" else 0
		var result: Reactions.Result = reactions.apply(grid, cell, entry.element_id, amount, 1)
		assert_eq(result.state, entry.state, "state read for %s|%s" % [entry.state_id, entry.element_id])
		assert_eq(result.action, entry.action, "action for %s|%s" % [entry.state_id, entry.element_id])
		if result.state == entry.state and result.action == entry.action:
			reachable += 1
		print("reactions: %s + %s -> %s (%s)" % [entry.state_id, entry.element_id, entry.action_id, entry.text])
	print("reactions: table rows %d, reachable %d" % [table.size(), reachable])
	assert_eq(reachable, 24, "every one of the 24 table cells is reached by apply")


func test_table_carries_the_words_of_design_6() -> void:
	var expected: Dictionary[String, String] = {
		"dry|drizzle": "damp, then a puddle",
		"dry|breeze": "nothing",
		"dry|sun": "warm",
		"dry|frost": "snow",
		"dry|fog": "damp, slowly",
		"dry|thunder": "scorch mark",
		"puddle|drizzle": "deeper, runs downhill",
		"puddle|breeze": "dries slowly",
		"puddle|sun": "steams into a small fog patch",
		"puddle|frost": "ice",
		"puddle|fog": "nothing",
		"puddle|thunder": "live for 3 s",
		"ice|drizzle": "wet ice, worse",
		"ice|breeze": "nothing",
		"ice|sun": "puddle",
		"ice|frost": "thicker",
		"ice|fog": "nothing",
		"ice|thunder": "cracks into a puddle",
		"snow|drizzle": "slush, then a puddle",
		"snow|breeze": "drifts downwind",
		"snow|sun": "melts to a puddle",
		"snow|frost": "deeper",
		"snow|fog": "nothing",
		"snow|thunder": "small crater",
	}
	var table: Array[Reactions.Reaction] = _reactions().table
	assert_eq(table.size(), 24)
	for entry: Reactions.Reaction in table:
		var key: String = "%s|%s" % [entry.state_id, entry.element_id]
		assert_true(expected.has(key), "unexpected table cell %s" % key)
		if expected.has(key):
			assert_eq(entry.text, expected[key], "DESIGN 6 text for %s" % key)


func test_snow_on_ice_reads_as_snow() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 140
	grid.temp[cell] = -60
	grid.snow[cell] = 100
	var result: Reactions.Result = _reactions().apply(grid, cell, "sun", 0, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW, "snow lying on ice is read as snow")
	assert_eq(result.action, Reactions.Action.MELTS, "the snow row wins over the ice row")
	assert_eq(grid.snow[cell], 92, "sun melts the snow, not the ice")
	assert_eq(grid.wet[cell], 148, "the meltwater joins the wet underneath")
	assert_eq(grid.temp[cell], -60, "still snow-covered, so still frozen")


func test_puddle_under_snow_reads_as_snow() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 200
	grid.snow[cell] = 100
	var reactions: Reactions = _reactions()
	var result: Reactions.Result = reactions.apply(grid, cell, "thunder", 0, 1)
	assert_eq(result.state, Reactions.GroundState.SNOW, "a puddle under snow is read as snow")
	assert_eq(result.action, Reactions.Action.CRATER)
	assert_eq(result.crater_cell, cell)
	assert_eq(grid.snow[cell], 70)
	assert_eq(grid.wet[cell], 200, "the puddle below is untouched")
	assert_eq(result.live_cells.size(), 0, "it is not a live puddle")
	assert_false(reactions.is_live(cell, 1))


func test_damp_ground_below_a_puddle_reads_as_dry() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 80
	var reactions: Reactions = _reactions()
	assert_gt(grid.wet[cell], _content.tuning.ground.damp_wet, "80 is damp by the ticket rule")
	assert_lt(grid.wet[cell], _content.tuning.ground.puddle_wet, "and not yet a puddle")
	var result: Reactions.Result = reactions.apply(grid, cell, "sun", 0, 1)
	assert_eq(result.state, Reactions.GroundState.DRY, "the table's dry row is everything below a puddle")
	assert_eq(result.action, Reactions.Action.WARMS)
	assert_eq(grid.temp[cell], 2)
	var wet: Reactions.Result = reactions.apply(grid, cell, "drizzle", 8, 2)
	assert_eq(wet.state, Reactions.GroundState.DRY)
	assert_eq(wet.action, Reactions.Action.WET)
	assert_eq(grid.wet[cell], 88, "drizzle on damp ground adds water toward a puddle")
	var edge: GroundGrid = _flat_grid()
	var edge_cell: int = _cell(12, 10)
	edge.wet[edge_cell] = 120
	var at_line: Reactions.Result = reactions.apply(edge, edge_cell, "frost", 0, 1)
	assert_eq(at_line.state, Reactions.GroundState.DRY, "wet exactly at 120 is not a puddle")
	edge.wet[edge_cell] = 121
	var past_line: Reactions.Result = reactions.apply(edge, edge_cell, "frost", 0, 1)
	assert_eq(past_line.state, Reactions.GroundState.PUDDLE, "wet 121 is a puddle")
	assert_eq(past_line.action, Reactions.Action.FREEZES)
	assert_eq(edge.temp[edge_cell], -40)


func test_state_thresholds_follow_the_ground_tuning() -> void:
	var ground: TuningDef.Ground = _content.tuning.ground
	var grid: GroundGrid = _flat_grid()
	var reactions: Reactions = _reactions()
	var cell: int = _cell(10, 10)
	# Ice needs wet at ice_wet and temp at ice_temp, both from content.
	grid.wet[cell] = 60
	grid.temp[cell] = -40
	assert_eq(reactions.apply(grid, cell, "fog", 0, 1).state, Reactions.GroundState.ICE)
	grid.wet[cell] = 59
	assert_eq(reactions.apply(grid, cell, "fog", 0, 1).state, Reactions.GroundState.DRY)
	grid.wet[cell] = 60
	grid.temp[cell] = -39
	assert_eq(reactions.apply(grid, cell, "fog", 0, 1).state, Reactions.GroundState.DRY)
	# Snow starts at snow_cover, both from content.
	grid.wet[cell] = 0
	grid.temp[cell] = 0
	grid.snow[cell] = 60
	assert_eq(reactions.apply(grid, cell, "fog", 0, 1).state, Reactions.GroundState.SNOW)
	grid.snow[cell] = 59
	assert_eq(reactions.apply(grid, cell, "fog", 0, 1).state, Reactions.GroundState.DRY)
	assert_eq(ground.ice_wet, 60)
	assert_eq(ground.ice_temp, -40)
	assert_eq(ground.snow_cover, 60)


func test_unknown_element_changes_nothing() -> void:
	var grid: GroundGrid = _flat_grid()
	var cell: int = _cell(10, 10)
	grid.wet[cell] = 200
	var before: int = grid.state_hash()
	var result: Reactions.Result = _reactions().apply(grid, cell, "hail", 8, 1)
	assert_eq(result.state, Reactions.GroundState.PUDDLE)
	assert_eq(result.action, Reactions.Action.NOTHING)
	assert_false(result.changed)
	assert_eq(grid.state_hash(), before)
