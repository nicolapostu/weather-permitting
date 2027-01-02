class_name ShiftScene
extends Node3D
## P2.8a: the shift scene, the whole loop in greybox. It builds the town, the
## player, the weather and the greybox HUD from code, runs the shift clock on
## physics time, and turns the player's own input actions into the loop:
## ready up at the gate (CONFIRM), brew a cloud at the brew spot (BREW), hook,
## haul and moor or drop it, the closing bell, the results, and again.
##
## Rulings kept here (P2.8a): the first shift of a run plays the pinned lines
## (FIRST_SHIFT_PINNED); the clock is the weather's ground step count over
## step_hz and ends at exactly the shift length; every address with a plot is
## asked for every step; a cloud going off is reported once per start at the
## nearest plot centre within WENT_OFF_RANGE_M; CONFIRM banks the total, saves
## and starts the next shift from the same company with a seed derived from
## the run seed and the shift index.
##
## Rulings kept here (P2.8b): the second shift pins the Collection ticket as
## the ticket of its first batch and spawns one stray M Thunder cloud at the
## bottom edge of town; the stray wanders on a seeded generator (its own, so
## the ticket draws do not move), is an ordinary cloud on the Weather stepper,
## and counts as collected on the step it is under control (held or moored)
## with its centre inside the Depot plot's cells. It is cleared with the other
## clouds at the end of the shift.

const PLAYER_SCENE: String = "res://src/game/player.tscn"
const CLOUD_SCENE: String = "res://src/game/cloud.tscn"
const TOWN_SCENE: String = "res://src/game/town.tscn"
const DEFAULT_RUN_SEED: int = 2027
const PLAYER_COUNT: int = 1
## The board soak, the 3:00 wind and the 6:00 keep dry of the first shift.
const FIRST_SHIFT_PINNED: Array[String] = ["allotments_soak", "windmill_wind", "laundry_keep_dry"]
## P2.8b: the second shift pins the Harbour Steps Collection ticket as the
## ticket of its first batch; its later batches draw at random from the plots.
const SECOND_SHIFT_PINNED: Array[String] = ["harbour_steps_collection"]
## The shift that pins the Collection ticket and gets the stray thundercloud.
const STRAY_SHIFT_INDEX: int = 1
## The Collection ticket's address. It is not a plot: the stray is brought to
## the Depot plot instead.
const STRAY_TICKET_ADDRESS: String = "harbour_steps"
## The stray: an M Thunder cloud (DESIGN 4: Thunder arrives before its
## permit; DESIGN 7: a solo stray is M). Never brewed.
const STRAY_SCENE: String = "res://src/game/stray_cloud.tscn"
const STRAY_SIZE_ID: String = "m"
const STRAY_ELEMENT_ID: String = "thunder"
const STRAY_DEPOT_ADDRESS: String = "depot"
## The stray's wander generator is seeded from the shift seed plus this.
const STRAY_SEED_OFFSET: int = 104729
## The next shift's seed moves on by SEED_STEP per shift worked.
const SEED_STEP: int = 7919
const GATE_RADIUS_M: float = 2.0
const BREW_RADIUS_M: float = 2.5
const MOOR_REACH_M: float = 1.5
const BREW_HEIGHT_M: float = 2.5
const WENT_OFF_RANGE_M: float = 8.0
## The gate is on the street between the Depot and the Allotments; the brew
## spot is on the street beside the middle of the Depot (greybox layout).
const GATE_CELL: Vector2i = Vector2i(46, 20)
const BREW_CELL: Vector2i = Vector2i(46, 16)
## Spawn on the street below the gate, 3.5 m from it (outside the 2 m gate).
const SPAWN_XZ: Vector2 = Vector2(-1.5, -24.0)
## Runs before the umbrella (-10), the player and clouds (0) and the camera (10).
const PHYSICS_PRIORITY: int = -20
const LOG_CATEGORY: String = "shift"
## P2.7 wiring: the debug fake loudness label sits bottom right on a layer
## above the HUD (10), right of every panel (the widest ends 16 px left of
## this spot) and below the notice line, so it is clear in every phase.
const DEBUG_LABEL_POSITION: Vector2 = Vector2(896.0, 748.0)
const DEBUG_LABEL_LAYER: int = 20

var content: Content = null
var town: Town = null
var weather: Weather = null
var player: PlayerBody = null
var camera: Camera3D = null
var company: Company = null
var store: CompanyStore = null
var shift: ShiftModel = null
var hud: ShiftHud = null
var ground_view: GroundView = null
var hearing: Hearing = null
var hands: Hands = null
var mood_ring: MoodRing = null
var settings_panel: SettingsPanel = null
## The tuning panel boot adds in the normal run (P2.9), or null. While it is
## open the player's controls are locked, like under any other menu.
var tuning_panel: TuningPanel = null
## The second shift's stray thundercloud while it is in the world, else null.
var stray: StrayCloud = null
var run_seed: int = DEFAULT_RUN_SEED
var save_folder: String = CompanyStore.DEFAULT_FOLDER
## Where the settings panel keeps settings.json; set before the scene enters
## the tree. Tests point it under res://reports/ and never user://.
var settings_folder: String = SettingsStore.DEFAULT_FOLDER
var shift_index: int = 0
var gate_position: Vector3 = Vector3.ZERO
var brew_spot: Vector3 = Vector3.ZERO
var spawn_position: Vector3 = Vector3.ZERO
var depot_center: Vector3 = Vector3.ZERO
var missing_inputs_total: int = 0

var _built: bool = false
var _step_hz: float = 5.0
var _shift_length_s: float = 0.0
var _results_max_s: float = 0.0
var _last_step: int = 0
var _brew_open: bool = false
var _brew_elements: Array[String] = []
var _brew_sizes: Array[String] = []
var _brew_element_index: int = 0
var _brew_size_index: int = 0
var _results_shown: bool = false
var _results_time_s: float = 0.0
var _went_off_state: Dictionary[int, bool] = {}


func _ready() -> void:
	if _built:
		return
	if content == null:
		var loaded: ContentLoadResult = ContentLoader.load_all()
		if loaded.is_ok():
			content = loaded.content
		else:
			Log.error(LOG_CATEGORY, "content failed to load: %s" % str(loaded.messages()))
			return
	if content.tickets == null or content.tickets.shift == null or content.tuning == null or content.tuning.ground == null:
		Log.error(LOG_CATEGORY, "content has no shift rules or ground tuning")
		return
	_built = true
	process_physics_priority = PHYSICS_PRIORITY
	InputActions.register()
	_shift_length_s = content.tickets.shift.length_s
	_results_max_s = content.tickets.shift.results_max_s
	_step_hz = float(maxi(1, content.tuning.ground.step_hz))
	_build_world()
	_build_company()
	_build_shift()


## The atmosphere of the loop, one tick. Input first, then the shift clock (the
## weather only ticks in the shift: the board and the results are untimed),
## then the HUD.
func _physics_process(delta: float) -> void:
	if not _built or shift == null:
		return
	_sync_controls_lock()
	_handle_input()
	_sync_controls_lock()
	if shift.phase == ShiftModel.Phase.RESULTS and not _results_shown:
		_enter_results()
	if shift.phase == ShiftModel.Phase.SHIFT:
		_tick_shift(delta)
	elif shift.phase == ShiftModel.Phase.RESULTS:
		_results_time_s += delta
		_drain_events()
		if _results_time_s >= _results_max_s:
			_confirm_results()
	_update_hud()


# --- public API the tests and the HUD read ----------------------------------

## True while the modal brew menu is open.
func is_brew_menu_open() -> bool:
	return _brew_open


func brew_menu_element_ids() -> Array[String]:
	return _brew_elements


func brew_menu_size_ids() -> Array[String]:
	return _brew_sizes


func brew_menu_element_id() -> String:
	if _brew_element_index >= 0 and _brew_element_index < _brew_elements.size():
		return _brew_elements[_brew_element_index]
	return ""


func brew_menu_size_id() -> String:
	if _brew_size_index >= 0 and _brew_size_index < _brew_sizes.size():
		return _brew_sizes[_brew_size_index]
	return ""


## True when the player stands within BREW_RADIUS_M of the brew spot.
func near_brew_spot() -> bool:
	if player == null:
		return false
	return _horizontal_distance(player.global_position, brew_spot) <= BREW_RADIUS_M


## Every rope the player holds right now.
func held_ropes() -> Array[Rope]:
	var out: Array[Rope] = []
	if player == null or not is_inside_tree():
		return out
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud == null:
			continue
		for rope: Rope in cloud.ropes:
			if rope.has_handler(player):
				out.append(rope)
	return out


## Index in town.bollards of the nearest bollard whose top is within
## MOOR_REACH_M horizontally of the player, or -1 when none is in reach.
func nearest_bollard_in_reach() -> int:
	if player == null or town == null:
		return -1
	var at: Vector3 = player.global_position
	var best: int = -1
	var best_m: float = MOOR_REACH_M
	for index: int in town.bollards.size():
		var top: Vector3 = town.bollards[index]
		var distance: float = Vector2(top.x - at.x, top.z - at.z).length()
		if distance <= best_m:
			if best < 0 or distance < best_m:
				best = index
				best_m = distance
	return best


## Starts the shift from the board (CONFIRM within GATE_RADIUS_M of the gate).
func start_shift() -> void:
	if shift == null or shift.phase != ShiftModel.Phase.BOARD:
		return
	hud.show_hud()
	shift.start()
	_drain_events()
	if shift_index == STRAY_SHIFT_INDEX:
		_spawn_stray()
	hud.set_hints(false, false)
	_update_hud()


# --- build -----------------------------------------------------------------

func _build_world() -> void:
	var town_packed: PackedScene = load(TOWN_SCENE) as PackedScene
	var player_packed: PackedScene = load(PLAYER_SCENE) as PackedScene
	if town_packed == null or player_packed == null:
		Log.error(LOG_CATEGORY, "town or player scene failed to load")
		return
	town = town_packed.instantiate() as Town
	if town == null:
		Log.error(LOG_CATEGORY, "town scene is not a Town")
		return
	add_child(town)
	gate_position = town.cell_to_world(GATE_CELL.y * GroundGrid.SIZE + GATE_CELL.x)
	brew_spot = town.cell_to_world(BREW_CELL.y * GroundGrid.SIZE + BREW_CELL.x)
	spawn_position = Vector3(SPAWN_XZ.x, town.height_at(SPAWN_XZ.x, SPAWN_XZ.y) + 0.05, SPAWN_XZ.y)
	depot_center = town.plot_center(STRAY_DEPOT_ADDRESS)
	player = player_packed.instantiate() as PlayerBody
	if player == null:
		Log.error(LOG_CATEGORY, "player scene is not a PlayerBody")
		return
	player.configure(content)
	add_child(player)
	player.global_position = spawn_position
	player.velocity = Vector3.ZERO
	camera = player.get_node_or_null("Camera") as Camera3D
	if camera != null:
		camera.current = true
	weather = Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.set_physics_process(false)
	ground_view = GroundView.new()
	ground_view.name = "GroundView"
	add_child(ground_view)
	var ground_mesh: MeshInstance3D = town.get_node_or_null(Town.GROUND_NODE) as MeshInstance3D
	if ground_mesh != null:
		ground_view.set_ground_mesh(ground_mesh)
	hearing = Hearing.new()
	hearing.name = "Hearing"
	hearing.configure(content)
	add_child(hearing)
	hearing.speaker = player
	hearing.set_debug_label_layout(DEBUG_LABEL_POSITION, DEBUG_LABEL_LAYER)
	hearing.notice.connect(_on_hearing_notice)
	hands = Hands.new()
	hands.name = "Hands"
	hands.configure(content)
	hands.player = player
	add_child(hands)
	hud = ShiftHud.new(content)
	hud.name = "Hud"
	add_child(hud)
	mood_ring = MoodRing.new()
	mood_ring.name = "MoodRing"
	mood_ring.configure(content)
	mood_ring.player = player
	hud.add_child(mood_ring)
	settings_panel = SettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	settings_panel.configure(content, hearing, SettingsStore.new(settings_folder))
	add_child(settings_panel)


func _build_company() -> void:
	store = CompanyStore.new(save_folder)
	var loaded: CompanyStore.LoadResult = store.load_company(content)
	if loaded.is_ok():
		company = loaded.company
	else:
		Log.error(LOG_CATEGORY, "company save could not be loaded (%s: %s); starting a new company" % [loaded.reason_key, loaded.detail])
		company = Company.new(content)


func _build_shift() -> void:
	var seed_value: int = _seed_for(shift_index)
	weather.configure(content, town, ground_view, seed_value)
	player.set_ground_grid(weather.grid, Town.GRID_ORIGIN)
	weather.add_player(player)
	_last_step = weather.step_count
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var pinned: Array[String] = []
	if shift_index == 0:
		pinned = FIRST_SHIFT_PINNED.duplicate()
	elif shift_index == STRAY_SHIFT_INDEX:
		pinned = SECOND_SHIFT_PINNED.duplicate()
	# Only tickets at the six plots can be served in this scene: random draws
	# stay on the town's plot addresses (the pinned lines are exempt).
	var plot_addresses: Array[String] = town.PLOT_ORDER.duplicate()
	shift = ShiftModel.new(content, rng, PLAYER_COUNT, _owned_permits(), pinned, plot_addresses)
	missing_inputs_total = 0
	_results_shown = false
	_results_time_s = 0.0
	_went_off_state.clear()
	_brew_open = false
	_sync_controls_lock()
	hud.set_brew_menu(false, _brew_elements, _brew_sizes, _brew_element_index, _brew_size_index)
	hud.show_board(shift.tickets)
	hud.set_clock(_shift_length_s)
	hud.set_hints(false, false)


func _seed_for(index: int) -> int:
	return run_seed + index * SEED_STEP


func _owned_permits() -> Array[String]:
	var out: Array[String] = []
	for permit: PermitDef in content.permits:
		if company.owns_permit(permit.id):
			out.append(permit.id)
	return out


func _licensed_elements() -> Array[String]:
	var out: Array[String] = []
	if content.weather == null:
		return out
	for element: ElementDef in content.weather.elements:
		for permit: PermitDef in content.permits:
			if permit.element_id == element.id and company.owns_permit(permit.id):
				out.append(element.id)
				break
	return out


func _brewable_sizes() -> Array[String]:
	var out: Array[String] = []
	var rules: TicketDefs.PlayerRules = content.tickets.rules_for(PLAYER_COUNT)
	if rules == null:
		return out
	for size: TuningDef.CloudSize in content.tuning.cloud_sizes:
		out.append(size.id)
		if size.id == rules.largest_cloud:
			break
	return out


# --- the clock -------------------------------------------------------------

func _tick_shift(delta: float) -> void:
	weather.physics_tick(delta)
	_update_cloud_ground()
	if weather.step_count != _last_step:
		_last_step = weather.step_count
		if shift.phase == ShiftModel.Phase.SHIFT:
			shift.begin_step(float(weather.step_count) / _step_hz)
			_fill_inputs()
			shift.end_step(weather.grid)
			missing_inputs_total += shift.missing_inputs
	if shift.phase == ShiftModel.Phase.SHIFT:
		_check_going_off()
	_drain_events()
	if shift.phase == ShiftModel.Phase.RESULTS:
		_enter_results()


func _fill_inputs() -> void:
	for address_id: String in town.PLOT_ORDER:
		var cells: PackedInt32Array = town.plot_cells(address_id)
		if cells.is_empty():
			continue
		var input: TicketBook.PlotInput = shift.input_for(address_id)
		input.cells = cells
		input.wind = weather.wind_at(town.plot_center(address_id)) != Vector3.ZERO
	# The Collection ticket's address is not a plot. Asking for it every step
	# keeps missing_inputs at zero, and the stray counts as collected on the
	# step it is under control at the Depot: held or moored with its centre
	# inside the Depot plot's cells.
	var stray_input: TicketBook.PlotInput = shift.input_for(STRAY_TICKET_ADDRESS)
	stray_input.stray_collected = _stray_collected_now()
	if stray_input.stray_collected and stray != null and not stray.is_home():
		stray.mark_home(Vector2(depot_center.x, depot_center.z))


func _update_cloud_ground() -> void:
	if not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud != null:
			cloud.ground_y = town.height_at(cloud.global_position.x, cloud.global_position.z)


func _check_going_off() -> void:
	if not is_inside_tree() or shift == null or shift.phase != ShiftModel.Phase.SHIFT:
		return
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud == null or cloud.model == null:
			continue
		var key: int = cloud.get_instance_id()
		var going: bool = cloud.model.is_going_off()
		var was: bool = bool(_went_off_state.get(key, false))
		if going and not was:
			_went_off_state[key] = true
			shift.cloud_went_off(_nearest_plot_address(cloud.global_position), shift.time_s)
		elif not going and was:
			_went_off_state[key] = false


## The nearest plot centre within WENT_OFF_RANGE_M horizontally, or "".
func _nearest_plot_address(at: Vector3) -> String:
	var best: String = ""
	var best_m: float = WENT_OFF_RANGE_M
	for address_id: String in town.PLOT_ORDER:
		if town.plot_cells(address_id).is_empty():
			continue
		var centre: Vector3 = town.plot_center(address_id)
		var distance: float = _horizontal_distance(at, centre)
		if distance <= best_m:
			if best == "" or distance < best_m:
				best = address_id
				best_m = distance
	return best


func _drain_events() -> void:
	if shift == null:
		return
	for event: ShiftModel.ShiftEvent in shift.take_events():
		hud.push_event(event, shift.tickets)


# --- input -----------------------------------------------------------------

func _handle_input() -> void:
	if shift == null or player == null:
		return
	# The settings panel is modal and handles its own keys (Escape closes it,
	# the movement actions move the selection), so nothing here reads input
	# while it is open.
	if _settings_open():
		return
	if Input.is_action_just_pressed(InputActions.BREW):
		if _brew_open:
			_close_brew_menu()
		elif shift.phase == ShiftModel.Phase.SHIFT and not player.are_controls_locked() and near_brew_spot():
			_open_brew_menu()
		return
	if _brew_open:
		_menu_navigation()
		if Input.is_action_just_pressed(InputActions.CONFIRM):
			_consume_jump()
			_brew_chosen()
		return
	if Input.is_action_just_pressed(InputActions.CONFIRM):
		if shift.phase == ShiftModel.Phase.BOARD:
			if _near_gate():
				_consume_jump()
				start_shift()
		elif shift.phase == ShiftModel.Phase.RESULTS:
			if _results_shown:
				_consume_jump()
				_confirm_results()
		return
	if Input.is_action_just_pressed(InputActions.MOOR):
		_moor()
	if Input.is_action_just_pressed(InputActions.DROP):
		_drop()


## True while the modal settings panel is open (P2.7b).
func _settings_open() -> bool:
	return settings_panel != null and settings_panel.is_open()


## True while the tuning panel is open (P2.9). Boot sets it in the normal run;
## the self-test run and a scene built on its own have none.
func _tuning_open() -> bool:
	return tuning_panel != null and tuning_panel.is_open()


## The one rule for the player's controls: the body ignores move, run, jump,
## hook and the umbrella while the settings panel is open, the tuning panel is
## open, the brew menu is open, or the results are showing; otherwise the body
## has control back.
func _sync_controls_lock() -> void:
	if player == null or shift == null:
		return
	var locked: bool = _settings_open() or _tuning_open() or _brew_open or shift.phase == ShiftModel.Phase.RESULTS
	if player.are_controls_locked() != locked:
		player.set_controls_locked(locked)


## Hearing's no-microphone notice, worded by content, on the HUD notice line.
func _on_hearing_notice(key: StringName) -> void:
	if hud == null or content == null:
		return
	hud.show_notice(content.text(String(key)))


## CONFIRM shares JOY_BUTTON_A with JUMP on purpose (P2.8a ruling 3): when a
## CONFIRM press acts (at the gate on the board, in the brew menu, on the
## results), the player is told to swallow that JUMP press in the same tick,
## before its own physics runs, so it does not jump. Releasing the action
## alone cannot do this: Input.is_action_just_pressed stays true for the rest
## of the tick the press landed in. A CONFIRM press that does nothing leaves
## JUMP alone.
func _consume_jump() -> void:
	if player != null:
		player.consume_jump()


func _near_gate() -> bool:
	return _horizontal_distance(player.global_position, gate_position) <= GATE_RADIUS_M


func _open_brew_menu() -> void:
	_brew_elements = _licensed_elements()
	_brew_sizes = _brewable_sizes()
	if _brew_elements.is_empty() or _brew_sizes.is_empty():
		return
	_brew_element_index = 0
	_brew_size_index = 0
	_brew_open = true
	_sync_controls_lock()
	hud.set_brew_menu(true, _brew_elements, _brew_sizes, _brew_element_index, _brew_size_index)


func _close_brew_menu() -> void:
	_brew_open = false
	_sync_controls_lock()
	hud.set_brew_menu(false, _brew_elements, _brew_sizes, _brew_element_index, _brew_size_index)


func _menu_navigation() -> void:
	var element_count: int = _brew_elements.size()
	if element_count > 0:
		if Input.is_action_just_pressed(InputActions.MOVE_BACK):
			_brew_element_index = (_brew_element_index + 1) % element_count
		elif Input.is_action_just_pressed(InputActions.MOVE_FORWARD):
			_brew_element_index = (_brew_element_index - 1 + element_count) % element_count
	var size_count: int = _brew_sizes.size()
	if size_count > 0:
		if Input.is_action_just_pressed(InputActions.MOVE_RIGHT):
			_brew_size_index = (_brew_size_index + 1) % size_count
		elif Input.is_action_just_pressed(InputActions.MOVE_LEFT):
			_brew_size_index = (_brew_size_index - 1 + size_count) % size_count
	hud.set_brew_menu(true, _brew_elements, _brew_sizes, _brew_element_index, _brew_size_index)


func _brew_chosen() -> void:
	if _brew_elements.is_empty() or _brew_sizes.is_empty():
		_close_brew_menu()
		return
	var element_id: String = _brew_elements[_brew_element_index]
	var size_id: String = _brew_sizes[_brew_size_index]
	_close_brew_menu()
	_spawn_cloud(size_id, element_id)


func _spawn_cloud(size_id: String, element_id: String) -> CloudBody:
	var packed: PackedScene = load(CLOUD_SCENE) as PackedScene
	if packed == null:
		return null
	var cloud: CloudBody = packed.instantiate() as CloudBody
	if cloud == null:
		return null
	cloud.configure(content, size_id, element_id)
	add_child(cloud)
	var at: Vector3 = brew_spot + Vector3.UP * BREW_HEIGHT_M
	cloud.global_position = at
	cloud.linear_velocity = Vector3.ZERO
	cloud.ground_y = town.height_at(at.x, at.z)
	weather.add_cloud(cloud)
	return cloud


## P2.8b: spawns the second shift's stray M Thunder cloud at the bottom edge of
## town, driven by its own seeded generator, and puts the appearing line on the
## HUD. It is added to the Weather stepper like any cloud.
func _spawn_stray() -> void:
	if stray != null:
		return
	var packed: PackedScene = load(STRAY_SCENE) as PackedScene
	if packed == null:
		Log.error(LOG_CATEGORY, "stray cloud scene failed to load")
		return
	var cloud: StrayCloud = packed.instantiate() as StrayCloud
	if cloud == null:
		Log.error(LOG_CATEGORY, "stray cloud scene is not a StrayCloud")
		return
	cloud.configure(content, STRAY_SIZE_ID, STRAY_ELEMENT_ID)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_for(shift_index) + STRAY_SEED_OFFSET
	var at_xz: Vector2 = cloud.begin_wander(rng)
	add_child(cloud)
	var ground: float = town.height_at(at_xz.x, at_xz.y)
	cloud.ground_y = ground
	var at: Vector3 = Vector3(at_xz.x, ground + cloud.altitude_m(), at_xz.y)
	cloud.global_position = at
	cloud.linear_velocity = Vector3.ZERO
	cloud.set_spawn_position(at)
	weather.add_cloud(cloud)
	stray = cloud
	_push_stray_event()


## True when the stray is under control (a rope holds it, held or moored) with
## its centre inside the Depot plot's cells.
func _stray_collected_now() -> bool:
	if stray == null or town == null or not is_instance_valid(stray) or stray.is_dropped():
		return false
	var cell: int = town.world_to_cell(stray.global_position)
	if cell < 0:
		return false
	return town.plot_cells(STRAY_DEPOT_ADDRESS).has(cell)


## The HUD event line when the stray appears. The scene owns the stray, so it
## pushes this event straight to the HUD, after the shift's own events of the
## same tick.
func _push_stray_event() -> void:
	if hud == null or shift == null:
		return
	var event: ShiftModel.ShiftEvent = ShiftModel.ShiftEvent.new()
	event.kind = ShiftHud.EVENT_STRAY
	event.time_s = shift.time_s
	hud.push_event(event, shift.tickets)


## The HUD shows the stray hint while the stray is loose (not yet home).
func _stray_hint_needed() -> bool:
	return stray != null and is_instance_valid(stray) and not stray.is_home()


func _moor() -> void:
	if player == null or town == null:
		return
	if player.are_controls_locked() or player.is_sitting():
		return
	var ropes: Array[Rope] = held_ropes()
	if ropes.is_empty():
		return
	var index: int = nearest_bollard_in_reach()
	if index < 0:
		return
	var point: Vector3 = town.bollards[index]
	for rope: Rope in ropes:
		rope.moor(point)


func _drop() -> void:
	if player == null:
		return
	if player.are_controls_locked() or player.is_sitting():
		return
	for rope: Rope in held_ropes():
		rope.drop(player)


# --- results and again -----------------------------------------------------

func _enter_results() -> void:
	if _results_shown or shift == null or shift.phase != ShiftModel.Phase.RESULTS:
		return
	_drain_events()
	_brew_open = false
	hud.set_brew_menu(false, _brew_elements, _brew_sizes, _brew_element_index, _brew_size_index)
	_results_shown = true
	_results_time_s = 0.0
	hud.set_hints(false, false)
	hud.show_results(shift.results(), shift.tickets)
	_sync_controls_lock()


func _confirm_results() -> void:
	if not _results_shown or shift == null or shift.phase != ShiftModel.Phase.RESULTS:
		return
	var results: ShiftModel.Results = shift.results()
	company.pay_in(results.total_bob)
	company.shifts_worked += 1
	var saved: CompanyStore.SaveResult = store.save(company)
	if not saved.ok:
		Log.error(LOG_CATEGORY, "save failed: %s %s" % [saved.reason_key, saved.detail])
	_next_shift()


func _next_shift() -> void:
	_clear_clouds()
	shift_index += 1
	player.global_position = spawn_position
	player.velocity = Vector3.ZERO
	player.wind = Vector3.ZERO
	_build_shift()
	_update_hud()


func _clear_clouds() -> void:
	if not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud == null or cloud.get_parent() != self:
			continue
		for rope: Rope in cloud.ropes:
			if rope != null:
				rope.release_all()
		weather.remove_cloud(cloud)
		remove_child(cloud)
		cloud.queue_free()
	stray = null


func _update_hud() -> void:
	if shift == null or hud == null or player == null:
		return
	if shift.phase != ShiftModel.Phase.SHIFT:
		return
	hud.set_clock(_shift_length_s - shift.time_s)
	hud.set_tickets(shift.tickets)
	var active: bool = not _brew_open
	hud.set_hints(active and near_brew_spot(), active and not held_ropes().is_empty() and nearest_bollard_in_reach() >= 0, active and _stray_hint_needed())


func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()
