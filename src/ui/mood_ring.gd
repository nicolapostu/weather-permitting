class_name MoodRing
extends Control
## P2.7b: the ring on the HUD for the cloud the player is holding (DESIGN 4
## and 13). It shows the held cloud's mood band by shape and motion, so it is
## readable in greyscale: calm is a thin steady ring, uneasy a dashed ring,
## upset a thick notched ring that shakes, and going off a broken ring that
## flashes. There is no text in it.
##
## The held cloud is the first cloud in group clouds (tree order) with a rope
## that has this player as a handler. Hidden when there is none.

const DIAMETER_PX: float = 96.0
const MARGIN_PX: float = 24.0
const RING_RADIUS_PX: float = 36.0
const CALM_WIDTH_PX: float = 3.0
const UNEASY_WIDTH_PX: float = 5.0
const UPSET_WIDTH_PX: float = 10.0
const GOING_OFF_WIDTH_PX: float = 7.0
const DASH_COUNT: int = 12
const NOTCH_COUNT: int = 4
const SHAKE_PX: float = 3.0
const SHAKE_HZ: float = 9.0
const FLASH_HZ: float = 4.0
const LOOK_CALM: String = "calm"
const LOOK_UNEASY: String = "uneasy"
const LOOK_UPSET: String = "upset"
const LOOK_GOING_OFF: String = "going_off"

## The player whose held cloud is shown. Null hides the ring.
var player: PlayerBody = null

var _content: Content = null
var _time: float = 0.0


## Uses the content this control reads its mood bands from.
func configure(content: Content) -> void:
	_content = content


func _ready() -> void:
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_right = 0.0
	anchor_bottom = 1.0
	offset_left = MARGIN_PX
	offset_right = MARGIN_PX + DIAMETER_PX
	offset_top = -MARGIN_PX - DIAMETER_PX
	offset_bottom = -MARGIN_PX
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = is_showing()


func _process(delta: float) -> void:
	_time += delta
	var showing: bool = is_showing()
	visible = showing
	if showing:
		queue_redraw()


## The first cloud in group clouds (tree order) with a rope that has the
## player as a handler, or null when the player holds nothing.
func held_cloud() -> CloudBody:
	if player == null or not is_instance_valid(player) or not is_inside_tree():
		return null
	var nodes: Array[Node] = get_tree().get_nodes_in_group(&"clouds")
	for node: Node in nodes:
		var cloud: CloudBody = node as CloudBody
		if cloud == null or cloud.is_queued_for_deletion():
			continue
		for rope: Rope in cloud.ropes:
			if rope != null and rope.has_handler(player):
				return cloud
	return null


## True while the player holds a cloud and the ring is on the HUD.
func is_showing() -> bool:
	return held_cloud() != null


## The held cloud's mood band id, or "" while hidden or while the cloud is
## going off (model.band() is null then).
func band_id() -> String:
	var cloud: CloudBody = held_cloud()
	if cloud == null or cloud.model == null:
		return ""
	var band: MoodBandDef = cloud.model.band()
	if band == null:
		return ""
	return band.id


## Which of the four drawn looks is showing: "calm", "uneasy", "upset",
## "going_off", or "" while hidden. The going-off look is its own look because
## a going-off cloud has no band.
func look_id() -> String:
	var cloud: CloudBody = held_cloud()
	if cloud == null or cloud.model == null:
		return ""
	var band: MoodBandDef = cloud.model.band()
	if band == null:
		return LOOK_GOING_OFF
	match band.id:
		LOOK_CALM, LOOK_UNEASY, LOOK_UPSET:
			return band.id
		_:
			return LOOK_CALM


func _draw() -> void:
	if _content == null:
		return
	var look: String = look_id()
	if look == "":
		return
	var center: Vector2 = size * 0.5
	if center == Vector2.ZERO:
		center = Vector2(DIAMETER_PX, DIAMETER_PX) * 0.5
	match look:
		LOOK_CALM:
			draw_arc(center, RING_RADIUS_PX, 0.0, TAU, 48, Color(1.0, 1.0, 1.0), CALM_WIDTH_PX, true)
		LOOK_UNEASY:
			_draw_dashed(center, Color(0.85, 0.85, 0.85))
		LOOK_UPSET:
			_draw_notched(center, Color(0.55, 0.2, 0.15))
		LOOK_GOING_OFF:
			_draw_broken(center, Color(1.0, 0.35, 0.2))


func _draw_dashed(center: Vector2, color: Color) -> void:
	var step: float = TAU / float(DASH_COUNT)
	for index: int in DASH_COUNT:
		var start: float = step * float(index)
		draw_arc(center, RING_RADIUS_PX, start, start + step * 0.55, 8, color, UNEASY_WIDTH_PX, true)


func _draw_notched(center: Vector2, color: Color) -> void:
	var shake: Vector2 = Vector2(sin(_time * TAU * SHAKE_HZ), cos(_time * TAU * SHAKE_HZ)) * SHAKE_PX
	var step: float = TAU / float(NOTCH_COUNT)
	for index: int in NOTCH_COUNT:
		var start: float = step * float(index) + step * 0.12
		draw_arc(center + shake, RING_RADIUS_PX, start, start + step * 0.76, 16, color, UPSET_WIDTH_PX, true)


func _draw_broken(center: Vector2, color: Color) -> void:
	var lit: bool = fmod(_time * FLASH_HZ, 1.0) < 0.5
	var shown: Color = color if lit else Color(color.r, color.g, color.b, 0.25)
	var arcs: Array[Vector2] = [
		Vector2(0.05, 0.28),
		Vector2(0.35, 0.58),
		Vector2(0.65, 0.92),
	]
	for span: Vector2 in arcs:
		draw_arc(center, RING_RADIUS_PX, TAU * span.x, TAU * span.y, 12, shown, GOING_OFF_WIDTH_PX, true)
