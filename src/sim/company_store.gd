class_name CompanyStore
extends RefCounted
## ARCHITECTURE 10: the company save file. Writes a temporary file in the same
## folder, flushes it, closes it, rotates at most OLD_COPIES older copies and
## renames the temporary file over company.json. On load it tries the newest
## readable copy and returns the key and file name for the caller to tell the
## player when that was not the first. Only FileAccess, DirAccess and JSON are
## used; every path comes from folder (user:// unless a test gives its own).

const DEFAULT_FOLDER: String = "user://"
const FILE_NAME: String = "company.json"
const TEMP_NAME: String = "company.json.tmp"
## Older copies kept beside company.json: company.1.json to company.3.json.
const OLD_COPIES: int = 3

const REASON_NOT_READABLE: String = "save.reason.not_readable"
const REASON_NOT_JSON: String = "save.reason.not_json"
const REASON_WRITE_FAILED: String = "save.reason.write_failed"
const NOTICE_NEW_COMPANY: String = "save.notice.new_company"
const NOTICE_PREVIOUS_COPY: String = "save.notice.previous_copy"

## The folder saves live in.
var folder: String = DEFAULT_FOLDER


## What save returns: ok and the file written, or a reason key.
class SaveResult:
	extends RefCounted

	var ok: bool = false
	var reason_key: String = ""
	var file: String = ""
	## Technical detail for logs, never player-facing text.
	var detail: String = ""


## What load_company returns. company is the loaded company or a new one; it is
## null when copies exist but none could be read, and reason_key says why.
class LoadResult:
	extends RefCounted

	var company: Company = null
	## The copy that was read; empty for a new company and when every copy failed.
	var file: String = ""
	## True when there was no save at all and a new company was made.
	var is_new: bool = false
	## True when the newest copy could not be read and an older one was used.
	var used_backup: bool = false
	## A key into content/strings/en.csv for the player when the newest copy was
	## not the one loaded: NOTICE_NEW_COMPANY or NOTICE_PREVIOUS_COPY, else "".
	var notice_key: String = ""
	## A key into content/strings/en.csv saying why there is no company, else "".
	var reason_key: String = ""
	## Technical detail for logs, never player-facing text.
	var detail: String = ""

	func is_ok() -> bool:
		return company != null


func _init(p_folder: String = DEFAULT_FOLDER) -> void:
	folder = p_folder


## Path of the newest save, company.json.
func file_path() -> String:
	return folder.path_join(FILE_NAME)


## Path of the temporary file save() writes before renaming it.
func temp_path() -> String:
	return folder.path_join(TEMP_NAME)


## File name of copy index: 0 is company.json, 1 to OLD_COPIES are older copies.
static func copy_name(index: int) -> String:
	if index <= 0:
		return FILE_NAME
	return "company.%d.json" % index


## Path of copy index inside folder.
func copy_path(index: int) -> String:
	return folder.path_join(copy_name(index))


## Writes company to the temporary file, flushes and closes it, rotates the
## older copies and renames the temporary file over company.json. Creates the
## folder when it is missing. Nothing is written unless the company would load
## again. A rotation that is blocked leaves the newest save as it was and the
## copies before the blocked move where they were; the blocked move itself can
## have removed its target, so at most the oldest copy is lost, as in any
## rotation.
func save(company: Company) -> SaveResult:
	var result: SaveResult = SaveResult.new()
	var data: Dictionary = company.to_dict()
	var problem: String = company.save_problem()
	if problem != "":
		result.reason_key = REASON_WRITE_FAILED
		result.detail = "company would not load: %s" % problem
		return result
	if not DirAccess.dir_exists_absolute(folder):
		if DirAccess.make_dir_recursive_absolute(folder) != OK:
			result.reason_key = REASON_WRITE_FAILED
			return result
	var text: String = JSON.stringify(data)
	var temp: String = temp_path()
	var handle: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if handle == null:
		result.reason_key = REASON_WRITE_FAILED
		return result
	handle.store_string(text)
	handle.flush()
	var write_error: Error = handle.get_error()
	handle.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp)
		result.reason_key = REASON_WRITE_FAILED
		return result
	if not _rotate():
		# A copy could not be moved, as when another process holds it open. The
		# newest save stays as it was, so nothing already saved is lost.
		DirAccess.remove_absolute(temp)
		result.reason_key = REASON_WRITE_FAILED
		result.detail = "rotation failed"
		return result
	if DirAccess.rename_absolute(temp, file_path()) != OK:
		DirAccess.remove_absolute(temp)
		result.reason_key = REASON_WRITE_FAILED
		result.detail = "final rename failed"
		return result
	result.ok = true
	result.file = file_path()
	return result


## Tries company.json, then company.1.json up to company.3.json. The first copy
## that reads as a company is used; when it is not company.json the result says
## so with used_backup, the key NOTICE_PREVIOUS_COPY and file naming the copy.
## With no copies at all a new company is returned with NOTICE_NEW_COMPANY.
## When copies exist but none reads, company is null and reason_key is the
## newest copy's reason.
func load_company(content: Content) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	var newest_reason: String = ""
	var newest_detail: String = ""
	if DirAccess.dir_exists_absolute(folder):
		for index: int in OLD_COPIES + 1:
			var path: String = copy_path(index)
			if not FileAccess.file_exists(path):
				continue
			var attempt: LoadResult = _read_copy(content, path)
			if attempt.is_ok():
				attempt.used_backup = index > 0
				if index > 0:
					attempt.notice_key = NOTICE_PREVIOUS_COPY
					attempt.detail = newest_detail
				return attempt
			if newest_reason == "":
				newest_reason = attempt.reason_key
				newest_detail = "%s: %s" % [path.get_file(), attempt.detail]
	if newest_reason != "":
		result.reason_key = newest_reason
		result.detail = newest_detail
		return result
	result.company = Company.new(content)
	result.is_new = true
	result.notice_key = NOTICE_NEW_COMPANY
	return result


## Reads one copy. On success file is path; on failure reason_key and detail
## say what is wrong with it.
static func _read_copy(content: Content, path: String) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	var handle: FileAccess = FileAccess.open(path, FileAccess.READ)
	if handle == null:
		result.reason_key = REASON_NOT_READABLE
		result.detail = "cannot open"
		return result
	var text: String = handle.get_as_text()
	handle.close()
	var json: JSON = JSON.new()
	var parsed: Error = json.parse(text)
	if parsed != OK:
		result.reason_key = REASON_NOT_JSON
		result.detail = "%s (line %d)" % [json.get_error_message(), json.get_error_line()]
		return result
	var load: Company.Load = Company.from_dict(content, json.data)
	if not load.is_ok():
		result.reason_key = load.reason_key
		result.detail = load.detail
		return result
	result.company = load.company
	result.file = path
	return result


## Shifts company.1.json up one, the last move replacing the oldest copy, then
## company.json to company.1.json, so company.json is free for the renamed
## temporary file. Returns false when a copy that exists could not be moved, as
## when another process holds it open. Nothing moved before that is lost; the
## blocked move itself can have removed its target, the oldest copy.
func _rotate() -> bool:
	for index: int in range(OLD_COPIES - 1, 0, -1):
		var older: String = copy_path(index)
		if not FileAccess.file_exists(older):
			continue
		if DirAccess.rename_absolute(older, copy_path(index + 1)) != OK:
			return false
	if FileAccess.file_exists(file_path()):
		if DirAccess.rename_absolute(file_path(), copy_path(1)) != OK:
			return false
	return true
