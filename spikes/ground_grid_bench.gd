extends SceneTree
## Spike: cost and behaviour of the ground simulation in plain typed GDScript.
## Run: godot --headless -s spikes/ground_grid_bench.gd
## Reference only. The real class is built test-first in Phase 1.

const PUDDLE: int = 120
const FREEZE: int = -40

var size: int
var wet: PackedInt32Array
var temp: PackedInt32Array
var snow: PackedInt32Array
var down: PackedInt32Array
var order: PackedInt32Array
var tick: int = 0


func _initialize() -> void:
	for n: int in [96, 128]:
		_setup(n)
		_fill_everything_wet()
		_report("%dx%d every cell wet" % [n, n], 60)
		_setup(n)
		_fill_patch(Vector2i(n / 2, 4), 10)
		_report("%dx%d one soaked patch, active cells only" % [n, n], 60)
	_check_water_runs_downhill()
	_check_deterministic()
	quit(0)


func _setup(n: int) -> void:
	size = n
	tick = 0
	var count: int = n * n
	wet = PackedInt32Array()
	wet.resize(count)
	temp = PackedInt32Array()
	temp.resize(count)
	snow = PackedInt32Array()
	snow.resize(count)
	down = PackedInt32Array()
	down.resize(count)
	# A plain slope: row 0 is the top of the hill.
	for i: int in count:
		down[i] = i + n if i + n < count else -1
	# Lowest cells first, so water moves exactly one cell per step.
	order = PackedInt32Array()
	for y: int in range(n - 1, -1, -1):
		for x: int in n:
			order.append(y * n + x)


func step_all() -> void:
	tick += 1
	for i: int in order:
		_step_cell(i)


func step_active() -> void:
	tick += 1
	var active: PackedInt32Array = PackedInt32Array()
	for i: int in order:
		if wet[i] != 0 or temp[i] != 0 or snow[i] != 0:
			active.append(i)
	for i: int in active:
		_step_cell(i)


func _step_cell(i: int) -> void:
	var w: int = wet[i]
	var t: int = temp[i]
	if w > PUDDLE and t > FREEZE:
		var d: int = down[i]
		if d >= 0:
			var room: int = 255 - wet[d]
			var move: int = mini(((w - PUDDLE) >> 1) + 4, room)
			w -= move
			wet[d] += move
	if snow[i] > 0 and t > 0 and w < 255:
		snow[i] -= 1
		w += 1
	if w > 0 and t >= 0 and ((tick + i) & 15) == 0:
		w -= 1
	if t != 0 and ((tick + i) & 7) == 0:
		temp[i] = t - signi(t)
	wet[i] = w


func _fill_everything_wet() -> void:
	for i: int in wet.size():
		wet[i] = 200
		temp[i] = 30
		snow[i] = 20


func _fill_patch(at: Vector2i, radius: int) -> void:
	for y: int in size:
		for x: int in size:
			if Vector2i(x, y).distance_squared_to(at) <= radius * radius:
				wet[y * size + x] = 255


func _report(label: String, steps: int) -> void:
	var t0: int = Time.get_ticks_usec()
	for _i: int in steps:
		step_active()
	var per_step: float = float(Time.get_ticks_usec() - t0) / float(steps) / 1000.0
	print("grid: %-46s %.2f ms per step" % [label, per_step])


## A large storm: radius 2.5 m, 40 wet units per cell per second, at 5 Hz.
func _check_water_runs_downhill() -> void:
	_setup(64)
	var cells: PackedInt32Array = PackedInt32Array()
	for y: int in 64:
		for x: int in 64:
			if Vector2i(x, y).distance_squared_to(Vector2i(32, 8)) <= 6:
				cells.append(y * 64 + x)
	for second: int in range(1, 41):
		for _t: int in 5:
			for i: int in cells:
				wet[i] = mini(255, wet[i] + 8)
			step_active()
		if second in [10, 20, 30, 40]:
			var far: int = 0
			var wide: int = 0
			for y: int in 64:
				if wet[y * 64 + 32] >= 64:
					far = y
			for x: int in 64:
				if wet[14 * 64 + x] >= 64:
					wide += 1
			print("grid: after %d s of storm, runoff reaches %d m below its edge, %d m wide" % [second, far - 10, wide])


func _check_deterministic() -> void:
	var hashes: PackedInt64Array = PackedInt64Array()
	for _run: int in 2:
		_setup(64)
		_fill_patch(Vector2i(32, 8), 8)
		for _i: int in 200:
			step_active()
		hashes.append(hash(wet) ^ hash(temp))
	print("grid: two identical runs match: %s" % (hashes[0] == hashes[1]))
