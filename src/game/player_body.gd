class_name PlayerBody
extends CharacterBody3D
## P2.3: third-person player body. Walk, run, gravity, grip from the ground
## under the feet, and an outside pull applied as an acceleration for the
## physics tick (ARCHITECTURE 5). Numbers come from content/tuning.json: the
## player block (walk, run, jump, mass, grips) and the ground ice thresholds.
## P2.5: jump, the open umbrella's fall cap, rain kept off, and hooking a
## cloud's rope with the closed umbrella (DESIGN 5). The body origin is at
## the feet.

const GRAVITY_MPS2: float = 9.81
## Slack on the hook reach, in metres: a cloud placed exactly at
## hook_reach_m + radius_m from the hook point still hooks.
const REACH_EPSILON_M: float = 0.001
## Most ropes one cloud may carry.
const MAX_ROPES: int = 2

## Movement is relative to the view: 0 faces -Z. The camera keeps this current.
var view_yaw: float = 0.0
## How wet the body is, 0 to 255. Raised by rain_on; P2.6 calls it.
var wetness: int = 0
## Wind velocity at the body in m/s, set by the world each physics tick (P2.6).
## It drifts the wanted horizontal velocity by player.wind_drift with the
## umbrella closed and by umbrella.wind_drift with it open.
var wind: Vector3 = Vector3.ZERO
var tuning: TuningDef = null
var ground_grid: GroundGrid = null
## World x and z of the corner of grid cell (0, 0).
var grid_origin: Vector2 = Vector2.ZERO
## Pull asked for since the last physics tick, in newtons.
var _pull_n: Vector3 = Vector3.ZERO
## Seconds left sitting on the floor after sit_down(); 0 means standing.
var _sit_left_s: float = 0.0
## Cloud size id per held rope, keyed by the rope's get_instance_id().
var _held_sizes: Dictionary[int, String] = {}
var _mass_error_logged: bool = false
## The Umbrella child of the player scene, or null when there is none.
var _umbrella: Umbrella = null
## P2.8a: while locked the body ignores move, run, jump, hook and the umbrella
## action (the open umbrella keeps its state); rope pulls, sitting and the wind
## still move it, and the camera still orbits.
var _controls_locked: bool = false
## P2.8a fix (L2): set by consume_jump() when the scene swallows a JUMP press
## that is the same joypad A press as a CONFIRM that acted. Cleared on the next
## physics tick whether or not that tick had a JUMP press.
var _jump_consumed: bool = false


func _ready() -> void:
	InputActions.register()
	if tuning == null:
		var loaded: ContentLoadResult = ContentLoader.load_all()
		if loaded.is_ok():
			tuning = loaded.content.tuning
		else:
			Log.error("player", "content failed to load: %s" % str(loaded.messages()))
	_configure_umbrella()


## Uses the tuning from an already loaded Content.
func configure(content: Content) -> void:
	if content != null:
		tuning = content.tuning
	_configure_umbrella()


## Gives the Umbrella child this body's tuning, if the scene has one.
func _configure_umbrella() -> void:
	if _umbrella == null:
		_umbrella = get_node_or_null("Umbrella") as Umbrella
	if _umbrella != null and tuning != null:
		_umbrella.configure(tuning)


## The ground the feet read for ice. Both may be set again by the world.
func set_ground_grid(grid: GroundGrid, origin: Vector2 = Vector2.ZERO) -> void:
	ground_grid = grid
	grid_origin = origin


func set_view_yaw(yaw: float) -> void:
	view_yaw = yaw


## Sits the body on the floor for seconds (P2.6: a live puddle's shock). While
## sitting it ignores move, run, jump and hook input and does not drift with
## the wind; it stands up by itself when the time runs out. A second sit_down
## while sitting restarts the count with the longer of the two times. A time
## that is not finite or not positive is ignored.
func sit_down(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	_sit_left_s = maxf(_sit_left_s, seconds)


## True while the body is sitting on the floor.
func is_sitting() -> bool:
	return _sit_left_s > 0.0


## Locks or unlocks the body's own actions (P2.8a ruling 4: the brew menu and
## the results). Locked: move, run, jump and hook are ignored and the umbrella
## action leaves the open state as it is. Rope pulls, sitting, the wind and a
## camera orbit still work.
func set_controls_locked(locked: bool) -> void:
	_controls_locked = locked
	if _umbrella == null:
		_umbrella = get_node_or_null("Umbrella") as Umbrella
	if _umbrella != null:
		_umbrella.set_controls_locked(locked)


## True while the body's own actions are locked.
func are_controls_locked() -> bool:
	return _controls_locked


## Swallows the next physics tick's JUMP press (P2.8a fix L2): the scene calls
## this before the body's physics runs when a CONFIRM press acts, because
## JOY_BUTTON_A is both JUMP and CONFIRM. A press the scene did not consume
## jumps as usual.
func consume_jump() -> void:
	_jump_consumed = true


## The rope contract (ARCHITECTURE 5): the rope calls this every physics tick
## with the tension it feels, in newtons. Pulls accumulate over the tick and
## are felt as an acceleration of force_n / mass_kg on this body's next tick.
## A pull that is not finite is ignored.
func apply_pull(force_n: Vector3) -> void:
	if not force_n.is_finite():
		return
	_pull_n += force_n


## P2.4's Rope calls this through Object.call with its get_instance_id() as
## rope_key when a cloud is taken, dropped or handed over. The body remembers
## the size of the cloud on each rope it holds; an empty size_id forgets that
## rope, and a key it never saw is harmless.
func set_holding_size(rope_key: int, size_id: String) -> void:
	if size_id == "":
		_held_sizes.erase(rope_key)
	else:
		_held_sizes[rope_key] = size_id


## True while any held cloud is larger than the first (smallest) size in
## content. DESIGN 5: running is not allowed while holding M or L.
func is_holding_heavy() -> bool:
	if tuning == null or tuning.cloud_sizes.is_empty():
		return false
	var smallest: String = tuning.cloud_sizes[0].id
	for size_id: String in _held_sizes.values():
		if size_id != smallest:
			return true
	return false


## The grid cell under a world position, or -1 when it is outside the grid.
func ground_cell_at(world_position: Vector3) -> int:
	var cell_x: int = floori(world_position.x - grid_origin.x)
	var cell_z: int = floori(world_position.z - grid_origin.y)
	if cell_x < 0 or cell_x >= GroundGrid.SIZE or cell_z < 0 or cell_z >= GroundGrid.SIZE:
		return -1
	return cell_z * GroundGrid.SIZE + cell_x


## Whether the cell under the feet is ice: wet >= ground.ice_wet and
## temp <= ground.ice_temp. No grid, or outside it, is not ice.
func is_on_ice() -> bool:
	if ground_grid == null or tuning == null or tuning.ground == null:
		return false
	var cell: int = ground_cell_at(global_position)
	if cell < 0:
		return false
	var ground: TuningDef.Ground = tuning.ground
	return ground_grid.wet[cell] >= ground.ice_wet and ground_grid.temp[cell] <= ground.ice_temp


## The grip in m/s^2 used right now: air when not on the floor, ice on ice,
## dry grip otherwise.
func current_grip_mps2() -> float:
	return _grip_mps2(is_on_floor())


func _grip_mps2(grounded: bool) -> float:
	if tuning == null or tuning.player == null:
		return 0.0
	if not grounded:
		return tuning.player.grip_air_mps2
	if is_on_ice():
		return tuning.player.grip_ice_mps2
	return tuning.player.grip_dry_mps2


func _wanted_velocity() -> Vector3:
	if _controls_locked:
		return Vector3.ZERO
	var input: Vector2 = Input.get_vector(
		InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT,
		InputActions.MOVE_FORWARD, InputActions.MOVE_BACK)
	var speed: float = tuning.player.walk_mps
	if Input.is_action_pressed(InputActions.RUN) and not is_holding_heavy():
		speed = tuning.player.run_mps
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, view_yaw) * speed


func _physics_process(delta: float) -> void:
	if tuning == null or tuning.player == null:
		return
	var mass_kg: float = tuning.player.mass_kg
	if not (mass_kg > 0.0):
		# The loader forbids this; a body set up by hand must not go NaN.
		if not _mass_error_logged:
			_mass_error_logged = true
			Log.error("player", "player.mass_kg must be greater than 0, got %s; the body stays put" % str(mass_kg))
		_pull_n = Vector3.ZERO
		velocity = Vector3.ZERO
		return
	var pull_n: Vector3 = _pull_n
	_pull_n = Vector3.ZERO
	var sitting: bool = _sit_left_s > 0.0
	if sitting:
		_sit_left_s = maxf(0.0, _sit_left_s - delta)
	var grounded: bool = is_on_floor()
	var grip: float = _grip_mps2(grounded)
	var want: Vector3 = Vector3.ZERO
	if not sitting:
		want = _wanted_velocity()
		var drift: float = tuning.player.wind_drift
		if _umbrella_is_open() and tuning.umbrella != null:
			drift = tuning.umbrella.wind_drift
		want += wind * drift
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z).move_toward(want, grip * delta)
	flat += Vector3(pull_n.x, 0.0, pull_n.z) / mass_kg * delta
	var vertical: float = velocity.y + (pull_n.y / mass_kg - GRAVITY_MPS2) * delta
	if grounded and vertical < 0.0:
		vertical = 0.0
	var jump_just_pressed: bool = Input.is_action_just_pressed(InputActions.JUMP)
	if _jump_consumed:
		_jump_consumed = false
		jump_just_pressed = false
	if grounded and not sitting and not _controls_locked and jump_just_pressed:
		vertical = tuning.player.jump_mps
	# The open umbrella slows a fall whatever gravity and a rope's pull do. The
	# cap is on the velocity the move uses, so every tick of the fall obeys it.
	if not grounded and _umbrella_is_open() and tuning.umbrella != null:
		vertical = maxf(vertical, -tuning.umbrella.fall_speed_mps)
	velocity = Vector3(flat.x, vertical, flat.z)
	move_and_slide()
	if not sitting and not _controls_locked and Input.is_action_just_pressed(InputActions.HOOK):
		_hook_nearest()


## Wets the body with what a cloud's rain delivers and returns what got
## through: 0 while the umbrella is open, otherwise wet, with a negative wet
## counting as 0. Wetness is held between 0 and 255.
func rain_on(wet: int) -> int:
	var through: int = 0
	if not _umbrella_is_open():
		through = maxi(wet, 0)
	wetness = clampi(wetness + through, 0, 255)
	return through


## Where the closed umbrella hooks a cloud: straight above the body at the
## rope hand plus the umbrella's length.
func hook_point() -> Vector3:
	if tuning == null or tuning.rope == null or tuning.umbrella == null:
		return global_position
	return global_position + Vector3.UP * (tuning.rope.hand_height_m + tuning.umbrella.length_m)


## The gap between the hook point and the cloud's surface: the distance to the
## cloud's centre less its radius. Reach and the hook's choice of cloud are
## both measured with this gap.
func hook_gap_m(cloud: CloudBody) -> float:
	if cloud == null or cloud.size_def == null:
		return INF
	return cloud.global_position.distance_to(hook_point()) - cloud.size_def.radius_m


## True when the nearest point of the cloud's sphere is within
## umbrella.hook_reach_m of the hook point.
func in_hook_reach(cloud: CloudBody) -> bool:
	if cloud == null or cloud.size_def == null or tuning == null or tuning.umbrella == null:
		return false
	return hook_gap_m(cloud) <= tuning.umbrella.hook_reach_m + REACH_EPSILON_M


## Takes or adds a rope on cloud with the closed umbrella (DESIGN 5): an empty
## or moored rope is taken (a moored one is unmoored), a cloud with no rope
## gets its first, and a second rope is added only on a cloud whose size is not
## the first in content and which carries fewer than MAX_ROPES. It takes
## nothing while the umbrella is open, the cloud is out of reach, the one rope
## of a first-size cloud is already held, or this body already holds a rope on
## that cloud.
func try_hook(cloud: CloudBody) -> bool:
	if not can_hook(cloud):
		return false
	for candidate: Rope in cloud.ropes:
		if candidate.is_moored() or not candidate.is_active():
			candidate.take(self)
			return true
	if cloud.ropes.is_empty():
		var first: Rope = cloud.add_rope()
		first.take(self)
		return true
	var second: Rope = cloud.add_rope()
	second.take(self)
	return true


## True when try_hook(cloud) would take a rope now: the umbrella is closed,
## the cloud is in reach, this body does not already hold a rope on it, and
## the cloud has an empty or moored rope, no ropes at all, or room for a
## second rope and a size that is not the first in content.
func can_hook(cloud: CloudBody) -> bool:
	if cloud == null or cloud.size_def == null or tuning == null:
		return false
	if tuning.rope == null or tuning.umbrella == null:
		return false
	if _umbrella_is_open() or not in_hook_reach(cloud):
		return false
	for rope: Rope in cloud.ropes:
		if rope.has_handler(self):
			return false
	for candidate: Rope in cloud.ropes:
		if candidate.is_moored() or not candidate.is_active():
			return true
	if cloud.ropes.is_empty():
		return true
	return cloud.ropes.size() < MAX_ROPES and not _is_first_cloud_size(cloud.size_def.id)


## The nearest cloud in the "clouds" group whose surface gap is within the
## closed umbrella's hook reach of the hook point, or null.
func nearest_cloud_in_reach() -> CloudBody:
	return _nearest_cloud(false)


## The cloud the hook action would take: among the clouds in the "clouds"
## group that are in reach and can actually be hooked now, the one with the
## smallest gap between the hook point and its surface. An exact tie in gap
## goes to the smallest global position (x first, then y, then z) and then the
## smallest size id, so neither scene tree nor group order can change the
## answer.
func nearest_hookable_cloud() -> CloudBody:
	return _nearest_cloud(true)


## The hook action: takes the nearest cloud in reach it can actually hook.
func _hook_nearest() -> void:
	var cloud: CloudBody = nearest_hookable_cloud()
	if cloud != null:
		try_hook(cloud)


## The cloud with the smallest surface gap among the group's clouds that are
## in reach (and hookable, when hookable_only is set).
func _nearest_cloud(hookable_only: bool) -> CloudBody:
	if not is_inside_tree() or tuning == null or tuning.umbrella == null:
		return null
	var best: CloudBody = null
	var best_gap_m: float = INF
	for node: Node in get_tree().get_nodes_in_group(CloudBody.GROUP):
		var cloud: CloudBody = node as CloudBody
		if cloud == null or cloud.size_def == null:
			continue
		if hookable_only:
			if not can_hook(cloud):
				continue
		elif not in_hook_reach(cloud):
			continue
		var gap_m: float = hook_gap_m(cloud)
		if best == null or _cloud_comes_before(cloud, gap_m, best, best_gap_m):
			best = cloud
			best_gap_m = gap_m
	return best


func _cloud_comes_before(cloud: CloudBody, cloud_gap_m: float, best: CloudBody, best_gap_m: float) -> bool:
	if cloud_gap_m != best_gap_m:
		return cloud_gap_m < best_gap_m
	var cloud_at: Vector3 = cloud.global_position
	var best_at: Vector3 = best.global_position
	if cloud_at.x != best_at.x:
		return cloud_at.x < best_at.x
	if cloud_at.y != best_at.y:
		return cloud_at.y < best_at.y
	if cloud_at.z != best_at.z:
		return cloud_at.z < best_at.z
	return cloud.size_def.id < best.size_def.id


func _is_first_cloud_size(size_id: String) -> bool:
	return not tuning.cloud_sizes.is_empty() and tuning.cloud_sizes[0].id == size_id


func _umbrella_is_open() -> bool:
	return _umbrella != null and _umbrella.is_open
