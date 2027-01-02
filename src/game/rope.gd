class_name Rope
extends RefCounted
## One rope from a cloud to one or more handlers, or to a fixed mooring point
## (ARCHITECTURE 5). Each rope is its own spring, shared among its handlers;
## the cloud receives the sum of its ropes' forces and each handler receives
## the equal and opposite pull (-along * tension) through apply_pull.
##
## A handler is anything in the tree at Node3D with a hand at
## global_position + Vector3.UP * hand_height_m and a method
## apply_pull(force_n: Vector3). The rope does not know what a player is.
## A handler may also have set_holding_size(rope_key: int, size_id: String):
## it is told the cloud's size id under this rope's instance id when it takes
## the rope or receives it, and an empty size id when it lets go.
## A handler that has been freed is let go on the next physics tick without
## being touched. A handler that has left the tree is let go on the next
## physics tick as well: its pull is zeroed and its holding size forgotten
## before it is dropped from the rope. A handler must be inside the tree to
## take the rope.

## One handler on this rope and the hand position seen on the last tick, used
## to measure the handler's velocity without knowing its type. The handler is
## kept untyped so a freed one can be tested with is_instance_valid before any
## typed access.
class Anchor:
	extends RefCounted
	var handler: Variant = null
	var last_hand: Vector3 = Vector3.ZERO
	var has_last: bool = false

## Total tension of this rope on the last physics tick, in newtons.
var tension_n: float = 0.0

var _spring_n_per_m: float = 0.0
var _damping_ns_per_m: float = 0.0
var _rest_m: float = 0.0
var _hand_height_m: float = 0.0
var _max_hand_mps: float = 0.0
var _anchors: Array[Anchor] = []
var _moored: bool = false
var _moor_point: Vector3 = Vector3.ZERO
var _size_id: String = ""


func _init(size_def: TuningDef.CloudSize, rope_def: TuningDef.RopeTuning) -> void:
	assert(size_def != null, "a rope needs a cloud size")
	assert(rope_def != null, "a rope needs the rope tuning")
	if size_def != null:
		_spring_n_per_m = size_def.spring_n_per_m
		_damping_ns_per_m = size_def.damping_ns_per_m
		_size_id = size_def.id
	if rope_def != null:
		_rest_m = rope_def.rest_m
		_hand_height_m = rope_def.hand_height_m
		_max_hand_mps = rope_def.max_hand_mps


## Ties handler to this rope. The handler must be inside the tree. Taking a
## handler on a moored rope turns it into a handler rope. Taking one already
## here does nothing.
func take(handler: Node3D) -> void:
	assert(handler != null, "a rope needs a handler")
	if handler == null:
		return
	assert(handler.has_method("apply_pull"), "a rope handler needs apply_pull(force_n: Vector3)")
	assert(handler.is_inside_tree(), "a rope handler must be inside the tree")
	_prune()
	if has_handler(handler):
		return
	_moored = false
	var anchor: Anchor = Anchor.new()
	anchor.handler = handler
	_anchors.append(anchor)
	_tell_holding_size(handler, _size_id)


## Moves the rope from handler from to handler to. The old handler's pull is
## zero and its holding size forgotten at once; the new one is told the size
## and feels the rope from the next tick. If to is already on this rope, from
## is simply let go. A freed handler is let go without being touched.
func hand_over(from: Variant, to: Variant) -> void:
	_prune()
	if not is_instance_valid(from) or not is_instance_valid(to):
		return
	if from == to:
		return
	var from_node: Node3D = from as Node3D
	var to_node: Node3D = to as Node3D
	if from_node == null or to_node == null:
		return
	assert(to_node.has_method("apply_pull"), "a rope handler needs apply_pull(force_n: Vector3)")
	var index: int = _anchor_index(from_node)
	if index < 0:
		return
	_release(from_node)
	if has_handler(to_node):
		_anchors.remove_at(index)
		return
	var anchor: Anchor = _anchors[index]
	anchor.handler = to_node
	anchor.has_last = false
	anchor.last_hand = Vector3.ZERO
	_tell_holding_size(to_node, _size_id)


## Ties this rope to a fixed point in the world instead of its handlers. Every
## handler that was on the rope has its pull cleared and its holding size
## forgotten at once; a freed handler is skipped.
func moor(point: Vector3) -> void:
	_prune()
	for anchor: Anchor in _anchors:
		var handler: Node3D = anchor.handler as Node3D
		if handler != null:
			_release(handler)
	_anchors.clear()
	_moored = true
	_moor_point = point


## Lets go of every handler on this rope at once (P2.8a fix): each handler's
## pull is zeroed and its holding size forgotten, the anchor list is emptied
## and the rope is inactive, so a cloud with no other active rope is dropped.
## A moored rope stays moored. A freed handler is removed without being
## touched; a handler that has left the tree is let go like _prune() does.
func release_all() -> void:
	_prune()
	for anchor: Anchor in _anchors:
		var handler: Node3D = anchor.handler as Node3D
		if handler != null:
			_release(handler)
	_anchors.clear()


## Lets go of handler. Its pull is zero and its holding size forgotten at
## once. Dropping the last handler leaves the rope empty, so a cloud with no
## active rope is dropped. A handler that is already freed is a safe no-op
## that removes the stale entry.
func drop(handler: Variant) -> void:
	_prune()
	if not is_instance_valid(handler):
		return
	var handler_node: Node3D = handler as Node3D
	if handler_node == null:
		return
	var index: int = _anchor_index(handler_node)
	if index < 0:
		return
	_anchors.remove_at(index)
	_release(handler_node)


func is_moored() -> bool:
	return _moored


## Whether this rope holds the cloud at all: moored or with a live handler.
func is_active() -> bool:
	return _moored or handler_count() > 0


## How many live handlers are on this rope. A freed handler is not counted; a
## handler that has left the tree is counted until the next tick lets it go.
func handler_count() -> int:
	var count: int = 0
	for anchor: Anchor in _anchors:
		if is_instance_valid(anchor.handler):
			count += 1
	return count


func has_handler(handler: Variant) -> bool:
	return _anchor_index(handler) >= 0


## One physics tick of spring forces. Returns the force this rope puts on the
## cloud and calls apply_pull on each handler with the equal and opposite
## pull. cloud_position and cloud_velocity are the cloud's state this tick;
## delta is the physics step, used to measure each handler's hand velocity,
## which is capped at max_hand_mps so a position jump (a respawn or a network
## correction) cannot spike the damping term. Each anchor farther than rest_m
## pulls with max(0, K * (dist - rest) - C * closing) / handlers, where closing
## is the cloud's velocity relative to the anchor along the rope, the same sign
## convention as the spike. The cloud gets along * tension; a handler gets
## -along * tension. Freed handlers and handlers that have left the tree are
## let go here, before any access.
func force_on_cloud(cloud_position: Vector3, cloud_velocity: Vector3, delta: float) -> Vector3:
	tension_n = 0.0
	_prune()
	var force: Vector3 = Vector3.ZERO
	if _moored:
		var to_moor: Vector3 = _moor_point - cloud_position
		var moor_dist: float = to_moor.length()
		if moor_dist > _rest_m:
			var moor_along: Vector3 = to_moor / moor_dist
			var moor_closing: float = cloud_velocity.dot(moor_along)
			var moor_tension: float = maxf(0.0, _spring_n_per_m * (moor_dist - _rest_m) - _damping_ns_per_m * moor_closing)
			force += moor_along * moor_tension
			tension_n += moor_tension
	if not _anchors.is_empty():
		var share: float = 1.0 / float(_anchors.size())
		for anchor: Anchor in _anchors:
			var handler: Node3D = anchor.handler as Node3D
			if handler == null:
				continue
			var hand: Vector3 = handler.global_position + Vector3.UP * _hand_height_m
			var hand_velocity: Vector3 = Vector3.ZERO
			if anchor.has_last and delta > 0.0:
				hand_velocity = (hand - anchor.last_hand) / delta
				if hand_velocity.length() > _max_hand_mps:
					hand_velocity = hand_velocity.normalized() * _max_hand_mps
			anchor.last_hand = hand
			anchor.has_last = true
			var to_hand: Vector3 = hand - cloud_position
			var dist: float = to_hand.length()
			var pull: Vector3 = Vector3.ZERO
			if dist > _rest_m:
				var along: Vector3 = to_hand / dist
				var closing: float = (cloud_velocity - hand_velocity).dot(along)
				var tension: float = maxf(0.0, (_spring_n_per_m * (dist - _rest_m) - _damping_ns_per_m * closing) * share)
				force += along * tension
				pull = -along * tension
				tension_n += tension
			handler.call("apply_pull", pull)
	return force


func _release(handler: Node3D) -> void:
	handler.call("apply_pull", Vector3.ZERO)
	_tell_holding_size(handler, "")


func _tell_holding_size(handler: Node3D, size_id: String) -> void:
	if handler.has_method("set_holding_size"):
		handler.call("set_holding_size", get_instance_id(), size_id)


## Drops anchors whose handler is gone or has left the tree. A freed handler is
## dropped without being touched; a handler that has left the tree has its pull
## cleared and its holding size forgotten before it is dropped.
func _prune() -> void:
	var index: int = _anchors.size() - 1
	while index >= 0:
		var anchor: Anchor = _anchors[index]
		if not is_instance_valid(anchor.handler):
			_anchors.remove_at(index)
		else:
			var handler: Node3D = anchor.handler as Node3D
			if handler == null or not handler.is_inside_tree():
				if handler != null:
					_release(handler)
				_anchors.remove_at(index)
		index -= 1


func _anchor_index(handler: Variant) -> int:
	if not is_instance_valid(handler):
		return -1
	for index: int in _anchors.size():
		if is_instance_valid(_anchors[index].handler) and _anchors[index].handler == handler:
			return index
	return -1
