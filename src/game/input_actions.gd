class_name InputActions
extends RefCounted
## Every input action the player uses, registered in one place for keyboard and
## controller. Movement and camera code reads actions, never device keys.
## Mouse motion orbits the camera as an InputEventMouseMotion, which is not an
## action InputMap can hold.

const MOVE_FORWARD: StringName = &"move_forward"
const MOVE_BACK: StringName = &"move_back"
const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const RUN: StringName = &"run"
const CAMERA_LEFT: StringName = &"camera_left"
const CAMERA_RIGHT: StringName = &"camera_right"
const CAMERA_UP: StringName = &"camera_up"
const CAMERA_DOWN: StringName = &"camera_down"
## Holds the umbrella open while pressed, or flips it when Umbrella.toggle is on.
const UMBRELLA: StringName = &"umbrella"
## Hooks a rope on the nearest cloud in reach.
const HOOK: StringName = &"hook"
## Jumps while on the floor.
const JUMP: StringName = &"jump"
const FAKE_LOUDNESS: StringName = &"fake_loudness"
const FAKE_LOUDNESS_DOWN: StringName = &"fake_loudness_down"
const FAKE_LOUDNESS_UP: StringName = &"fake_loudness_up"
const PAT: StringName = &"pat"
const HUM: StringName = &"hum"
const SETTINGS: StringName = &"settings"
## P2.8a: the loop actions. MOOR ties the held ropes to the nearest bollard in
## reach, DROP lets them go, BREW opens or closes the brew menu, and CONFIRM
## readies up at the gate, brews in the menu and goes again on the results.
## CONFIRM shares JOY_BUTTON_A with JUMP on purpose; it acts only at the gate,
## in the brew menu and on the results.
const MOOR: StringName = &"moor"
const DROP: StringName = &"drop"
const BREW: StringName = &"brew"
const CONFIRM: StringName = &"confirm"
## P2.9: the developer tools. TUNING_PANEL opens the tuning panel (F1) and
## PERF_OVERLAY the performance overlay (F2).
const TUNING_PANEL: StringName = &"tuning_panel"
const PERF_OVERLAY: StringName = &"perf_overlay"

## Every action this class registers, for clearing input and for tests.
const ALL: Array[StringName] = [
	MOVE_FORWARD, MOVE_BACK, MOVE_LEFT, MOVE_RIGHT, RUN,
	CAMERA_LEFT, CAMERA_RIGHT, CAMERA_UP, CAMERA_DOWN,
	UMBRELLA, HOOK, JUMP,
	FAKE_LOUDNESS, FAKE_LOUDNESS_DOWN, FAKE_LOUDNESS_UP,
	PAT, HUM, SETTINGS,
	MOOR, DROP, BREW, CONFIRM,
	TUNING_PANEL, PERF_OVERLAY,
]

const DEADZONE: float = 0.2


## Adds the actions to InputMap once. An action already in InputMap is left
## alone, so a remapped project map wins.
static func register() -> void:
	var forward: Array[InputEvent] = [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)]
	var back: Array[InputEvent] = [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)]
	var left: Array[InputEvent] = [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)]
	var right: Array[InputEvent] = [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)]
	var run: Array[InputEvent] = [_key(KEY_SHIFT), _button(JOY_BUTTON_RIGHT_SHOULDER)]
	var camera_left: Array[InputEvent] = [_axis(JOY_AXIS_RIGHT_X, -1.0)]
	var camera_right: Array[InputEvent] = [_axis(JOY_AXIS_RIGHT_X, 1.0)]
	var camera_up: Array[InputEvent] = [_axis(JOY_AXIS_RIGHT_Y, -1.0)]
	var camera_down: Array[InputEvent] = [_axis(JOY_AXIS_RIGHT_Y, 1.0)]
	var umbrella: Array[InputEvent] = [_mouse_button(MOUSE_BUTTON_RIGHT), _button(JOY_BUTTON_LEFT_SHOULDER)]
	var hook: Array[InputEvent] = [_key(KEY_E), _mouse_button(MOUSE_BUTTON_LEFT), _button(JOY_BUTTON_X)]
	var jump: Array[InputEvent] = [_key(KEY_SPACE), _button(JOY_BUTTON_A)]
	var fake_loudness: Array[InputEvent] = [_key(KEY_F3)]
	var fake_loudness_down: Array[InputEvent] = [_key(KEY_BRACKETLEFT)]
	var fake_loudness_up: Array[InputEvent] = [_key(KEY_BRACKETRIGHT)]
	var pat: Array[InputEvent] = [_key(KEY_F), _button(JOY_BUTTON_Y)]
	var hum: Array[InputEvent] = [_key(KEY_Q), _button(JOY_BUTTON_B)]
	var settings: Array[InputEvent] = [_key(KEY_ESCAPE), _button(JOY_BUTTON_START)]
	var moor: Array[InputEvent] = [_key(KEY_R), _button(JOY_BUTTON_RIGHT_STICK)]
	var drop: Array[InputEvent] = [_key(KEY_G), _button(JOY_BUTTON_DPAD_DOWN)]
	var brew: Array[InputEvent] = [_key(KEY_B), _button(JOY_BUTTON_DPAD_UP)]
	var confirm: Array[InputEvent] = [_key(KEY_ENTER), _key(KEY_KP_ENTER), _button(JOY_BUTTON_A)]
	var tuning_panel: Array[InputEvent] = [_key(KEY_F1), _button(JOY_BUTTON_BACK)]
	var perf_overlay: Array[InputEvent] = [_key(KEY_F2), _button(JOY_BUTTON_LEFT_STICK)]
	_add(MOVE_FORWARD, forward)
	_add(MOVE_BACK, back)
	_add(MOVE_LEFT, left)
	_add(MOVE_RIGHT, right)
	_add(RUN, run)
	_add(CAMERA_LEFT, camera_left)
	_add(CAMERA_RIGHT, camera_right)
	_add(CAMERA_UP, camera_up)
	_add(CAMERA_DOWN, camera_down)
	_add(UMBRELLA, umbrella)
	_add(HOOK, hook)
	_add(JUMP, jump)
	_add(FAKE_LOUDNESS, fake_loudness)
	_add(FAKE_LOUDNESS_DOWN, fake_loudness_down)
	_add(FAKE_LOUDNESS_UP, fake_loudness_up)
	_add(PAT, pat)
	_add(HUM, hum)
	_add(SETTINGS, settings)
	_add(MOOR, moor)
	_add(DROP, drop)
	_add(BREW, brew)
	_add(CONFIRM, confirm)
	_add(TUNING_PANEL, tuning_panel)
	_add(PERF_OVERLAY, perf_overlay)


static func _add(action: StringName, events: Array[InputEvent]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, DEADZONE)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


static func _key(physical_keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	return event


static func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


static func _button(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	return event


static func _mouse_button(button: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	return event
