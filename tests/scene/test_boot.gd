extends GutTest
## P2.8a: boot. The smoke path is unchanged (three lines, exit 0) and
## --shift-seed=<n> picks the run seed, defaulting to 2027.

const BOOT_SCENE: String = "res://src/boot/boot.tscn"
const DEFAULT_SEED: int = 2027


func test_smoke_path_prints_the_same_three_lines_and_exits_zero() -> void:
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		BOOT_SCENE,
		"--",
		"--smoke",
		"--steam=fake",
	]), out, true)
	var text: String = "\n".join(PackedStringArray(out))
	assert_eq(code, 0, "boot --smoke exits 0: %s" % text)
	var boot_lines: Array[String] = []
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with("boot:") or line.begins_with("content:") or line.begins_with("steam:"):
			boot_lines.append(line)
	var version: String = str(ProjectSettings.get_setting("application/config/version"))
	var engine: String = str(Engine.get_version_info()["string"])
	var expected: Array[String] = [
		"boot: Weather Permitting %s on Godot %s" % [version, engine],
		"content: ok",
		"steam: fake",
	]
	assert_eq(boot_lines.size(), expected.size(), "the smoke path prints exactly its three lines: %s" % str(boot_lines))
	for index: int in mini(boot_lines.size(), expected.size()):
		assert_eq(boot_lines[index], expected[index], "smoke line %d" % index)
	assert_false(text.contains("SCRIPT ERROR"), "no script errors in the smoke run")
	print("boot: --smoke --steam=fake exits 0 and prints '%s' / '%s' / '%s'" % [boot_lines[0] if boot_lines.size() > 0 else "", boot_lines[1] if boot_lines.size() > 1 else "", boot_lines[2] if boot_lines.size() > 2 else ""])


func test_shift_seed_argument_defaults_to_2027_and_reads_a_number() -> void:
	assert_eq(Boot.parse_shift_seed(PackedStringArray([])), DEFAULT_SEED, "no argument gives the default seed")
	assert_eq(Boot.parse_shift_seed(PackedStringArray(["--shift-seed=99"])), 99, "--shift-seed=99 reads 99")
	assert_eq(Boot.parse_shift_seed(PackedStringArray(["--smoke", "--shift-seed=1234"])), 1234, "the seed is read beside another flag")
	assert_eq(Boot.parse_shift_seed(PackedStringArray(["--shift-seed=1", "--shift-seed=77"])), 77, "the last --shift-seed= wins")
	assert_eq(Boot.parse_shift_seed(PackedStringArray(["--shift-seed=abc"])), DEFAULT_SEED, "a non-number falls back to the default")
	assert_eq(Boot.parse_shift_seed(PackedStringArray(["--shift-seed="])), DEFAULT_SEED, "an empty value falls back to the default")
	assert_eq(Boot.parse_shift_seed(PackedStringArray(["--shift-seed=-5"])), DEFAULT_SEED, "a negative seed falls back to the default")
	print("boot: --shift-seed default %d; 99 -> 99; last of two wins; abc, empty and -5 fall back to %d" % [DEFAULT_SEED, DEFAULT_SEED])


func test_boot_builds_the_shift_scene_with_the_seed_and_folder() -> void:
	var loaded: ContentLoadResult = ContentLoader.load_all()
	assert_eq(loaded.errors.size(), 0, "content loads")
	var scene: ShiftScene = Boot.build_shift(loaded.content, 4242, "res://reports/test_boot")
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return
	scene.free()
	print("boot: Boot.build_shift builds a ShiftScene with the given seed and save folder without entering the tree")
