class_name PlayerBody
extends CharacterBody3D
## P2.3: third-person player body. Walk, run, gravity, grip from the ground
## under the feet, and an outside pull applied as an acceleration for the
## physics tick (ARCHITECTURE 5). Numbers come from content/tuning.json: the
## player block (walk, run, mass, grips) and the ground ice thresholds.
## The body origin is at the feet.

const GRAVITY_MPS2: float = 9.81

## Movement is relative to the view: 0 faces -Z. The camera keeps this current.
var view_yaw: float = 0.0
var tuning: TuningDef = null
var ground_grid: GroundGrid = null
## World x and z of the corner of grid cell (0, 0).
var grid_origin: Vector2 = Vector2.ZERO
## Pull asked for since the last physics tick, in newtons.
var _pull_n: Vector3 = Vector3.ZERO
## Cloud size id per held rope, keyed by the rope's get_instance_id().
var _held_sizes: Dictionary[int, String] = {}
var _mass_error_logged: bool = false


func _ready() -> void:
	InputActions.register()
	if tuning == null:
		var loaded: ContentLoadResult = ContentLoader.load_all()
		if loaded.is_ok():
			tuning = loaded.content.tuning
		else:
			Log.error("player", "content failed to load: %s" % str(loaded.messages()))


## Uses the tuning from an already loaded Content.
func configure(content: Content) -> void:
	if content != null:
		tuning = content.tuning


## The ground the feet read for ice. Both may be set again by the world.
func set_ground_grid(grid: GroundGrid, origin: Vector2 = Vector2.ZERO) -> void:
	ground_grid = grid
	grid_origin = origin


func set_view_yaw(yaw: float) -> void:
	view_yaw = yaw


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
	var grounded: bool = is_on_floor()
	var grip: float = _grip_mps2(grounded)
	var want: Vector3 = _wanted_velocity()
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z).move_toward(want, grip * delta)
	flat += Vector3(pull_n.x, 0.0, pull_n.z) / mass_kg * delta
	var vertical: float = velocity.y + (pull_n.y / mass_kg - GRAVITY_MPS2) * delta
	if grounded and vertical < 0.0:
		vertical = 0.0
	velocity = Vector3(flat.x, vertical, flat.z)
	move_and_slide()
