extends SceneTree
## P2.4 test fixture: runs the spike's nine cloud-and-handler scenarios through
## CloudBody + Rope, with a stand-in handler that moves exactly like the spike's
## (spikes/cloud_leash_probe.gd), and prints the same table. Run by
## tests/scene/test_cloud_rope.gd in a child process with --fixed-fps 60:
##   godot --headless --fixed-fps 60 -s res://tests/scene/fixtures/cloud_rope_probe.gd
## The stand-in handler is a test fixture, not a game class.

const G: float = 9.81
const CLOUD_SCENE: String = "res://src/game/cloud.tscn"


class StandInHandler:
	extends Node3D
	var vel: Vector3 = Vector3.ZERO
	var pull: Vector3 = Vector3.ZERO
	var airborne_ticks: int = 0
	var peak_height: float = 0.0

	func apply_pull(force_n: Vector3) -> void:
		pull = force_n


var content: Content = null
var cloud_scene: PackedScene = null
var cloud: CloudBody = null
var rope: Rope = null
var handlers: Array[StandInHandler] = []
var runs: Array[Array] = []
var run_index: int = -1
var clock: float = 0.0
var max_lag: float = 0.0
var max_tension: float = 0.0
var settle_time: float = -1.0
var bad: bool = false
var handler_mass_kg: float = 0.0
var walk_mps: float = 0.0
var hand_height_m: float = 0.0


func _initialize() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	if not result.is_ok():
		printerr("content: %s" % [result.messages()])
		quit(1)
		return
	content = result.content
	handler_mass_kg = content.tuning.player.mass_kg
	walk_mps = content.tuning.player.walk_mps
	hand_height_m = content.tuning.rope.hand_height_m
	cloud_scene = load(CLOUD_SCENE) as PackedScene
	for size_id: String in ["s", "m", "l"]:
		for count: int in [1, 2, 4]:
			runs.append([size_id, count])


func _next_run() -> void:
	run_index += 1
	if cloud != null:
		cloud.free()
		cloud = null
	rope = null
	for old: StandInHandler in handlers:
		old.free()
	handlers.clear()
	if run_index >= runs.size():
		quit(1 if bad else 0)
		return
	var size_id: String = runs[run_index][0]
	var count: int = runs[run_index][1]
	var node: Node = cloud_scene.instantiate()
	cloud = node as CloudBody
	cloud.configure(content, size_id, "drizzle")
	cloud.position = Vector3(0.0, 2.5, 0.0)
	root.add_child(cloud)
	cloud.set_physics_process(false)
	rope = cloud.add_rope()
	for i: int in count:
		var h: StandInHandler = StandInHandler.new()
		h.position = Vector3(cos(TAU * i / count), 0.0, sin(TAU * i / count)) * (0.0 if count == 1 else 1.5)
		root.add_child(h)
		handlers.append(h)
		rope.take(h)
	clock = 0.0
	max_lag = 0.0
	max_tension = 0.0
	settle_time = -1.0


func _physics_process(delta: float) -> bool:
	if run_index < 0:
		_next_run()
	if cloud == null or run_index >= runs.size():
		return false
	clock += delta
	# 0-3 s stand, 3-9 s walk, 9-13 s stop dead.
	var want: Vector3 = Vector3(walk_mps, 0.0, 0.0) if clock > 3.0 and clock <= 9.0 else Vector3.ZERO
	cloud.physics_step(delta)
	for h: StandInHandler in handlers:
		max_tension = maxf(max_tension, h.pull.length())
		var hand: Vector3 = h.global_position + Vector3.UP * hand_height_m
		var to_hand: Vector3 = hand - cloud.global_position
		if clock > 4.5 and clock <= 9.0:
			max_lag = maxf(max_lag, Vector2(to_hand.x, to_hand.z).length())
		_move_handler(h, want, h.pull, delta)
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


func _move_handler(h: StandInHandler, want: Vector3, pull: Vector3, delta: float) -> void:
	var pos: Vector3 = h.global_position
	var vel: Vector3 = h.vel
	var on_floor: bool = pos.y <= 0.001
	var grip: float = 30.0 if on_floor else 4.0
	var flat: Vector3 = Vector3(vel.x, 0.0, vel.z).move_toward(want, grip * delta)
	flat += Vector3(pull.x, 0.0, pull.z) / handler_mass_kg * delta
	var up: float = vel.y + (pull.y / handler_mass_kg - G) * delta
	if on_floor and up < 0.0:
		up = 0.0
	vel = Vector3(flat.x, up, flat.z)
	pos += vel * delta
	pos.y = maxf(pos.y, 0.0)
	h.vel = vel
	h.global_position = pos
	if pos.y > 0.02:
		h.airborne_ticks += 1
	h.peak_height = maxf(h.peak_height, pos.y)


func _finish() -> void:
	var air: float = 0.0
	var peak: float = 0.0
	var total: float = clock * 60.0
	for h: StandInHandler in handlers:
		air = maxf(air, float(h.airborne_ticks) / total * 100.0)
		peak = maxf(peak, h.peak_height)
	var size_id: String = runs[run_index][0]
	var count: int = runs[run_index][1]
	print("%4s %8d | %6.2f m  %7.2f m  %9.0f N  %13s  %8.0f%% of the time, peak %.1f m" % [
		size_id.to_upper(), count, cloud.global_position.y, max_lag, max_tension,
		("%.1f s" % settle_time) if settle_time >= 0.0 else "never", air, peak])
	_next_run()
