class_name PlayerCamera
extends Camera3D
## P2.3: third-person camera. Follows the body, orbits with mouse motion or the
## right stick, and when a held cloud is set it aims between the body and the
## cloud and pulls back until both fit inside the frame. The numbers here are
## framing, not gameplay.

## Height above the body origin of the point kept in frame.
const BODY_FOCUS_HEIGHT: float = 1.0
const BASE_DISTANCE: float = 5.0
const MIN_DISTANCE: float = 3.0
const MAX_DISTANCE: float = 32.0
## Camera elevation above the aim point, in radians.
const PITCH_MIN: float = -0.2
const PITCH_MAX: float = 1.2
const PITCH_START: float = 0.32
## Share of the narrower half field of view the framing may use, so a point
## stays a visible band inside the frame edge.
const FRAME_FILL: float = 0.72
const MOUSE_SENSITIVITY: float = 0.003
## Radians per second at full right-stick deflection.
const STICK_YAW_RATE: float = 2.5
const STICK_PITCH_RATE: float = 1.5

@export var target_path: NodePath = NodePath("..")
var target: PlayerBody = null
var held_cloud: Node3D = null
var yaw: float = 0.0
var pitch: float = PITCH_START


func _ready() -> void:
	InputActions.register()
	# Run after the body has moved this physics tick.
	process_physics_priority = 10
	if target == null and not target_path.is_empty():
		var node: Node = get_node_or_null(target_path)
		if node is PlayerBody:
			target = node
	_update_pose()


func set_target(body: PlayerBody) -> void:
	target = body
	_update_pose()


## The cloud to keep in frame; null clears it.
func set_held_cloud(node: Node3D) -> void:
	held_cloud = node
	_update_pose()


## Turns the camera around the body. Positive yaw delta swings the camera
## toward +X; positive pitch delta raises it.
func orbit(yaw_delta: float, pitch_delta: float) -> void:
	yaw = wrapf(yaw + yaw_delta, -PI, PI)
	pitch = clampf(pitch + pitch_delta, PITCH_MIN, PITCH_MAX)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		orbit(-motion.relative.x * MOUSE_SENSITIVITY, motion.relative.y * MOUSE_SENSITIVITY)


func _physics_process(delta: float) -> void:
	var look: Vector2 = Input.get_vector(
		InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT,
		InputActions.CAMERA_UP, InputActions.CAMERA_DOWN)
	if look.length_squared() > 0.0:
		orbit(-look.x * STICK_YAW_RATE * delta, look.y * STICK_PITCH_RATE * delta)
	if target != null:
		target.set_view_yaw(yaw)
	_update_pose()


func _update_pose() -> void:
	if target == null or not is_inside_tree():
		return
	var body_point: Vector3 = target.global_position + Vector3.UP * BODY_FOCUS_HEIGHT
	var aim: Vector3 = body_point
	var radius: float = 0.0
	if held_cloud != null and is_instance_valid(held_cloud) and held_cloud.is_inside_tree():
		var cloud_point: Vector3 = held_cloud.global_position
		aim = (body_point + cloud_point) * 0.5
		radius = body_point.distance_to(aim)
	var distance: float = BASE_DISTANCE
	if radius > 0.0:
		distance = maxf(BASE_DISTANCE, radius / (sin(_min_half_fov()) * FRAME_FILL))
	distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)
	var offset: Vector3 = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	global_position = aim + offset
	look_at(aim, Vector3.UP)


## The narrower of the vertical and horizontal half fields of view, in radians.
func _min_half_fov() -> float:
	var half_vertical: float = deg_to_rad(fov) * 0.5
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return half_vertical
	var size: Vector2 = viewport.get_visible_rect().size
	if size.y <= 0.0:
		return half_vertical
	var half_horizontal: float = atan(tan(half_vertical) * size.x / size.y)
	return minf(half_vertical, half_horizontal)
