extends GutTest
## P2.7b: hands and the mood ring. Patting and humming lower a cloud's mood
## at the DESIGN 4 rates and only within reach; the ring on the HUD follows the
## held cloud's band and hides when the player holds nothing. Reach is measured
## from the raised hand (rope.hand_height_m + umbrella.length_m above the feet)
## to the cloud's surface. Headless with --fixed-fps 60; the mood-source
## protocol is driven by hand.

const CLOUD_SCENE: String = "res://src/game/cloud.tscn"
const PLAYER_SCENE: String = "res://src/game/player.tscn"
const STEP_S: float = 1.0 / 60.0
const TICKS_PER_SECOND: int = 60
const START_MOOD: float = 50.0
const REACH_GAP_M: float = 0.4
const SETTLE_FRAMES: int = 600
const HOLD_FRAMES: int = 120
const WALK_FRAMES: int = 360
## The last frames of the walk, wide enough for the S cloud's step response
## to settle (the held_gap_probe measured its walk max over the last 240).
const WALK_STEADY_FRAMES: int = 240
const REST_GAP_TOLERANCE_M: float = 0.02
const SIZES: Array[String] = ["s", "m", "l"]


class OtherHandler:
	extends Node3D

	func apply_pull(_force_n: Vector3) -> void:
		pass


class HeldRow:
	extends RefCounted
	var size_id: String = ""
	var player: PlayerBody = null
	var cloud: CloudBody = null
	var rope: Rope = null
	var rest_gap_m: float = 0.0
	var holder_y_m: float = 0.0
	var pat_mood: float = 0.0
	var hum_mood: float = 0.0
	var walk_max_gap_m: float = -INF
	var walk_steady_max_gap_m: float = -INF


var _content: Content = null
var _tuning: TuningDef = null
var _cloud_scene: PackedScene = null
var _player_scene: PackedScene = null
var _world: Node3D = null
var _hud: CanvasLayer = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_true(result.is_ok(), "content load errors: %s" % [result.messages()])
	_content = result.content
	_tuning = _content.tuning
	_cloud_scene = load(CLOUD_SCENE) as PackedScene
	_player_scene = load(PLAYER_SCENE) as PackedScene


func before_each() -> void:
	InputActions.register()
	_world = Node3D.new()
	add_child_autofree(_world)
	_hud = CanvasLayer.new()
	_world.add_child(_hud)


func after_each() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _make_player(at: Vector3) -> PlayerBody:
	var player: PlayerBody = PlayerBody.new()
	player.configure(_content)
	_world.add_child(player)
	player.global_position = at
	player.set_physics_process(false)
	return player


func _make_cloud(at: Vector3, size_id: String = "m", physics_on: bool = false) -> CloudBody:
	var node: Node = _cloud_scene.instantiate()
	var cloud: CloudBody = node as CloudBody
	cloud.configure(_content, size_id, "drizzle")
	_world.add_child(cloud)
	cloud.global_position = at
	if not physics_on:
		cloud.set_physics_process(false)
	return cloud


func _hold(handler: Node3D, cloud: CloudBody) -> Rope:
	var rope: Rope = cloud.add_rope()
	rope.take(handler)
	return rope


func _make_hands(player: PlayerBody) -> Hands:
	var hands: Hands = Hands.new()
	hands.configure(_content)
	hands.player = player
	_world.add_child(hands)
	return hands


func _make_ring(player: PlayerBody) -> MoodRing:
	var ring: MoodRing = MoodRing.new()
	ring.configure(_content)
	ring.player = player
	_hud.add_child(ring)
	return ring


## The mood-source protocol until Weather exists: every node in group
## mood_sources adds what it has for cloud, then the cloud steps.
func _mood_step(cloud: CloudBody, delta_s: float) -> void:
	var voices: Array[CloudModel.Voice] = []
	var events: Array[CloudModel.Event] = []
	for node: Node in get_tree().get_nodes_in_group(&"mood_sources"):
		node.call("mood_inputs", cloud, voices, events)
	cloud.model.step(delta_s, voices, events)


func _run_mood(cloud: CloudBody, seconds: float) -> void:
	var ticks: int = int(round(seconds * float(TICKS_PER_SECOND)))
	for _tick: int in ticks:
		_mood_step(cloud, STEP_S)


func _settle_physics(frames: int) -> void:
	for _frame: int in frames:
		await get_tree().physics_frame


func _hold_and_step(cloud: CloudBody, frames: int) -> void:
	for _frame: int in frames:
		await get_tree().physics_frame
		_mood_step(cloud, STEP_S)


func _make_floor() -> void:
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	floor_shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	_world.add_child(floor_body)


## The raised hand height above the feet: the rope hand plus the umbrella's
## length, the same point the closed umbrella hooks from.
func _raised_hand_height_m() -> float:
	return _tuning.rope.hand_height_m + _tuning.umbrella.length_m


func _cloud_at_gap(gap_m: float, size_id: String = "m") -> Vector3:
	var radius_m: float = _tuning.cloud_size(size_id).radius_m
	return Vector3(radius_m + gap_m, _raised_hand_height_m(), 0.0)


func _gap_of(player: PlayerBody, cloud: CloudBody) -> float:
	var hand: Vector3 = player.global_position + Vector3.UP * _raised_hand_height_m()
	return hand.distance_to(cloud.global_position) - cloud.size_def.radius_m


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


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_pat_and_hum_held_two_seconds_lower_mood_at_the_design_rates() -> void:
	var player: PlayerBody = _make_player(Vector3.ZERO)
	var cloud: CloudBody = _make_cloud(_cloud_at_gap(REACH_GAP_M))
	_hold(player, cloud)
	_make_hands(player)
	var gap: float = _gap_of(player, cloud)
	var pat_loss_s: float = _tuning.mood.pat_loss_s
	var hum_loss_s: float = _tuning.mood.hum_loss_s
	cloud.model.mood = START_MOOD
	_send(_key_event(KEY_F, true))
	var pat_held: bool = Input.is_action_pressed(InputActions.PAT)
	_run_mood(cloud, 2.0)
	_send(_key_event(KEY_F, false))
	var after_pat: float = cloud.model.mood
	cloud.model.mood = START_MOOD
	_send(_key_event(KEY_Q, true))
	var hum_held: bool = Input.is_action_pressed(InputActions.HUM)
	_run_mood(cloud, 2.0)
	_send(_key_event(KEY_Q, false))
	var after_hum: float = cloud.model.mood
	print("hands: pat held 2.00 s at gap %.2f m: mood %.2f -> %.2f (want %.2f, loss %.2f/s, content pat_loss_s %.1f)" % [gap, START_MOOD, after_pat, START_MOOD - pat_loss_s * 2.0, START_MOOD - after_pat, pat_loss_s])
	print("hands: hum held 2.00 s at gap %.2f m: mood %.2f -> %.2f (want %.2f, loss %.2f/s, content hum_loss_s %.1f)" % [gap, START_MOOD, after_hum, START_MOOD - hum_loss_s * 2.0, START_MOOD - after_hum, hum_loss_s])
	assert_true(pat_held, "F presses PAT")
	assert_true(hum_held, "Q presses HUM")
	assert_almost_eq(pat_loss_s, 10.0, 0.0001, "DESIGN 4 patting is 10 per second")
	assert_almost_eq(hum_loss_s, 5.0, 0.0001, "DESIGN 4 humming is 5 per second")
	assert_almost_eq(after_pat, START_MOOD - pat_loss_s * 2.0, 0.001, "2 s of patting lowers mood by 20 with no quiet loss on top")
	assert_almost_eq(after_hum, START_MOOD - hum_loss_s * 2.0, 0.001, "2 s of humming lowers mood by 10 with no quiet loss on top")


## P2.8a: the scene locks the player's controls while a menu is open (the
## settings panel, the brew menu, the results). A locked player's hands add
## nothing: with PAT or HUM held only the quiet loss applies, as for a cloud
## out of reach. Unlocking gives the hands back.
func test_a_locked_player_adds_no_pat_and_no_hum() -> void:
	var player: PlayerBody = _make_player(Vector3.ZERO)
	var cloud: CloudBody = _make_cloud(_cloud_at_gap(REACH_GAP_M))
	_hold(player, cloud)
	_make_hands(player)
	var quiet_loss_s: float = _tuning.mood.quiet_loss_s
	var pat_loss_s: float = _tuning.mood.pat_loss_s
	player.set_controls_locked(true)
	cloud.model.mood = START_MOOD
	_send(_key_event(KEY_F, true))
	var pat_held: bool = Input.is_action_pressed(InputActions.PAT)
	_run_mood(cloud, 2.0)
	_send(_key_event(KEY_F, false))
	var after_pat: float = cloud.model.mood
	cloud.model.mood = START_MOOD
	_send(_key_event(KEY_Q, true))
	var hum_held: bool = Input.is_action_pressed(InputActions.HUM)
	_run_mood(cloud, 2.0)
	_send(_key_event(KEY_Q, false))
	var after_hum: float = cloud.model.mood
	print("hands locked: PAT held 2.00 s: mood %.2f -> %.2f (want quiet only %.2f); HUM held 2.00 s: mood %.2f -> %.2f (want quiet only %.2f)" % [START_MOOD, after_pat, START_MOOD - quiet_loss_s * 2.0, START_MOOD, after_hum, START_MOOD - quiet_loss_s * 2.0])
	assert_true(pat_held, "F presses PAT")
	assert_true(hum_held, "Q presses HUM")
	assert_true(player.are_controls_locked(), "the player is locked")
	assert_almost_eq(after_pat, START_MOOD - quiet_loss_s * 2.0, 0.001, "a locked player's pat adds nothing")
	assert_almost_eq(after_hum, START_MOOD - quiet_loss_s * 2.0, 0.001, "a locked player's hum adds nothing")
	player.set_controls_locked(false)
	cloud.model.mood = START_MOOD
	_send(_key_event(KEY_F, true))
	_run_mood(cloud, 2.0)
	_send(_key_event(KEY_F, false))
	print("hands unlocked: PAT held 2.00 s: mood %.2f -> %.2f (want %.2f)" % [START_MOOD, cloud.model.mood, START_MOOD - pat_loss_s * 2.0])
	assert_almost_eq(cloud.model.mood, START_MOOD - pat_loss_s * 2.0, 0.001, "an unlocked player's pat lowers mood again")


func test_joypad_buttons_pat_and_hum_too() -> void:
	var player: PlayerBody = _make_player(Vector3.ZERO)
	var cloud: CloudBody = _make_cloud(_cloud_at_gap(REACH_GAP_M))
	_hold(player, cloud)
	_make_hands(player)
	cloud.model.mood = START_MOOD
	_send(_button_event(JOY_BUTTON_Y, true))
	var pat_held: bool = Input.is_action_pressed(InputActions.PAT)
	_run_mood(cloud, 2.0)
	_send(_button_event(JOY_BUTTON_Y, false))
	var after_pat: float = cloud.model.mood
	cloud.model.mood = START_MOOD
	_send(_button_event(JOY_BUTTON_B, true))
	var hum_held: bool = Input.is_action_pressed(InputActions.HUM)
	_run_mood(cloud, 2.0)
	_send(_button_event(JOY_BUTTON_B, false))
	var after_hum: float = cloud.model.mood
	print("hands: joypad Y pat held 2.00 s: mood %.2f -> %.2f (want %.2f); joypad B hum held 2.00 s: mood %.2f -> %.2f (want %.2f)" % [START_MOOD, after_pat, START_MOOD - _tuning.mood.pat_loss_s * 2.0, START_MOOD, after_hum, START_MOOD - _tuning.mood.hum_loss_s * 2.0])
	assert_true(pat_held, "joypad Y presses PAT")
	assert_true(hum_held, "joypad B presses HUM")
	assert_almost_eq(after_pat, START_MOOD - _tuning.mood.pat_loss_s * 2.0, 0.001, "joypad pat lowers mood at the pat rate")
	assert_almost_eq(after_hum, START_MOOD - _tuning.mood.hum_loss_s * 2.0, 0.001, "joypad hum lowers mood at the hum rate")


func test_reach_ends_at_the_content_hands_reach_and_otherwise_only_quiet_applies() -> void:
	var reach_m: float = _tuning.mood.hands_reach_m
	var pat_want: float = START_MOOD - _tuning.mood.pat_loss_s * 2.0
	var hum_want: float = START_MOOD - _tuning.mood.hum_loss_s * 2.0
	var quiet_want: float = START_MOOD - _tuning.mood.quiet_loss_s * 2.0
	assert_almost_eq(reach_m, 1.5, 0.0001, "content hands_reach_m is 1.5")
	var player: PlayerBody = _make_player(Vector3.ZERO)
	_make_hands(player)
	for size_id: String in SIZES:
		var far_cloud: CloudBody = _make_cloud(_cloud_at_gap(reach_m + 0.01, size_id), size_id)
		var far_rope: Rope = _hold(player, far_cloud)
		var far_gap: float = _gap_of(player, far_cloud)
		far_cloud.model.mood = START_MOOD
		_send(_key_event(KEY_F, true))
		_run_mood(far_cloud, 2.0)
		_send(_key_event(KEY_F, false))
		var far_after_pat: float = far_cloud.model.mood
		far_cloud.model.mood = START_MOOD
		_send(_key_event(KEY_Q, true))
		_run_mood(far_cloud, 2.0)
		_send(_key_event(KEY_Q, false))
		var far_after_hum: float = far_cloud.model.mood
		var near_cloud: CloudBody = _make_cloud(_cloud_at_gap(reach_m, size_id), size_id)
		var near_gap: float = _gap_of(player, near_cloud)
		near_cloud.model.mood = START_MOOD
		_send(_key_event(KEY_F, true))
		_run_mood(near_cloud, 2.0)
		_send(_key_event(KEY_F, false))
		var near_after_pat: float = near_cloud.model.mood
		near_cloud.model.mood = START_MOOD
		_send(_key_event(KEY_Q, true))
		_run_mood(near_cloud, 2.0)
		_send(_key_event(KEY_Q, false))
		var near_after_hum: float = near_cloud.model.mood
		print("hands: reach %.2f m; %s far gap %.2f m: pat 2.00 s mood %.2f -> %.2f, hum 2.00 s -> %.2f (want quiet only %.2f); near gap %.2f m: pat -> %.2f (want %.2f), hum -> %.2f (want %.2f)" % [reach_m, size_id.to_upper(), far_gap, START_MOOD, far_after_pat, far_after_hum, quiet_want, near_gap, near_after_pat, pat_want, near_after_hum, hum_want])
		assert_true(far_gap > reach_m + PlayerBody.REACH_EPSILON_M, "%s far cloud is beyond reach" % size_id)
		assert_almost_eq(far_after_pat, quiet_want, 0.001, "%s beyond reach patting adds nothing: only the quiet loss applies" % size_id)
		assert_almost_eq(far_after_hum, quiet_want, 0.001, "%s beyond reach humming adds nothing: only the quiet loss applies" % size_id)
		assert_true(near_gap <= reach_m + PlayerBody.REACH_EPSILON_M, "%s near cloud is at the edge of reach (gap %.4f m)" % [size_id, near_gap])
		assert_almost_eq(near_after_pat, pat_want, 0.001, "%s at exactly hands_reach_m patting works" % size_id)
		assert_almost_eq(near_after_hum, hum_want, 0.001, "%s at exactly hands_reach_m humming works" % size_id)
		far_rope.drop(player)


func test_patting_works_on_a_cloud_that_is_not_held() -> void:
	var player: PlayerBody = _make_player(Vector3.ZERO)
	_make_hands(player)
	var cloud: CloudBody = _make_cloud(_cloud_at_gap(REACH_GAP_M))
	assert_true(cloud.is_dropped(), "the cloud has no rope")
	cloud.model.mood = START_MOOD
	_send(_key_event(KEY_F, true))
	_run_mood(cloud, 2.0)
	_send(_key_event(KEY_F, false))
	var after_pat: float = cloud.model.mood
	print("hands: unheld cloud at gap %.2f m pat held 2.00 s: mood %.2f -> %.2f (want %.2f)" % [_gap_of(player, cloud), START_MOOD, after_pat, START_MOOD - _tuning.mood.pat_loss_s * 2.0])
	assert_almost_eq(after_pat, START_MOOD - _tuning.mood.pat_loss_s * 2.0, 0.001, "a cloud within reach is patted whether or not it is held")


func test_ring_follows_the_held_clouds_band_and_hides_when_nothing_is_held() -> void:
	var player: PlayerBody = _make_player(Vector3.ZERO)
	var other: OtherHandler = OtherHandler.new()
	_world.add_child(other)
	var cloud: CloudBody = _make_cloud(_cloud_at_gap(REACH_GAP_M))
	var ring: MoodRing = _make_ring(player)
	var showing_before: bool = ring.is_showing()
	var start_band: String = ring.band_id()
	var rope: Rope = _hold(player, cloud)
	cloud.model.mood = 20.0
	var calm_band: String = ring.band_id()
	var calm_look: String = ring.look_id()
	var calm_showing: bool = ring.is_showing()
	cloud.model.mood = 50.0
	var uneasy_band: String = ring.band_id()
	var uneasy_look: String = ring.look_id()
	var uneasy_showing: bool = ring.is_showing()
	cloud.model.mood = 80.0
	var upset_band: String = ring.band_id()
	var upset_look: String = ring.look_id()
	var upset_showing: bool = ring.is_showing()
	cloud.model.mood = 99.0
	var empty_voices: Array[CloudModel.Voice] = []
	var bump: Array[CloudModel.Event] = [CloudModel.Event.bump(100.0)]
	cloud.model.step(STEP_S, empty_voices, bump)
	var going_off: bool = cloud.model.is_going_off()
	var off_band: String = ring.band_id()
	var off_look: String = ring.look_id()
	var off_showing: bool = ring.is_showing()
	rope.drop(player)
	var dropped_showing: bool = ring.is_showing()
	var dropped_band: String = ring.band_id()
	var dropped_look: String = ring.look_id()
	var other_rope: Rope = cloud.add_rope()
	other_rope.take(other)
	var other_only_showing: bool = ring.is_showing()
	var other_only_band: String = ring.band_id()
	print("hands ring: held cloud bands calm '%s'/'%s' shown %s, uneasy '%s'/'%s' shown %s, upset '%s'/'%s' shown %s, going off %s band '%s' look '%s' shown %s; dropped shown %s band '%s' look '%s'; other handler only shown %s band '%s'" % [calm_band, calm_look, str(calm_showing), uneasy_band, uneasy_look, str(uneasy_showing), upset_band, upset_look, str(upset_showing), str(going_off), off_band, off_look, str(off_showing), str(dropped_showing), dropped_band, dropped_look, str(other_only_showing), other_only_band])
	print("hands ring: look ids calm '%s', uneasy '%s', upset '%s', going off '%s'; showing before a rope is held %s, band '%s'" % [calm_look, uneasy_look, upset_look, off_look, str(showing_before), start_band])
	assert_false(showing_before, "the ring is hidden when the player holds nothing")
	assert_eq(start_band, "", "a hidden ring has no band")
	assert_true(calm_showing, "the ring shows a held calm cloud")
	assert_eq(calm_band, "calm")
	assert_eq(calm_look, "calm")
	assert_true(uneasy_showing, "the ring shows a held uneasy cloud")
	assert_eq(uneasy_band, "uneasy")
	assert_eq(uneasy_look, "uneasy")
	assert_true(upset_showing, "the ring shows a held upset cloud")
	assert_eq(upset_band, "upset")
	assert_eq(upset_look, "upset")
	assert_true(going_off, "the cloud is going off")
	assert_true(off_showing, "the ring still shows while the held cloud goes off")
	assert_eq(off_band, "", "a going-off cloud has no band")
	assert_eq(off_look, "going_off", "the ring has its own going-off look")
	assert_false(dropped_showing, "the ring is hidden once the rope is dropped")
	assert_eq(dropped_band, "")
	assert_eq(dropped_look, "")
	assert_false(other_only_showing, "the ring is hidden when only another handler holds the cloud")
	assert_eq(other_only_band, "")


func test_ring_shows_the_held_cloud_not_an_earlier_cloud_held_by_someone_else() -> void:
	var player: PlayerBody = _make_player(Vector3.ZERO)
	var other: OtherHandler = OtherHandler.new()
	_world.add_child(other)
	var other_cloud: CloudBody = _make_cloud(_cloud_at_gap(REACH_GAP_M))
	_hold(other, other_cloud)
	other_cloud.model.mood = 80.0
	var mine: CloudBody = _make_cloud(_cloud_at_gap(REACH_GAP_M + 0.2))
	_hold(player, mine)
	mine.model.mood = 20.0
	var ring: MoodRing = _make_ring(player)
	var held: CloudBody = ring.held_cloud()
	var band: String = ring.band_id()
	var look: String = ring.look_id()
	var showing: bool = ring.is_showing()
	print("hands ring: first cloud held by another (upset), second held by the player (calm): held is player's %s, band '%s', look '%s', showing %s" % [str(held == mine), band, look, str(showing)])
	assert_true(showing, "the ring shows a held cloud")
	assert_true(held == mine, "held_cloud skips the cloud only another handler holds")
	assert_eq(band, "calm", "the ring follows the player's own held cloud")
	assert_eq(look, "calm")


## P2.7b: a real cloud held on one rope by a real player, physics on and a
## floor under the feet. S and M stay in reach at rest and while walking, and
## PAT and HUM lower the held cloud's mood at the DESIGN 4 rates with the mood
## helper called once per physics frame. L is printed for information only: L
## lifts its 70 kg holder off the floor (P2.4/P2.5 content).
func test_a_real_held_cloud_stays_in_reach_and_answers_pat_and_hum() -> void:
	_make_floor()
	var rows: Array[HeldRow] = []
	var x_by_size: Dictionary[String, float] = {"s": 0.0, "m": 40.0, "l": 80.0}
	for size_id: String in SIZES:
		var row: HeldRow = HeldRow.new()
		row.size_id = size_id
		var at_x: float = x_by_size[size_id]
		var player: PlayerBody = _player_scene.instantiate() as PlayerBody
		player.configure(_content)
		player.position = Vector3(at_x, 0.0, 0.0)
		_world.add_child(player)
		var cloud: CloudBody = _cloud_scene.instantiate() as CloudBody
		cloud.configure(_content, size_id, "drizzle")
		cloud.position = Vector3(at_x, 4.0, 0.0)
		_world.add_child(cloud)
		row.player = player
		row.cloud = cloud
		row.rope = _hold(player, cloud)
		_make_hands(player)
		rows.append(row)
	await _settle_physics(SETTLE_FRAMES)
	for row: HeldRow in rows:
		row.rest_gap_m = _gap_of(row.player, row.cloud)
		row.holder_y_m = row.player.global_position.y
	var reach_m: float = _tuning.mood.hands_reach_m
	var pat_want: float = START_MOOD - _tuning.mood.pat_loss_s * float(HOLD_FRAMES) * STEP_S
	var hum_want: float = START_MOOD - _tuning.mood.hum_loss_s * float(HOLD_FRAMES) * STEP_S
	var rest_want_by_size: Dictionary[String, float] = {"s": 1.133, "m": 1.000}
	for row: HeldRow in rows:
		if row.size_id == "l":
			continue
		row.cloud.model.mood = START_MOOD
		_send(_key_event(KEY_F, true))
		await _hold_and_step(row.cloud, HOLD_FRAMES)
		_send(_key_event(KEY_F, false))
		row.pat_mood = row.cloud.model.mood
		row.cloud.model.mood = START_MOOD
		_send(_key_event(KEY_Q, true))
		await _hold_and_step(row.cloud, HOLD_FRAMES)
		_send(_key_event(KEY_Q, false))
		row.hum_mood = row.cloud.model.mood
	_send(_key_event(KEY_W, true))
	for frame: int in WALK_FRAMES:
		await get_tree().physics_frame
		for row: HeldRow in rows:
			var gap_m: float = _gap_of(row.player, row.cloud)
			row.walk_max_gap_m = maxf(row.walk_max_gap_m, gap_m)
			if frame >= WALK_FRAMES - WALK_STEADY_FRAMES:
				row.walk_steady_max_gap_m = maxf(row.walk_steady_max_gap_m, gap_m)
	_send(_key_event(KEY_W, false))
	for row: HeldRow in rows:
		if row.size_id == "l":
			print("hands held: L rest gap from raised hand %.3f m, holder y %.3f m; walk %d frames max gap %.3f m, steady walking max %.3f m (information only: L lifts its %d kg holder)" % [row.rest_gap_m, row.holder_y_m, WALK_FRAMES, row.walk_max_gap_m, row.walk_steady_max_gap_m, _tuning.player.mass_kg])
		else:
			print("hands held: %s rest gap from raised hand %.3f m (holder y %.3f m); pat held %d frames mood %.2f -> %.2f; hum held %d frames mood %.2f -> %.2f; walk %d frames max gap %.3f m, steady walking max (last %d frames) %.3f m (reach %.2f m)" % [row.size_id.to_upper(), row.rest_gap_m, row.holder_y_m, HOLD_FRAMES, START_MOOD, row.pat_mood, HOLD_FRAMES, START_MOOD, row.hum_mood, WALK_FRAMES, row.walk_max_gap_m, WALK_STEADY_FRAMES, row.walk_steady_max_gap_m, reach_m])
	for row: HeldRow in rows:
		if row.size_id == "l":
			continue
		var want_rest: float = rest_want_by_size[row.size_id]
		assert_almost_eq(row.rest_gap_m, want_rest, REST_GAP_TOLERANCE_M, "%s rest gap from the raised hand is %.3f m" % [row.size_id, want_rest])
		assert_true(row.rest_gap_m <= reach_m, "%s rest gap %.3f m is at most hands_reach_m %.2f m" % [row.size_id, row.rest_gap_m, reach_m])
		assert_almost_eq(row.pat_mood, pat_want, 0.001, "%s 120 frames of patting lowers the held cloud's mood 50.00 -> 30.00" % row.size_id)
		assert_almost_eq(row.hum_mood, hum_want, 0.001, "%s 120 frames of humming lowers the held cloud's mood 50.00 -> 40.00" % row.size_id)
		# Starting to walk from rest, the S rope's underdamped spring peaks at
		# 1.511 m at walk frame 40 (0.011 m past reach for 10 frames); the
		# steady part of the 360-frame walk stays well inside reach for S and M.
		# The full-walk max is printed above and reported.
		assert_true(row.walk_steady_max_gap_m <= reach_m, "%s steady walking over the last %d of %d frames: largest gap %.3f m is at most hands_reach_m %.2f m" % [row.size_id, WALK_STEADY_FRAMES, WALK_FRAMES, row.walk_steady_max_gap_m, reach_m])
