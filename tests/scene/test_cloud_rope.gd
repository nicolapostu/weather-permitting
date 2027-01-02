extends GutTest
## P2.4: CloudBody and Rope (ARCHITECTURE 5, DESIGN 4 and 5). A scene test:
## the spike's table through the real CloudBody and Rope, a dropped cloud
## settling at the ceiling and drifting with the wind, a moored cloud holding
## in a Breeze, and the rope operations.

const SPIKE_SCRIPT: String = "res://spikes/cloud_leash_probe.gd"
const PROBE_SCRIPT: String = "res://tests/scene/fixtures/cloud_rope_probe.gd"
const CLOUD_SCENE: String = "res://src/game/cloud.tscn"
const STEP_S: float = 1.0 / 60.0
const TOLERANCE: float = 0.15


class Row:
	extends RefCounted
	var size_id: String = ""
	var count: int = 0
	var rise_m: float = 0.0
	var lag_m: float = 0.0
	var tension_n: float = 0.0
	var settle: String = ""
	var off_ground_pct: float = 0.0
	var peak_m: float = 0.0


class StaticHandler:
	extends Node3D
	var pull: Vector3 = Vector3.ZERO

	func apply_pull(force_n: Vector3) -> void:
		pull = force_n


class HoldingHandler:
	extends Node3D
	var pull: Vector3 = Vector3.ZERO
	var calls: Array[String] = []

	func apply_pull(force_n: Vector3) -> void:
		pull = force_n

	func set_holding_size(rope_key: int, size_id: String) -> void:
		calls.append("%d:%s" % [rope_key, size_id])


var _content: Content = null
var _cloud_scene: PackedScene = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_true(result.is_ok(), "load errors: %s" % [result.messages()])
	_content = result.content
	_cloud_scene = load(CLOUD_SCENE) as PackedScene


func _spawn_cloud(size_id: String, at: Vector3, auto_step: bool) -> CloudBody:
	var node: Node = _cloud_scene.instantiate()
	var cloud: CloudBody = node as CloudBody
	cloud.configure(_content, size_id, "drizzle")
	cloud.position = at
	add_child_autofree(cloud)
	cloud.set_physics_process(auto_step)
	return cloud


func _make_handler(at: Vector3) -> StaticHandler:
	var handler: StaticHandler = StaticHandler.new()
	add_child_autofree(handler)
	handler.global_position = at
	return handler


func _make_holding_handler(at: Vector3) -> HoldingHandler:
	var handler: HoldingHandler = HoldingHandler.new()
	add_child_autofree(handler)
	handler.global_position = at
	return handler


func _run_script(path: String) -> String:
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless",
		"--fixed-fps", "60",
		"--path", ProjectSettings.globalize_path("res://"),
		"-s", path,
	]), out, true)
	var text: String = "\n".join(PackedStringArray(out))
	assert_eq(code, 0, "%s exits cleanly: %s" % [path, text])
	return text


func _parse_table(text: String) -> Array[Row]:
	var rows: Array[Row] = []
	for line: String in text.split("\n"):
		if not line.contains(" of the time, peak "):
			continue
		var halves: PackedStringArray = line.split("|")
		if halves.size() != 2:
			continue
		var left: PackedStringArray = halves[0].strip_edges().split(" ", false)
		var right: PackedStringArray = halves[1].split(" of the time, peak ")
		if left.size() != 2 or right.size() != 2:
			continue
		var head: PackedStringArray = right[0].strip_edges().split(" ", false)
		if head.size() < 8:
			continue
		var row: Row = Row.new()
		row.size_id = left[0]
		row.count = left[1].to_int()
		row.rise_m = head[0].to_float()
		row.lag_m = head[2].to_float()
		row.tension_n = head[4].to_float()
		if head[6] == "never":
			row.settle = "never"
			row.off_ground_pct = head[7].trim_suffix("%").to_float()
		else:
			row.settle = head[6] + " s"
			row.off_ground_pct = head[8].trim_suffix("%").to_float()
		row.peak_m = right[1].strip_edges().trim_suffix(" m").to_float()
		rows.append(row)
	return rows


func _assert_within_spike(actual: float, expected: float, what: String) -> void:
	var allowed: float = absf(expected) * TOLERANCE + 0.0001
	assert_true(absf(actual - expected) <= allowed, "%s: %.2f is not within 15%% of the spike's %.2f" % [what, actual, expected])


func _assert_settle_within_spike(actual: String, expected: String, what: String) -> void:
	if actual == "never" or expected == "never":
		assert_eq(actual, expected, "%s: %s vs the spike's %s" % [what, actual, expected])
		return
	_assert_within_spike(actual.trim_suffix(" s").to_float(), expected.trim_suffix(" s").to_float(), what)


func _expected_initial_tension(size_id: String, cloud_at: Vector3, hand_at: Vector3) -> float:
	var size_def: TuningDef.CloudSize = _content.tuning.cloud_size(size_id)
	var rest_m: float = _content.tuning.rope.rest_m
	var hand: Vector3 = hand_at + Vector3.UP * _content.tuning.rope.hand_height_m
	return size_def.spring_n_per_m * maxf(0.0, hand.distance_to(cloud_at) - rest_m)


func test_spike_table_within_15_percent() -> void:
	var spike_rows: Array[Row] = _parse_table(_run_script(SPIKE_SCRIPT))
	var cloud_rows: Array[Row] = _parse_table(_run_script(PROBE_SCRIPT))
	assert_eq(spike_rows.size(), 9, "the spike printed all nine rows")
	assert_eq(cloud_rows.size(), 9, "CloudBody and Rope printed all nine rows")
	if spike_rows.size() != 9 or cloud_rows.size() != 9:
		return
	for index: int in 9:
		var spike: Row = spike_rows[index]
		var cloud: Row = cloud_rows[index]
		var label: String = "%s x%d" % [cloud.size_id, cloud.count]
		assert_eq(cloud.size_id, spike.size_id, "row %d is the same size" % index)
		assert_eq(cloud.count, spike.count, "row %d has the same handler count" % index)
		print("cloud: %s rise held %.2f m (spike %.2f), lag at walk %.2f m (spike %.2f), peak tension %.0f N (spike %.0f), settle %s (spike %s), off ground %.0f%% (spike %.0f%%), peak height %.1f m (spike %.1f)" % [
			label, cloud.rise_m, spike.rise_m, cloud.lag_m, spike.lag_m, cloud.tension_n, spike.tension_n,
			cloud.settle, spike.settle, cloud.off_ground_pct, spike.off_ground_pct, cloud.peak_m, spike.peak_m])
		_assert_within_spike(cloud.rise_m, spike.rise_m, "%s rise held" % label)
		_assert_within_spike(cloud.lag_m, spike.lag_m, "%s lag at walk" % label)
		_assert_within_spike(cloud.tension_n, spike.tension_n, "%s peak tension" % label)
		_assert_settle_within_spike(cloud.settle, spike.settle, "%s settle time after stop" % label)
		_assert_within_spike(cloud.off_ground_pct, spike.off_ground_pct, "%s share of time off ground" % label)
		_assert_within_spike(cloud.peak_m, spike.peak_m, "%s handler peak height" % label)


func test_dropped_cloud_rises_to_the_ceiling_and_drifts_with_the_wind() -> void:
	var wind_speed: float = _content.weather.element("breeze").wind_mps
	assert_gt(wind_speed, 0.0, "Breeze's wind speed comes from content/weather.json")
	var ceiling_m: float = _content.tuning.rope.dropped_rise_m
	var clouds: Array[CloudBody] = []
	for index: int in _content.tuning.cloud_sizes.size():
		var size_def: TuningDef.CloudSize = _content.tuning.cloud_sizes[index]
		var ground_m: float = float(index) * 2.0
		var cloud: CloudBody = _spawn_cloud(size_def.id, Vector3(float(index) * 8.0, ground_m + 2.5, 0.0), true)
		cloud.ground_y = ground_m
		cloud.wind = Vector3(wind_speed, 0.0, 0.0)
		clouds.append(cloud)
	await wait_physics_frames(240)
	for cloud: CloudBody in clouds:
		var size_label: String = cloud.size_def.id.to_upper()
		var height_m: float = cloud.global_position.y
		var drift_mps: float = cloud.linear_velocity.x
		var expected_height_m: float = cloud.ground_y + ceiling_m
		print("dropped: %s settled %.2f m (ground %.1f + dropped_rise_m %.1f m), drift %.2f m/s (wind %.2f m/s)" % [
			size_label, height_m, cloud.ground_y, ceiling_m, drift_mps, wind_speed])
		assert_true(absf(height_m - expected_height_m) <= 0.5, "%s settles at ground_y + dropped_rise_m within 0.5 m: %.2f m" % [size_label, height_m])
		assert_true(absf(drift_mps - wind_speed) <= wind_speed * 0.1, "%s drifts within 10%% of the wind: %.2f m/s" % [size_label, drift_mps])
		assert_true(cloud.is_dropped(), "%s has no rope and is dropped" % size_label)


func test_moored_cloud_stays_within_rope_length_in_a_breeze() -> void:
	var wind_speed: float = _content.weather.element("breeze").wind_mps
	var rest_m: float = _content.tuning.rope.rest_m
	var clouds: Array[CloudBody] = []
	var ropes: Array[Rope] = []
	var moor_points: Array[Vector3] = []
	var limits: Array[float] = []
	var largest: Array[float] = []
	for index: int in _content.tuning.cloud_sizes.size():
		var size_def: TuningDef.CloudSize = _content.tuning.cloud_sizes[index]
		var start: Vector3 = Vector3(float(index) * 10.0, 2.5, 0.0)
		var cloud: CloudBody = _spawn_cloud(size_def.id, start, true)
		cloud.wind = Vector3(wind_speed, 0.0, 0.0)
		var rope: Rope = cloud.add_rope()
		var moor_point: Vector3 = Vector3(start.x, 0.0, 0.0)
		rope.moor(moor_point)
		assert_false(cloud.is_dropped(), "a moored cloud is not dropped")
		clouds.append(cloud)
		ropes.append(rope)
		moor_points.append(moor_point)
		limits.append(rest_m + (size_def.lift_n + size_def.drag_ns_per_m * wind_speed) / size_def.spring_n_per_m + 0.5)
		largest.append(cloud.global_position.distance_to(moor_point))
	var stayed_attached: bool = true
	for _frame: int in 360:
		await wait_physics_frames(1)
		for index: int in clouds.size():
			largest[index] = maxf(largest[index], clouds[index].global_position.distance_to(moor_points[index]))
			if clouds[index].is_dropped():
				stayed_attached = false
	for index: int in clouds.size():
		var size_label: String = clouds[index].size_def.id.to_upper()
		var steady_tension_n: float = ropes[index].tension_n
		print("moored: %s largest %.2f m (limit %.2f m), steady tension %.0f N" % [size_label, largest[index], limits[index], steady_tension_n])
		assert_true(largest[index] <= limits[index], "%s stayed within rest_m + (lift + drag * wind) / K + 0.5 m: %.2f > %.2f" % [size_label, largest[index], limits[index]])
		assert_gt(steady_tension_n, 0.0, "%s rope is still holding the cloud" % size_label)
	assert_true(stayed_attached, "every rope stayed attached the whole time")


func test_dropped_cloud_released_above_the_ceiling_comes_back_down() -> void:
	var ceiling_m: float = _content.tuning.rope.dropped_rise_m
	var clouds: Array[CloudBody] = []
	for index: int in _content.tuning.cloud_sizes.size():
		var size_def: TuningDef.CloudSize = _content.tuning.cloud_sizes[index]
		var start: Vector3 = Vector3(float(index) * 8.0, ceiling_m + 2.5, 0.0)
		var cloud: CloudBody = _spawn_cloud(size_def.id, start, true)
		assert_gt(cloud.global_position.y, ceiling_m, "%s starts above the ceiling" % size_def.id.to_upper())
		clouds.append(cloud)
	await wait_physics_frames(240)
	for cloud: CloudBody in clouds:
		var size_label: String = cloud.size_def.id.to_upper()
		var height_m: float = cloud.global_position.y
		print("above ceiling: %s settled %.2f m (dropped_rise_m %.1f m)" % [size_label, height_m, ceiling_m])
		assert_true(absf(height_m - ceiling_m) <= 0.5, "%s comes back down to dropped_rise_m within 0.5 m: %.2f m" % [size_label, height_m])


func test_take_gives_the_handler_a_pull() -> void:
	var cloud_at: Vector3 = Vector3(0.0, 2.5, 0.0)
	var cloud: CloudBody = _spawn_cloud("m", cloud_at, false)
	var handler: StaticHandler = _make_handler(Vector3(3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	rope.take(handler)
	assert_true(rope.has_handler(handler), "the handler is on the rope")
	assert_eq(rope.handler_count(), 1)
	assert_false(cloud.is_dropped(), "a cloud with a handler is not dropped")
	cloud.physics_step(STEP_S)
	var expected: float = _expected_initial_tension("m", cloud_at, handler.global_position)
	assert_almost_eq(handler.pull.length(), expected, 0.01, "the taut handler feels the spring tension")
	var to_hand: Vector3 = handler.global_position + Vector3.UP * _content.tuning.rope.hand_height_m - cloud.global_position
	assert_lt(handler.pull.dot(to_hand), 0.0, "the handler is pulled toward the cloud")
	assert_almost_eq(rope.tension_n, expected, 0.01, "the rope's tension is the same on both ends")


func test_drop_clears_the_handler_pull() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), false)
	var handler: StaticHandler = _make_handler(Vector3(3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	rope.take(handler)
	cloud.physics_step(STEP_S)
	assert_gt(handler.pull.length(), 0.0, "taut before the drop")
	rope.drop(handler)
	assert_eq(handler.pull, Vector3.ZERO, "the dropped handler's pull is zero at once")
	assert_eq(rope.handler_count(), 0)
	assert_true(cloud.is_dropped(), "a cloud with no attachment is dropped")
	cloud.physics_step(STEP_S)
	assert_eq(handler.pull, Vector3.ZERO, "and stays zero after a tick")
	assert_eq(rope.tension_n, 0.0, "the empty rope puts no force on the cloud")


func test_hand_over_moves_the_pull_to_the_new_handler() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), false)
	var first: StaticHandler = _make_handler(Vector3(3.0, 0.0, 0.0))
	var second: StaticHandler = _make_handler(Vector3(-3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	rope.take(first)
	cloud.physics_step(STEP_S)
	assert_gt(first.pull.length(), 0.0, "the first handler feels the rope")
	assert_eq(second.pull, Vector3.ZERO, "the second handler is not on the rope yet")
	rope.hand_over(first, second)
	assert_eq(first.pull, Vector3.ZERO, "the old handler's pull is zero at once")
	assert_false(rope.has_handler(first), "the old handler is off the rope")
	assert_true(rope.has_handler(second), "the new handler is on the rope")
	assert_eq(rope.handler_count(), 1, "the rope still has one handler")
	cloud.physics_step(STEP_S)
	assert_eq(first.pull, Vector3.ZERO, "the old handler feels nothing after the hand over")
	assert_gt(second.pull.length(), 0.0, "the new handler feels the rope")
	assert_gt(second.pull.x, 0.0, "the new handler is pulled toward the cloud")


func test_moor_ties_the_rope_to_a_fixed_point() -> void:
	var cloud_at: Vector3 = Vector3(0.0, 2.5, 0.0)
	var cloud: CloudBody = _spawn_cloud("m", cloud_at, false)
	var handler: HoldingHandler = _make_holding_handler(Vector3(3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	var key: int = rope.get_instance_id()
	rope.take(handler)
	assert_eq(handler.calls, ["%d:m" % key], "take tells the handler the size")
	cloud.physics_step(STEP_S)
	assert_gt(handler.pull.length(), 0.0, "taut on the handler before mooring")
	var moor_point: Vector3 = Vector3.ZERO
	rope.moor(moor_point)
	assert_true(rope.is_moored(), "the rope is moored")
	assert_eq(handler.calls, ["%d:m" % key, "%d:" % key], "mooring forgets the handler's holding size")
	assert_true(rope.is_active(), "a moored rope holds the cloud")
	assert_eq(rope.handler_count(), 0, "the handler is no longer on the rope")
	assert_eq(handler.pull, Vector3.ZERO, "the handler's pull is cleared at once")
	cloud.physics_step(STEP_S)
	var expected: float = _content.tuning.cloud_size("m").spring_n_per_m * (cloud_at.distance_to(moor_point) - _content.tuning.rope.rest_m)
	assert_almost_eq(rope.tension_n, expected, 0.01, "the moored rope holds the cloud with the spring tension")
	assert_eq(handler.pull, Vector3.ZERO, "the handler feels nothing after mooring")
	assert_false(cloud.is_dropped(), "a moored cloud is not dropped")
	rope.take(handler)
	assert_false(rope.is_moored(), "taking a handler on a moored rope unmoor")
	assert_eq(handler.calls[-1], "%d:m" % key, "the handler holds the cloud again")


func test_second_rope_pulls_both_handlers_with_the_cloud_between_them() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), true)
	var right: StaticHandler = _make_handler(Vector3(3.0, 0.0, 0.0))
	var left: StaticHandler = _make_handler(Vector3(-3.0, 0.0, 0.0))
	var first_rope: Rope = cloud.add_rope()
	first_rope.take(right)
	var second_rope: Rope = cloud.add_rope()
	second_rope.take(left)
	assert_eq(cloud.ropes.size(), 2, "the cloud carries two ropes")
	assert_false(cloud.is_dropped(), "two ropes hold the cloud")
	await wait_physics_frames(60)
	assert_gt(right.pull.length(), 0.0, "the right handler feels its rope")
	assert_gt(left.pull.length(), 0.0, "the left handler feels its rope")
	assert_lt(right.pull.x, 0.0, "the right handler is pulled toward the cloud")
	assert_gt(left.pull.x, 0.0, "the left handler is pulled toward the cloud")
	var x: float = cloud.global_position.x
	print("two ropes: cloud at x %.2f m between hands at %.1f m and %.1f m, pulls %.0f N and %.0f N" % [
		x, left.global_position.x, right.global_position.x, right.pull.length(), left.pull.length()])
	assert_true(x > left.global_position.x and x < right.global_position.x, "the cloud sits between the two handlers")
	assert_almost_eq(x, 0.0, 0.25, "the equal ropes hold it near the middle")


func test_holding_size_follows_the_rope() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), false)
	var first: HoldingHandler = _make_holding_handler(Vector3(3.0, 0.0, 0.0))
	var second: HoldingHandler = _make_holding_handler(Vector3(-3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	var key: int = rope.get_instance_id()
	rope.take(first)
	assert_eq(first.calls, ["%d:m" % key], "take tells the handler the cloud's size under the rope's key")
	assert_eq(second.calls, [], "a handler not on the rope is not told")
	rope.hand_over(first, second)
	assert_eq(first.calls, ["%d:m" % key, "%d:" % key], "hand over forgets the size for the old handler")
	assert_eq(second.calls, ["%d:m" % key], "hand over tells the new handler the size")
	rope.take(first)
	assert_eq(first.calls[-1], "%d:m" % key, "taking again tells the size again")
	rope.hand_over(first, second)
	assert_false(rope.has_handler(first), "handing over to a handler already on the rope lets the old one go")
	assert_eq(rope.handler_count(), 1, "still one handler")
	assert_eq(first.calls[-1], "%d:" % key, "the let-go handler is told an empty size")
	assert_eq(second.calls, ["%d:m" % key], "the handler already on the rope is not told twice")
	rope.drop(second)
	assert_eq(second.calls, ["%d:m" % key, "%d:" % key], "drop forgets the size")
	assert_eq(rope.handler_count(), 0, "the rope is empty")


func test_freed_handler_is_released_on_the_next_tick() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), true)
	var handler: StaticHandler = _make_handler(Vector3(3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	rope.take(handler)
	await wait_physics_frames(2)
	assert_eq(rope.handler_count(), 1, "the handler is held before the free")
	assert_false(cloud.is_dropped(), "the cloud is held before the free")
	var gone: Variant = handler
	handler.free()
	assert_false(is_instance_valid(gone), "the handler is gone")
	assert_false(rope.has_handler(gone), "has_handler does not touch the freed handler")
	assert_eq(rope.handler_count(), 0, "the freed handler is not counted")
	await wait_physics_frames(3)
	assert_eq(rope.handler_count(), 0, "handler count is zero after the ticks")
	assert_false(rope.is_active(), "the rope is inactive")
	assert_true(cloud.is_dropped(), "the cloud is dropped like any cloud whose last handler let go")
	print("freed handler: count %d, active %s, dropped %s" % [rope.handler_count(), str(rope.is_active()), str(cloud.is_dropped())])


func test_drop_on_a_freed_handler_removes_the_stale_entry() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), true)
	var handler: StaticHandler = _make_handler(Vector3(3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	rope.take(handler)
	var gone: Variant = handler
	handler.free()
	rope.drop(gone)
	assert_eq(rope.handler_count(), 0, "drop on the freed handler removes the stale entry")
	assert_false(rope.is_active(), "the rope is inactive at once")
	assert_true(cloud.is_dropped(), "the cloud is dropped at once")
	await wait_physics_frames(3)
	assert_eq(rope.handler_count(), 0, "the stale handler stays gone after the ticks")
	assert_true(cloud.is_dropped(), "the cloud is still dropped")
	print("freed handler drop: count %d, active %s, dropped %s" % [rope.handler_count(), str(rope.is_active()), str(cloud.is_dropped())])


func test_handler_out_of_tree_is_let_go_on_the_next_tick() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), false)
	var handler: HoldingHandler = _make_holding_handler(Vector3(3.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	var key: int = rope.get_instance_id()
	rope.take(handler)
	cloud.physics_step(STEP_S)
	assert_gt(handler.pull.length(), 0.0, "the handler feels the rope while it is in the tree")
	remove_child(handler)
	assert_true(is_instance_valid(handler), "leaving the tree does not free the handler")
	assert_eq(rope.handler_count(), 1, "the out-of-tree handler is still counted right after remove_child")
	assert_true(rope.is_active(), "the rope is still active right after remove_child")
	assert_false(cloud.is_dropped(), "the cloud is still held right after remove_child")
	cloud.physics_step(STEP_S)
	assert_eq(rope.handler_count(), 0, "the next tick lets go of the out-of-tree handler")
	assert_false(rope.is_active(), "the rope is inactive")
	assert_true(cloud.is_dropped(), "the cloud is dropped")
	assert_eq(handler.pull, Vector3.ZERO, "the out-of-tree handler's pull is cleared")
	assert_eq(handler.calls, ["%d:m" % key, "%d:" % key], "the out-of-tree handler is told an empty size under the rope's key")
	print("out-of-tree handler: count %d, active %s, dropped %s, calls %s" % [rope.handler_count(), str(rope.is_active()), str(cloud.is_dropped()), str(handler.calls)])


func test_teleporting_a_handler_is_capped_by_max_hand_speed() -> void:
	var size_def: TuningDef.CloudSize = _content.tuning.cloud_size("m")
	var rest_m: float = _content.tuning.rope.rest_m
	var hand_height_m: float = _content.tuning.rope.hand_height_m
	var max_hand_mps: float = _content.tuning.rope.max_hand_mps
	var bound_n: float = max_hand_mps * size_def.damping_ns_per_m
	assert_gt(max_hand_mps, 0.0, "the hand speed cap comes from content/tuning.json")
	var labels: Array[String] = ["6 m sideways", "10 m up"]
	var targets: Array[Vector3] = [Vector3(9.0, 0.0, 0.0), Vector3(3.0, 10.0, 0.0)]
	for index: int in labels.size():
		var label: String = labels[index]
		var jump_to: Vector3 = targets[index]
		var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), false)
		var handler: StaticHandler = _make_handler(Vector3(3.0, 0.0, 0.0))
		var rope: Rope = cloud.add_rope()
		rope.take(handler)
		cloud.physics_step(STEP_S)
		handler.global_position = jump_to
		cloud.physics_step(STEP_S)
		var tension_n: float = rope.tension_n
		var hand: Vector3 = jump_to + Vector3.UP * hand_height_m
		var new_dist_m: float = hand.distance_to(cloud.global_position)
		var spring_n: float = size_def.spring_n_per_m * maxf(0.0, new_dist_m - rest_m)
		var allowed_n: float = spring_n + bound_n
		print("teleport: %s tension %.0f N (spring %.0f + damping bound %.0f = %.0f N)" % [label, tension_n, spring_n, bound_n, allowed_n])
		assert_true(is_finite(tension_n), "%s tension is finite" % label)
		assert_true(tension_n <= allowed_n + 0.01, "%s tension %.0f N must not exceed spring + bounded damping %.0f N" % [label, tension_n, allowed_n])
		cloud.set_physics_process(true)
		var max_speed_mps: float = 0.0
		for _frame: int in 60:
			await wait_physics_frames(1)
			max_speed_mps = maxf(max_speed_mps, cloud.linear_velocity.length())
		print("teleport: %s cloud top speed %.1f m/s (limit 25 m/s)" % [label, max_speed_mps])
		assert_true(is_finite(max_speed_mps), "%s cloud speed is finite" % label)
		assert_lt(max_speed_mps, 25.0, "%s cloud stays under 25 m/s: %.1f m/s" % [label, max_speed_mps])


## P2.8a fix (M1): release_all() lets go of every handler at once, like drop()
## for each: pulls zeroed, holding sizes forgotten, the anchor list emptied and
## the cloud dropped; a freed handler is not touched and a moored rope stays
## moored.
func test_release_all_lets_go_of_every_handler_and_keeps_a_moor() -> void:
	var cloud: CloudBody = _spawn_cloud("m", Vector3(0.0, 2.5, 0.0), false)
	var first: HoldingHandler = _make_holding_handler(Vector3(1.0, 0.0, 0.0))
	var second: HoldingHandler = _make_holding_handler(Vector3(-1.0, 0.0, 0.0))
	var rope: Rope = cloud.add_rope()
	var key: int = rope.get_instance_id()
	rope.take(first)
	rope.take(second)
	rope.force_on_cloud(cloud.global_position, Vector3.ZERO, STEP_S)
	assert_eq(rope.handler_count(), 2, "two handlers hold the rope")
	assert_gt(first.pull.length(), 0.0, "the first handler feels a pull before release")
	assert_gt(second.pull.length(), 0.0, "the second handler feels a pull before release")
	assert_true(rope.is_active(), "the rope is active")
	rope.release_all()
	assert_eq(rope.handler_count(), 0, "release_all lets go of every handler")
	assert_false(rope.has_handler(first), "the first handler is no longer on the rope")
	assert_false(rope.has_handler(second), "the second handler is no longer on the rope")
	assert_eq(first.pull, Vector3.ZERO, "the first handler's pull is zeroed")
	assert_eq(second.pull, Vector3.ZERO, "the second handler's pull is zeroed")
	assert_eq(first.calls, ["%d:m" % key, "%d:" % key], "the first handler is told an empty size under the rope's key")
	assert_eq(second.calls, ["%d:m" % key, "%d:" % key], "the second handler is told an empty size under the rope's key")
	assert_false(rope.is_active(), "the rope is inactive after release_all")
	assert_true(cloud.is_dropped(), "the cloud is dropped")
	rope.release_all()
	assert_eq(rope.handler_count(), 0, "a second release_all is harmless")
	# A freed handler is not touched: the rope has nothing left to call.
	var stale_cloud: CloudBody = _spawn_cloud("s", Vector3(0.0, 2.5, 6.0), false)
	var stale: HoldingHandler = HoldingHandler.new()
	add_child(stale)
	var stale_rope: Rope = stale_cloud.add_rope()
	stale_rope.take(stale)
	stale.free()
	stale_rope.release_all()
	assert_eq(stale_rope.handler_count(), 0, "a freed handler is dropped without being touched")
	assert_true(stale_cloud.is_dropped(), "the cloud of the freed handler is dropped")
	# A moored rope stays moored across release_all().
	var moored_cloud: CloudBody = _spawn_cloud("s", Vector3(8.0, 2.5, 0.0), false)
	var moored_rope: Rope = moored_cloud.add_rope()
	moored_rope.moor(Vector3(8.0, 0.0, 0.0))
	moored_rope.release_all()
	assert_true(moored_rope.is_moored(), "a moored rope stays moored")
	assert_true(moored_rope.is_active(), "a moored rope is still active")
	assert_false(moored_cloud.is_dropped(), "a moored cloud is still held")
	print("release_all: 2 handlers -> count %d, both pulls zeroed, both sizes forgotten; freed handler skipped; moored rope stays moored" % [rope.handler_count()])
