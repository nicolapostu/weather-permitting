extends SceneTree
## Spike: a cloud on a leash, in Jolt, with 1 to 4 handlers.
## Run: godot --headless --fixed-fps 60 -s spikes/cloud_leash_probe.gd
## Add "-- --delay=6" to give every handler 6 ticks (100 ms) of one-way network
## delay: the host sees old hand positions, the handler feels old tension.
## Reference only. Proves the starting constants in docs/ARCHITECTURE.md.

const G: float = 9.81
const HANDLER_MASS: float = 70.0
const HAND_HEIGHT: float = 1.2
const REST: float = 1.5
const CEILING: float = 7.0
const WALK: float = 4.0

# size: mass kg, lift N, spring N/m, damping N.s/m, air drag N.s/m, radius m
const SIZES: Dictionary[String, Array] = {
	"S": [6.0, 120.0, 90.0, 18.0, 9.0, 0.7],
	"M": [14.0, 320.0, 200.0, 40.0, 20.0, 1.1],
	"L": [30.0, 820.0, 420.0, 90.0, 42.0, 1.6],
}


class Handler:
	var pos: Vector3
	var sent: Array[Vector3] = []
	var sent_vel: Array[Vector3] = []
	var felt: Array[Vector3] = []
	var worst_jerk: float = 0.0
	var vel: Vector3 = Vector3.ZERO
	var airborne_ticks: int = 0
	var peak_height: float = 0.0


var cloud: RigidBody3D
var handlers: Array[Handler] = []
var cfg: Array = []
var clock: float = 0.0
var runs: Array[Array] = []
var run_index: int = -1
var max_lag: float = 0.0
var max_tension: float = 0.0
var stop_time: float = -1.0
var settle_time: float = -1.0
var bad: bool = false
var delay: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--delay="):
			delay = arg.get_slice("=", 1).to_int()
	print("one-way delay: %d ticks (%d ms)" % [delay, roundi(delay * 1000.0 / 60.0)])
	for size_name: String in ["S", "M", "L"]:
		for count: int in [1, 2, 4]:
			runs.append([size_name, count])
	print("size handlers | rise held  lag at walk  peak tension  settles after stop  handler off ground")
	_next_run()


func _next_run() -> void:
	run_index += 1
	if cloud != null:
		cloud.free()
	if run_index >= runs.size():
		quit(1 if bad else 0)
		return
	cfg = SIZES[runs[run_index][0]]
	handlers.clear()
	var count: int = runs[run_index][1]
	for i: int in count:
		var h: Handler = Handler.new()
		h.pos = Vector3(cos(TAU * i / count), 0.0, sin(TAU * i / count)) * (0.0 if count == 1 else 1.5)
		handlers.append(h)
	cloud = RigidBody3D.new()
	cloud.mass = cfg[0]
	cloud.gravity_scale = 0.0
	cloud.can_sleep = false
	cloud.lock_rotation = true
	var shape: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = cfg[5]
	shape.shape = sphere
	cloud.add_child(shape)
	cloud.position = Vector3(0.0, 2.5, 0.0)
	root.add_child(cloud)
	clock = 0.0
	max_lag = 0.0
	max_tension = 0.0
	settle_time = -1.0


func _physics_process(delta: float) -> bool:
	if cloud == null or run_index >= runs.size():
		return false
	clock += delta
	# 0-3 s stand, 3-9 s walk, 9-13 s stop dead.
	var want: Vector3 = Vector3(WALK, 0.0, 0.0) if clock > 3.0 and clock <= 9.0 else Vector3.ZERO
	var height_fade: float = clampf(CEILING - cloud.global_position.y, 0.0, 1.0)
	var force: Vector3 = Vector3.UP * (cfg[1] as float) * height_fade
	force -= cloud.linear_velocity * (cfg[4] as float)
	var share: float = 1.0 / float(handlers.size())
	for h: Handler in handlers:
		# What the host knows about the hand is `delay` ticks old.
		h.sent.append(h.pos + Vector3.UP * HAND_HEIGHT)
		h.sent_vel.append(h.vel)
		var seen: int = maxi(0, h.sent.size() - 1 - delay)
		var hand: Vector3 = h.sent[seen]
		var to_hand: Vector3 = hand - cloud.global_position
		var dist: float = to_hand.length()
		var tension: float = 0.0
		if dist > REST:
			var along: Vector3 = to_hand / dist
			var closing: float = (cloud.linear_velocity - h.sent_vel[seen]).dot(along)
			tension = maxf(0.0, ((cfg[2] as float) * (dist - REST) - (cfg[3] as float) * closing) * share)
			force += along * tension
			h.felt.append(-along * tension)
		else:
			h.felt.append(Vector3.ZERO)
		# What the handler feels is `delay` ticks old too.
		var pull: Vector3 = h.felt[maxi(0, h.felt.size() - 1 - delay)]
		_move_handler(h, want, pull, delta)
		max_tension = maxf(max_tension, tension)
		if clock > 4.5 and clock <= 9.0:
			max_lag = maxf(max_lag, Vector2(to_hand.x, to_hand.z).length())
	cloud.apply_central_force(force)
	if not cloud.global_position.is_finite():
		bad = true
		_finish()
		return false
	if clock > 9.0:
		if cloud.linear_velocity.length() > 0.35:
			settle_time = -1.0
		elif settle_time < 0.0:
			settle_time = clock - 9.0
	if clock >= 13.0:
		_finish()
	return false


func _move_handler(h: Handler, want: Vector3, pull: Vector3, delta: float) -> void:
	var on_floor: bool = h.pos.y <= 0.001
	var grip: float = 30.0 if on_floor else 4.0
	var flat: Vector3 = Vector3(h.vel.x, 0.0, h.vel.z).move_toward(want, grip * delta)
	flat += Vector3(pull.x, 0.0, pull.z) / HANDLER_MASS * delta
	var up: float = h.vel.y + (pull.y / HANDLER_MASS - G) * delta
	if on_floor and up < 0.0:
		up = 0.0
	h.vel = Vector3(flat.x, up, flat.z)
	h.pos += h.vel * delta
	h.pos.y = maxf(h.pos.y, 0.0)
	if h.pos.y > 0.02:
		h.airborne_ticks += 1
	h.peak_height = maxf(h.peak_height, h.pos.y)


func _finish() -> void:
	var air: float = 0.0
	var peak: float = 0.0
	for h: Handler in handlers:
		air = maxf(air, float(h.airborne_ticks) / (clock * 60.0) * 100.0)
		peak = maxf(peak, h.peak_height)
	print("%4s %8d | %6.2f m  %7.2f m  %9.0f N  %13s  %8.0f%% of the time, peak %.1f m" % [
		runs[run_index][0], runs[run_index][1], cloud.global_position.y, max_lag, max_tension,
		("%.1f s" % settle_time) if settle_time >= 0.0 else "never", air, peak])
	_next_run()
