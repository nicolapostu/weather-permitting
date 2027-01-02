class_name Hands
extends Node3D
## P2.7b: hands (DESIGN 4 and 5). A mood source in group mood_sources: the
## stepper calls mood_inputs(cloud, voices, events) once per cloud per physics
## tick before cloud.model.step(). Patting (PAT held) and humming (HUM held)
## add only a CloudModel.Event.pat() or hum() event, never a voice, and work on
## any cloud within reach of the player's hand, held or not.
##
## Reach: the hand point is the player's position plus rope.hand_height_m and
## umbrella.length_m up, the same point the closed umbrella hooks from (2.2 m
## above the feet); the gap is the distance from there to the cloud's centre
## minus the cloud diameter's half (cloud.size_def.radius_m). At most
## mood.hands_reach_m plus PlayerBody.REACH_EPSILON_M is in reach, and with no
## umbrella tuning nothing is in reach.

## The player whose hand reaches. Null adds nothing.
var player: PlayerBody = null

var _tuning: TuningDef = null


## Uses the content this node reads its tuning from.
func configure(content: Content) -> void:
	if content != null:
		_tuning = content.tuning


func _ready() -> void:
	add_to_group(&"mood_sources")
	InputActions.register()
	if _tuning == null:
		var loaded: ContentLoadResult = ContentLoader.load_all()
		if not loaded.is_ok():
			Log.error("hands", "content failed to load: %s" % str(loaded.messages()))
			return
		_tuning = loaded.content.tuning


## The mood source protocol: for a cloud within reach, appends one pat event
## while PAT is held and one hum event while HUM is held. Appends no voices.
## A player whose controls are locked adds nothing.
func mood_inputs(cloud: CloudBody, out_voices: Array[CloudModel.Voice], out_events: Array[CloudModel.Event]) -> void:
	if out_voices == null or out_events == null:
		return
	if cloud == null:
		return
	if not _within_reach(cloud):
		return
	# P2.8a: the scene locks the player's controls while a menu is open (the
	# settings panel, the brew menu, the results). A locked player's hands add
	# nothing, like a cloud out of reach.
	if player.are_controls_locked():
		return
	if Input.is_action_pressed(InputActions.PAT):
		out_events.append(CloudModel.Event.pat())
	if Input.is_action_pressed(InputActions.HUM):
		out_events.append(CloudModel.Event.hum())


## Where the raised hand is: the player's feet plus rope.hand_height_m and the
## closed umbrella's length up, the same point the umbrella hooks from.
func hand_position() -> Vector3:
	if player == null or _tuning == null or _tuning.rope == null or _tuning.umbrella == null:
		return Vector3.ZERO
	return player.global_position + Vector3.UP * (_tuning.rope.hand_height_m + _tuning.umbrella.length_m)


## True when cloud's gap from the raised hand is at most mood.hands_reach_m,
## with PlayerBody.REACH_EPSILON_M of slack. With no umbrella tuning nothing is
## in reach.
func _within_reach(cloud: CloudBody) -> bool:
	if player == null or cloud == null:
		return false
	if _tuning == null or _tuning.rope == null or _tuning.umbrella == null or _tuning.mood == null:
		return false
	if cloud.size_def == null:
		return false
	var hand: Vector3 = hand_position()
	var gap_m: float = hand.distance_to(cloud.global_position) - cloud.size_def.radius_m
	return gap_m <= _tuning.mood.hands_reach_m + PlayerBody.REACH_EPSILON_M
