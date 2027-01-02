class_name PerfOverlay
extends CanvasLayer
## P2.9: the performance overlay (F2). Four lines, refreshed four times a
## second: frame time in ms with frames per second beside it, the cost of the
## last GroundGrid.step in ms, awake physics bodies and draw calls.
##
## "awake bodies" counts real bodies under the whole scene tree (nodes added
## by code included): RigidBody3D nodes that are neither frozen nor sleeping,
## plus CharacterBody3D nodes whose velocity is not exactly Vector3.ZERO.
## Those are the two body types the game uses (CloudBody extends RigidBody3D,
## PlayerBody extends CharacterBody3D). The engine's own
## Performance.PHYSICS_3D_ACTIVE_OBJECTS monitor is not used: it reads
## PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS), which the Jolt server
## this project uses (3d/physics_engine in project.godot) returns as 0 even
## while a rigid body is falling.
##
## The weather stepper (src/game/weather.gd) times GroundGrid.step and reports
## it with PerfOverlay.report_ground_step_usec(microseconds); until a step has
## run the overlay prints "not running".

const REFRESH_HZ: float = 4.0
const REFRESH_PERIOD: float = 1.0 / REFRESH_HZ
const REFRESH_TOLERANCE: float = 0.0001
const SECONDS_TO_MS: float = 1e3
const USEC_PER_MS: float = 1e3
const FONT_SIZE: int = 18
const MARGIN: float = 12.0
const LAYER: int = 11
const TEXT_COLOR: Color = Color(1.0, 1.0, 1.0)
const NOT_RUNNING: String = "not running"

## Milliseconds of the last GroundGrid.step, or -1 when no step has reported
## yet. The weather stepper reports each step through report_ground_step_usec.
static var last_ground_step_ms: float = -1.0

var _lines: Array[String] = ["", "", "", ""]
var _labels: Array[Label] = []
var _elapsed: float = 0.0
var _panel: PanelContainer = null
var _root: Control = null


## A node that runs GroundGrid.step reports its cost here, in milliseconds.
## A negative or non-finite value is ignored.
static func report_ground_step_ms(milliseconds: float) -> void:
	if not is_finite(milliseconds) or milliseconds < 0.0:
		return
	last_ground_step_ms = milliseconds


## The same for a node that timed the step with Time.get_ticks_usec().
static func report_ground_step_usec(microseconds: int) -> void:
	report_ground_step_ms(float(microseconds) / USEC_PER_MS)


func _ready() -> void:
	InputActions.register()
	layer = LAYER
	_build_shell()
	visible = false


## The four lines as last refreshed.
func lines() -> Array[String]:
	var out: Array[String] = []
	for line: String in _lines:
		out.append(line)
	return out


## Refreshes the four lines now. While visible this runs four times a second.
func refresh() -> void:
	var frame_s: float = Performance.get_monitor(Performance.TIME_PROCESS)
	var frame_ms: float = frame_s * SECONDS_TO_MS
	var fps: float = 0.0
	if frame_ms > 0.0:
		fps = SECONDS_TO_MS / frame_ms
	_lines[0] = "frame %.2f ms (%.1f fps)" % [frame_ms, fps]
	if last_ground_step_ms < 0.0:
		_lines[1] = "ground step %s" % NOT_RUNNING
	else:
		_lines[1] = "ground step %.2f ms" % last_ground_step_ms
	var awake: int = 0
	if get_tree() != null:
		awake = _count_awake_bodies(get_tree().root)
	_lines[2] = "awake bodies %d" % awake
	_lines[3] = "draw calls %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	for i: int in _lines.size():
		if i < _labels.size():
			_labels[i].text = _lines[i]


## Counts the awake bodies under node: RigidBody3D nodes that are neither
## frozen nor sleeping, plus CharacterBody3D nodes whose velocity is not
## exactly Vector3.ZERO.
func _count_awake_bodies(node: Node) -> int:
	var count: int = 0
	if node is RigidBody3D:
		var rigid: RigidBody3D = node as RigidBody3D
		if not rigid.freeze and not rigid.sleeping:
			count += 1
	elif node is CharacterBody3D:
		var body: CharacterBody3D = node as CharacterBody3D
		if body.velocity != Vector3.ZERO:
			count += 1
	for child: Node in node.get_children():
		count += _count_awake_bodies(child)
	return count


func _process(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	if _elapsed >= REFRESH_PERIOD - REFRESH_TOLERANCE:
		_elapsed -= REFRESH_PERIOD
		if _elapsed < 0.0:
			_elapsed = 0.0
		refresh()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.PERF_OVERLAY):
		visible = not visible
		if visible:
			_elapsed = 0.0
			refresh()
		get_viewport().set_input_as_handled()


func _build_shell() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.name = "PerfRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.name = "PerfPanel"
	_panel.position = Vector2(MARGIN, MARGIN)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "PerfColumn"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	for i: int in 4:
		var label: Label = Label.new()
		label.name = "PerfLine%d" % i
		label.text = ""
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", TEXT_COLOR)
		column.add_child(label)
		_labels.append(label)
