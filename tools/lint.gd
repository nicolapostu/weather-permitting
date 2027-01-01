extends SceneTree
## Loads every script, scene and resource the project owns and exits 1 if any
## fails. GUT skips test files that do not parse and still exits 0, so this must
## run before the tests.

const ROOTS: Array[String] = ["res://src", "res://tests", "res://content", "res://tools", "res://spikes"]
const EXTENSIONS: Array[String] = ["gd", "tscn", "tres", "gdshader"]


func _initialize() -> void:
	var checked: int = 0
	var failed: PackedStringArray = PackedStringArray()
	for root_dir: String in ROOTS:
		for path: String in _files_under(root_dir):
			checked += 1
			if not _loads(path):
				failed.append(path)
	for path: String in failed:
		printerr("lint: FAILED %s" % path)
	print("lint: %d files checked, %d failed" % [checked, failed.size()])
	quit(1 if failed.size() > 0 or checked == 0 else 0)


func _loads(path: String) -> bool:
	# A scene with a missing script still loads, minus the script. Check first.
	for dep: String in ResourceLoader.get_dependencies(path):
		var target: String = dep.get_slice("::", dep.get_slice_count("::") - 1)
		if target.begins_with("res://") and not ResourceLoader.exists(target):
			printerr("lint: %s needs %s, which does not exist" % [path, target])
			return false
	var res: Resource = ResourceLoader.load(path)
	if res == null:
		return false
	var script: GDScript = res as GDScript
	if script != null:
		return script.can_instantiate() or script.is_abstract()
	return true


func _files_under(dir_path: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	for sub: String in DirAccess.get_directories_at(dir_path):
		out.append_array(_files_under(dir_path.path_join(sub)))
	for file: String in DirAccess.get_files_at(dir_path):
		if file.get_extension() in EXTENSIONS:
			out.append(dir_path.path_join(file))
	return out
