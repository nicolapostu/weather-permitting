extends Node3D
## Spike: the look, built only from code-generated low-poly parts.
## Run: bash tools/shot.sh res://spikes/look/look_target.tscn docs/look-target.png
## Reference for shape language, palette and the ground and umbrella shaders.

const N: int = 96
const PAL: Dictionary[String, Color] = {
	"grass": Color("9ebf7a"), "grass2": Color("8bb06c"), "path": Color("d9c7a3"), "soil": Color("8a6244"),
	"wall1": Color("f3e9d6"), "wall2": Color("f0d6b4"), "wall3": Color("e3ecea"), "wall4": Color("f2c9b8"),
	"roof1": Color("c8573f"), "roof2": Color("3f7f86"), "roof3": Color("5b6a8c"), "roof4": Color("b88a3a"),
	"wood": Color("7a5a43"), "dark": Color("34363f"), "glass": Color("8fb7c9"), "cream": Color("fff6e3"),
	"coat1": Color("f2b632"), "coat2": Color("d9534a"), "coat3": Color("3b8ea5"), "coat4": Color("7c5fa8"),
	"skin1": Color("f1c7a3"), "skin2": Color("8d5b3f"), "skin3": Color("d9a57c"), "skin4": Color("5f3c2b"),
}

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var grid_img: Image


func _ready() -> void:
	rng.seed = 11
	_grid()
	_environment()
	_terrain()
	_street()
	_plots()
	_cast()
	_stamp()
	_camera()
	_hud()


func height(x: float, z: float) -> float:
	var slope: float = (48.0 - z) / 96.0
	return slope * 13.0 + sin(x * 0.13) * 0.5 + sin(z * 0.17 + 1.0) * 0.35


func on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


func _grid() -> void:
	grid_img = Image.create(N, N, false, Image.FORMAT_RGB8)
	grid_img.fill(Color(0.0, 0.5, 0.0))
	_blot(Vector2(-3.4, 5.0), 3.9, Color(1.0, 0.5, 0.0))
	for i: int in 10:
		_blot(Vector2(-3.4 + sin(i * 0.9) * 0.5 - i * 0.25, 7.5 + i * 1.3), 1.5, Color(0.9, 0.5, 0.0))
	_blot(Vector2(10.0, 4.5), 6.2, Color(1.0, 0.1, 0.0))
	_blot(Vector2(17.5, -6.0), 7.5, Color(0.2, 0.2, 1.0))


func _blot(at: Vector2, radius: float, value: Color) -> void:
	for y: int in N:
		for x: int in N:
			var p: Vector2 = Vector2(x - N / 2.0 + 0.5, y - N / 2.0 + 0.5)
			var k: float = clampf((radius - p.distance_to(at)) / 1.6, 0.0, 1.0)
			if k > 0.0:
				grid_img.set_pixel(x, y, grid_img.get_pixel(x, y).lerp(value, k))


func _environment() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c9dade")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d6ee")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("c9dade")
	env.fog_density = 0.0016
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -38.0, 0.0)
	sun.light_color = Color("fff0d6")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_blur = 1.4
	add_child(sun)


func _mat(c: Color, rough: float = 0.9, emit: float = 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


func _add(mesh: Mesh, mat: Material, at: Vector3, parent: Node3D = self, scl: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.scale = scl
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


func _box(size: Vector3) -> BoxMesh:
	var b: BoxMesh = BoxMesh.new()
	b.size = size
	return b


func _cyl(r_top: float, r_bottom: float, h: float, sides: int = 8) -> CylinderMesh:
	var c: CylinderMesh = CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c


## Flat-shaded ball: the building block of clouds, bushes and heads.
func _ball(radius: float, seg: int = 9, rings: int = 6) -> ArrayMesh:
	var src: SphereMesh = SphereMesh.new()
	src.radius = radius
	src.height = radius * 2.0
	src.radial_segments = seg
	src.rings = rings
	return _flat(src)


func _flat(src: Mesh) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.create_from(src, 0)
	st.deindex()
	var arrays: Array = st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out: SurfaceTool = SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(0, verts.size(), 3):
		var nrm: Vector3 = (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i])
		if nrm.length_squared() < 0.0000001:
			continue
		for k: int in 3:
			out.set_normal(nrm.normalized())
			out.add_vertex(verts[i + k])
	return out.commit()


func _terrain() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zi: int in N:
		for xi: int in N:
			var x: float = xi - N / 2.0
			var z: float = zi - N / 2.0
			var c: Color = PAL["grass"] if (xi + zi) % 2 == 0 else PAL["grass2"]
			c = PAL["grass"].lerp(PAL["grass2"], rng.randf())
			if absf(x + 0.5 - _street_x(z)) < 3.0:
				c = PAL["path"].darkened(rng.randf() * 0.05)
			if x >= -12.0 and x < -7.0 and z >= 0.0 and z < 9.0 and (xi % 2 == 0):
				c = PAL["soil"]
			var p: Array[Vector3] = [on_ground(x, z), on_ground(x + 1, z), on_ground(x + 1, z + 1), on_ground(x, z + 1)]
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				var nrm: Vector3 = (p[tri[2]] - p[tri[0]]).cross(p[tri[1]] - p[tri[0]]).normalized()
				for k: int in tri:
					st.set_color(c)
					st.set_normal(nrm)
					st.add_vertex(p[k])
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://spikes/look/ground.gdshader")
	mat.set_shader_parameter("grid_tex", ImageTexture.create_from_image(grid_img))
	mat.set_shader_parameter("grid_size", float(N))
	_add(st.commit(), mat, Vector3.ZERO)


func _street_x(z: float) -> float:
	return sin(z * 0.06) * 3.0


func _street() -> void:
	var spots: Array[Vector3] = [
		Vector3(-9.5, 0.0, -6.0), Vector3(-10.5, 0.0, -15.0), Vector3(-10.0, 0.0, -24.0), Vector3(-8.5, 0.0, -33.0),
		Vector3(7.0, 0.0, -17.0), Vector3(6.5, 0.0, -26.0), Vector3(6.0, 0.0, -35.0), Vector3(18.0, 0.0, -19.0),
		Vector3(-21.0, 0.0, -12.0), Vector3(-22.0, 0.0, -25.0), Vector3(19.0, 0.0, -31.0), Vector3(-34.0, 0.0, -19.0), Vector3(31.0, 0.0, -24.0),
	]
	for i: int in spots.size():
		_house(on_ground(spots[i].x, spots[i].z), i, 90.0 if spots[i].x < 0.0 else -90.0)
	for z: float in [-28.0, -18.0, -8.0]:
		_lamp(on_ground(_street_x(z) + 3.9, z))
	for _i: int in 46:
		var x: float = rng.randf_range(-44.0, 44.0)
		var z: float = rng.randf_range(-46.0, 0.0)
		if absf(x) > 15.0:
			_tree(on_ground(x, z))


func _house(at: Vector3, i: int, yaw: float) -> void:
	var h: Node3D = Node3D.new()
	h.position = at
	h.rotation_degrees.y = yaw + rng.randf_range(-6.0, 6.0)
	add_child(h)
	var w: float = rng.randf_range(5.0, 6.4)
	var d: float = rng.randf_range(4.6, 5.6)
	var tall: float = rng.randf_range(3.6, 5.4)
	var wall: Color = [PAL["wall1"], PAL["wall2"], PAL["wall3"], PAL["wall4"]][i % 4]
	var roof: Color = [PAL["roof1"], PAL["roof2"], PAL["roof3"], PAL["roof4"]][(i * 3 + 1) % 4]
	_add(_box(Vector3(w, tall + 3.0, d)), _mat(wall), Vector3(0, tall / 2.0 - 1.5, 0), h)
	var prism: PrismMesh = PrismMesh.new()
	prism.size = Vector3(d + 0.9, 2.3, w + 0.8)
	_add(prism, _mat(roof), Vector3(0, tall + 1.15, 0), h, Vector3.ONE, Vector3(0, 90, 0))
	_add(_box(Vector3(0.6, 1.7, 0.6)), _mat(PAL["roof1"].darkened(0.25)), Vector3(w * 0.28, tall + 1.9, d * 0.18), h)
	_add(_box(Vector3(1.1, 2.1, 0.12)), _mat(roof.darkened(0.15)), Vector3(0, 1.0, d / 2.0), h)
	for sx: float in [-1.0, 1.0]:
		for row: int in (2 if tall > 4.4 else 1):
			_add(_box(Vector3(1.0, 1.0, 0.1)), _mat(PAL["cream"]), Vector3(sx * w * 0.31, 1.5 + row * 2.0, d / 2.0), h)
			_add(_box(Vector3(0.78, 0.78, 0.14)), _mat(PAL["glass"], 0.25), Vector3(sx * w * 0.31, 1.5 + row * 2.0, d / 2.0), h)


func _lamp(at: Vector3) -> void:
	_add(_cyl(0.07, 0.1, 3.4, 6), _mat(PAL["dark"]), at + Vector3.UP * 1.7)
	_add(_ball(0.28, 7, 4), _mat(Color("ffe9a8"), 0.6, 0.7), at + Vector3.UP * 3.5)


func _tree(at: Vector3) -> void:
	var s: float = rng.randf_range(0.8, 1.35)
	_add(_cyl(0.16, 0.22, 1.5, 6), _mat(PAL["wood"]), at + Vector3.UP * 0.7)
	_add(_ball(1.3 * s, 7, 5), _mat(Color("6f9c62").lightened(rng.randf() * 0.16)), at + Vector3.UP * (1.6 + s))


func _plots() -> void:
	# Allotment crops on the left.
	for zi: int in 9:
		for xi: int in range(0, 5, 2):
			var at: Vector3 = on_ground(-11.5 + xi, 0.5 + zi)
			_add(_cyl(0.0, 0.26, 0.55, 5), _mat(Color("5f9a4f").lightened(rng.randf() * 0.2)), at + Vector3.UP * 0.25)
	# Laundry line, just downhill of the allotment: where the runoff goes.
	var a: Vector3 = on_ground(-10.4, 12.6)
	var b: Vector3 = on_ground(-4.9, 13.4)
	for p: Vector3 in [a, b]:
		_add(_cyl(0.07, 0.07, 2.6, 6), _mat(PAL["wood"]), p + Vector3.UP * 1.3)
	_rope(a + Vector3.UP * 2.45, b + Vector3.UP * 2.45, 0.18, 0.025)
	var cloths: Array[Color] = [PAL["cream"], PAL["coat2"], PAL["roof2"], PAL["cream"], PAL["coat1"]]
	for i: int in cloths.size():
		var at: Vector3 = a.lerp(b, 0.14 + i * 0.18) + Vector3.UP * 1.72
		_add(_box(Vector3(0.9, 1.15, 0.05)), _mat(cloths[i]), at, self, Vector3.ONE, Vector3(rng.randf_range(-10, 10), 0, 0))
	# Pond, frozen.
	var pond: Vector3 = on_ground(10.0, 4.5)
	_add(_cyl(4.0, 4.0, 0.3, 14), _mat(Color("bfe3ee"), 0.12), pond + Vector3.UP * 0.44)
	_add(_cyl(4.5, 4.8, 0.7, 14), _mat(Color("a89b86")), pond + Vector3.UP * 0.05)
	# Bollards to moor a cloud to.
	for z: float in [1.0, 11.0]:
		_add(_cyl(0.16, 0.2, 0.9, 7), _mat(PAL["coat2"]), on_ground(_street_x(z) - 3.7, z) + Vector3.UP * 0.4)


func _cloud(at: Vector3, size: float, mood: float) -> Node3D:
	var c: Node3D = Node3D.new()
	c.position = at
	add_child(c)
	var col: Color = Color("fdfdff").lerp(Color("4b5170"), mood)
	var puffs: Array[Vector4] = [
		Vector4(0, 0.05, 0, 1.0), Vector4(-0.95, -0.12, 0.08, 0.72), Vector4(0.98, -0.1, 0.0, 0.74),
		Vector4(-0.45, 0.5, -0.1, 0.66), Vector4(0.5, 0.52, 0.05, 0.62), Vector4(1.6, -0.25, 0.05, 0.42), Vector4(-1.55, -0.27, 0.0, 0.44),
	]
	for p: Vector4 in puffs:
		_add(_ball(p.w * size, 10, 7), _mat(col, 1.0, 0.1 * (1.0 - mood)), Vector3(p.x, p.y, p.z) * size, c, Vector3(1, 0.86, 1))
	for sx: float in [-1.0, 1.0]:
		_add(_ball(0.085 * size, 6, 4), _mat(Color("23252e")), Vector3(sx * 0.26, 0.08, 0.985) * size, c, Vector3(1, 1.5 - mood, 0.5))
		if mood > 0.5:
			_add(_box(Vector3(0.28, 0.055, 0.05) * size), _mat(Color("23252e")), Vector3(sx * 0.27, 0.3, 0.97) * size, c, Vector3.ONE, Vector3(0, 0, sx * 22.0))
	return c


func _rope(a: Vector3, b: Vector3, sag: float, r: float = 0.03) -> void:
	var prev: Vector3 = a
	for i: int in range(1, 11):
		var t: float = i / 10.0
		var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * sag
		var seg: MeshInstance3D = _add(_cyl(r, r, prev.distance_to(p) + 0.02, 5), _mat(Color("caa873")), (prev + p) * 0.5)
		var dir: Vector3 = (p - prev).normalized()
		seg.quaternion = Quaternion(Vector3.UP, dir)
		prev = p


func _umbrella_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 8
	var rings: int = 5
	var point: Callable = func(ring: int, side: int) -> Vector3:
		var t: float = ring / float(rings)
		var ang: float = TAU * side / sides
		var r: float = sin(t * PI * 0.5) * 1.15
		return Vector3(cos(ang) * r, 0.62 * cos(t * PI * 0.5) - (0.06 if ring == rings else 0.0), sin(ang) * r)
	for s: int in sides:
		for g: int in rings:
			var quad: Array[Vector3] = [point.call(g, s), point.call(g, s + 1), point.call(g + 1, s + 1), point.call(g + 1, s)]
			var uvs: Array[Vector2] = [
				Vector2(float(s) / sides, float(g) / rings), Vector2(float(s + 1) / sides, float(g) / rings),
				Vector2(float(s + 1) / sides, float(g + 1) / rings), Vector2(float(s) / sides, float(g + 1) / rings)]
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				var nrm: Vector3 = (quad[tri[2]] - quad[tri[0]]).cross(quad[tri[1]] - quad[tri[0]])
				if nrm.length_squared() < 0.0000001:
					continue
				for k: int in tri:
					st.set_normal(nrm.normalized())
					st.set_uv(uvs[k])
					st.add_vertex(quad[k])
	return st.commit()


func _umbrella(parent: Node3D, at: Vector3, rot: Vector3, a: Color, b: Color, pattern: int) -> void:
	var u: Node3D = Node3D.new()
	u.position = at
	u.rotation_degrees = rot
	parent.add_child(u)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://spikes/look/canopy.gdshader")
	mat.set_shader_parameter("color_a", a)
	mat.set_shader_parameter("color_b", b)
	mat.set_shader_parameter("pattern", pattern)
	_add(_umbrella_mesh(), mat, Vector3(0, 0.75, 0), u)
	_add(_cyl(0.03, 0.03, 1.5, 6), _mat(PAL["dark"]), Vector3(0, 0.6, 0), u)
	_add(_cyl(0.0, 0.05, 0.16, 6), _mat(PAL["dark"]), Vector3(0, 1.43, 0), u)


func _worker(x: float, z: float, yaw: float, coat: Color, skin: Color, hat: int) -> Node3D:
	var w: Node3D = Node3D.new()
	w.position = on_ground(x, z)
	w.rotation_degrees.y = yaw
	add_child(w)
	for sx: float in [-1.0, 1.0]:
		_add(_box(Vector3(0.22, 0.34, 0.36)), _mat(PAL["dark"]), Vector3(sx * 0.17, 0.17, 0.03), w)
	_add(_flat(_cyl(0.2, 0.47, 0.98, 9)), _mat(coat), Vector3(0, 0.78, 0), w)
	_add(_flat(_cyl(0.24, 0.27, 0.14, 9)), _mat(coat.darkened(0.18)), Vector3(0, 1.25, 0), w)
	_add(_ball(0.3, 9, 7), _mat(skin), Vector3(0, 1.52, 0), w)
	for sx: float in [-1.0, 1.0]:
		_add(_ball(0.035, 5, 3), _mat(PAL["dark"]), Vector3(sx * 0.11, 1.55, 0.28), w)
	match hat:
		0:
			_add(_flat(_cyl(0.16, 0.33, 0.26, 9)), _mat(coat.lightened(0.1)), Vector3(0, 1.78, 0), w)
			_add(_flat(_cyl(0.42, 0.5, 0.06, 9)), _mat(coat.lightened(0.1)), Vector3(0, 1.66, -0.05), w, Vector3.ONE, Vector3(8, 0, 0))
		1:
			_add(_flat(_cyl(0.3, 0.3, 0.46, 10)), _mat(PAL["dark"]), Vector3(0, 1.95, 0), w)
			_add(_flat(_cyl(0.46, 0.46, 0.05, 10)), _mat(PAL["dark"]), Vector3(0, 1.74, 0), w)
			_add(_flat(_cyl(0.31, 0.31, 0.1, 10)), _mat(PAL["coat2"]), Vector3(0, 1.82, 0), w)
		2:
			_add(_flat(_cyl(0.0, 0.3, 0.62, 9)), _mat(PAL["coat1"]), Vector3(0, 2.02, 0), w)
			_add(_ball(0.1, 6, 4), _mat(PAL["cream"]), Vector3(0, 2.36, 0), w)
	return w


func _hand(w: Node3D, at: Vector3, skin: Color) -> Vector3:
	_add(_ball(0.11, 6, 5), _mat(skin), at, w)
	return w.transform * at


func _rain(at: Vector3, radius: float, top_y: float, ground_y: float, count: int) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _box(Vector3(0.022, 0.55, 0.022))
	mm.instance_count = count
	for i: int in count:
		var ang: float = rng.randf() * TAU
		var r: float = sqrt(rng.randf()) * radius
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(at.x + cos(ang) * r, rng.randf_range(ground_y, top_y), at.z + sin(ang) * r)))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _mat(Color("7fb2d6"), 0.3, 0.25)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _cast() -> void:
	# Two people holding a storm that is about to go off.
	var storm_at: Vector3 = on_ground(-3.4, 5.0) + Vector3.UP * 5.5
	_cloud(storm_at, 1.75, 0.92)
	_rain(storm_at, 2.5, storm_at.y - 1.0, height(-3.4, 5.0), 210)
	var w1: Node3D = _worker(-6.3, 9.0, 140.0, PAL["coat1"], PAL["skin1"], 0)
	var w2: Node3D = _worker(-0.9, 9.3, 200.0, PAL["coat2"], PAL["skin4"], 1)
	_rope(_hand(w1, Vector3(0.24, 1.3, 0.4), PAL["skin1"]), storm_at + Vector3(-1.0, -0.9, 0.6), 0.1)
	_rope(_hand(w2, Vector3(-0.2, 1.3, 0.42), PAL["skin4"]), storm_at + Vector3(1.0, -0.9, 0.6), 0.1)
	_umbrella(w1, Vector3(-0.5, 1.45, -0.1), Vector3(-26, 0, 30), Color("e04f45"), PAL["cream"], 0)
	_hand(w1, Vector3(-0.47, 1.35, -0.05), PAL["skin1"])
	# One person walking a calm little cloud.
	var calm_at: Vector3 = on_ground(4.1, 8.6) + Vector3.UP * 4.0
	_cloud(calm_at, 0.95, 0.0)
	var w3: Node3D = _worker(3.3, 11.6, 20.0, PAL["coat3"], PAL["skin3"], 2)
	_rope(_hand(w3, Vector3(0.3, 1.35, 0.3), PAL["skin3"]), calm_at + Vector3(0.0, -0.75, 0.1), 0.25)
	_umbrella(w3, Vector3(-0.5, 1.3, -0.05), Vector3(-10, 0, 34), Color("2f6f8f"), Color("ffd35c"), 2)
	_hand(w3, Vector3(-0.47, 1.22, 0.0), PAL["skin3"])
	# One person who has found the ice.
	var w4: Node3D = _worker(9.2, 5.4, 300.0, PAL["coat4"], PAL["skin2"], 0)
	w4.position.y += 1.0
	w4.rotation_degrees.z = 62.0
	_umbrella(w4, Vector3(0.9, 1.5, 0.2), Vector3(10, 0, -62), Color("7c5fa8"), Color("f4e3ff"), 1)


func _stamp() -> void:
	# The sky is switched off. Someone has stamped it.
	var holder: Node3D = Node3D.new()
	holder.position = Vector3(19.0, 54.5, -95.0)
	holder.rotation_degrees = Vector3(0.0, 0.0, 8.0)
	add_child(holder)
	var red: Color = Color("c63f37", 0.78)
	for row: Array in [["PERMIT", 0.0720, 8.2], ["EXPIRED", 0.0630, -7.0]]:
		var l: Label3D = Label3D.new()
		l.text = row[0]
		l.font_size = 256
		l.pixel_size = row[1]
		l.outline_size = 22
		l.outline_modulate = red
		l.modulate = red
		l.position = Vector3(0.0, row[2] as float, 0.0)
		holder.add_child(l)
	var line: StandardMaterial3D = _mat(red)
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for y: float in [18.0, -16.6]:
		_add(_box(Vector3(73.0, 1.3, 0.1)), line, Vector3(0, y, 0), holder)
	for x: float in [-36.5, 36.5]:
		_add(_box(Vector3(1.3, 33.3, 0.1)), line, Vector3(x, 0.7, 0), holder)


func _ticket(layer: CanvasLayer, at: Vector2, who: String, ask: String, pay: String, strip: Color) -> void:
	var panel: PanelContainer = PanelContainer.new()
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color("fff8e8")
	box.border_color = strip
	box.border_width_left = 10
	box.set_corner_radius_all(6)
	box.set_content_margin_all(12)
	box.content_margin_left = 22
	box.shadow_color = Color(0, 0, 0, 0.18)
	box.shadow_size = 5
	panel.add_theme_stylebox_override("panel", box)
	panel.position = at
	panel.custom_minimum_size = Vector2(330, 0)
	layer.add_child(panel)
	var col: VBoxContainer = VBoxContainer.new()
	panel.add_child(col)
	for line: Array in [[who, 18, Color("6d6a75")], [ask, 22, Color("2b2d36")], [pay, 18, strip.darkened(0.25)]]:
		var l: Label = Label.new()
		l.text = line[0]
		l.add_theme_font_size_override("font_size", line[1] as int)
		l.add_theme_color_override("font_color", line[2] as Color)
		col.add_child(l)


func _hud() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_ticket(layer, Vector2(24, 24), "The Allotments", "Soak the beds", "60 bob   1:40 left", PAL["coat3"])
	_ticket(layer, Vector2(24, 156), "Pell's Laundry", "Keep it DRY. Please.", "90 bob   downhill of the above", PAL["coat2"])
	var clock: Label = Label.new()
	clock.text = "Closing bell  5:12"
	clock.add_theme_font_size_override("font_size", 26)
	clock.add_theme_color_override("font_color", Color("2b2d36"))
	clock.position = Vector2(1036, 26)
	layer.add_child(clock)


func _camera() -> void:
	var cam: Camera3D = Camera3D.new()
	add_child(cam)
	cam.fov = 54.0
	cam.position = on_ground(0.6, 24.0) + Vector3(0, 3.0, 0)
	cam.look_at(on_ground(0.5, 4.0) + Vector3(0, 3.4, 0))
	cam.current = true
