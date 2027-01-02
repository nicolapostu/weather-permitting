class_name Weather
extends Node3D
## P2.6: weather that falls (PLAN P2.6, DESIGN 4 and 6). One node owns the
## ground and the weather: it steps the GroundGrid at ground.step_hz, lets the
## clouds' minds run each physics tick through the mood sources, and makes
## Drizzle, Breeze and Thunder act on the ground, people and other clouds.
##
## Ground: configure() makes the grid from the Town and a Reactions from
## content. The grid steps every roundi(physics_ticks_per_second /
## ground.step_hz) physics ticks, calling grid.step(tick) with tick counting
## steps from 0. step_count is the number of whole weather steps run and
## run_step() runs one whole step by hand for tests. physics_tick(delta) runs
## one physics tick by hand; _physics_process calls it.
##
## Clouds and players are explicit lists: add_cloud / remove_cloud /
## add_player / remove_player. Entries that are freed or have left the tree
## are dropped. Adding a player gives it the grid and Town.GRID_ORIGIN, and
## every physics tick each player gets player.wind from wind_at() and each
## cloud gets cloud.wind from wind_at() with itself left out, so a Breeze
## cloud pushes people, laundry and other clouds but never itself.
##
## Mood sources are the nodes in the "mood_sources" group. Each one has
## mood_inputs(cloud, out_voices, out_events) -> void, called once per cloud
## per physics tick before the model steps. A node in the group without that
## method is dropped with one Log.error line, not one per tick.
##
## Drizzle: a cell is under a cloud when its centre is within
## size_def.drizzle_radius_m of the cloud, measured horizontally. While a
## Drizzle cloud has volume and is not going off, each ground step puts
## roundi(drizzle_wet_per_s / ground.step_hz) wet on each cell under it and
## drains 1 / step_hz seconds of volume. What a going-off cloud releases is
## gathered each physics tick and put down as roundi(seconds * wet_per_s) at
## the next ground step, so a release of 40% of the volume lands in whole
## ground-step lumps. Players under a raining cloud get rain_on(amount) once
## per ground step with the same amount a cell gets, and the umbrella decides
## what gets through. A fixed pool of CPUParticles3D is built once in _ready;
## each tick the pool is placed on the raining clouds and the rest switched
## off, so the node count never changes.
##
## Breeze: wind blows toward +x. wind_at(at, except) returns Vector3(max
## wind_mps, 0, 0) over Breeze clouds that are not going off and are not
## `except`, within breeze_range_m horizontally of at, else zero. Breeze clouds
## do not spend volume by blowing. Each ground step every cell under a Breeze
## cloud gets the breeze reaction.
##
## Thunder: a Thunder cloud that is not going off strikes every
## thunder_strike_every_s seconds, counted in whole physics ticks, while its
## volume is above 0, and each strike drains that many seconds of volume.
## Strikes the model reports while going off are struck too. The target is the
## thing within thunder_range_m horizontally whose top is highest above the
## ground at its own position (other clouds: centre + radius_m; players: feet +
## the capsule's height; bollards: town.bollards) with ties to the nearer; the
## Thunder cloud is never its own target and nothing in range means the ground
## cell under the cloud. A strike on the ground or on a player applies thunder
## to the ground cell; a strike on a bollard or a cloud has no ground effect.
## Live cells are kept as a union and handed to the ground view each ground
## step while Reactions.is_live(cell, tick); the view's list is cleared once
## when the last live cell expires. Everyone standing on a live cell sits down
## for ground.live_puddle_sit_s, and a player struck directly sits down too.
## Every other cloud within mood.lightning_in_m of the target gets
## CloudModel.Event.lightning(distance) on the tick of the strike.

## The group mood sources join.
const MOOD_SOURCES: StringName = &"mood_sources"
const DRIZZLE: String = "drizzle"
const BREEZE: String = "breeze"
const THUNDER: String = "thunder"
const LOG_CATEGORY: String = "weather"
## Two tops within this many metres of each other count as a tie, and the
## nearer one is picked.
const HEIGHT_EPSILON: float = 0.0001
## The fixed rain particle pool, built once and never resized.
const EMITTER_POOL_SIZE: int = 6
const EMITTER_AMOUNT: int = 24
const EMITTER_LIFETIME_S: float = 0.5

enum TargetKind { GROUND, CLOUD, PLAYER, BOLLARD }


## One cloud's remembered weather state between ticks.
class CloudEntry:
	extends RefCounted
	var cloud: CloudBody = null
	## Mood inputs gathered from the mood sources this tick.
	var voices: Array[CloudModel.Voice] = []
	var events: Array[CloudModel.Event] = []
	## Rain a going-off model released since the last ground step.
	var rain_released_s: float = 0.0
	## Whole physics ticks since this Thunder cloud last struck.
	var thunder_ticks: int = 0
	## True once the cloud's model has stepped this tick.
	var stepped: bool = false


## What one strike hit, kept in last_strike for tests and future readouts.
class Strike:
	extends RefCounted
	var kind: int = 0
	## Where the target is: a cloud's centre, a player's feet, a bollard's top
	## (town.bollards) or a ground cell's centre.
	var position: Vector3 = Vector3.ZERO
	var cloud: CloudBody = null
	var player: PlayerBody = null
	var bollard_index: int = -1
	var cell: int = -1


## The grid the weather acts on, readable and replaceable by a test.
var grid: GroundGrid = null
## The town the grid was built from and bollards come from.
var town: Town = null
## The content the weather reads its numbers from.
var content: Content = null
## The Reactions table built from content.
var reactions: Reactions = null
## The view given to configure(), or null.
var ground_view: GroundView = null
## The seed given to configure().
var seed_value: int = 0
## Whole weather steps run so far; the tick passed to grid.step is the count
## before the step, so it counts steps from 0.
var step_count: int = 0
## Breeze and Thunder reach, copied from tuning.weather in configure().
var breeze_range_m: float = 0.0
var thunder_strike_every_s: float = 0.0
var thunder_range_m: float = 0.0
## The most recent strike and how many strikes have landed.
var last_strike: Strike = null
var strike_count: int = 0

var _clouds: Array[CloudEntry] = []
var _players: Array[PlayerBody] = []
var _bad_sources: Dictionary[int, bool] = {}
var _live_cells: PackedInt32Array = PackedInt32Array()
var _view_live: bool = false
var _emitters: Array[CPUParticles3D] = []
var _ticks_per_step: int = 1
var _ticks_since_step: int = 0


func configure(p_content: Content, p_town: Town, p_ground_view: GroundView = null, p_seed_value: int = 0) -> void:
	assert(p_content != null and p_town != null, "Weather needs Content and a Town")
	if p_content == null or p_town == null:
		return
	content = p_content
	town = p_town
	seed_value = p_seed_value
	grid = p_town.make_ground_grid(p_content, p_seed_value)
	reactions = Reactions.new(p_content)
	ground_view = p_ground_view
	if ground_view != null:
		ground_view.configure(p_content)
		ground_view.set_grid(grid)
	step_count = 0
	_ticks_since_step = 0
	_ticks_per_step = 1
	if p_content.tuning != null and p_content.tuning.ground != null:
		_ticks_per_step = maxi(1, roundi(float(Engine.physics_ticks_per_second) / float(p_content.tuning.ground.step_hz)))
	var weather_tuning: TuningDef.WeatherTuning = p_content.tuning.weather if p_content.tuning != null else null
	assert(weather_tuning != null, "tuning.json has no weather section")
	if weather_tuning != null:
		breeze_range_m = weather_tuning.breeze_range_m
		thunder_strike_every_s = weather_tuning.thunder_strike_every_s
		thunder_range_m = weather_tuning.thunder_range_m


## Whether the ground's step rate is configured (the weather can step).
func is_configured() -> bool:
	return content != null and content.tuning != null and content.tuning.ground != null and grid != null and reactions != null


func add_cloud(cloud: CloudBody) -> void:
	if cloud == null:
		return
	for entry: CloudEntry in _clouds:
		if entry.cloud == cloud:
			return
	var new_entry: CloudEntry = CloudEntry.new()
	new_entry.cloud = cloud
	_clouds.append(new_entry)


func remove_cloud(cloud: CloudBody) -> void:
	if cloud == null:
		return
	var index: int = _clouds.size() - 1
	while index >= 0:
		if _clouds[index].cloud == cloud:
			_clouds.remove_at(index)
		index -= 1


func add_player(player: PlayerBody) -> void:
	if player == null:
		return
	if _players.has(player):
		return
	_players.append(player)
	if grid != null:
		player.set_ground_grid(grid, Town.GRID_ORIGIN)


func remove_player(player: PlayerBody) -> void:
	if player == null:
		return
	var index: int = _players.size() - 1
	while index >= 0:
		if _players[index] == player:
			_players.remove_at(index)
		index -= 1


## Wind at a world position: +x at the maximum of the Breeze clouds' wind_mps
## that are not going off, are not `except`, and whose horizontal distance to
## the position is at most breeze_range_m, otherwise zero. A cloud asks with
## itself as `except` so it is not blown by its own wind.
func wind_at(at: Vector3, except: CloudBody = null) -> Vector3:
	var best: float = 0.0
	if content != null and content.weather != null:
		var breeze: ElementDef = content.weather.element(BREEZE)
		var breeze_wind: float = breeze.wind_mps if breeze != null else 0.0
		if breeze_wind > 0.0:
			for entry: CloudEntry in _clouds:
				var cloud: CloudBody = entry.cloud
				if not is_instance_valid(cloud) or cloud.model == null:
					continue
				if cloud == except:
					continue
				if cloud.model.element_id != BREEZE or cloud.model.is_going_off():
					continue
				if _horizontal_distance(cloud.global_position, at) <= breeze_range_m:
					best = maxf(best, breeze_wind)
	return Vector3(best, 0.0, 0.0)


## Every grid cell whose centre lies within radius_m horizontally of at.
func cells_under(at: Vector3, radius_m: float) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if radius_m <= 0.0:
		return out
	var cell_m: float = Town.CELL_M
	var min_cx: int = maxi(0, floori((at.x - radius_m - Town.GRID_ORIGIN.x) / cell_m))
	var max_cx: int = mini(GroundGrid.SIZE - 1, floori((at.x + radius_m - Town.GRID_ORIGIN.x) / cell_m))
	var min_cz: int = maxi(0, floori((at.z - radius_m - Town.GRID_ORIGIN.y) / cell_m))
	var max_cz: int = mini(GroundGrid.SIZE - 1, floori((at.z + radius_m - Town.GRID_ORIGIN.y) / cell_m))
	var radius_sq: float = radius_m * radius_m
	for cz: int in range(min_cz, max_cz + 1):
		var centre_z: float = Town.GRID_ORIGIN.y + (float(cz) + 0.5) * cell_m
		for cx: int in range(min_cx, max_cx + 1):
			var centre_x: float = Town.GRID_ORIGIN.x + (float(cx) + 0.5) * cell_m
			var dx: float = centre_x - at.x
			var dz: float = centre_z - at.z
			if dx * dx + dz * dz <= radius_sq:
				out.append(cz * GroundGrid.SIZE + cx)
	return out


func _ready() -> void:
	_build_emitters()


func _physics_process(delta: float) -> void:
	physics_tick(delta)


## One whole physics tick: prune, run the clouds' minds through the mood
## sources, act on their results and strikes, set every cloud's and player's
## wind, place the particle pool, and step the ground when due.
func physics_tick(delta: float) -> void:
	if not is_configured():
		return
	_prune()
	var sources: Array[Node] = []
	if is_inside_tree():
		sources = get_tree().get_nodes_in_group(MOOD_SOURCES)
	for entry: CloudEntry in _clouds:
		entry.voices.clear()
		entry.events.clear()
		entry.stepped = false
		var cloud: CloudBody = entry.cloud
		if cloud == null or cloud.model == null:
			continue
		for source: Node in sources:
			if source == null or not is_instance_valid(source):
				continue
			if source.has_method("mood_inputs"):
				source.call("mood_inputs", cloud, entry.voices, entry.events)
			else:
				_report_bad_source(source)
	var strike_plan: Array[CloudEntry] = []
	# Phase 1a: clouds already going off step first; their reported strikes
	# must happen before the other clouds step so the lightning event is felt
	# on the same tick.
	for entry: CloudEntry in _clouds:
		var cloud: CloudBody = entry.cloud
		if cloud == null or cloud.model == null:
			continue
		if cloud.model.is_going_off():
			var result: CloudModel.StepResult = cloud.model.step(delta, entry.voices, entry.events)
			entry.stepped = true
			if result.rain_released > 0.0:
				entry.rain_released_s += result.rain_released
			for _i: int in result.thunder_strikes:
				strike_plan.append(entry)
	# Phase 1b: a Thunder cloud that is not going off counts whole physics
	# ticks between strikes and spends thunder_strike_every_s of volume on each.
	var strike_ticks: int = maxi(1, roundi(thunder_strike_every_s * float(Engine.physics_ticks_per_second)))
	for entry: CloudEntry in _clouds:
		var cloud: CloudBody = entry.cloud
		if cloud == null or cloud.model == null or entry.stepped:
			continue
		if cloud.model.element_id != THUNDER:
			continue
		if cloud.model.volume > 0.0:
			entry.thunder_ticks += 1
			if entry.thunder_ticks >= strike_ticks:
				entry.thunder_ticks = 0
				cloud.model.volume = maxf(0.0, cloud.model.volume - thunder_strike_every_s)
				strike_plan.append(entry)
		else:
			entry.thunder_ticks = 0
	# Every planned strike lands now, adding its lightning events to the
	# clouds that have not stepped yet this tick.
	for entry: CloudEntry in strike_plan:
		var cloud: CloudBody = entry.cloud
		if cloud == null or cloud.model == null:
			continue
		_strike(cloud, step_count)
	# Phase 2: the clouds that were not going off step with the mood inputs and
	# any lightning events gathered this tick.
	for entry: CloudEntry in _clouds:
		var cloud: CloudBody = entry.cloud
		if cloud == null or cloud.model == null or entry.stepped:
			continue
		var result: CloudModel.StepResult = cloud.model.step(delta, entry.voices, entry.events)
		entry.stepped = true
		if result.rain_released > 0.0:
			entry.rain_released_s += result.rain_released
		for _i: int in result.thunder_strikes:
			_strike(cloud, step_count)
	for entry: CloudEntry in _clouds:
		var cloud: CloudBody = entry.cloud
		if cloud != null:
			cloud.wind = wind_at(cloud.global_position, cloud)
	for player: PlayerBody in _players:
		if player != null:
			player.wind = wind_at(player.global_position)
	_assign_emitters()
	_ticks_since_step += 1
	if _ticks_since_step >= _ticks_per_step:
		_ticks_since_step = 0
		run_step()


## One whole weather step at tick step_count: drizzle, going-off rain, breeze
## and player rain act on the ground, the grid steps at tick, the live cells
## still live are handed to the view, and the step count goes up by one. The
## grid step's cost is reported to the performance overlay (P2.9).
func run_step() -> void:
	if not is_configured():
		return
	_prune()
	var tick: int = step_count
	var ground: TuningDef.Ground = content.tuning.ground
	var step_hz: float = float(maxi(1, ground.step_hz))
	var per_step_volume: float = 1.0 / step_hz
	for entry: CloudEntry in _clouds:
		var cloud: CloudBody = entry.cloud
		if cloud == null or cloud.model == null or cloud.size_def == null:
			continue
		var model: CloudModel = cloud.model
		var size_def: TuningDef.CloudSize = cloud.size_def
		var going_off: bool = model.is_going_off()
		var amount: int = 0
		if not going_off and model.element_id == DRIZZLE and model.volume > 0.0:
			amount += roundi(size_def.drizzle_wet_per_s / step_hz)
			model.volume = maxf(0.0, model.volume - per_step_volume)
		if entry.rain_released_s > 0.0:
			amount += roundi(entry.rain_released_s * size_def.drizzle_wet_per_s)
			entry.rain_released_s = 0.0
		if amount > 0:
			var rain_cells: PackedInt32Array = cells_under(cloud.global_position, size_def.drizzle_radius_m)
			for cell: int in rain_cells:
				reactions.apply(grid, cell, DRIZZLE, amount, tick)
			for player: PlayerBody in _players:
				if player == null:
					continue
				if _horizontal_distance(player.global_position, cloud.global_position) <= size_def.drizzle_radius_m:
					player.rain_on(amount)
		if model.element_id == BREEZE:
			var breeze_cells: PackedInt32Array = cells_under(cloud.global_position, size_def.drizzle_radius_m)
			for cell: int in breeze_cells:
				reactions.apply(grid, cell, BREEZE, 0, tick)
	# P2.9: the cost of the step goes to the performance overlay (F2).
	var started_usec: int = Time.get_ticks_usec()
	grid.step(tick)
	PerfOverlay.report_ground_step_usec(Time.get_ticks_usec() - started_usec)
	var still_live: PackedInt32Array = PackedInt32Array()
	for cell: int in _live_cells:
		if reactions.is_live(cell, tick):
			still_live.append(cell)
	_live_cells = still_live
	if ground_view != null:
		if still_live.size() > 0:
			ground_view.set_live_cells(still_live)
			_view_live = true
		elif _view_live:
			ground_view.set_live_cells(PackedInt32Array())
			_view_live = false
	step_count += 1


func _strike(striking: CloudBody, tick: int) -> void:
	if town == null or grid == null or reactions == null or content == null or content.tuning == null:
		return
	var target: Strike = Strike.new()
	target.kind = TargetKind.GROUND
	var origin: Vector3 = striking.global_position
	var found: bool = false
	var best_height: float = 0.0
	var best_dist: float = 0.0
	for entry: CloudEntry in _clouds:
		var other: CloudBody = entry.cloud
		if other == null or other == striking or other.model == null or other.size_def == null:
			continue
		var cloud_at: Vector3 = other.global_position
		var cloud_dist: float = _horizontal_distance(cloud_at, origin)
		if cloud_dist > thunder_range_m:
			continue
		var cloud_height: float = (cloud_at.y + other.size_def.radius_m) - town.height_at(cloud_at.x, cloud_at.z)
		if _is_better_target(cloud_height, cloud_dist, found, best_height, best_dist):
			found = true
			best_height = cloud_height
			best_dist = cloud_dist
			target.kind = TargetKind.CLOUD
			target.cloud = other
			target.player = null
			target.bollard_index = -1
			target.cell = -1
			target.position = cloud_at
	for player: PlayerBody in _players:
		if player == null:
			continue
		var player_at: Vector3 = player.global_position
		var player_dist: float = _horizontal_distance(player_at, origin)
		if player_dist > thunder_range_m:
			continue
		var player_height: float = (player_at.y + _capsule_height_in(player)) - town.height_at(player_at.x, player_at.z)
		if _is_better_target(player_height, player_dist, found, best_height, best_dist):
			found = true
			best_height = player_height
			best_dist = player_dist
			target.kind = TargetKind.PLAYER
			target.cloud = null
			target.player = player
			target.bollard_index = -1
			target.cell = -1
			target.position = player_at
	for index: int in town.bollards.size():
		var top: Vector3 = town.bollards[index]
		var bollard_dist: float = _horizontal_distance(top, origin)
		if bollard_dist > thunder_range_m:
			continue
		var bollard_height: float = top.y - town.height_at(top.x, top.z)
		if _is_better_target(bollard_height, bollard_dist, found, best_height, best_dist):
			found = true
			best_height = bollard_height
			best_dist = bollard_dist
			target.kind = TargetKind.BOLLARD
			target.cloud = null
			target.player = null
			target.bollard_index = index
			target.cell = -1
			target.position = top
	if not found:
		var ground_cell: int = town.world_to_cell(origin)
		target.kind = TargetKind.GROUND
		target.cell = ground_cell
		target.position = town.cell_to_world(ground_cell) if ground_cell >= 0 else origin
	last_strike = target
	strike_count += 1
	var ground: TuningDef.Ground = content.tuning.ground
	var live_sit_s: float = ground.live_puddle_sit_s if ground != null else 0.0
	var struck_cell: int = -1
	if target.kind == TargetKind.PLAYER and target.player != null:
		struck_cell = town.world_to_cell(target.player.global_position)
	elif target.kind == TargetKind.GROUND:
		struck_cell = target.cell
	if struck_cell >= 0:
		var result: Reactions.Result = reactions.apply(grid, struck_cell, THUNDER, 0, tick)
		if result.live_cells.size() > 0:
			for cell: int in result.live_cells:
				if not _live_cells.has(cell):
					_live_cells.append(cell)
			for player: PlayerBody in _players:
				if player == null:
					continue
				var cell_under: int = town.world_to_cell(player.global_position)
				if result.live_cells.has(cell_under):
					player.sit_down(live_sit_s)
	if target.kind == TargetKind.PLAYER and target.player != null:
		target.player.sit_down(live_sit_s)
	var mood: TuningDef.Mood = content.tuning.mood
	if mood != null:
		for entry: CloudEntry in _clouds:
			var other: CloudBody = entry.cloud
			if other == null or other == striking:
				continue
			var distance: float = other.global_position.distance_to(target.position)
			if distance <= mood.lightning_in_m:
				entry.events.append(CloudModel.Event.lightning(distance))


func _is_better_target(height: float, dist: float, found: bool, best_height: float, best_dist: float) -> bool:
	if not found:
		return true
	if height > best_height + HEIGHT_EPSILON:
		return true
	if absf(height - best_height) <= HEIGHT_EPSILON and dist < best_dist:
		return true
	return false


func _capsule_height_in(node: Node) -> float:
	for child: Node in node.get_children():
		var shape_node: CollisionShape3D = child as CollisionShape3D
		if shape_node != null:
			var capsule: CapsuleShape3D = shape_node.shape as CapsuleShape3D
			if capsule != null:
				return capsule.height
		var nested: float = _capsule_height_in(child)
		if nested > 0.0:
			return nested
	return 0.0


func _report_bad_source(source: Node) -> void:
	var id: int = source.get_instance_id()
	if _bad_sources.has(id):
		return
	_bad_sources[id] = true
	Log.error(LOG_CATEGORY, "mood source %s has no mood_inputs(cloud, out_voices, out_events); dropped" % str(source.get_path()))


func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


func _prune() -> void:
	var index: int = _clouds.size() - 1
	while index >= 0:
		var entry: CloudEntry = _clouds[index]
		if not is_instance_valid(entry.cloud) or not entry.cloud.is_inside_tree():
			_clouds.remove_at(index)
		index -= 1
	index = _players.size() - 1
	while index >= 0:
		var player: PlayerBody = _players[index]
		if not is_instance_valid(player) or not player.is_inside_tree():
			_players.remove_at(index)
		index -= 1


func _build_emitters() -> void:
	if not _emitters.is_empty():
		return
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.62, 0.72, 0.86)
	material.roughness = 0.85
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.04, 0.25, 0.04)
	for index: int in EMITTER_POOL_SIZE:
		var emitter: CPUParticles3D = CPUParticles3D.new()
		emitter.name = "RainEmitter%d" % index
		emitter.amount = EMITTER_AMOUNT
		emitter.lifetime = EMITTER_LIFETIME_S
		emitter.local_coords = false
		emitter.emitting = false
		emitter.visible = false
		emitter.mesh = mesh
		emitter.material_override = material
		emitter.direction = Vector3.DOWN
		emitter.spread = 10.0
		emitter.gravity = Vector3(0.0, -9.8, 0.0)
		emitter.initial_velocity_min = 1.0
		emitter.initial_velocity_max = 2.0
		emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		emitter.emission_sphere_radius = 1.0
		emitter.scale_amount_min = 1.0
		emitter.scale_amount_max = 1.0
		add_child(emitter)
		_emitters.append(emitter)


func _assign_emitters() -> void:
	if _emitters.is_empty():
		return
	var raining: Array[CloudBody] = []
	for entry: CloudEntry in _clouds:
		var cloud: CloudBody = entry.cloud
		if cloud == null or cloud.model == null:
			continue
		if cloud.model.element_id == DRIZZLE and (cloud.model.volume > 0.0 or cloud.model.is_going_off()):
			raining.append(cloud)
	for index: int in _emitters.size():
		var emitter: CPUParticles3D = _emitters[index]
		if index < raining.size():
			var cloud: CloudBody = raining[index]
			if is_inside_tree():
				emitter.global_position = cloud.global_position
			else:
				emitter.position = cloud.global_position - global_position
			emitter.emitting = true
			emitter.visible = true
		else:
			emitter.emitting = false
			emitter.visible = false
