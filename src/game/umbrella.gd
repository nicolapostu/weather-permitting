class_name Umbrella
extends Node3D
## P2.5: the umbrella (DESIGN 5). Everyone always carries one: a greybox shaft
## and a canopy that shows only while open, held at the rope hand height on
## the body's right side. The umbrella action holds it open while pressed;
## with toggle on, a press flips it instead. is_open is the truth the rest of
## the game reads: the fall cap, rain and hooking all consult it. Length, fall
## cap and hook reach come from content/tuning.json.

## Sideways offset from the body's centre line to the hand, in metres. Visual
## only: the hook point is straight above the body.
const HAND_SIDE_M: float = 0.35
## Greybox sizes, in metres. Visual only.
const SHAFT_RADIUS_M: float = 0.02
const CANOPY_RADIUS_M: float = 0.55
const CANOPY_HEIGHT_M: float = 0.15
## Runs before the player body (priority 0), so the tick in which the umbrella
## opens already feels the fall cap in PlayerBody._physics_process.
const PHYSICS_PRIORITY: int = -10

## True while the umbrella is open. Read by PlayerBody and the tests.
var is_open: bool = false
## With toggle on, a press of the umbrella action flips is_open; with it off
## the action holds the umbrella open for as long as it is pressed.
var toggle: bool = false
var tuning: TuningDef = null

var _was_pressed: bool = false
## P2.8a: while the body's controls are locked the umbrella action is ignored
## and is_open keeps its state.
var _controls_locked: bool = false
var _shaft: MeshInstance3D = null
var _canopy: MeshInstance3D = null


func _ready() -> void:
	InputActions.register()
	process_physics_priority = PHYSICS_PRIORITY
	if tuning == null:
		var loaded: ContentLoadResult = ContentLoader.load_all()
		if loaded.is_ok():
			tuning = loaded.content.tuning
		else:
			Log.error("umbrella", "content failed to load: %s" % str(loaded.messages()))
	_build_greybox()


## Takes the tuning the body uses. Safe before or after the node is in the
## tree.
func configure(tuning_def: TuningDef) -> void:
	tuning = tuning_def
	_build_greybox()


## True while the umbrella keeps rain off: the same as is_open.
func keeps_off() -> bool:
	return is_open


## Locks or unlocks the umbrella action (P2.8a ruling 4). While locked,
## is_open keeps its state: the canopy neither opens, closes nor toggles.
func set_controls_locked(locked: bool) -> void:
	_controls_locked = locked


func _physics_process(_delta: float) -> void:
	var pressed: bool = Input.is_action_pressed(InputActions.UMBRELLA)
	if not _controls_locked:
		if toggle:
			if pressed and not _was_pressed:
				is_open = not is_open
		else:
			is_open = pressed
	_was_pressed = pressed
	_update_canopy()


## Lays the greybox out from the tuning: the node sits at the hand on the
## body's right, the shaft runs umbrella.length_m upward from it and the
## canopy sits at the top of the shaft.
func _build_greybox() -> void:
	if tuning == null or tuning.umbrella == null or tuning.rope == null:
		return
	var length_m: float = tuning.umbrella.length_m
	position = Vector3(HAND_SIDE_M, tuning.rope.hand_height_m, 0.0)
	if _shaft == null:
		_shaft = MeshInstance3D.new()
		_shaft.name = "Shaft"
		add_child(_shaft)
	if _canopy == null:
		_canopy = MeshInstance3D.new()
		_canopy.name = "Canopy"
		add_child(_canopy)
	var shaft_mesh: CylinderMesh = CylinderMesh.new()
	shaft_mesh.bottom_radius = SHAFT_RADIUS_M
	shaft_mesh.top_radius = SHAFT_RADIUS_M
	shaft_mesh.height = length_m
	_shaft.mesh = shaft_mesh
	_shaft.position = Vector3(0.0, length_m * 0.5, 0.0)
	var canopy_mesh: CylinderMesh = CylinderMesh.new()
	canopy_mesh.bottom_radius = CANOPY_RADIUS_M
	canopy_mesh.top_radius = 0.0
	canopy_mesh.height = CANOPY_HEIGHT_M
	_canopy.mesh = canopy_mesh
	_canopy.position = Vector3(0.0, length_m - CANOPY_HEIGHT_M * 0.5, 0.0)
	_update_canopy()


## The canopy shows only while the umbrella is open.
func _update_canopy() -> void:
	if _canopy != null:
		_canopy.visible = is_open
