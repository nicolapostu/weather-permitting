extends GutTest
## P1.8: CompanyStore, the save rules in ARCHITECTURE 10. Scratch files live
## under res://reports/, never user://, because every project on this machine
## shares user:// and two check runs at once would collide there.

const SCRATCH: String = "res://reports/test_company_store"

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])


func _store(name: String) -> CompanyStore:
	var folder: String = SCRATCH.path_join(name)
	_clean(folder)
	return CompanyStore.new(folder)


func _clean(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	_remove_tree(folder)


func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _company(money: int) -> Company:
	var company: Company = Company.new(_content)
	company.money = money
	return company


func _write_text(path: String, text: String) -> void:
	var handle: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(handle, "can write %s" % path)
	if handle == null:
		return
	handle.store_string(text)
	handle.close()


func _load_file(path: String) -> Company:
	var text: String = FileAccess.get_file_as_string(path)
	var json: JSON = JSON.new()
	var parsed: Error = json.parse(text)
	assert_eq(parsed, OK, "%s is JSON" % path)
	if parsed != OK:
		return null
	var load: Company.Load = Company.from_dict(_content, json.data)
	assert_true(load.is_ok(), "%s loads: %s %s" % [path, load.reason_key, load.detail])
	return load.company


func _files(folder: String) -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(folder):
		return PackedStringArray()
	return DirAccess.get_files_at(folder)


func test_first_run_with_no_save_gives_a_new_company_and_says_it_is_new() -> void:
	var store: CompanyStore = _store("first_run")
	assert_false(DirAccess.dir_exists_absolute(store.folder))
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok())
	assert_true(load.is_new)
	assert_false(load.used_backup)
	assert_eq(load.file, "")
	assert_eq(load.reason_key, "")
	assert_eq(load.notice_key, "save.notice.new_company")
	assert_true(_content.has_text(load.notice_key))
	assert_eq(_content.text(load.notice_key), "No save found. Starting a new company.")
	var company: Company = load.company
	assert_not_null(company)
	if company == null:
		return
	assert_eq(company.money, 0)
	assert_eq(company.upgrades.size(), 6)
	assert_eq(company.upgrade_level("yard"), 0)
	assert_eq(company.permits.size(), 6)
	assert_true(company.owns_permit("drizzle"))
	assert_true(company.owns_permit("breeze"))
	assert_false(company.owns_permit("sun"))
	assert_eq(company.almanac.size(), 0)
	assert_eq(company.town.size(), 12)
	assert_eq(company.town_level("depot"), 0)
	assert_eq(company.shifts_worked, 0)
	assert_false(FileAccess.file_exists(store.file_path()), "a load with no save writes nothing")
	print("company_store: first run, no save -> is_new %s, notice_key %s, money %d, upgrades %d, permits %d (drizzle %s, breeze %s, sun %s), town %d" % [load.is_new, load.notice_key, company.money, company.upgrades.size(), company.permits.size(), company.owns_permit("drizzle"), company.owns_permit("breeze"), company.owns_permit("sun"), company.town.size()])


func test_save_creates_a_missing_folder_and_leaves_no_temporary_file() -> void:
	var store: CompanyStore = _store("missing_folder")
	assert_false(DirAccess.dir_exists_absolute(store.folder))
	var company: Company = _company(480)
	var bought: Company.Purchase = company.buy_upgrade("yard")
	assert_true(bought.ok)
	assert_eq(bought.cost, 100)
	assert_eq(company.money, 380)
	assert_eq(company.upgrade_level("yard"), 1)
	var write: CompanyStore.SaveResult = store.save(company)
	assert_true(write.ok)
	assert_eq(write.reason_key, "")
	assert_eq(write.file, store.file_path())
	assert_true(DirAccess.dir_exists_absolute(store.folder), "save made the missing folder")
	assert_true(FileAccess.file_exists(store.file_path()))
	assert_false(FileAccess.file_exists(store.temp_path()), "the temporary file was renamed away")
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok())
	assert_false(load.is_new)
	assert_false(load.used_backup)
	assert_eq(load.notice_key, "")
	assert_eq(load.reason_key, "")
	assert_eq(load.file, store.file_path())
	assert_eq(load.company.money, 380)
	assert_eq(load.company.upgrade_level("yard"), 1)
	print("company_store: save made missing folder %s; temp file left %s; loaded %s money %d yard %d" % [DirAccess.dir_exists_absolute(store.folder), FileAccess.file_exists(store.temp_path()), load.file.get_file(), load.company.money, load.company.upgrade_level("yard")])


func test_save_and_load_keep_every_field() -> void:
	var store: CompanyStore = _store("round_trip")
	var company: Company = Company.new(_content)
	company.pay_in(10000)
	assert_true(company.buy_upgrade("yard").ok)
	assert_true(company.buy_upgrade("yard").ok)
	assert_true(company.buy_permit("sun").ok)
	assert_true(company.buy_permit("thunder").ok)
	assert_true(company.record_brew("squall"))
	assert_true(company.record_brew("haar"))
	assert_true(company.set_town_level("depot", 3))
	assert_true(company.set_town_level("windmill", 1))
	company.shifts_worked = 7
	company.inspections_passed = 2
	company.inspections_failed = 1
	company.forms_filed = 1
	assert_eq(company.money, 6900)
	assert_true(store.save(company).ok)
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok(), "reason %s" % load.reason_key)
	if load.company == null:
		return
	var back: Company = load.company
	assert_eq(back.money, 6900)
	assert_eq(back.upgrade_level("yard"), 2)
	assert_eq(back.upgrade_level("still"), 0)
	assert_true(back.owns_permit("drizzle"))
	assert_true(back.owns_permit("sun"))
	assert_true(back.owns_permit("thunder"))
	assert_false(back.owns_permit("frost"))
	assert_false(back.owns_permit("fog"))
	assert_eq(back.almanac.size(), 2)
	assert_eq(back.almanac[0], "haar")
	assert_eq(back.almanac[1], "squall")
	assert_eq(back.town_level("depot"), 3)
	assert_eq(back.town_level("windmill"), 1)
	assert_eq(back.town_level("glasshouse"), 0)
	assert_eq(back.shifts_worked, 7)
	assert_eq(back.inspections_passed, 2)
	assert_eq(back.inspections_failed, 1)
	assert_eq(back.forms_filed, 1)
	assert_eq(JSON.stringify(back.to_dict()), JSON.stringify(company.to_dict()))


func test_save_cut_off_half_way_leaves_the_previous_company_loadable() -> void:
	var store: CompanyStore = _store("cut_off")
	var saved: Company = Company.new(_content)
	saved.pay_in(1000)
	assert_true(saved.buy_upgrade("yard").ok)
	assert_true(saved.buy_permit("sun").ok)
	assert_true(saved.record_brew("squall"))
	assert_true(saved.set_town_level("depot", 2))
	saved.shifts_worked = 9
	assert_eq(saved.money, 600)
	var write: CompanyStore.SaveResult = store.save(saved)
	assert_true(write.ok)
	# A crash during the next save: only half of the JSON reached the
	# temporary file, and nothing was rotated or renamed.
	var next: Company = _company(9999)
	var full: String = JSON.stringify(next.to_dict())
	var half: String = full.substr(0, full.length() / 2)
	assert_gt(half.length(), 0)
	assert_lt(half.length(), full.length())
	_write_text(store.temp_path(), half)
	assert_true(FileAccess.file_exists(store.temp_path()))
	assert_eq(_files(store.folder).size(), 2, "company.json and the half-written temporary file")
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok(), "reason %s" % load.reason_key)
	assert_not_null(load.company)
	if load.company == null:
		return
	assert_eq(load.file, store.file_path(), "the half-written temporary file was not read")
	assert_false(load.is_new)
	assert_false(load.used_backup)
	assert_eq(load.notice_key, "")
	assert_eq(load.reason_key, "")
	assert_eq(load.company.money, 600)
	assert_eq(load.company.upgrade_level("yard"), 1)
	assert_true(load.company.owns_permit("sun"))
	assert_true(load.company.has_brewed("squall"))
	assert_eq(load.company.town_level("depot"), 2)
	assert_eq(load.company.shifts_worked, 9)
	assert_eq(JSON.stringify(load.company.to_dict()), JSON.stringify(saved.to_dict()), "the company loaded equals the one saved before")
	print("company_store: half-written temp %d of %d chars left; loaded %s money %d yard %d sun %s squall %s depot %d shifts %d; equals saved %s" % [half.length(), full.length(), load.file.get_file(), load.company.money, load.company.upgrade_level("yard"), load.company.owns_permit("sun"), load.company.has_brewed("squall"), load.company.town_level("depot"), load.company.shifts_worked, JSON.stringify(load.company.to_dict()) == JSON.stringify(saved.to_dict())])
	# The next save writes the temporary file cleanly over the half-written one.
	var repair: CompanyStore.SaveResult = store.save(next)
	assert_true(repair.ok)
	assert_false(FileAccess.file_exists(store.temp_path()))
	var after: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(after.is_ok())
	assert_eq(after.company.money, 9999)
	assert_eq(after.file, store.file_path())


func test_corrupt_newest_file_falls_back_to_the_previous_copy_and_says_so() -> void:
	var store: CompanyStore = _store("corrupt_newest")
	var previous: Company = _company(480)
	previous.upgrades["yard"] = 1
	assert_true(store.save(previous).ok)
	var newest: Company = _company(1000)
	assert_true(store.save(newest).ok)
	assert_eq(store.copy_name(0), "company.json")
	assert_eq(store.copy_name(1), "company.1.json")
	assert_eq(store.copy_path(1).get_file(), "company.1.json")
	# 1. The newest file is not JSON at all.
	_write_text(store.file_path(), "this is not json {{")
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok(), "reason %s" % load.reason_key)
	assert_not_null(load.company)
	if load.company == null:
		return
	assert_eq(load.company.money, 480, "falls back to the previous copy")
	assert_eq(load.company.upgrade_level("yard"), 1)
	assert_eq(load.file, store.copy_path(1), "file is the copy used")
	assert_eq(load.file.get_file(), "company.1.json", "names the file it used")
	assert_true(load.used_backup, "says it was not the first copy")
	assert_false(load.is_new)
	assert_eq(load.reason_key, "")
	assert_eq(load.notice_key, "save.notice.previous_copy")
	assert_true(_content.has_text(load.notice_key))
	assert_eq(_content.text(load.notice_key), "The newest save could not be read, so the previous copy was loaded.")
	assert_true(load.detail.contains("company.json"), load.detail)
	assert_true(load.detail.contains("line 0"), load.detail)
	print("company_store: corrupt company.json -> used %s, money %d, yard %d, used_backup %s, notice_key %s, detail '%s'" % [load.file.get_file(), load.company.money, load.company.upgrade_level("yard"), load.used_backup, load.notice_key, load.detail])
	# 2. The newest file is JSON of a shape that is not a company.
	_write_text(store.file_path(), "{\"version\": 1, \"money\": \"plenty\"}")
	var wrong_shape: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(wrong_shape.is_ok(), "reason %s" % wrong_shape.reason_key)
	if wrong_shape.company != null:
		assert_eq(wrong_shape.company.money, 480)
		assert_eq(wrong_shape.file.get_file(), "company.1.json")
		assert_true(wrong_shape.used_backup)
		assert_eq(wrong_shape.notice_key, "save.notice.previous_copy")
		assert_true(wrong_shape.detail.contains("money"), wrong_shape.detail)
		print("company_store: wrong-shape company.json -> used %s, money %d, used_backup %s, notice_key %s, detail '%s'" % [wrong_shape.file.get_file(), wrong_shape.company.money, wrong_shape.used_backup, wrong_shape.notice_key, wrong_shape.detail])
	# 3. The newest file is JSON that is not even an object.
	_write_text(store.file_path(), "[1, 2, 3]")
	var not_object: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(not_object.is_ok(), "reason %s" % not_object.reason_key)
	if not_object.company != null:
		assert_eq(not_object.company.money, 480)
		assert_eq(not_object.file.get_file(), "company.1.json")
		assert_true(not_object.used_backup)
		assert_eq(not_object.notice_key, "save.notice.previous_copy")
		print("company_store: non-object company.json -> used %s, money %d, used_backup %s, notice_key %s" % [not_object.file.get_file(), not_object.company.money, not_object.used_backup, not_object.notice_key])


func test_falls_back_past_more_than_one_corrupt_copy() -> void:
	var store: CompanyStore = _store("fall_past")
	assert_true(store.save(_company(110)).ok)
	assert_true(store.save(_company(220)).ok)
	assert_true(store.save(_company(330)).ok)
	assert_eq(store.copy_name(0), "company.json")
	assert_eq(store.copy_name(2), "company.2.json")
	_write_text(store.file_path(), "not json")
	_write_text(store.copy_path(1), "{\"version\": 1, \"money\": true}")
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok(), "reason %s" % load.reason_key)
	assert_not_null(load.company)
	if load.company == null:
		return
	assert_eq(load.company.money, 110)
	assert_eq(load.file.get_file(), "company.2.json")
	assert_true(load.used_backup)
	assert_eq(load.notice_key, "save.notice.previous_copy")


func test_four_saves_in_a_row_leave_four_loadable_generations() -> void:
	var store: CompanyStore = _store("four_generations")
	var amounts: Array[int] = [110, 220, 330, 440]
	for amount: int in amounts:
		var write: CompanyStore.SaveResult = store.save(_company(amount))
		assert_true(write.ok)
	assert_eq(CompanyStore.OLD_COPIES, 3, "three older copies beside the newest")
	assert_eq(store.copy_name(0), "company.json")
	assert_eq(store.copy_name(1), "company.1.json")
	assert_eq(store.copy_name(2), "company.2.json")
	assert_eq(store.copy_name(3), "company.3.json")
	assert_eq(_files(store.folder).size(), 4, "files: %s" % [str(_files(store.folder))])
	var expected: Array[int] = [440, 330, 220, 110]
	for index: int in 4:
		var path: String = store.copy_path(index)
		assert_true(FileAccess.file_exists(path), path)
		var loaded: Company = _load_file(path)
		assert_not_null(loaded, path)
		if loaded != null:
			assert_eq(loaded.money, expected[index], "%s holds generation %d" % [store.copy_name(index), 4 - index])
	var newest: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(newest.is_ok())
	assert_eq(newest.company.money, 440)
	assert_eq(newest.file, store.file_path())
	assert_false(newest.used_backup)
	assert_eq(newest.notice_key, "")
	print("company_store: 4 saves -> company.json %d, company.1.json %d, company.2.json %d, company.3.json %d" % [_load_file(store.copy_path(0)).money, _load_file(store.copy_path(1)).money, _load_file(store.copy_path(2)).money, _load_file(store.copy_path(3)).money])


func test_rotation_keeps_three_older_copies_and_drops_the_oldest() -> void:
	var store: CompanyStore = _store("rotation")
	var amounts: Array[int] = [110, 220, 330, 440, 550]
	for amount: int in amounts:
		var write: CompanyStore.SaveResult = store.save(_company(amount))
		assert_true(write.ok)
	var files: PackedStringArray = _files(store.folder)
	files.sort()
	assert_eq(files.size(), 4, "files: %s" % [str(files)])
	assert_eq(str(files), str(PackedStringArray(["company.1.json", "company.2.json", "company.3.json", "company.json"])))
	assert_false(FileAccess.file_exists(store.copy_path(4)))
	assert_eq(store.copy_name(4), "company.4.json")
	var expected: Array[int] = [550, 440, 330, 220]
	for index: int in 4:
		var loaded: Company = _load_file(store.copy_path(index))
		assert_not_null(loaded, store.copy_path(index))
		if loaded != null:
			assert_eq(loaded.money, expected[index], "%s" % store.copy_name(index))
	var found_oldest: bool = false
	for index: int in 4:
		var loaded: Company = _load_file(store.copy_path(index))
		if loaded != null and loaded.money == 110:
			found_oldest = true
	assert_false(found_oldest, "the oldest generation, 110, was dropped")
	assert_false(FileAccess.file_exists(store.temp_path()))
	print("company_store: 5 saves -> files %s; company.json %d, company.1.json %d, company.2.json %d, company.3.json %d; oldest 110 present %s" % [str(files), _load_file(store.copy_path(0)).money, _load_file(store.copy_path(1)).money, _load_file(store.copy_path(2)).money, _load_file(store.copy_path(3)).money, found_oldest])


func test_newest_from_a_newer_version_falls_back_and_names_why() -> void:
	var store: CompanyStore = _store("future_fallback")
	assert_true(store.save(_company(480)).ok)
	var future: Company = _company(1000)
	assert_true(store.save(future).ok)
	var data: Dictionary = future.to_dict()
	data["version"] = Company.VERSION + 1
	_write_text(store.file_path(), JSON.stringify(data))
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok(), "reason %s" % load.reason_key)
	assert_not_null(load.company)
	if load.company != null:
		assert_eq(load.company.money, 480)
	assert_eq(load.file.get_file(), "company.1.json")
	assert_true(load.used_backup)
	assert_eq(load.notice_key, "save.notice.previous_copy")
	assert_true(load.detail.contains("company.json"), load.detail)
	assert_true(load.detail.contains("version 2"), load.detail)


func test_only_a_file_from_the_future_is_refused_with_a_reason() -> void:
	var store: CompanyStore = _store("future_only")
	DirAccess.make_dir_recursive_absolute(store.folder)
	var future: Company = _company(1000)
	var data: Dictionary = future.to_dict()
	data["version"] = 7
	_write_text(store.file_path(), JSON.stringify(data))
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_false(load.is_ok())
	assert_null(load.company)
	assert_false(load.is_new)
	assert_false(load.used_backup)
	assert_eq(load.notice_key, "")
	assert_eq(load.file, "")
	assert_eq(load.reason_key, "save.reason.newer_version")
	assert_true(_content.has_text(load.reason_key))
	assert_true(load.detail.contains("company.json"), load.detail)
	assert_true(load.detail.contains("version 7"), load.detail)
	print("company_store: only company.json version 7 -> company %s, reason_key %s, detail '%s'" % [str(load.company), load.reason_key, load.detail])


func test_all_copies_corrupt_is_refused_with_a_reason() -> void:
	var store: CompanyStore = _store("all_corrupt")
	DirAccess.make_dir_recursive_absolute(store.folder)
	_write_text(store.file_path(), "garbage, not json")
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_false(load.is_ok())
	assert_null(load.company)
	assert_false(load.is_new)
	assert_eq(load.notice_key, "")
	assert_eq(load.file, "")
	assert_eq(load.reason_key, "save.reason.not_json")
	assert_true(_content.has_text(load.reason_key))
	assert_true(load.detail.contains("company.json"), load.detail)
	_write_text(store.file_path(), "{\"version\": 1}")
	var wrong: CompanyStore.LoadResult = store.load_company(_content)
	assert_false(wrong.is_ok())
	assert_null(wrong.company)
	assert_false(wrong.is_new)
	assert_eq(wrong.reason_key, "save.reason.wrong_shape")
	assert_true(_content.has_text(wrong.reason_key))
	assert_true(wrong.detail.contains("money"), wrong.detail)


func _write_company(store: CompanyStore, index: int, money: int) -> void:
	_write_text(store.copy_path(index), JSON.stringify(_company(money).to_dict()))


func _money_in(path: String) -> int:
	var company: Company = _load_file(path)
	assert_not_null(company, path)
	if company == null:
		return -1
	return company.money


func _assert_not_written(store: CompanyStore, company: Company, detail_has: String) -> void:
	var write: CompanyStore.SaveResult = store.save(company)
	assert_false(write.ok, "refused: %s" % detail_has)
	assert_eq(write.reason_key, "save.reason.write_failed")
	assert_true(write.detail.contains(detail_has), "detail ''%s'' names ''%s''" % [write.detail, detail_has])
	assert_false(FileAccess.file_exists(store.temp_path()))


func test_a_blocked_rotation_leaves_every_save_already_on_disk() -> void:
	var store: CompanyStore = _store("blocked_rotation")
	DirAccess.make_dir_recursive_absolute(store.folder)
	_write_company(store, 0, 440)
	_write_company(store, 1, 330)
	_write_company(store, 2, 220)
	# A directory where the oldest copy belongs makes that rename fail, as a
	# file held open by another process would.
	DirAccess.make_dir_recursive_absolute(store.copy_path(3))
	var blocked: CompanyStore.SaveResult = store.save(_company(550))
	assert_false(blocked.ok)
	assert_eq(blocked.reason_key, "save.reason.write_failed")
	assert_true(_content.has_text(blocked.reason_key))
	assert_false(FileAccess.file_exists(store.temp_path()), "the temporary file is removed")
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_true(load.is_ok())
	assert_eq(load.file, store.file_path())
	assert_false(load.used_backup)
	assert_eq(load.company.money, 440, "the newest save is untouched")
	assert_eq(_money_in(store.copy_path(1)), 330)
	assert_eq(_money_in(store.copy_path(2)), 220)
	print("company_store: rotation blocked at company.3.json -> ok %s, reason %s; company.json still %d, company.1.json %d, company.2.json %d" % [blocked.ok, blocked.reason_key, load.company.money, _money_in(store.copy_path(1)), _money_in(store.copy_path(2))])
	DirAccess.remove_absolute(store.copy_path(3))
	var retry: CompanyStore.SaveResult = store.save(_company(550))
	assert_true(retry.ok)
	assert_eq(_money_in(store.file_path()), 550)
	assert_eq(_money_in(store.copy_path(1)), 440)
	assert_eq(_money_in(store.copy_path(2)), 330)
	assert_eq(_money_in(store.copy_path(3)), 220)


func test_a_rotation_blocked_at_the_last_move_keeps_the_newest_save() -> void:
	var store: CompanyStore = _store("blocked_last_move")
	DirAccess.make_dir_recursive_absolute(store.folder)
	_write_company(store, 0, 440)
	_write_company(store, 2, 220)
	_write_company(store, 3, 110)
	# A directory where company.1.json belongs blocks the last move of the rotation.
	DirAccess.make_dir_recursive_absolute(store.copy_path(1))
	var blocked: CompanyStore.SaveResult = store.save(_company(550))
	assert_false(blocked.ok)
	assert_eq(blocked.reason_key, "save.reason.write_failed")
	assert_false(FileAccess.file_exists(store.temp_path()))
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_eq(load.file, store.file_path())
	assert_false(load.used_backup)
	assert_eq(load.company.money, 440)
	assert_eq(_money_in(store.copy_path(3)), 220, "the next-oldest copy moved up; the oldest went as in any rotation")
	DirAccess.remove_absolute(store.copy_path(1))
	var retry: CompanyStore.SaveResult = store.save(_company(550))
	assert_true(retry.ok)
	assert_eq(_money_in(store.file_path()), 550)
	assert_eq(_money_in(store.copy_path(1)), 440)
	assert_eq(_money_in(store.copy_path(3)), 220)


func test_a_final_rename_that_fails_leaves_no_temporary_file() -> void:
	var store: CompanyStore = _store("blocked_final_rename")
	DirAccess.make_dir_recursive_absolute(store.file_path())
	var blocked: CompanyStore.SaveResult = store.save(_company(550))
	assert_false(blocked.ok)
	assert_eq(blocked.reason_key, "save.reason.write_failed")
	assert_eq(blocked.detail, "final rename failed")
	assert_false(FileAccess.file_exists(store.temp_path()), "the temporary file is removed")
	assert_true(DirAccess.dir_exists_absolute(store.file_path()), "what was in the way is left alone")
	DirAccess.remove_absolute(store.file_path())
	assert_true(store.save(_company(550)).ok)
	assert_eq(store.load_company(_content).company.money, 550)


func test_a_company_the_reader_would_refuse_is_not_written() -> void:
	var store: CompanyStore = _store("refused_company")
	assert_true(store.save(_company(600)).ok)
	var unknown_blend: Company = _company(9999)
	unknown_blend.almanac.append("volcano")
	_assert_not_written(store, unknown_blend, "almanac")
	var twice: Company = _company(9999)
	twice.almanac.append("squall")
	twice.almanac.append("squall")
	_assert_not_written(store, twice, "almanac")
	var level: Company = _company(9999)
	level.upgrades["yard"] = 9
	_assert_not_written(store, level, "upgrades.yard")
	var look: Company = _company(9999)
	look.town["depot"] = 9
	_assert_not_written(store, look, "town.depot")
	var counter: Company = _company(9999)
	counter.shifts_worked = -1
	_assert_not_written(store, counter, "counters.shifts_worked")
	var debt: Company = _company(9999)
	debt.money = -1
	_assert_not_written(store, debt, "money")
	assert_eq(_files(store.folder).size(), 1, "still only the one good save: %s" % [str(_files(store.folder))])
	var load: CompanyStore.LoadResult = store.load_company(_content)
	assert_eq(load.file, store.file_path())
	assert_false(load.used_backup)
	assert_eq(load.company.money, 600)
	print("company_store: six companies the reader would refuse -> nothing written; company.json still %d, files %d" % [load.company.money, _files(store.folder).size()])
