class_name Log
extends RefCounted
## Tagged, levelled logging that works without a scene tree. Any layer except
## src/sim may use it; src/sim stays pure and never calls it.
##
## Lines go to the console and to a rotating file, user://logs/game.log.
## Rotation rule: before a line is appended, if it would push game.log past
## MAX_BYTES then game.log becomes game.1.log, game.1.log becomes game.2.log and
## so on up to KEEP numbered files, and the oldest is dropped. The folder then
## holds at most KEEP + 1 game logs and at most (KEEP + 1) * MAX_BYTES of them,
## plus the one line being appended.
##
## Separately, Log counts the engine's own SCRIPT ERRORs so tests can read how
## many happened. push_error and push_warning are not script errors.

enum Level { DEBUG, INFO, WARN, ERROR }

const LEVEL_NAMES: Array[String] = ["DEBUG", "INFO", "WARN", "ERROR"]
const DIR: String = "user://logs"
const FILE_NAME: String = "game.log"
const MAX_BYTES: int = 64 * 1024
const KEEP: int = 3

## Lines below this level are dropped. Tests that change it must put it back.
static var min_level: Level = Level.DEBUG
## The folder the files are written to. The game uses DIR; a test may give
## itself another so that two runs on one machine cannot trip each other.
static var log_dir: String = DIR
static var _watcher: ScriptErrorWatcher = null
static var _script_errors: int = 0


static func debug(category: String, message: String) -> void:
	write(Level.DEBUG, category, message)


static func info(category: String, message: String) -> void:
	write(Level.INFO, category, message)


static func warn(category: String, message: String) -> void:
	write(Level.WARN, category, message)


static func error(category: String, message: String) -> void:
	write(Level.ERROR, category, message)


## Writes one line when level is at least min_level. Every line names its level
## and its category, in the machine's local time: "2027-01-01T12:00:00 [INFO] [net] joined".
static func write(level: Level, category: String, message: String) -> void:
	install()
	if level < min_level:
		return
	var line: String = "%s [%s] [%s] %s\n" % [
		Time.get_datetime_string_from_system(false),
		LEVEL_NAMES[level],
		category,
		message,
	]
	print(line.trim_suffix("\n"))
	_append(line)


## Registers the script-error watcher. Safe to call more than once.
static func install() -> void:
	if _watcher != null:
		return
	_watcher = ScriptErrorWatcher.new()
	OS.add_logger(_watcher)


## How many engine SCRIPT ERRORs have been logged since the watcher was installed
## or the counter was last reset. Installs the watcher if it is not yet on.
static func script_error_count() -> int:
	install()
	return _script_errors


## Sets the script-error counter back to zero. For tests.
static func reset_script_errors() -> void:
	install()
	_script_errors = 0


## Path of the file currently being written.
static func file_path() -> String:
	return log_dir.path_join(FILE_NAME)


## Path of rotated file index: 0 is the live file, 1..KEEP are the older ones.
static func rotate_path(index: int) -> String:
	if index <= 0:
		return file_path()
	return log_dir.path_join("%s.%d.log" % [FILE_NAME.get_basename(), index])


static func _append(line: String) -> void:
	DirAccess.make_dir_recursive_absolute(log_dir)
	var path: String = file_path()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	var size: int = file.get_length()
	if size > 0 and size + line.to_utf8_buffer().size() > MAX_BYTES:
		file.close()
		_rotate()
		file = FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return
	file.seek_end()
	file.store_string(line)
	file.close()


static func _rotate() -> void:
	if FileAccess.file_exists(rotate_path(KEEP)):
		DirAccess.remove_absolute(rotate_path(KEEP))
	for index: int in range(KEEP - 1, 0, -1):
		if FileAccess.file_exists(rotate_path(index)):
			DirAccess.rename_absolute(rotate_path(index), rotate_path(index + 1))
	if FileAccess.file_exists(file_path()):
		DirAccess.rename_absolute(file_path(), rotate_path(1))


## Engine-side hook. Godot calls this for push_error (0), push_warning (1),
## SCRIPT ERROR (2) and shader errors; only SCRIPT ERRORs are counted.
class ScriptErrorWatcher extends Logger:
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			Log._script_errors += 1
