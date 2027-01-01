class_name CloudBody
extends RigidBody3D
## One cloud's body: a Jolt RigidBody3D around a CloudModel, with gravity off,
## rotation locked and sleep off (ARCHITECTURE 5). Every physics tick the host
## applies lift, air drag and the forces of its ropes. The numbers come from
## content/tuning.json through Content.
##
## Lift follows ARCHITECTURE 5 below the ceiling, but not above it. The
## pseudocode clamps (7 - height_above_ground) to [0, 1]; with gravity off that
## leaves a dropped cloud with no downward force above the ceiling, so it
## overshoots to 12-14 m and never comes back. Here only the top is clamped:
## min(1, dropped_rise_m - height_above_ground) is the same linear lift below
## the ceiling and pulls down above it, so a dropped cloud settles at
## dropped_rise_m. The spike never rises above the ceiling, so its table is
## unchanged.

## The group every cloud joins, so a closed umbrella can find the nearest one.
const GROUP: StringName = &"clouds"

## The sim side of this cloud: size, element, volume and mood (DESIGN 4).
var model: CloudModel = null
## The size tuning this body was configured with.
var size_def: TuningDef.CloudSize = null
## The rope tuning this body and its ropes read.
var rope_def: TuningDef.RopeTuning = null
## Wind velocity in m/s, set by the world or a test. It enters the drag term.
var wind: Vector3 = Vector3.ZERO
## Height of the ground below the cloud, in metres. Lift is measured above it.
var ground_y: float = 0.0
## Every rope tied to this cloud, in the order they were added.
var ropes: Array[Rope] = []


## Wraps a CloudModel for size_id and element_id and takes the forces for that
## size and the rope constants from content. Safe before or after the body is
## in the tree.
func configure(content: Content, size_id: String, element_id: String) -> void:
	assert(content != null, "a cloud needs content")
	if content == null:
		return
	size_def = content.tuning.cloud_size(size_id)
	rope_def = content.tuning.rope
	assert(size_def != null, "unknown cloud size '%s'" % size_id)
	assert(rope_def != null, "tuning.json has no rope section")
	if size_def == null or rope_def == null:
		return
	model = CloudModel.new(content, size_id, element_id)
	gravity_scale = 0.0
	lock_rotation = true
	can_sleep = false
	mass = size_def.mass_kg
	_set_size_visuals(size_def.radius_m)


## Adds a rope from this cloud and returns it, so a cloud may carry a second
## rope. The rope starts with no handlers and no mooring.
func add_rope() -> Rope:
	assert(size_def != null and rope_def != null, "configure the cloud before adding a rope")
	var rope: Rope = Rope.new(size_def, rope_def)
	ropes.append(rope)
	return rope


## True when no rope is attached to a handler or to a mooring point. A dropped
## cloud rises to dropped_rise_m and drifts with the wind.
func is_dropped() -> bool:
	for rope: Rope in ropes:
		if rope.is_active():
			return false
	return true


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	physics_step(delta)


## One physics tick of forces: lift, air drag and every rope (ARCHITECTURE 5).
## Kept callable so a test can drive the forces a fixed step at a time.
func physics_step(delta: float) -> void:
	if model == null or size_def == null or rope_def == null:
		return
	# Lift fades linearly with height and is zero at dropped_rise_m; above it
	# the same term pushes down (see the class comment for why this differs
	# from the ARCHITECTURE 5 clamp).
	var height_above_ground: float = global_position.y - ground_y
	var lift_scale: float = minf(1.0, rope_def.dropped_rise_m - height_above_ground)
	var force: Vector3 = Vector3.UP * size_def.lift_n * lift_scale
	force -= (linear_velocity - wind) * size_def.drag_ns_per_m
	for rope: Rope in ropes:
		force += rope.force_on_cloud(global_position, linear_velocity, delta)
	apply_central_force(force)


func _set_size_visuals(radius_m: float) -> void:
	var collision: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null:
		var shape: SphereShape3D = collision.shape as SphereShape3D
		if shape != null:
			var sphere: SphereShape3D = shape.duplicate() as SphereShape3D
			sphere.radius = radius_m
			collision.shape = sphere
	var mesh_node: MeshInstance3D = get_node_or_null("Mesh") as MeshInstance3D
	if mesh_node != null:
		var mesh: SphereMesh = mesh_node.mesh as SphereMesh
		if mesh != null:
			var sphere_mesh: SphereMesh = mesh.duplicate() as SphereMesh
			sphere_mesh.radius = radius_m
			sphere_mesh.height = radius_m * 2.0
			mesh_node.mesh = sphere_mesh
