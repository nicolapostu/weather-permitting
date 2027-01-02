class_name StrayCloud
extends CloudBody
## P2.8b: the stray thundercloud of the second shift (DESIGN 4 and 7). It is
## an ordinary CloudBody on the Weather stepper: wind, drag, ropes, mood
## sources, rain, lightning and going off behave as for any cloud except that
## while no rope holds it (held or moored) it wanders under its own steering
## instead of getting the lift that raises a dropped brewed cloud. Once home
## it settles at the Depot and stays there.
##
## The wander is seeded: begin_wander() takes a RandomNumberGenerator the scene
## seeded from the run and shift. No global randomness and no engine time. The
## spawn is at the bottom edge of the slope (the Harbour Steps end), outside
## the six plots; every waypoint is on the west side of the slope, clear of the
## plots, and the hover height is low enough for the closed umbrella's hook to
## take it from the ground below.

## The seeded start: z at the bottom edge of the hill, x within these bounds.
const SPAWN_Z_M: float = 45.0
const SPAWN_MIN_X_M: float = -38.0
const SPAWN_MAX_X_M: float = -24.0
## Where it wanders: west of the plot column (the plots start at x = -12),
## inside the slope (half 48 m). The first leg heads north into town.
const WANDER_MIN_X_M: float = -43.0
const WANDER_MAX_X_M: float = -14.0
const WANDER_MIN_Z_M: float = -43.0
const WANDER_MAX_Z_M: float = 42.0
const FIRST_MIN_X_M: float = -36.0
const FIRST_MAX_X_M: float = -16.0
const FIRST_MIN_Z_M: float = -24.0
const FIRST_MAX_Z_M: float = 0.0
## How high above the ground it floats: low enough for a closed umbrella
## (hook point 2.2 m up, reach 5 m, M radius 1.1 m) to take it from the
## ground below.
const ALTITUDE_MIN_M: float = 2.6
const ALTITUDE_MAX_M: float = 3.6
## Horizontal speed of the wander and the arrival radius of a waypoint.
const WANDER_SPEED_MPS: float = 2.0
const WAYPOINT_ARRIVE_M: float = 1.2
## Once home (collected at the Depot) it returns to the given point and stays.
const HOME_SPEED_MPS: float = 2.0
const HOME_ARRIVE_M: float = 0.2
## Vertical and horizontal steering: how fast the height hold moves (m/s) and
## how strongly it chases the wanted height (per second).
const VERTICAL_SPEED_MAX_MPS: float = 2.0
const HEIGHT_GAIN_PER_S: float = 1.5
## Hard guard: a centre beyond this distance from the middle of the slope is
## steered straight back in.
const SLOPE_KEEP_M: float = 45.5
const RETURN_SPEED_MPS: float = 3.0

var _rng: RandomNumberGenerator = null
var _home: bool = false
var _home_xz: Vector2 = Vector2.ZERO
var _target_xz: Vector2 = Vector2.ZERO
var _has_target: bool = false
var _altitude_m: float = ALTITUDE_MIN_M
var _spawn_at: Vector3 = Vector3.ZERO


## Picks the seeded start at the bottom edge of the town and the wandering
## height. Returns the spawn point's world x and z; the caller puts it on the
## hill and remembers the position with set_spawn_position().
func begin_wander(rng: RandomNumberGenerator) -> Vector2:
	assert(rng != null, "the stray's wander needs a seeded generator")
	_rng = rng
	if _rng == null:
		return Vector2.ZERO
	var x: float = _rng.randf_range(SPAWN_MIN_X_M, SPAWN_MAX_X_M)
	_altitude_m = _rng.randf_range(ALTITUDE_MIN_M, ALTITUDE_MAX_M)
	_home = false
	_has_target = false
	_pick_next_target()
	return Vector2(x, SPAWN_Z_M)


## The hover height above the ground the stray keeps while no rope holds it.
func altitude_m() -> float:
	return _altitude_m


## Remembers where the stray appeared, for the scene and tests to report.
func set_spawn_position(at: Vector3) -> void:
	_spawn_at = at


## Where the stray appeared when the shift started.
func spawn_position() -> Vector3:
	return _spawn_at


## True once the stray has been collected at the Depot.
func is_home() -> bool:
	return _home


## Marks the stray collected at at_xz: from now on, unroped, it settles at
## that point and stays there instead of wandering on.
func mark_home(at_xz: Vector2) -> void:
	_home = true
	_home_xz = at_xz
	_target_xz = at_xz
	_has_target = true


## One physics tick. A rope (held or moored) governs it with the normal cloud
## forces; with no active rope it wanders (or stays home) under its own
## steering instead of getting the lift that raises a dropped cloud.
func physics_step(delta: float) -> void:
	if model == null or size_def == null or rope_def == null:
		return
	if not is_dropped():
		super.physics_step(delta)
		return
	var drag: float = size_def.drag_ns_per_m
	if drag <= 0.0:
		return
	var desired: Vector3 = _desired_velocity()
	apply_central_force((desired - linear_velocity) * drag)


## The ground velocity the steering asks for: the wind plus the steer toward
## the target while wandering, or the steer home once home; vertical is the
## height hold. The normal cloud drag then pulls the body toward it.
func _desired_velocity() -> Vector3:
	var at: Vector3 = global_position
	var xz: Vector2 = Vector2(at.x, at.z)
	var height_m: float = at.y - ground_y
	var vertical: float = clampf((_altitude_m - height_m) * HEIGHT_GAIN_PER_S, -VERTICAL_SPEED_MAX_MPS, VERTICAL_SPEED_MAX_MPS)
	var steer_x: float = 0.0
	var steer_z: float = 0.0
	if _rng != null:
		if _home:
			var to_home: Vector2 = _home_xz - xz
			var home_dist: float = to_home.length()
			if home_dist > HOME_ARRIVE_M:
				var home_dir: Vector2 = to_home / home_dist
				var home_speed: float = minf(HOME_SPEED_MPS, home_dist * HEIGHT_GAIN_PER_S)
				steer_x = home_dir.x * home_speed
				steer_z = home_dir.y * home_speed
		else:
			if not _has_target or _target_xz.distance_to(xz) <= WAYPOINT_ARRIVE_M:
				_pick_next_target()
			var to_target: Vector2 = _target_xz - xz
			var dist: float = to_target.length()
			if dist > 0.0001:
				var dir: Vector2 = to_target / dist
				var speed: float = minf(WANDER_SPEED_MPS, dist * HEIGHT_GAIN_PER_S)
				steer_x = dir.x * speed
				steer_z = dir.y * speed
	# Never leave the slope: outside SLOPE_KEEP_M steer straight back in.
	if absf(at.x) > SLOPE_KEEP_M:
		steer_x = -signf(at.x) * RETURN_SPEED_MPS
	if absf(at.z) > SLOPE_KEEP_M:
		steer_z = -signf(at.z) * RETURN_SPEED_MPS
	if _home:
		# Home means home: it does not drift with the wind once collected.
		return Vector3(steer_x, vertical, steer_z)
	return Vector3(wind.x + steer_x, vertical, wind.z + steer_z)


## Picks the next seeded waypoint: the first leg heads north into town, later
## legs anywhere in the wander box west of the plots.
func _pick_next_target() -> void:
	if _rng == null:
		return
	if not _has_target:
		_target_xz = Vector2(
			_rng.randf_range(FIRST_MIN_X_M, FIRST_MAX_X_M),
			_rng.randf_range(FIRST_MIN_Z_M, FIRST_MAX_Z_M))
		_has_target = true
		return
	_target_xz = Vector2(
		_rng.randf_range(WANDER_MIN_X_M, WANDER_MAX_X_M),
		_rng.randf_range(WANDER_MIN_Z_M, WANDER_MAX_Z_M))
