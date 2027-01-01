extends GutTest
## P2.5: the umbrella. Open and closed uses from DESIGN 5, headless with
## synthetic key, mouse and joypad events as in test_player_body.gd. Numbers
## come from content/tuning.json; tolerances are stated with each assertion.

const PLAYER_SCENE: String = "res://src/game/player.tscn"
const CLOUD_SCENE: String = "res://src/game/cloud.tscn"
const START: Vector3 = Vector3(10.5, 0.05, 20.5)
const FLOOR_HALF: float = 100.0
const FALL_HEIGHT_M: float = 20.0
## How far the nearest point of a cloud's sphere is from the hook point.
const REACH_NEAR_M: float = 5.0
const REACH_FAR_M: float = 6.0
const DOWN_PULL_N: float = 3000.0


## Another handler on a rope, so a cloud can be held by someone else.
class OtherHandler:
	extends Node3D
	var pull: Vector3 = Vector3.ZERO

	func apply_pull(force_n: Vector3) -> void:
		pull = force_n


var _content: Content = null
var _tuning: TuningDef = null
var _cloud_scene: PackedScene = null
var _world: Node3D = null
var _player: PlayerBody = null
var _umbrella: Umbrella = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	_tuning = _content.tuning
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	assert_not_null(_tuning.player)
	assert_not_null(_tuning.rope)
	assert_not_null(_tuning.umbrella)
	if _tuning.player == null or _tuning.rope == null or _tuning.umbrella == null:
		return
	assert_almost_eq(_tuning.player.jump_mps, 4.0, 0.0001, "player.jump_mps in content/tuning.json")
	assert_almost_eq(_tuning.umbrella.length_m, 1.0, 0.0001, "umbrella.length_m in content/tuning.json")
	_cloud_scene = load(CLOUD_SCENE) as PackedScene


func before_each() -> void:
	InputActions.register()
	_clear_input()
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(FLOOR_HALF * 2.0, 1.0, FLOOR_HALF * 2.0)
	floor_shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	_world.add_child(floor_body)
	var scene: PackedScene = load(PLAYER_SCENE) as PackedScene
	_player = scene.instantiate() as PlayerBody
	_player.configure(_content)
	_player.position = START
	_world.add_child(_player)
	_umbrella = _player.get_node_or_null("Umbrella") as Umbrella
	assert_not_null(_umbrella, "the player scene has an Umbrella child")
	await _settle(30)


func after_each() -> void:
	_clear_input()


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _settle(ticks: int) -> void:
	for i: int in ticks:
		await get_tree().physics_frame


func _key_event(physical_keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	event.keycode = physical_keycode
	event.pressed = pressed
	return event


func _button_event(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _mouse_event(button: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _spawn_cloud(size_id: String, at: Vector3, empty_rope: bool, auto_step: bool) -> CloudBody:
	var node: Node = _cloud_scene.instantiate()
	var cloud: CloudBody = node as CloudBody
	cloud.configure(_content, size_id, "drizzle")
	cloud.position = at
	_world.add_child(cloud)
	cloud.set_physics_process(auto_step)
	if empty_rope:
		cloud.add_rope()
	return cloud


func _other_handler(at: Vector3) -> OtherHandler:
	var handler: OtherHandler = OtherHandler.new()
	_world.add_child(handler)
	handler.global_position = at
	return handler


## Done when: open, falling is 2.5 m/s or slower. The fall is 20 m and a
## steady downward pull of DOWN_PULL_N rides on it, so the cap has to beat
## gravity and a rope at once. The cap is read on the velocity of every tick.
func test_open_umbrella_caps_a_20_m_fall() -> void:
	var cap: float = _tuning.umbrella.fall_speed_mps
	Input.action_press(InputActions.UMBRELLA)
	await _settle(2)
	assert_true(_umbrella.is_open, "the umbrella opens while the action is held")
	_player.global_position = Vector3(START.x, FALL_HEIGHT_M, START.z)
	_player.velocity = Vector3.ZERO
	var fastest_down: float = 0.0
	var ticks: int = 0
	var landed: bool = false
	while ticks < 1200:
		_player.apply_pull(Vector3.DOWN * DOWN_PULL_N)
		await get_tree().physics_frame
		ticks += 1
		var down_mps: float = -_player.velocity.y
		fastest_down = maxf(fastest_down, down_mps)
		assert_lte(down_mps, cap + 0.001, "tick %d: downward speed %.3f m/s exceeds the cap %.2f m/s" % [ticks, down_mps, cap])
		if _player.is_on_floor():
			landed = true
			break
	Input.action_release(InputActions.UMBRELLA)
	print("umbrella: open 20 m fall with %.0f N down peaked at %.2f m/s downward over %d ticks, landed %s (cap %.2f m/s, at least 2.00)" % [
		DOWN_PULL_N, fastest_down, ticks, str(landed), cap])
	assert_true(landed, "the body reached the floor")
	assert_gte(fastest_down, 2.0, "the open umbrella is a cap, not a crawl")
	assert_almost_eq(fastest_down, cap, 0.01, "the cap is the content fall_speed_mps")


## Done when: open, falling is 2.5 m/s or slower. Closed is ordinary gravity.
func test_closed_umbrella_falls_past_the_cap() -> void:
	var cap: float = _tuning.umbrella.fall_speed_mps
	assert_false(_umbrella.is_open, "the umbrella starts closed")
	_player.global_position = Vector3(START.x, FALL_HEIGHT_M, START.z)
	_player.velocity = Vector3.ZERO
	var fastest_down: float = 0.0
	var ticks: int = 0
	var landed: bool = false
	while ticks < 600:
		await get_tree().physics_frame
		ticks += 1
		fastest_down = maxf(fastest_down, -_player.velocity.y)
		if _player.is_on_floor():
			landed = true
			break
	print("umbrella: closed 20 m fall reached %.2f m/s downward in %d ticks, landed %s (cap %.2f m/s)" % [
		fastest_down, ticks, str(landed), cap])
	assert_true(landed, "the body reached the floor")
	assert_gt(fastest_down, cap, "a closed umbrella falls faster than the open cap")


## Done when: rain on an open umbrella does not wet the player.
func test_rain_on_is_kept_off_by_the_open_umbrella() -> void:
	Input.action_press(InputActions.UMBRELLA)
	await _settle(2)
	assert_true(_umbrella.is_open, "the umbrella is open while the action is held")
	assert_true(_umbrella.keeps_off(), "an open umbrella keeps rain off")
	var through_open: int = _player.rain_on(30)
	var wet_after_open: int = _player.wetness
	Input.action_release(InputActions.UMBRELLA)
	await _settle(2)
	assert_false(_umbrella.keeps_off(), "a released umbrella is closed")
	var through_closed: int = _player.rain_on(30)
	var wet_after_closed: int = _player.wetness
	var last_through: int = 0
	for i: int in 20:
		last_through = _player.rain_on(30)
	var wet_saturated: int = _player.wetness
	var through_negative: int = _player.rain_on(-50)
	var wet_after_negative: int = _player.wetness
	print("umbrella: rain open returned %d wetness %d; closed returned %d wetness %d; 20 more of 30 returned %d wetness %d; rain -50 returned %d wetness %d" % [
		through_open, wet_after_open, through_closed, wet_after_closed, last_through, wet_saturated, through_negative, wet_after_negative])
	assert_eq(through_open, 0, "an open umbrella lets no rain through")
	assert_eq(wet_after_open, 0, "the body stays dry under an open umbrella")
	assert_eq(through_closed, 30, "a closed umbrella lets the rain through")
	assert_eq(wet_after_closed, 30, "the body wets by what got through")
	assert_eq(last_through, 30, "rain_on returns what got through even when the body is full")
	assert_eq(wet_saturated, 255, "wetness saturates at 255")
	assert_eq(through_negative, 0, "a negative wet counts as zero")
	assert_eq(wet_after_negative, 255, "a negative wet leaves wetness unchanged")


## Done when: a closed umbrella hooks a rope 5 m away and not 6 m.
func test_closed_umbrella_hooks_at_five_metres_and_not_six() -> void:
	var reach_m: float = _tuning.umbrella.hook_reach_m
	var radius_m: float = _tuning.cloud_size("s").radius_m
	var hook: Vector3 = _player.hook_point()
	var near_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -(REACH_NEAR_M + radius_m)), true, false)
	var far_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -(REACH_FAR_M + radius_m)), true, false)
	var near_nearest_m: float = near_cloud.global_position.distance_to(hook) - radius_m
	var far_nearest_m: float = far_cloud.global_position.distance_to(hook) - radius_m
	assert_false(_umbrella.is_open, "the umbrella starts closed")
	var near_hooked: bool = _player.try_hook(near_cloud)
	var far_hooked: bool = _player.try_hook(far_cloud)
	var near_rope: Rope = near_cloud.ropes[0]
	var far_rope: Rope = far_cloud.ropes[0]
	assert_true(near_hooked, "a cloud whose nearest point is 5.0 m away is hooked")
	assert_true(near_rope.has_handler(_player), "the near cloud's rope is in the player's hands")
	assert_eq(near_cloud.ropes.size(), 1, "hooking the empty rope adds no second rope")
	assert_false(far_hooked, "a cloud whose nearest point is 6.0 m away is not hooked")
	assert_eq(far_rope.handler_count(), 0, "the far cloud's rope is still empty")
	assert_false(far_rope.is_active(), "the far cloud's rope is still inactive")
	assert_almost_eq(near_nearest_m, REACH_NEAR_M, 0.01, "the near cloud's nearest point is 5.0 m from the hook point")
	assert_almost_eq(far_nearest_m, REACH_FAR_M, 0.01, "the far cloud's nearest point is 6.0 m from the hook point")
	# Let go before the open-umbrella check, so no rope pulls the body off its mark.
	near_rope.drop(_player)
	assert_false(near_rope.is_active(), "the near rope is empty again")
	var open_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, REACH_NEAR_M + radius_m), true, false)
	Input.action_press(InputActions.UMBRELLA)
	await _settle(2)
	assert_true(_umbrella.is_open, "the umbrella is open while the action is held")
	var open_nearest_m: float = open_cloud.global_position.distance_to(hook) - radius_m
	var open_hooked: bool = _player.try_hook(open_cloud)
	Input.action_release(InputActions.UMBRELLA)
	assert_almost_eq(open_nearest_m, REACH_NEAR_M, 0.01, "the open-umbrella cloud's nearest point is 5.0 m from the hook point")
	assert_false(open_hooked, "an open umbrella hooks nothing")
	assert_eq(open_cloud.ropes[0].handler_count(), 0, "the open umbrella left the rope empty")
	print("umbrella: hook reach %.1f m; nearest point %.2f m hooked %s, %.2f m hooked %s, %.2f m with the umbrella open hooked %s" % [
		reach_m, near_nearest_m, str(near_hooked), far_nearest_m, str(far_hooked), open_nearest_m, str(open_hooked)])


func test_hook_takes_an_empty_rope_on_a_first_size_cloud() -> void:
	var hook: Vector3 = _player.hook_point()
	var cloud: CloudBody = _spawn_cloud("s", hook + Vector3(2.0, 0.0, 0.0), true, false)
	var rope: Rope = cloud.ropes[0]
	assert_false(rope.is_active(), "the rope starts empty")
	var hooked: bool = _player.try_hook(cloud)
	print("umbrella: first-size cloud with an empty rope hooked %s, ropes %d, handlers %d, active %s, dropped %s" % [
		str(hooked), cloud.ropes.size(), rope.handler_count(), str(rope.is_active()), str(cloud.is_dropped())])
	assert_true(hooked, "a closed umbrella takes an empty rope")
	assert_eq(cloud.ropes.size(), 1, "the empty rope is taken, no second rope is added")
	assert_true(rope.has_handler(_player), "the player holds the rope")
	assert_eq(rope.handler_count(), 1)
	assert_true(rope.is_active())
	assert_false(cloud.is_dropped(), "a cloud with a handler is not dropped")


func test_hook_takes_a_moored_rope_and_unmoors_it() -> void:
	var hook: Vector3 = _player.hook_point()
	var cloud: CloudBody = _spawn_cloud("m", hook + Vector3(0.0, 0.0, -2.0), true, false)
	var rope: Rope = cloud.ropes[0]
	rope.moor(_player.global_position)
	assert_true(rope.is_moored(), "the rope is moored")
	var hooked: bool = _player.try_hook(cloud)
	print("umbrella: moored rope hooked %s, ropes %d, moored after %s, handlers %d" % [
		str(hooked), cloud.ropes.size(), str(rope.is_moored()), rope.handler_count()])
	assert_true(hooked, "a closed umbrella takes a moored rope")
	assert_eq(cloud.ropes.size(), 1, "the moored rope is taken, not a second rope")
	assert_false(rope.is_moored(), "taking the moored rope unmoor it")
	assert_true(rope.has_handler(_player), "the player holds the rope")
	assert_eq(rope.handler_count(), 1)


func test_hook_adds_a_second_rope_on_m_and_l_but_not_on_s() -> void:
	var hook: Vector3 = _player.hook_point()
	var first_size: String = _tuning.cloud_sizes[0].id
	var parts: Array[String] = []
	for size_id: String in ["s", "m", "l"]:
		var cloud: CloudBody = _spawn_cloud(size_id, hook + Vector3(1.5, 0.0, 0.0), true, false)
		var first_rope: Rope = cloud.ropes[0]
		var other: OtherHandler = _other_handler(_player.global_position + Vector3(-2.0, 0.0, 0.0))
		first_rope.take(other)
		var hooked: bool = _player.try_hook(cloud)
		var want: bool = size_id != first_size
		assert_eq(hooked, want, "size %s: hooked %s, want %s" % [size_id, str(hooked), str(want)])
		if hooked:
			assert_eq(cloud.ropes.size(), 2, "size %s: a second rope is added" % size_id)
			assert_true(cloud.ropes[1].has_handler(_player), "size %s: the player holds the second rope" % size_id)
			assert_true(first_rope.has_handler(other), "size %s: the other handler keeps the first rope" % size_id)
		else:
			assert_eq(cloud.ropes.size(), 1, "size %s: no second rope is added" % size_id)
			assert_false(first_rope.has_handler(_player), "size %s: the player holds nothing" % size_id)
		parts.append("%s hooked %s ropes %d" % [size_id.to_upper(), str(hooked), cloud.ropes.size()])
	print("umbrella: one rope already held by someone else (first size %s): %s" % [first_size, ", ".join(PackedStringArray(parts))])


func test_hook_takes_nothing_when_two_ropes_are_held_or_we_hold_one() -> void:
	var hook: Vector3 = _player.hook_point()
	var other_one: OtherHandler = _other_handler(_player.global_position + Vector3(-2.0, 0.0, 0.0))
	var other_two: OtherHandler = _other_handler(_player.global_position + Vector3(2.0, 0.0, 0.0))
	var full_cloud: CloudBody = _spawn_cloud("m", hook + Vector3(1.5, 0.0, 0.0), true, false)
	full_cloud.add_rope()
	full_cloud.ropes[0].take(other_one)
	full_cloud.ropes[1].take(other_two)
	var third_hooked: bool = _player.try_hook(full_cloud)
	assert_false(third_hooked, "an M cloud with two ropes already held takes no third")
	assert_eq(full_cloud.ropes.size(), 2, "no third rope is added")
	var mine_cloud: CloudBody = _spawn_cloud("m", hook + Vector3(1.5, 0.0, 0.0), true, false)
	mine_cloud.ropes[0].take(_player)
	mine_cloud.add_rope()
	mine_cloud.ropes[1].take(other_one)
	var again_hooked: bool = _player.try_hook(mine_cloud)
	assert_false(again_hooked, "a body that already holds a rope on the cloud takes nothing")
	assert_eq(mine_cloud.ropes.size(), 2, "no rope is added for a body already on the cloud")
	assert_true(mine_cloud.ropes[0].has_handler(_player), "the body keeps its rope")
	var held_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(1.5, 0.0, 0.0), true, false)
	held_cloud.ropes[0].take(_player)
	var s_again: bool = _player.try_hook(held_cloud)
	assert_false(s_again, "an S cloud already in this body's hands takes nothing")
	assert_eq(held_cloud.ropes.size(), 1, "no second rope on the S cloud")
	print("umbrella: M with two ropes held hooked %s ropes %d; M already held by us hooked %s ropes %d; S already held hooked %s ropes %d" % [
		str(third_hooked), full_cloud.ropes.size(), str(again_hooked), mine_cloud.ropes.size(), str(s_again), held_cloud.ropes.size()])


## A dropped cloud rests at ground + rope.dropped_rise_m; a standing body
## reaches it with a closed umbrella for S and M.
func test_a_dropped_s_and_m_cloud_are_in_reach_of_a_standing_body() -> void:
	var ceiling_m: float = _tuning.rope.dropped_rise_m
	var reach_m: float = _tuning.umbrella.hook_reach_m
	var parts: Array[String] = []
	for size_id: String in ["s", "m"]:
		var radius_m: float = _tuning.cloud_size(size_id).radius_m
		var above: Vector3 = Vector3(_player.global_position.x, ceiling_m, _player.global_position.z)
		var cloud: CloudBody = _spawn_cloud(size_id, above, true, true)
		await wait_physics_frames(240)
		var hook: Vector3 = _player.hook_point()
		var centre_m: float = cloud.global_position.distance_to(hook)
		var nearest_m: float = centre_m - radius_m
		var dropped: bool = cloud.is_dropped()
		var in_reach: bool = _player.in_hook_reach(cloud)
		var hooked: bool = _player.try_hook(cloud)
		assert_true(dropped, "the %s cloud is dropped before any rope is hooked" % size_id.to_upper())
		assert_true(in_reach, "the dropped %s cloud is in reach: nearest point %.2f m, reach %.2f m" % [size_id.to_upper(), nearest_m, reach_m])
		assert_true(hooked, "a standing body hooks the dropped %s cloud" % size_id.to_upper())
		assert_true(cloud.ropes[0].has_handler(_player), "the dropped %s cloud's rope is in the player's hands" % size_id.to_upper())
		parts.append("%s centre %.2f m nearest %.2f m (reach %.2f m) hooked %s" % [size_id.to_upper(), centre_m, nearest_m, reach_m, str(hooked)])
		cloud.ropes[0].drop(_player)
		cloud.set_physics_process(false)
		cloud.global_position = cloud.global_position + Vector3(20.0, 0.0, 0.0)
	print("umbrella: dropped clouds above a standing body: %s" % "; ".join(PackedStringArray(parts)))


## DESIGN 4: one person holding an S cloud can walk it and still jump.
func test_jump_leaves_the_floor_also_holding_an_s_cloud() -> void:
	await _settle(1)
	var start_y: float = _player.global_position.y
	_send(_key_event(KEY_SPACE, true))
	await get_tree().physics_frame
	_send(_key_event(KEY_SPACE, false))
	var plain_peak: float = start_y
	for i: int in 120:
		await get_tree().physics_frame
		plain_peak = maxf(plain_peak, _player.global_position.y)
		if i > 10 and _player.is_on_floor():
			break
	await _settle(30)
	var cloud_at: Vector3 = Vector3(_player.global_position.x + 0.5, 4.0, _player.global_position.z)
	var cloud: CloudBody = _spawn_cloud("s", cloud_at, true, true)
	var rope: Rope = cloud.ropes[0]
	rope.take(_player)
	await _settle(120)
	var holding_heavy: bool = _player.is_holding_heavy()
	var base_y: float = _player.global_position.y
	_send(_button_event(JOY_BUTTON_A, true))
	await get_tree().physics_frame
	_send(_button_event(JOY_BUTTON_A, false))
	var held_peak: float = base_y
	for i: int in 150:
		await get_tree().physics_frame
		held_peak = maxf(held_peak, _player.global_position.y)
		if i > 10 and _player.is_on_floor():
			break
	print("umbrella: jump with Space peaks %.2f m above the floor; holding an S cloud (heavy %s, handler %s) controller A jumps %.2f m above the floor" % [
		plain_peak - start_y, str(holding_heavy), str(rope.has_handler(_player)), held_peak - base_y])
	assert_true(rope.has_handler(_player), "the S cloud is on the player's rope")
	assert_false(holding_heavy, "holding S is not heavy")
	assert_gt(plain_peak - start_y, 0.5, "the jump leaves the floor")
	assert_gt(held_peak - base_y, 0.5, "one person holding an S cloud still jumps")


func test_open_umbrella_caps_the_fall_after_a_jump() -> void:
	var cap: float = _tuning.umbrella.fall_speed_mps
	await _settle(1)
	Input.action_press(InputActions.UMBRELLA)
	await _settle(2)
	assert_true(_umbrella.is_open, "the umbrella is open while the action is held")
	var start_y: float = _player.global_position.y
	_send(_key_event(KEY_SPACE, true))
	await get_tree().physics_frame
	_send(_key_event(KEY_SPACE, false))
	var peak: float = start_y
	var fastest_down: float = 0.0
	var falling_ticks: int = 0
	for i: int in 180:
		await get_tree().physics_frame
		peak = maxf(peak, _player.global_position.y)
		var down_mps: float = -_player.velocity.y
		if down_mps > 0.0:
			falling_ticks += 1
			fastest_down = maxf(fastest_down, down_mps)
			assert_lte(down_mps, cap + 0.001, "jump fall tick %d: downward speed %.3f m/s exceeds the cap %.2f m/s" % [i + 1, down_mps, cap])
		if i > 10 and _player.is_on_floor():
			break
	Input.action_release(InputActions.UMBRELLA)
	print("umbrella: jump with the umbrella open peaks %.2f m above the floor and the fall back peaks at %.2f m/s downward over %d falling ticks (cap %.2f m/s)" % [
		peak - start_y, fastest_down, falling_ticks, cap])
	assert_gt(peak - start_y, 0.5, "the jump still leaves the floor with the umbrella open")
	assert_lte(fastest_down, cap + 0.001, "the open umbrella caps the fall after the jump")
	assert_gte(fastest_down, 2.0, "the fall after the jump reaches the cap, not a crawl")


func test_umbrella_action_opens_with_keyboard_and_controller() -> void:
	await _settle(1)
	assert_false(_umbrella.is_open, "the umbrella starts closed")
	_send(_mouse_event(MOUSE_BUTTON_RIGHT, true))
	await _settle(2)
	var key_open: bool = _umbrella.is_open
	var key_keeps_off: bool = _umbrella.keeps_off()
	_send(_mouse_event(MOUSE_BUTTON_RIGHT, false))
	await _settle(2)
	var key_closed: bool = _umbrella.is_open
	_send(_button_event(JOY_BUTTON_LEFT_SHOULDER, true))
	await _settle(2)
	var pad_open: bool = _umbrella.is_open
	var pad_keeps_off: bool = _umbrella.keeps_off()
	_send(_button_event(JOY_BUTTON_LEFT_SHOULDER, false))
	await _settle(2)
	var pad_closed: bool = _umbrella.is_open
	print("umbrella: keyboard right mouse open %s keeps off %s, released %s; controller left shoulder open %s keeps off %s, released %s" % [
		str(key_open), str(key_keeps_off), str(key_closed), str(pad_open), str(pad_keeps_off), str(pad_closed)])
	assert_true(key_open, "the right mouse button opens the umbrella")
	assert_true(key_keeps_off, "an open umbrella keeps rain off")
	assert_false(key_closed, "releasing the right mouse button closes it")
	assert_true(pad_open, "the left shoulder button opens the umbrella")
	assert_true(pad_keeps_off, "an open umbrella keeps rain off")
	assert_false(pad_closed, "releasing the left shoulder button closes it")


func test_toggle_umbrella_flips_on_each_press() -> void:
	await _settle(1)
	_umbrella.toggle = true
	assert_false(_umbrella.is_open, "a toggle umbrella starts closed")
	_send(_mouse_event(MOUSE_BUTTON_RIGHT, true))
	await _settle(2)
	var after_first_press: bool = _umbrella.is_open
	_send(_mouse_event(MOUSE_BUTTON_RIGHT, false))
	await _settle(2)
	var after_first_release: bool = _umbrella.is_open
	_send(_mouse_event(MOUSE_BUTTON_RIGHT, true))
	await _settle(2)
	var after_second_press: bool = _umbrella.is_open
	_send(_mouse_event(MOUSE_BUTTON_RIGHT, false))
	await _settle(2)
	var after_second_release: bool = _umbrella.is_open
	print("umbrella: toggle on: press opens %s, release keeps %s, second press closes %s, release keeps %s" % [
		str(after_first_press), str(after_first_release), str(after_second_press), str(after_second_release)])
	assert_true(after_first_press, "the first press opens a toggle umbrella")
	assert_true(after_first_release, "releasing does not close a toggle umbrella")
	assert_false(after_second_press, "the second press closes it")
	assert_false(after_second_release, "releasing again leaves it closed")


func test_hook_action_hooks_with_keyboard_mouse_and_controller() -> void:
	var hook: Vector3 = _player.hook_point()
	var radius_m: float = _tuning.cloud_size("s").radius_m
	await _settle(1)
	var near_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(1.0 + radius_m, 0.0, 0.0), true, false)
	var far_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(3.0 + radius_m, 0.0, 0.0), true, false)
	var nearest: CloudBody = _player.nearest_cloud_in_reach()
	assert_eq(nearest, near_cloud, "the helper picks the nearest cloud in reach")
	_send(_key_event(KEY_E, true))
	await _settle(2)
	_send(_key_event(KEY_E, false))
	await _settle(2)
	var key_nearest: bool = near_cloud.ropes[0].has_handler(_player)
	var key_far: bool = far_cloud.ropes[0].has_handler(_player)
	assert_true(key_nearest, "E hooks the nearest cloud in reach")
	assert_false(key_far, "E hooks only the nearest cloud")
	near_cloud.global_position = Vector3(80.0, 2.0, 80.0)
	far_cloud.global_position = Vector3(80.0, 2.0, 84.0)
	var mouse_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -(1.0 + radius_m)), true, false)
	_send(_mouse_event(MOUSE_BUTTON_LEFT, true))
	await _settle(2)
	_send(_mouse_event(MOUSE_BUTTON_LEFT, false))
	await _settle(2)
	var mouse_hooked: bool = mouse_cloud.ropes[0].has_handler(_player)
	assert_true(mouse_hooked, "the left mouse button hooks a cloud in reach")
	mouse_cloud.global_position = Vector3(80.0, 2.0, 88.0)
	var pad_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -(2.0 + radius_m)), true, false)
	_send(_button_event(JOY_BUTTON_X, true))
	await _settle(2)
	_send(_button_event(JOY_BUTTON_X, false))
	await _settle(2)
	var pad_hooked: bool = pad_cloud.ropes[0].has_handler(_player)
	assert_true(pad_hooked, "controller X hooks a cloud in reach")
	print("umbrella: hook action E hooked nearest %s and far %s; left mouse hooked %s; controller X hooked %s" % [
		str(key_nearest), str(key_far), str(mouse_hooked), str(pad_hooked)])


## The hook action takes the nearest cloud in reach it can actually hook, not
## merely the nearest cloud in reach, and an exact tie goes to the smaller
## global position so tree and group order never matter.
func test_hook_action_takes_the_nearest_cloud_it_can_hook() -> void:
	var hook: Vector3 = _player.hook_point()
	var radius_m: float = _tuning.cloud_size("s").radius_m
	await _settle(1)
	# 1. The nearer cloud is already in this body's hands; the farther one is hookable.
	var held_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(1.0 + radius_m, 0.0, 0.0), true, false)
	var held_rope: Rope = held_cloud.ropes[0]
	held_rope.take(_player)
	var free_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(3.0 + radius_m, 0.0, 0.0), true, false)
	var held_nearest_m: float = held_cloud.global_position.distance_to(hook) - radius_m
	var free_nearest_m: float = free_cloud.global_position.distance_to(hook) - radius_m
	_send(_key_event(KEY_E, true))
	await _settle(2)
	_send(_key_event(KEY_E, false))
	await _settle(2)
	var took_far: bool = free_cloud.ropes[0].has_handler(_player)
	var held_ropes_after: int = held_cloud.ropes.size()
	var free_ropes_after: int = free_cloud.ropes.size()
	assert_true(took_far, "the hook press takes the farther cloud when the nearer one is already held")
	assert_true(held_rope.has_handler(_player), "the body keeps its rope on the nearer cloud")
	assert_eq(held_ropes_after, 1, "no rope is added to the cloud the body already holds")
	assert_eq(free_ropes_after, 1, "the farther cloud's empty rope is taken")
	held_cloud.global_position = Vector3(80.0, 2.0, 80.0)
	free_cloud.global_position = Vector3(80.0, 2.0, 84.0)
	# 2. Both hookable: the press still takes the nearer one.
	var near_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -(2.0 + radius_m)), true, false)
	var far_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -(4.0 + radius_m)), true, false)
	var near_nearest_m: float = near_cloud.global_position.distance_to(hook) - radius_m
	var far_nearest_m: float = far_cloud.global_position.distance_to(hook) - radius_m
	_send(_key_event(KEY_E, true))
	await _settle(2)
	_send(_key_event(KEY_E, false))
	await _settle(2)
	var took_near: bool = near_cloud.ropes[0].has_handler(_player)
	var took_far_when_both: bool = far_cloud.ropes[0].has_handler(_player)
	assert_true(took_near, "with both hookable the press takes the nearer cloud")
	assert_false(took_far_when_both, "with both hookable the farther cloud is left alone")
	near_cloud.global_position = Vector3(80.0, 2.0, 88.0)
	far_cloud.global_position = Vector3(80.0, 2.0, 92.0)
	# 3. Only a cloud this body cannot hook is in reach: the press takes nothing.
	var other: OtherHandler = _other_handler(_player.global_position + Vector3(-2.0, 0.0, 0.0))
	var blocked_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, 2.0 + radius_m), true, false)
	blocked_cloud.ropes[0].take(other)
	var blocked_nearest_m: float = blocked_cloud.global_position.distance_to(hook) - radius_m
	_send(_key_event(KEY_E, true))
	await _settle(2)
	_send(_key_event(KEY_E, false))
	await _settle(2)
	var blocked_took: bool = blocked_cloud.ropes[0].has_handler(_player)
	var blocked_ropes: int = blocked_cloud.ropes.size()
	assert_false(blocked_took, "a cloud whose only rope is held by someone else is not hooked")
	assert_eq(blocked_ropes, 1, "no rope is added to the blocked cloud")
	assert_true(blocked_cloud.ropes[0].has_handler(other), "the other handler keeps the blocked cloud's rope")
	blocked_cloud.global_position = Vector3(80.0, 2.0, 96.0)
	# 4. An exact tie goes to the cloud with the smaller global position (x first),
	# whatever order the clouds joined the group in: the larger x is spawned first.
	var tie_high: CloudBody = _spawn_cloud("s", hook + Vector3(3.0, 0.0, 0.0), true, false)
	var tie_low: CloudBody = _spawn_cloud("s", hook + Vector3(-3.0, 0.0, 0.0), true, false)
	var tie_high_nearest_m: float = tie_high.global_position.distance_to(hook) - radius_m
	var tie_low_nearest_m: float = tie_low.global_position.distance_to(hook) - radius_m
	_send(_key_event(KEY_E, true))
	await _settle(2)
	_send(_key_event(KEY_E, false))
	await _settle(2)
	var took_tie_low: bool = tie_low.ropes[0].has_handler(_player)
	var took_tie_high: bool = tie_high.ropes[0].has_handler(_player)
	assert_true(took_tie_low, "on a tie the cloud with the smaller position is hooked")
	assert_false(took_tie_high, "the other tied cloud is not hooked")
	print("umbrella: hook press takes the nearest it can: held cloud at %.2f m skipped, farther at %.2f m hooked %s (ropes %d and %d); both hookable took nearer %.2f m %s and farther %.2f m %s; only blocked at %.2f m (ropes %d) hooked %s; tie %.2f m vs %.2f m took the smaller position %s, other %s" % [
		held_nearest_m, free_nearest_m, str(took_far), held_ropes_after, free_ropes_after,
		near_nearest_m, str(took_near), far_nearest_m, str(took_far_when_both),
		blocked_nearest_m, blocked_ropes, str(blocked_took),
		tie_high_nearest_m, tie_low_nearest_m, str(took_tie_low), str(took_tie_high)])


## Opening the umbrella mid-fall caps the fall on the very tick it opens: the
## umbrella updates before the body moves in every physics tick, so the tick
## that first sees the press already obeys the cap.
func test_opening_the_umbrella_mid_fall_caps_that_tick() -> void:
	var cap: float = _tuning.umbrella.fall_speed_mps
	var cap_descent_m: float = cap / 60.0
	await _settle(1)
	assert_false(_umbrella.is_open, "the umbrella starts closed")
	_player.global_position = Vector3(START.x, FALL_HEIGHT_M, START.z)
	_player.velocity = Vector3.ZERO
	var closed_ticks: int = 0
	var before_open_mps: float = 0.0
	while closed_ticks < 600:
		await get_tree().physics_frame
		closed_ticks += 1
		before_open_mps = -_player.velocity.y
		if before_open_mps > 10.0:
			break
	assert_gt(before_open_mps, cap + 1.0, "the closed fall is faster than the cap before the press")
	var last_y: float = _player.global_position.y
	Input.action_press(InputActions.UMBRELLA)
	var opening_tick: int = 0
	var opening_open: bool = false
	var opening_velocity_y: float = 0.0
	var opening_descent_m: float = 0.0
	var open_ticks: int = 0
	var worst_down_mps: float = 0.0
	var worst_descent_m: float = 0.0
	var landed: bool = false
	for i: int in 1200:
		await get_tree().physics_frame
		var tick: int = i + 1
		var is_open_now: bool = _umbrella.is_open
		var velocity_y: float = _player.velocity.y
		var y_now: float = _player.global_position.y
		var descent_m: float = last_y - y_now
		last_y = y_now
		if is_open_now:
			open_ticks += 1
			worst_down_mps = maxf(worst_down_mps, -velocity_y)
			worst_descent_m = maxf(worst_descent_m, descent_m)
			if opening_tick == 0:
				opening_tick = tick
				opening_open = is_open_now
				opening_velocity_y = velocity_y
				opening_descent_m = descent_m
			assert_lte(-velocity_y, cap + 0.001, "open tick %d: velocity.y %.3f m/s is below -%.2f m/s" % [tick, velocity_y, cap])
			assert_lte(descent_m, cap_descent_m + 0.001, "open tick %d: descended %.5f m, more than cap / 60 = %.5f m" % [tick, descent_m, cap_descent_m])
			if _player.is_on_floor():
				landed = true
				break
		else:
			assert_eq(opening_tick, 0, "the umbrella stays open while the action is held (tick %d)" % tick)
	Input.action_release(InputActions.UMBRELLA)
	print("umbrella: opening mid-fall at %.2f m/s after %d closed ticks: open tick %d is_open %s velocity.y %.3f m/s descent %.5f m; %d open ticks, worst velocity %.3f m/s, worst descent %.5f m, landed %s (cap %.2f m/s, cap/60 %.5f m)" % [
		before_open_mps, closed_ticks, opening_tick, str(opening_open), opening_velocity_y, opening_descent_m,
		open_ticks, worst_down_mps, worst_descent_m, str(landed), cap, cap_descent_m])
	assert_gt(opening_tick, 0, "the umbrella opened")
	assert_true(opening_open, "the opening tick reports the umbrella open")
	assert_lte(-opening_velocity_y, cap + 0.001, "the opening tick's velocity is capped")
	assert_lte(opening_descent_m, cap_descent_m + 0.001, "the opening tick's descent is capped")
	assert_true(landed, "the body lands under the open umbrella")


## The hook and the reach helper order clouds by the gap between the hook point
## and the cloud's surface (centre distance less its radius), so a bigger cloud
## whose centre is farther can still be the nearer cloud.
func test_the_hook_orders_clouds_by_the_gap_to_their_surface() -> void:
	var hook: Vector3 = _player.hook_point()
	var s_radius_m: float = _tuning.cloud_size("s").radius_m
	var l_radius_m: float = _tuning.cloud_size("l").radius_m
	await _settle(1)
	# Case 1: the L cloud's centre is farther (3.5 m) than the S cloud's (3.0 m),
	# but its surface is nearer (gap 1.9 m against 2.3 m).
	var s_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -3.0), true, false)
	var l_cloud: CloudBody = _spawn_cloud("l", hook + Vector3(0.0, 0.0, 3.5), true, false)
	var s_centre_m: float = s_cloud.global_position.distance_to(hook)
	var l_centre_m: float = l_cloud.global_position.distance_to(hook)
	var s_gap_m: float = s_centre_m - s_radius_m
	var l_gap_m: float = l_centre_m - l_radius_m
	assert_gt(l_centre_m, s_centre_m, "the L cloud's centre is farther than the S cloud's")
	assert_lt(l_gap_m, s_gap_m, "the L cloud's surface is nearer than the S cloud's")
	var helper_picks_l: bool = _player.nearest_cloud_in_reach() == l_cloud
	assert_true(helper_picks_l, "the reach helper picks the cloud with the smaller surface gap")
	_send(_key_event(KEY_E, true))
	await _settle(2)
	_send(_key_event(KEY_E, false))
	await _settle(2)
	var press_took_l: bool = l_cloud.ropes[0].has_handler(_player)
	var press_took_s: bool = s_cloud.ropes[0].has_handler(_player)
	assert_true(press_took_l, "the hook press takes the L cloud whose surface is nearer")
	assert_false(press_took_s, "the S cloud with the farther surface is left alone")
	l_cloud.global_position = Vector3(80.0, 2.0, 80.0)
	s_cloud.global_position = Vector3(80.0, 2.0, 84.0)
	# Case 2: the S cloud is nearer by both its centre (2.0 m against 4.5 m)
	# and its surface gap (1.3 m against 2.9 m).
	var s_near_cloud: CloudBody = _spawn_cloud("s", hook + Vector3(0.0, 0.0, -2.0), true, false)
	var l_far_cloud: CloudBody = _spawn_cloud("l", hook + Vector3(0.0, 0.0, 4.5), true, false)
	var s_near_centre_m: float = s_near_cloud.global_position.distance_to(hook)
	var l_far_centre_m: float = l_far_cloud.global_position.distance_to(hook)
	var s_near_gap_m: float = s_near_centre_m - s_radius_m
	var l_far_gap_m: float = l_far_centre_m - l_radius_m
	assert_lt(s_near_centre_m, l_far_centre_m, "the S cloud's centre is nearer than the L cloud's")
	assert_lt(s_near_gap_m, l_far_gap_m, "the S cloud's surface is nearer than the L cloud's")
	var helper_picks_s: bool = _player.nearest_cloud_in_reach() == s_near_cloud
	assert_true(helper_picks_s, "the reach helper picks the S cloud nearer by both")
	_send(_key_event(KEY_E, true))
	await _settle(2)
	_send(_key_event(KEY_E, false))
	await _settle(2)
	var took_s_near: bool = s_near_cloud.ropes[0].has_handler(_player)
	var took_l_far: bool = l_far_cloud.ropes[0].has_handler(_player)
	assert_true(took_s_near, "the hook press takes the S cloud nearer by both")
	assert_false(took_l_far, "the L cloud farther by both is left alone")
	print("umbrella: gap order: S centre %.2f m gap %.2f m, L centre %.2f m gap %.2f m -> helper takes L %s, press took L %s S %s; S centre %.2f m gap %.2f m, L centre %.2f m gap %.2f m -> helper takes S %s, press took S %s L %s" % [
		s_centre_m, s_gap_m, l_centre_m, l_gap_m, str(helper_picks_l), str(press_took_l), str(press_took_s),
		s_near_centre_m, s_near_gap_m, l_far_centre_m, l_far_gap_m, str(helper_picks_s), str(took_s_near), str(took_l_far)])
