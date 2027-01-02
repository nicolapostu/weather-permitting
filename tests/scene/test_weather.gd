extends GutTest
## P2.6: weather that falls (PLAN P2.6, DESIGN 4 and 6). Drizzle, Breeze and
## Thunder act on the ground, people and other clouds through the Weather node.
## Headless with --fixed-fps 60. Numbers come from content/tuning.json and
## content/weather.json; tolerances are stated with each assertion.

const PLAYER_SCENE: String = "res://src/game/player.tscn"
const CLOUD_SCENE: String = "res://src/game/cloud.tscn"
const TOWN_SCENE: String = "res://src/game/town.tscn"
const SEED: int = 20270106
const STEP_S: float = 1.0 / 60.0
const FLOOR_HALF: float = 100.0
const MOOD_SOURCE_GROUP: StringName = &"mood_sources"
## The four 3 by 3 blocks of the Allotments sweep: three across the top rows and
## one below, covering 33 of the plot's 45 cells (73%).
const SWEEP_BLOCKS: Array[Vector2i] = [
	Vector2i(37, 23), Vector2i(40, 23), Vector2i(43, 23), Vector2i(43, 25)
]
const SWEEP_DWELL_STEPS: int = 22
const SWEEP_MAX_STEPS: int = 200

## A scripted rope handler that walks the sweep one block at a time.
class ScriptedHandler:
	extends Node3D
	var pull: Vector3 = Vector3.ZERO
	var waypoints: Array[Vector3] = []
	var dwell_steps: int = 1
	var step_index: int = 0

	func apply_pull(force_n: Vector3) -> void:
		pull = force_n

	func place_for_step(step: int) -> void:
		step_index = step
		var block: int = step / dwell_steps
		if block >= waypoints.size():
			block = waypoints.size() - 1
		if block >= 0 and block < waypoints.size():
			global_position = waypoints[block]


## A mood source that appends one shout voice to every cloud it is asked about.
class FakeMoodSource:
	extends Node3D
	var calls: int = 0
	var relative_db: float = 0.0

	func mood_inputs(_cloud: CloudBody, out_voices: Array[CloudModel.Voice], _out_events: Array[CloudModel.Event]) -> void:
		calls += 1
		out_voices.append(CloudModel.Voice.new(relative_db, 0.0))


## A node in the mood_sources group that has no mood_inputs method at all.
class NoMethodSource:
	extends Node3D


var _content: Content = null
var _tuning: TuningDef = null
var _cloud_scene: PackedScene = null
var _player_scene: PackedScene = null
var _town_scene: PackedScene = null
var _world: Node3D = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content
	_tuning = _content.tuning
	assert_not_null(_tuning.weather, "tuning.json has a weather section")
	assert_not_null(_tuning.player, "tuning.json has a player section")
	assert_not_null(_tuning.umbrella, "tuning.json has an umbrella section")
	if _tuning.weather != null:
		assert_gt(_tuning.weather.breeze_range_m, 0.0, "weather.breeze_range_m is positive")
		assert_gt(_tuning.weather.thunder_strike_every_s, 0.0, "weather.thunder_strike_every_s is positive")
		assert_gt(_tuning.weather.thunder_range_m, 0.0, "weather.thunder_range_m is positive")
	if _tuning.player != null:
		assert_gte(_tuning.player.wind_drift, 0.0, "player.wind_drift is not negative")
	if _tuning.umbrella != null:
		assert_gte(_tuning.umbrella.wind_drift, 0.0, "umbrella.wind_drift is not negative")
	_cloud_scene = load(CLOUD_SCENE) as PackedScene
	_player_scene = load(PLAYER_SCENE) as PackedScene
	_town_scene = load(TOWN_SCENE) as PackedScene
	assert_not_null(_cloud_scene, "cloud scene loads")
	assert_not_null(_player_scene, "player scene loads")
	assert_not_null(_town_scene, "town scene loads")


func before_each() -> void:
	InputActions.register()
	_clear_input()
	_world = Node3D.new()
	add_child_autofree(_world)


func after_each() -> void:
	_clear_input()


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _flat_heights() -> PackedInt32Array:
	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(GroundGrid.CELL_COUNT)
	return heights


func _flat_grid(seed_value: int = SEED) -> GroundGrid:
	return GroundGrid.new(_content, _flat_heights(), seed_value)


func _town_script() -> Town:
	var town: Town = Town.new()
	autofree(town)
	return town


func _make_town_scene() -> Town:
	var town: Town = _town_scene.instantiate() as Town
	assert_not_null(town, "town scene instantiates")
	add_child_autofree(town)
	await _frames(2)
	return town


func _new_weather(town: Town, view: GroundView = null, auto_step: bool = false) -> Weather:
	var weather: Weather = Weather.new()
	weather.configure(_content, town, view, SEED)
	add_child_autofree(weather)
	weather.set_physics_process(auto_step)
	return weather


func _spawn_cloud(element_id: String, size_id: String, at: Vector3, physics: bool = false) -> CloudBody:
	var node: Node = _cloud_scene.instantiate()
	var cloud: CloudBody = node as CloudBody
	cloud.configure(_content, size_id, element_id)
	cloud.position = at
	add_child_autofree(cloud)
	cloud.set_physics_process(physics)
	return cloud


func _spawn_player(at: Vector3, physics: bool = true) -> PlayerBody:
	var player: PlayerBody = _player_scene.instantiate() as PlayerBody
	player.configure(_content)
	player.position = at
	add_child_autofree(player)
	player.set_physics_process(physics)
	return player


func _make_floor() -> StaticBody3D:
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(FLOOR_HALF * 2.0, 1.0, FLOOR_HALF * 2.0)
	floor_shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	_world.add_child(floor_body)
	return floor_body


func _find_line(line_id: String) -> TicketLineDef:
	for line: TicketLineDef in _content.tickets.lines:
		if line.id == line_id:
			return line
	return null


func _above_ground(town: Town, x: float, z: float, centre_height_m: float) -> Vector3:
	return Vector3(x, town.height_at(x, z) + centre_height_m, z)


## Done when: one M Drizzle cloud is enough to finish the Allotments ticket.
func test_one_m_drizzle_cloud_finishes_the_allotments_ticket() -> void:
	var town: Town = _town_script()
	var weather: Weather = _new_weather(town)
	var start: Vector3 = town.cell_to_world(SWEEP_BLOCKS[0].y * GroundGrid.SIZE + SWEEP_BLOCKS[0].x)
	var cloud: CloudBody = _spawn_cloud("drizzle", "m", start + Vector3.UP * 3.0)
	cloud.set_physics_process(true)
	weather.add_cloud(cloud)
	var handler: ScriptedHandler = ScriptedHandler.new()
	handler.dwell_steps = SWEEP_DWELL_STEPS
	for block: Vector2i in SWEEP_BLOCKS:
		handler.waypoints.append(town.cell_to_world(block.y * GroundGrid.SIZE + block.x))
	add_child_autofree(handler)
	handler.global_position = handler.waypoints[0]
	var rope: Rope = cloud.add_rope()
	rope.take(handler)
	var soak_line: TicketLineDef = _find_line("allotments_soak")
	var keep_line: TicketLineDef = _find_line("laundry_keep_dry")
	assert_not_null(soak_line, "content has the allotments_soak line")
	assert_not_null(keep_line, "content has the laundry_keep_dry line")
	if soak_line == null or keep_line == null:
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var book: TicketBook = TicketBook.new(_content)
	var soak: TicketBook.Ticket = TicketBook.make_ticket(rng, _content, soak_line, 1)
	var keep: TicketBook.Ticket = TicketBook.make_ticket(rng, _content, keep_line, 1)
	var soak_input: TicketBook.PlotInput = TicketBook.PlotInput.new()
	soak_input.cells = town.plot_cells("allotments")
	var keep_input: TicketBook.PlotInput = TicketBook.PlotInput.new()
	keep_input.cells = town.plot_cells("laundry")
	var step_hz: int = _tuning.ground.step_hz
	var steps: int = 0
	while not soak.done and steps < SWEEP_MAX_STEPS:
		handler.place_for_step(steps)
		await _frames(int(round(float(Engine.physics_ticks_per_second) / float(step_hz))))
		weather.run_step()
		steps += 1
		var time_s: float = float(steps) / float(step_hz)
		book.step(soak, weather.grid, soak_input, time_s)
		book.step(keep, weather.grid, keep_input, time_s)
	var wet_cells: int = 0
	for cell: int in soak_input.cells:
		if weather.grid.wet[cell] >= _tuning.ground.soaked_wet:
			wet_cells += 1
	var share: float = float(wet_cells) / float(soak_input.cells.size())
	var volume_left: float = cloud.model.volume
	var keep_held: bool = keep.broken_keeps.is_empty()
	print("weather: one M Drizzle cloud: allotments_soak done %s at %.2f s, share %d of %d (%.2f), volume left %.2f s of %.1f s; laundry keep dry held %s after %d ground steps" % [
		str(soak.done), soak.finished_at_s, wet_cells, soak_input.cells.size(), share, volume_left,
		cloud.size_def.rain_s, str(keep_held), steps])
	assert_true(soak.done, "one M Drizzle cloud finishes the Allotments soak ticket (share %.2f, volume left %.2f s)" % [share, volume_left])


## Done when: lightning picks the tallest thing within range.
func test_lightning_picks_the_tallest_thing_within_range() -> void:
	var town: Town = await _make_town_scene()
	var range_m: float = _tuning.weather.thunder_range_m if _tuning.weather != null else 0.0
	var lines: Array[String] = []
	# 1. A taller and a lower cloud: the taller wins.
	var weather: Weather = _new_weather(town)
	var striker: CloudBody = _spawn_cloud("thunder", "s", _above_ground(town, -30.0, 20.0, 6.0))
	weather.add_cloud(striker)
	var radius_m: float = _tuning.cloud_size("m").radius_m
	var low: CloudBody = _spawn_cloud("drizzle", "m", _above_ground(town, -26.0, 20.0, 1.0))
	var tall: CloudBody = _spawn_cloud("drizzle", "m", _above_ground(town, -33.0, 20.0, 4.0))
	low.model.volume = 0.0
	tall.model.volume = 0.0
	weather.add_cloud(low)
	weather.add_cloud(tall)
	assert_true(_strike_now(weather, striker), "the Thunder cloud struck")
	var hit: Weather.Strike = weather.last_strike
	assert_not_null(hit, "a strike was recorded")
	if hit == null:
		return
	assert_eq(hit.kind, Weather.TargetKind.CLOUD, "a cloud is the tallest thing")
	assert_eq(hit.cloud, tall, "the taller cloud is picked over the lower one")
	lines.append("taller cloud top %.2f m beat lower cloud top %.2f m (hit cloud %s)" % [
		_cloud_top_height(town, tall), _cloud_top_height(town, low), str(hit.cloud == tall)])
	# 2. A player is tallest.
	weather = _new_weather(town)
	striker = _spawn_cloud("thunder", "s", _above_ground(town, -30.0, 20.0, 6.0))
	weather.add_cloud(striker)
	var player: PlayerBody = _spawn_player(_above_ground(town, -26.0, 20.0, 0.0), false)
	weather.add_player(player)
	assert_true(_strike_now(weather, striker), "the Thunder cloud struck")
	hit = weather.last_strike
	assert_not_null(hit, "a strike was recorded")
	if hit == null:
		return
	assert_eq(hit.kind, Weather.TargetKind.PLAYER, "a player is the tallest thing")
	assert_eq(hit.player, player, "the player is the target")
	lines.append("player top %.2f m was hit" % _player_top_height(town, player))
	# 3. A bollard is tallest.
	weather = _new_weather(town)
	var bollard: Vector3 = town.bollards[0]
	striker = _spawn_cloud("thunder", "s", Vector3(bollard.x - 3.0, town.height_at(bollard.x - 3.0, bollard.z) + 6.0, bollard.z))
	weather.add_cloud(striker)
	assert_true(_strike_now(weather, striker), "the Thunder cloud struck")
	hit = weather.last_strike
	assert_not_null(hit, "a strike was recorded")
	if hit == null:
		return
	assert_eq(hit.kind, Weather.TargetKind.BOLLARD, "a bollard is the tallest thing")
	assert_eq(hit.bollard_index, 0, "the nearest bollard is the target")
	assert_almost_eq(hit.position.y, bollard.y, 0.0001, "the strike lands on the bollard's top")
	lines.append("bollard top %.2f m was hit at (%.1f, %.1f)" % [bollard.y - town.height_at(bollard.x, bollard.z), hit.position.x, hit.position.z])
	# 4. Nothing in range: the ground cell under the cloud.
	weather = _new_weather(town)
	striker = _spawn_cloud("thunder", "s", _above_ground(town, -30.0, 20.0, 6.0))
	weather.add_cloud(striker)
	assert_true(_strike_now(weather, striker), "the Thunder cloud struck")
	hit = weather.last_strike
	assert_not_null(hit, "a strike was recorded")
	if hit == null:
		return
	assert_eq(hit.kind, Weather.TargetKind.GROUND, "nothing in range means the ground under the cloud")
	assert_eq(hit.cell, town.world_to_cell(Vector3(-30.0, 0.0, 20.0)), "the ground cell under the cloud is struck")
	lines.append("nothing in range hit ground cell %d" % hit.cell)
	# 5. A tie in height goes to the nearer.
	weather = _new_weather(town)
	striker = _spawn_cloud("thunder", "s", _above_ground(town, -30.0, 20.0, 6.0))
	weather.add_cloud(striker)
	var far_tied: CloudBody = _spawn_cloud("drizzle", "m", _above_ground(town, -36.0, 20.0, 5.0 - radius_m))
	var near_tied: CloudBody = _spawn_cloud("drizzle", "m", _above_ground(town, -27.0, 20.0, 5.0 - radius_m))
	far_tied.model.volume = 0.0
	near_tied.model.volume = 0.0
	weather.add_cloud(far_tied)
	weather.add_cloud(near_tied)
	assert_true(_strike_now(weather, striker), "the Thunder cloud struck")
	hit = weather.last_strike
	assert_not_null(hit, "a strike was recorded")
	if hit == null:
		return
	assert_eq(hit.kind, Weather.TargetKind.CLOUD, "a tied-height cloud is picked")
	assert_eq(hit.cloud, near_tied, "the nearer of two equal tops wins")
	lines.append("tie at %.2f m went to the nearer cloud at 3.0 m (hit %s)" % [_cloud_top_height(town, near_tied), str(hit.cloud == near_tied)])
	# 6. Something outside thunder_range_m is ignored.
	weather = _new_weather(town)
	striker = _spawn_cloud("thunder", "s", _above_ground(town, -30.0, 20.0, 6.0))
	weather.add_cloud(striker)
	var far_cloud: CloudBody = _spawn_cloud("drizzle", "m", _above_ground(town, -30.0 + range_m + 1.0, 20.0, 20.0))
	far_cloud.model.volume = 0.0
	weather.add_cloud(far_cloud)
	assert_true(_strike_now(weather, striker), "the Thunder cloud struck")
	hit = weather.last_strike
	assert_not_null(hit, "a strike was recorded")
	if hit == null:
		return
	assert_eq(hit.kind, Weather.TargetKind.GROUND, "a target outside thunder_range_m is ignored")
	lines.append("cloud %.1f m away ignored (range %.1f m), hit ground cell %d" % [range_m + 1.0, range_m, hit.cell])
	print("weather: lightning picked: %s" % "; ".join(lines))


func _strike_now(weather: Weather, striker: CloudBody) -> bool:
	var strike_ticks: int = maxi(1, roundi(weather.thunder_strike_every_s * float(Engine.physics_ticks_per_second)))
	striker.model.volume = striker.size_def.rain_s
	striker.model.mood = 0.0
	weather.last_strike = null
	var before: int = weather.strike_count
	for i: int in strike_ticks + 1:
		weather.physics_tick(STEP_S)
		if weather.strike_count > before:
			return true
	return false


func _cloud_top_height(town: Town, cloud: CloudBody) -> float:
	var at: Vector3 = cloud.global_position
	return (at.y + cloud.size_def.radius_m) - town.height_at(at.x, at.z)


func _player_capsule_height(player: PlayerBody) -> float:
	for child: Node in player.get_children():
		var shape_node: CollisionShape3D = child as CollisionShape3D
		if shape_node == null:
			continue
		var capsule: CapsuleShape3D = shape_node.shape as CapsuleShape3D
		if capsule != null:
			return capsule.height
	return 0.0


func _player_top_height(town: Town, player: PlayerBody) -> float:
	var at: Vector3 = player.global_position
	return (at.y + _player_capsule_height(player)) - town.height_at(at.x, at.z)


## Done when: a strike on a puddle sits down everyone standing in it.
func test_a_strike_on_a_puddle_sits_down_everyone_standing_in_it() -> void:
	var town: Town = _town_script()
	var view: GroundView = GroundView.new()
	add_child_autofree(view)
	var weather: Weather = _new_weather(town, view, true)
	var flat: GroundGrid = _flat_grid()
	weather.grid = flat
	view.set_grid(flat)
	_make_floor()
	var start_cell: int = 20 * GroundGrid.SIZE + 20
	var corridor: Array[int] = []
	for cz: int in range(20, 35):
		corridor.append(cz * GroundGrid.SIZE + 20)
	corridor.append(34 * GroundGrid.SIZE + 21)
	for cell: int in corridor:
		flat.wet[cell] = 200
		flat.temp[cell] = -10
	var start: Vector3 = town.cell_to_world(start_cell)
	var thunder: CloudBody = _spawn_cloud("thunder", "s", Vector3(start.x, 3.0, start.z))
	weather.add_cloud(thunder)
	var first_cell: Vector3 = town.cell_to_world(34 * GroundGrid.SIZE + 20)
	var second_cell: Vector3 = town.cell_to_world(34 * GroundGrid.SIZE + 21)
	var first: PlayerBody = _spawn_player(Vector3(first_cell.x, 0.05, first_cell.z))
	var second: PlayerBody = _spawn_player(Vector3(second_cell.x, 0.05, second_cell.z))
	weather.add_player(first)
	weather.add_player(second)
	var frames: int = 0
	while weather.strike_count == 0 and frames < 420:
		await get_tree().physics_frame
		frames += 1
	assert_gt(weather.strike_count, 0, "the Thunder cloud struck within 7 s (took %d frames)" % frames)
	assert_not_null(weather.last_strike, "a strike was recorded")
	var hit: Weather.Strike = weather.last_strike
	if hit == null:
		return
	assert_eq(hit.kind, Weather.TargetKind.GROUND, "nothing tall was in range, so the puddle cell was struck")
	assert_eq(hit.cell, start_cell, "the ground cell under the cloud was struck")
	assert_true(first.is_sitting(), "the first player in the puddle sits down")
	assert_true(second.is_sitting(), "the second player in the puddle sits down")
	second.sit_down(0.2)
	assert_true(second.is_sitting(), "a shorter second sit_down leaves the longer time running")
	view.refresh()
	var live_count: int = _live_alpha_count(view)
	assert_eq(live_count, corridor.size(), "the view's live list holds the whole connected puddle")
	var sit_ticks: int = 0
	var elapsed: int = 0
	var moved: float = 0.0
	Input.action_press(InputActions.MOVE_RIGHT)
	Input.action_press(InputActions.RUN)
	var start_first: Vector3 = first.global_position
	var start_second: Vector3 = second.global_position
	while (first.is_sitting() or second.is_sitting()) and sit_ticks < 300:
		await get_tree().physics_frame
		elapsed += 1
		sit_ticks += 1
		moved = maxf(moved, maxf(first.global_position.distance_to(start_first), second.global_position.distance_to(start_second)))
		if sit_ticks == 30:
			Input.action_release(InputActions.MOVE_RIGHT)
			Input.action_release(InputActions.RUN)
	assert_false(first.is_sitting(), "the first player stands up by itself")
	assert_false(second.is_sitting(), "the second player stands up by itself")
	var want_sit_ticks: int = roundi(_tuning.ground.live_puddle_sit_s * float(Engine.physics_ticks_per_second))
	assert_true(absf(float(sit_ticks - want_sit_ticks)) <= 4.0, "both stood after about %.1f s: %d ticks (want %d)" % [_tuning.ground.live_puddle_sit_s, sit_ticks, want_sit_ticks])
	assert_lt(moved, 0.01, "they did not move while sitting under move and run input (moved %.4f m)" % moved)
	var expire_frames: int = elapsed
	var live_after_expiry: int = corridor.size()
	while expire_frames < 300:
		await get_tree().physics_frame
		expire_frames += 1
		view.refresh()
		live_after_expiry = _live_alpha_count(view)
		if live_after_expiry == 0:
			break
	assert_eq(live_after_expiry, 0, "the view's live list empties after live_puddle_s")
	var want_live_frames: int = roundi(_tuning.ground.live_puddle_s * float(Engine.physics_ticks_per_second))
	assert_true(absf(float(expire_frames - want_live_frames)) <= 6.0, "the live list emptied after about %.1f s: %d frames (want %d)" % [_tuning.ground.live_puddle_s, expire_frames, want_live_frames])
	first.sit_down(0.5)
	await _frames(12)
	first.sit_down(1.0)
	await _frames(30)
	assert_true(first.is_sitting(), "a longer second sit_down extends the time")
	await _frames(36)
	assert_false(first.is_sitting(), "the extended sit ends after the longer time")
	print("weather: strike on puddle cell %d: %d players sat for %d ticks (want %d), moved %.4f m with input held; view live cells %d then %d after %d frames (want about %d); a longer second sit_down extended 0.3 s left to 1.0 s" % [
		start_cell, 2, sit_ticks, want_sit_ticks, moved, live_count, live_after_expiry, expire_frames, want_live_frames])


func _live_alpha_count(view: GroundView) -> int:
	var bytes: PackedByteArray = view.grid_image.get_data()
	var count: int = 0
	var offset: int = 3
	while offset < bytes.size():
		if bytes[offset] != 0:
			count += 1
		offset += 4
	return count


## Breeze: discards the wind beyond its range, pushes a cloud downwind, drifts
## a player by the closed and open umbrella's numbers, and dries a puddle slowly.
func test_breeze_pushes_clouds_players_and_dries_a_puddle() -> void:
	var town: Town = _town_script()
	var breeze_wind: float = _content.weather.element("breeze").wind_mps
	# Wind range.
	var range_weather: Weather = _new_weather(town)
	var breeze: CloudBody = _spawn_cloud("breeze", "s", Vector3(0.0, 20.0, 0.0))
	range_weather.add_cloud(breeze)
	var at_edge: Vector3 = range_weather.wind_at(Vector3(range_weather.breeze_range_m, 0.0, 0.0))
	var beyond: Vector3 = range_weather.wind_at(Vector3(range_weather.breeze_range_m + 0.1, 0.0, 0.0))
	assert_almost_eq(at_edge.x, breeze_wind, 0.0001, "the wind reaches breeze_range_m")
	assert_eq(at_edge.y, 0.0, "the wind has no vertical part")
	assert_eq(beyond, Vector3.ZERO, "the wind is zero beyond breeze_range_m")
	breeze.model.mood = float(_content.weather.mood.goes_off_at) + 1.0
	range_weather.physics_tick(STEP_S)
	assert_eq(range_weather.wind_at(Vector3.ZERO), Vector3.ZERO, "a Breeze cloud going off makes no wind")
	# A Breeze cloud dries a puddle one unit every breeze_dry_every_steps ground steps.
	var dry_weather: Weather = _new_weather(town)
	var flat: GroundGrid = _flat_grid()
	dry_weather.grid = flat
	var cell: int = 10 * GroundGrid.SIZE + 10
	flat.wet[cell] = 200
	flat.temp[cell] = -10
	var dry_at: Vector3 = town.cell_to_world(cell)
	var drier: CloudBody = _spawn_cloud("breeze", "s", Vector3(dry_at.x, 5.0, dry_at.z))
	dry_weather.add_cloud(drier)
	var wet_before: int = flat.wet[cell]
	for i: int in 20:
		dry_weather.run_step()
	var wet_after: int = flat.wet[cell]
	var want_dried: int = 4
	assert_eq(wet_before - wet_after, want_dried, "20 ground steps dry 4 units (one every 5 steps)")
	assert_eq(flat.evaporated, want_dried, "the dried water is counted as evaporated")
	# A Breeze cloud pushes another cloud downwind and drifts a player.
	_make_floor()
	var push_weather: Weather = _new_weather(town, null, true)
	var fixed_breeze: CloudBody = _spawn_cloud("breeze", "s", Vector3(-7.0, 8.0, 40.0))
	push_weather.add_cloud(fixed_breeze)
	var pushed: CloudBody = _spawn_cloud("drizzle", "m", Vector3(-4.0, 8.0, 40.0), true)
	push_weather.add_cloud(pushed)
	var push_start_x: float = pushed.global_position.x
	await _frames(120)
	var push_speed: float = pushed.linear_velocity.x
	var push_travel: float = pushed.global_position.x - push_start_x
	assert_gt(push_travel, 2.0, "the Breeze cloud pushed the other cloud downwind (%.2f m)" % push_travel)
	assert_gt(push_speed, breeze_wind * 0.8, "the pushed cloud moved at about the wind speed (%.2f m/s)" % push_speed)
	fixed_breeze.global_position = Vector3(0.0, 8.0, 60.0)
	var player: PlayerBody = _spawn_player(Vector3(-8.0, 0.05, 60.0))
	push_weather.add_player(player)
	var umbrella: Umbrella = player.get_node_or_null("Umbrella") as Umbrella
	assert_not_null(umbrella, "the player has an umbrella child")
	if umbrella == null:
		return
	await _frames(90)
	var closed_speed: float = player.velocity.x
	var want_closed: float = breeze_wind * _tuning.player.wind_drift
	assert_almost_eq(closed_speed, want_closed, maxf(0.05, absf(want_closed) * 0.05), "closed umbrella drift is wind_mps * player.wind_drift")
	Input.action_press(InputActions.UMBRELLA)
	await _frames(2)
	assert_true(umbrella.is_open, "the umbrella opened")
	await _frames(60)
	var open_speed: float = player.velocity.x
	var want_open: float = breeze_wind * _tuning.umbrella.wind_drift
	Input.action_release(InputActions.UMBRELLA)
	assert_almost_eq(open_speed, want_open, maxf(0.05, absf(want_open) * 0.05), "open umbrella drift is wind_mps * umbrella.wind_drift")
	print("weather: breeze %.2f m/s within %.1f m and 0 beyond; pushed cloud %.2f m at %.2f m/s; player drift closed %.2f (want %.2f), open %.2f (want %.2f); puddle dried %d to %d over 20 steps" % [
		breeze_wind, range_weather.breeze_range_m, push_travel, push_speed, closed_speed, want_closed, open_speed, want_open, wet_before, wet_after])


## A Breeze cloud is not blown by its own wind: alone it stays at rest, two
## Breezes push each other toward +x, and a Drizzle cloud and a player in the
## wind are still pushed downwind.
func test_a_breeze_cloud_is_not_blown_by_itself() -> void:
	var town: Town = _town_script()
	var breeze_wind: float = _content.weather.element("breeze").wind_mps
	var hover_y: float = _tuning.rope.dropped_rise_m
	var weather: Weather = _new_weather(town, null, true)
	var lone_at: Vector3 = Vector3(0.0, hover_y, 0.0)
	var lone: CloudBody = _spawn_cloud("breeze", "s", lone_at, true)
	weather.add_cloud(lone)
	await _frames(120)
	var lone_moved: float = lone.global_position.distance_to(lone_at)
	assert_lt(lone_moved, 0.05, "a free Breeze cloud alone is not pushed by its own wind: moved %.3f m in 120 ticks" % lone_moved)
	var pair_a: CloudBody = _spawn_cloud("breeze", "s", Vector3(-3.0, hover_y, 40.0), true)
	var pair_b: CloudBody = _spawn_cloud("breeze", "s", Vector3(1.0, hover_y, 40.0), true)
	weather.add_cloud(pair_a)
	weather.add_cloud(pair_b)
	var pair_a_start: float = pair_a.global_position.x
	var pair_b_start: float = pair_b.global_position.x
	await _frames(120)
	var pair_a_travel: float = pair_a.global_position.x - pair_a_start
	var pair_b_travel: float = pair_b.global_position.x - pair_b_start
	var pair_a_speed: float = pair_a.linear_velocity.x
	var pair_b_speed: float = pair_b.linear_velocity.x
	assert_gt(pair_a_travel, 2.0, "the first of two Breezes drifted downwind (%.2f m)" % pair_a_travel)
	assert_gt(pair_b_travel, 2.0, "the second of two Breezes drifted downwind (%.2f m)" % pair_b_travel)
	assert_gt(pair_a_speed, breeze_wind * 0.8, "the first Breeze cloud moved at about the wind speed (%.2f m/s)" % pair_a_speed)
	assert_gt(pair_b_speed, breeze_wind * 0.8, "the second Breeze cloud moved at about the wind speed (%.2f m/s)" % pair_b_speed)
	# A Drizzle cloud and a player in the wind are still pushed downwind.
	_make_floor()
	var pusher: CloudBody = _spawn_cloud("breeze", "s", Vector3(-8.0, hover_y, 70.0))
	weather.add_cloud(pusher)
	var pushed: CloudBody = _spawn_cloud("drizzle", "m", Vector3(-5.0, hover_y, 70.0), true)
	weather.add_cloud(pushed)
	var pushed_start: float = pushed.global_position.x
	var player: PlayerBody = _spawn_player(Vector3(-9.0, 0.05, 70.0))
	weather.add_player(player)
	var umbrella: Umbrella = player.get_node_or_null("Umbrella") as Umbrella
	assert_not_null(umbrella, "the player has an umbrella child")
	if umbrella == null:
		return
	await _frames(120)
	var push_travel: float = pushed.global_position.x - pushed_start
	var push_speed: float = pushed.linear_velocity.x
	assert_gt(push_travel, 2.0, "the Drizzle cloud was pushed downwind by the Breeze (%.2f m)" % push_travel)
	assert_gt(push_speed, breeze_wind * 0.8, "the Drizzle cloud moved at about the wind speed (%.2f m/s)" % push_speed)
	await _frames(90)
	var closed_speed: float = player.velocity.x
	var want_closed: float = breeze_wind * _tuning.player.wind_drift
	assert_almost_eq(closed_speed, want_closed, maxf(0.05, absf(want_closed) * 0.05), "closed umbrella drift is wind_mps * player.wind_drift")
	Input.action_press(InputActions.UMBRELLA)
	await _frames(2)
	assert_true(umbrella.is_open, "the umbrella opened")
	await _frames(60)
	var open_speed: float = player.velocity.x
	var want_open: float = breeze_wind * _tuning.umbrella.wind_drift
	Input.action_release(InputActions.UMBRELLA)
	assert_almost_eq(open_speed, want_open, maxf(0.05, absf(want_open) * 0.05), "open umbrella drift is wind_mps * umbrella.wind_drift")
	print("weather: a lone Breeze cloud moved %.3f m over 120 ticks (want < 0.05); two Breezes pushed each other %.2f m and %.2f m toward +x at %.2f and %.2f m/s; Drizzle was pushed %.2f m at %.2f m/s; player drift closed %.2f (want %.2f), open %.2f (want %.2f)" % [
		lone_moved, pair_a_travel, pair_b_travel, pair_a_speed, pair_b_speed, push_travel, push_speed, closed_speed, want_closed, open_speed, want_open])


## Rain on people: a player under a Drizzle cloud gets wet by the amount a cell
## gets each ground step; an open umbrella keeps it all off.
func test_rain_on_people_respects_the_umbrella() -> void:
	var town: Town = _town_script()
	var weather: Weather = _new_weather(town)
	var cell: int = 10 * GroundGrid.SIZE + 10
	var at: Vector3 = town.cell_to_world(cell)
	var player: PlayerBody = _spawn_player(Vector3(at.x, 0.05, at.z), false)
	weather.add_player(player)
	var umbrella: Umbrella = player.get_node_or_null("Umbrella") as Umbrella
	assert_not_null(umbrella, "the player has an umbrella child")
	if umbrella == null:
		return
	var drizzle: CloudBody = _spawn_cloud("drizzle", "m", Vector3(at.x, 5.0, at.z))
	weather.add_cloud(drizzle)
	var amount: int = roundi(_tuning.cloud_size("m").drizzle_wet_per_s / float(_tuning.ground.step_hz))
	assert_eq(player.wetness, 0, "a dry player starts at wetness 0")
	weather.run_step()
	assert_eq(player.wetness, amount, "one ground step under the cloud wets the player by the cell's amount")
	weather.run_step()
	weather.run_step()
	assert_eq(player.wetness, amount * 3, "three ground steps wet the player three times")
	Input.action_press(InputActions.UMBRELLA)
	await _frames(2)
	assert_true(umbrella.is_open, "the umbrella opened")
	var before_open: int = player.wetness
	for i: int in 5:
		weather.run_step()
	Input.action_release(InputActions.UMBRELLA)
	var through_open: int = player.wetness - before_open
	assert_eq(through_open, 0, "an open umbrella lets nothing through")
	print("weather: rain on people: %d wet per ground step (3 steps -> wetness %d); open umbrella let %d through over 5 steps" % [amount, amount * 3, through_open])


## Going off: 40% of the volume falls in 4 s onto the cells below, three strikes
## land, mood returns to 30, and a neighbour within lightning_in_m gains
## lightning_gain * temper.
func test_going_off_pours_its_volume_strikes_three_times_and_returns_to_mood_30() -> void:
	var town: Town = _town_script()
	var weather: Weather = _new_weather(town)
	var flat: GroundGrid = _flat_grid()
	weather.grid = flat
	var striker_cell: int = 20 * GroundGrid.SIZE + 20
	var under: Array[int] = [striker_cell, striker_cell - 1, striker_cell + 1, striker_cell - GroundGrid.SIZE, striker_cell + GroundGrid.SIZE]
	for cell: int in under:
		flat.temp[cell] = -10
	var striker_at: Vector3 = town.cell_to_world(striker_cell)
	var striker: CloudBody = _spawn_cloud("thunder", "s", Vector3(striker_at.x, 20.0, striker_at.z))
	weather.add_cloud(striker)
	striker.model.mood = 0.0
	var start_volume: float = striker.model.volume
	var near: CloudBody = _spawn_cloud("drizzle", "m", Vector3(striker_at.x + 4.0, 20.0, striker_at.z))
	var far: CloudBody = _spawn_cloud("drizzle", "m", Vector3(striker_at.x + 24.0, 20.0, striker_at.z))
	near.model.volume = 0.0
	far.model.volume = 0.0
	near.model.mood = 50.0
	far.model.mood = 50.0
	weather.add_cloud(near)
	weather.add_cloud(far)
	for i: int in 11:
		weather.physics_tick(STEP_S)
	striker.model.mood = float(_content.weather.mood.goes_off_at) + 1.0
	weather.physics_tick(STEP_S)
	assert_true(striker.model.is_going_off(), "the cloud started going off")
	var lightning_gain: float = 0.0
	var gain_seen: bool = false
	var strikes_before: int = weather.strike_count
	for i: int in 240:
		weather.physics_tick(STEP_S)
		if not gain_seen and weather.strike_count > strikes_before:
			lightning_gain = near.model.mood - far.model.mood
			gain_seen = true
	assert_true(gain_seen, "a strike landed while going off")
	var strikes: int = weather.strike_count - strikes_before
	var want_volume_left: float = start_volume * (1.0 - _content.weather.mood.release_share)
	var want_wet: int = roundi(start_volume * _content.weather.mood.release_share * _tuning.cloud_size("s").drizzle_wet_per_s)
	var wet_values: Array[int] = []
	for cell: int in under:
		wet_values.append(flat.wet[cell])
	var want_gain: float = _tuning.mood.lightning_gain * near.model.temper
	assert_almost_eq(striker.model.volume, want_volume_left, 0.01, "40% of the volume was poured out in 4 s")
	assert_eq(strikes, _content.weather.mood.thunder_strikes, "the model's three strikes were struck")
	assert_almost_eq(striker.model.mood, float(_content.weather.mood.after_goes_off), 0.0001, "mood returns to after_goes_off")
	assert_false(striker.model.is_going_off(), "the cloud stopped going off")
	for cell: int in under:
		assert_true(absf(float(flat.wet[cell] - want_wet)) <= 1.0, "cell %d got the released rain: %d wet (want %d)" % [cell, flat.wet[cell], want_wet])
	assert_almost_eq(lightning_gain, want_gain, 0.001, "a cloud within lightning_in_m gained lightning_gain * temper")
	print("weather: going off poured %.1f%% of %.1f s in 4 s (cells wet %s, want %d), %d strikes, mood %.2f, lightning gain %.2f (want %.2f), volume left %.2f s" % [
		_content.weather.mood.release_share * float(10 * 10), start_volume, str(wet_values), want_wet, strikes, striker.model.mood, lightning_gain, want_gain, striker.model.volume])


func test_the_grid_steps_at_five_hertz() -> void:
	var town: Town = _town_script()
	var weather: Weather = _new_weather(town)
	var weather_grid: GroundGrid = _flat_grid()
	weather.grid = weather_grid
	var cell: int = 70 * GroundGrid.SIZE + 70
	weather_grid.wet[cell] = 200
	weather_grid.temp[cell] = 5
	var manual: GroundGrid = _flat_grid()
	manual.wet[cell] = 200
	manual.temp[cell] = 5
	for tick: int in 5:
		manual.step(tick)
	for i: int in 60:
		weather.physics_tick(STEP_S)
	assert_eq(weather.step_count, 5, "60 physics ticks make 5 grid steps")
	assert_eq(weather_grid.state_hash(), manual.state_hash(), "the grid stepped with ticks 0 to 4")
	print("weather: 60 physics ticks made %d grid steps (ticks 0 to 4), grid hash %d equals manual step(0..4) %d" % [
		weather.step_count, weather_grid.state_hash(), manual.state_hash()])


func test_mood_sources_change_mood_and_a_bad_source_is_dropped_once() -> void:
	var town: Town = _town_script()
	var weather: Weather = _new_weather(town)
	var cloud: CloudBody = _spawn_cloud("drizzle", "m", Vector3(-10.0, 10.0, -10.0))
	weather.add_cloud(cloud)
	cloud.model.mood = 50.0
	var source: FakeMoodSource = FakeMoodSource.new()
	source.relative_db = _tuning.hearing.shout_db + 10.0
	add_child_autofree(source)
	source.add_to_group(MOOD_SOURCE_GROUP)
	var ticks: int = 30
	for i: int in ticks:
		weather.physics_tick(STEP_S)
	var expected_rate: float = _tuning.mood.shout_gain_per_db_s * 10.0 * cloud.model.temper
	var expected_mood: float = 50.0 + expected_rate * float(ticks) * STEP_S
	var raised_mood: float = cloud.model.mood
	assert_almost_eq(raised_mood, expected_mood, 0.001, "the mood source's voice raised the cloud's mood")
	assert_eq(source.calls, ticks, "mood_inputs is called once per cloud per tick")
	var log_before: int = _log_size()
	var bad: NoMethodSource = NoMethodSource.new()
	bad.name = "MoodSourceWithoutMethod"
	add_child_autofree(bad)
	bad.add_to_group(MOOD_SOURCE_GROUP)
	for i: int in 5:
		weather.physics_tick(STEP_S)
	assert_eq(source.calls, ticks + 5, "the good source still supplies mood input")
	var added_lines: String = _log_since(log_before)
	var error_lines: int = 0
	for line: String in added_lines.split("\n"):
		if line.contains("MoodSourceWithoutMethod"):
			error_lines += 1
	assert_eq(error_lines, 1, "a source without mood_inputs is dropped with one error line, not one per tick")
	print("weather: mood source raised mood 50.00 -> %.2f in %d ticks (%d calls, want %.2f); bad source logged %d error line over 5 ticks" % [
		raised_mood, ticks, source.calls - 5, expected_mood, error_lines])


func _log_size() -> int:
	Log.install()
	var path: String = Log.file_path()
	if not FileAccess.file_exists(path):
		return 0
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var size: int = file.get_length()
	file.close()
	return size


func _log_since(offset: int) -> String:
	var path: String = Log.file_path()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var length: int = file.get_length() - offset
	if length <= 0:
		file.close()
		return ""
	file.seek(offset)
	var bytes: PackedByteArray = file.get_buffer(length)
	file.close()
	return bytes.get_string_from_utf8()


func test_pooled_rain_emitters_never_change_node_count_and_follow_raining_clouds() -> void:
	var town: Town = _town_script()
	var weather: Weather = _new_weather(town)
	var emitters_none: int = _emitter_count(weather)
	var children_none: int = weather.get_child_count()
	assert_gt(emitters_none, 0, "the pool is built once with the node")
	var cloud_one: CloudBody = _spawn_cloud("drizzle", "m", Vector3(-10.0, 20.0, -10.0))
	weather.add_cloud(cloud_one)
	weather.physics_tick(STEP_S)
	var emitters_one: int = _emitter_count(weather)
	var emitting_one: int = _emitting_emitters(weather)
	var children_one: int = weather.get_child_count()
	assert_eq(emitters_one, emitters_none, "one cloud does not add an emitter")
	assert_eq(children_one, children_none, "one cloud does not change the node count")
	assert_eq(emitting_one, 1, "one raining cloud uses one emitter")
	assert_true(_emitter_follows(weather, cloud_one), "the active emitter sits on the raining cloud")
	var cloud_two: CloudBody = _spawn_cloud("drizzle", "m", Vector3(0.0, 20.0, 0.0))
	var cloud_three: CloudBody = _spawn_cloud("drizzle", "m", Vector3(10.0, 20.0, 10.0))
	weather.add_cloud(cloud_two)
	weather.add_cloud(cloud_three)
	weather.physics_tick(STEP_S)
	var emitters_three: int = _emitter_count(weather)
	var emitting_three: int = _emitting_emitters(weather)
	var children_three: int = weather.get_child_count()
	assert_eq(emitters_three, emitters_none, "three clouds do not add emitters")
	assert_eq(children_three, children_none, "three clouds do not change the node count")
	assert_eq(emitting_three, 3, "three raining clouds use three emitters")
	var followed: int = 0
	for cloud: CloudBody in [cloud_one, cloud_two, cloud_three]:
		if _emitter_follows(weather, cloud):
			followed += 1
	assert_eq(followed, 3, "each raining cloud has an emitter on it")
	cloud_three.model.volume = 0.0
	weather.physics_tick(STEP_S)
	var emitting_spent: int = _emitting_emitters(weather)
	assert_eq(emitting_spent, 2, "a cloud with no rain left turns its emitter off")
	print("weather: pooled emitters: %d CPUParticles3D with 0, 1 and 3 clouds (children %d, %d, %d); emitting %d, %d then %d when one cloud runs dry; %d of 3 emitters followed their clouds" % [
		emitters_none, children_none, children_one, children_three, emitting_one, emitting_three, emitting_spent, followed])


func _emitter_count(weather: Weather) -> int:
	var count: int = 0
	for child: Node in weather.get_children():
		if child is CPUParticles3D:
			count += 1
	return count


func _emitting_emitters(weather: Weather) -> int:
	var count: int = 0
	for child: Node in weather.get_children():
		var emitter: CPUParticles3D = child as CPUParticles3D
		if emitter != null and emitter.emitting:
			count += 1
	return count


func _emitter_follows(weather: Weather, cloud: CloudBody) -> bool:
	for child: Node in weather.get_children():
		var emitter: CPUParticles3D = child as CPUParticles3D
		if emitter != null and emitter.emitting and emitter.global_position.distance_to(cloud.global_position) <= 0.01:
			return true
	return false
