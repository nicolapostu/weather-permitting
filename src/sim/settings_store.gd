class_name SettingsStore
extends RefCounted
## P2.7b: settings saved under a folder (user:// unless a test gives its own),
## file settings.json. Written the ARCHITECTURE 10 way: a temporary file in the
## same folder, flushed, closed and renamed over the old settings.json. A
## missing or unreadable file gives the defaults. Only FileAccess, DirAccess
## and JSON are used.

const DEFAULT_FOLDER: String = "user://"
const FILE_NAME: String = "settings.json"
const TEMP_NAME: String = "settings.json.tmp"

## The folder settings live in.
var folder: String = DEFAULT_FOLDER


func _init(p_folder: String = DEFAULT_FOLDER) -> void:
	folder = p_folder


## Path of the settings file.
func file_path() -> String:
	return folder.path_join(FILE_NAME)


## Path of the temporary file save() writes before renaming it.
func temp_path() -> String:
	return folder.path_join(TEMP_NAME)


## Writes settings to the temporary file, flushes and closes it and renames it
## over settings.json. Creates the folder when it is missing. Returns false and
## leaves the old settings file as it was when anything fails.
func save(settings: Settings) -> bool:
	if settings == null:
		return false
	if not DirAccess.dir_exists_absolute(folder):
		if DirAccess.make_dir_recursive_absolute(folder) != OK:
			return false
	var temp: String = temp_path()
	var handle: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if handle == null:
		return false
	handle.store_string(JSON.stringify(settings.to_dict()))
	handle.flush()
	var write_error: Error = handle.get_error()
	handle.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(temp, file_path()) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true


## The saved settings, or the defaults when the file is missing, unreadable or
## not valid JSON. Wrong field types fall back through Settings.from_dict().
func load_settings() -> Settings:
	var path: String = file_path()
	if not FileAccess.file_exists(path):
		return Settings.new()
	var handle: FileAccess = FileAccess.open(path, FileAccess.READ)
	if handle == null:
		return Settings.new()
	var text: String = handle.get_as_text()
	handle.close()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return Settings.new()
	return Settings.from_dict(json.data)
