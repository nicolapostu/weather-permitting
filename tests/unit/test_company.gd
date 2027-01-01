extends GutTest
## P1.8: Company, everything that is saved (DESIGN 9): money, upgrade levels,
## permits, the Almanac, the town and the counters. Pure rules, no files here.

const V0_SAMPLE: String = "res://tests/fixtures/company/company_v0.json"

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	_content = result.content
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])


func _read_fixture(path: String) -> Variant:
	var text: String = FileAccess.get_file_as_string(path)
	assert_ne(text, "", "fixture %s is readable" % path)
	var json: JSON = JSON.new()
	var parsed: Error = json.parse(text)
	assert_eq(parsed, OK, "fixture %s is JSON" % path)
	return json.data


func _example() -> Company:
	var company: Company = Company.new(_content)
	company.money = 1234
	company.upgrades["yard"] = 2
	company.upgrades["still"] = 1
	company.permits["sun"] = true
	company.permits["thunder"] = true
	company.almanac.append("squall")
	company.almanac.append("haar")
	company.town["depot"] = 3
	company.town["windmill"] = 1
	company.shifts_worked = 7
	company.inspections_passed = 2
	company.inspections_failed = 1
	company.forms_filed = 1
	return company


func _assert_refused(data: Variant, reason_key: String, detail_has: String) -> void:
	var load: Company.Load = Company.from_dict(_content, data)
	assert_false(load.is_ok(), "should be refused; detail names %s" % detail_has)
	assert_null(load.company)
	assert_eq(load.reason_key, reason_key)
	assert_true(load.detail.contains(detail_has), "detail '%s' names '%s'" % [load.detail, detail_has])
	assert_true(_content.has_text(load.reason_key), "text for %s" % load.reason_key)


func test_new_company_starts_with_the_starts_owned_permits_and_nothing_else() -> void:
	var company: Company = Company.new(_content)
	assert_eq(company.money, 0)
	assert_eq(company.upgrades.size(), 6)
	for upgrade: UpgradeDef in _content.upgrades:
		assert_eq(company.upgrade_level(upgrade.id), 0, "%s starts at level 0" % upgrade.id)
		assert_eq(company.next_upgrade_price(upgrade.id), upgrade.prices[0])
	assert_eq(company.permits.size(), 6)
	assert_true(company.owns_permit("drizzle"))
	assert_true(company.owns_permit("breeze"))
	assert_false(company.owns_permit("sun"))
	assert_false(company.owns_permit("frost"))
	assert_false(company.owns_permit("fog"))
	assert_false(company.owns_permit("thunder"))
	assert_false(company.owns_permit("hail"))
	assert_eq(company.almanac.size(), 0)
	assert_eq(company.town.size(), 12)
	for address: AddressDef in _content.addresses:
		assert_eq(company.town_level(address.id), 0, "%s starts neglected" % address.id)
	assert_eq(company.shifts_worked, 0)
	assert_eq(company.inspections_passed, 0)
	assert_eq(company.inspections_failed, 0)
	assert_eq(company.forms_filed, 0)


func test_pay_in_banks_a_whole_number_of_bob() -> void:
	var company: Company = Company.new(_content)
	company.pay_in(480)
	assert_eq(company.money, 480)
	company.pay_in(20)
	assert_eq(company.money, 500)


func test_pay_in_never_goes_into_debt() -> void:
	var company: Company = Company.new(_content)
	company.pay_in(100)
	company.pay_in(-150)
	print("company: pay_in(100) then pay_in(-150) -> money %d" % company.money)
	assert_eq(company.money, 0, "a fine beyond the balance takes what there is and no more")
	company.pay_in(-20)
	assert_eq(company.money, 0)
	assert_eq(company.save_problem(), "")
	company.pay_in(50)
	assert_eq(company.money, 50)


func test_buy_upgrade_takes_content_prices_and_raises_the_level() -> void:
	var company: Company = Company.new(_content)
	var yard: UpgradeDef = _content.upgrade("yard")
	assert_eq(yard.prices.size(), 3)
	company.pay_in(5000)
	var first: Company.Purchase = company.buy_upgrade("yard")
	assert_true(first.ok)
	assert_eq(first.reason_key, "")
	assert_eq(first.cost, 100)
	assert_eq(company.money, 4900)
	assert_eq(company.upgrade_level("yard"), 1)
	assert_eq(company.next_upgrade_price("yard"), 500)
	var second: Company.Purchase = company.buy_upgrade("yard")
	assert_true(second.ok)
	assert_eq(second.cost, 500)
	assert_eq(company.money, 4400)
	assert_eq(company.upgrade_level("yard"), 2)
	assert_eq(company.next_upgrade_price("yard"), 1800)
	var third: Company.Purchase = company.buy_upgrade("yard")
	assert_true(third.ok)
	assert_eq(third.cost, 1800)
	assert_eq(company.money, 2600)
	assert_eq(company.upgrade_level("yard"), 3)
	assert_eq(company.next_upgrade_price("yard"), -1)
	var fourth: Company.Purchase = company.buy_upgrade("yard")
	assert_false(fourth.ok)
	assert_eq(fourth.reason_key, "company.reason.upgrade_maxed")
	assert_eq(fourth.cost, 0)
	assert_eq(company.money, 2600, "a refused purchase takes nothing")
	assert_eq(company.upgrade_level("yard"), 3)


func test_buy_refusals_name_a_reason_and_change_nothing() -> void:
	var company: Company = Company.new(_content)
	var price: int = _content.upgrade("yard").prices[0]
	assert_eq(price, 100)
	company.pay_in(price - 1)
	var short: Company.Purchase = company.buy_upgrade("yard")
	assert_false(short.ok)
	assert_eq(short.reason_key, "company.reason.not_enough_money")
	assert_eq(short.cost, 0)
	assert_eq(company.money, 99)
	assert_eq(company.upgrade_level("yard"), 0)
	var unknown_upgrade: Company.Purchase = company.buy_upgrade("volcano")
	assert_false(unknown_upgrade.ok)
	assert_eq(unknown_upgrade.reason_key, "company.reason.unknown_upgrade")
	assert_eq(company.money, 99)
	company.pay_in(1)
	assert_eq(company.money, 100)
	assert_true(company.buy_upgrade("yard").ok)
	assert_eq(company.money, 0)


func test_buy_permit_owns_it_once_and_refuses_unknown_or_owned() -> void:
	var company: Company = Company.new(_content)
	var sun: Company.Purchase = company.buy_permit("sun")
	assert_false(sun.ok)
	assert_eq(sun.reason_key, "company.reason.not_enough_money")
	assert_eq(sun.cost, 0)
	assert_false(company.owns_permit("sun"))
	company.pay_in(700)
	var bought: Company.Purchase = company.buy_permit("sun")
	assert_true(bought.ok)
	assert_eq(bought.reason_key, "")
	assert_eq(bought.cost, 300)
	assert_eq(company.money, 400)
	assert_true(company.owns_permit("sun"))
	var again: Company.Purchase = company.buy_permit("sun")
	assert_false(again.ok)
	assert_eq(again.reason_key, "company.reason.permit_owned")
	assert_eq(again.cost, 0)
	assert_eq(company.money, 400)
	var starting: Company.Purchase = company.buy_permit("drizzle")
	assert_false(starting.ok)
	assert_eq(starting.reason_key, "company.reason.permit_owned")
	var unknown: Company.Purchase = company.buy_permit("hail")
	assert_false(unknown.ok)
	assert_eq(unknown.reason_key, "company.reason.unknown_permit")
	assert_eq(company.money, 400)
	var frost: Company.Purchase = company.buy_permit("frost")
	assert_false(frost.ok, "400 bob does not buy a 700 bob permit")
	assert_eq(frost.reason_key, "company.reason.not_enough_money")
	assert_eq(frost.cost, 0)
	assert_eq(company.money, 400)
	assert_false(company.owns_permit("frost"))


func test_every_upgrade_and_permit_costs_the_design_11_total() -> void:
	var company: Company = Company.new(_content)
	company.pay_in(25700)
	var spent: int = 0
	for upgrade: UpgradeDef in _content.upgrades:
		for level: int in 3:
			var result: Company.Purchase = company.buy_upgrade(upgrade.id)
			assert_true(result.ok, "%s level %d: %s" % [upgrade.id, level + 1, result.reason_key])
			spent += result.cost
	for permit: PermitDef in _content.permits:
		if permit.starts_owned:
			continue
		var result: Company.Purchase = company.buy_permit(permit.id)
		assert_true(result.ok, "permit %s: %s" % [permit.id, result.reason_key])
		spent += result.cost
	assert_eq(spent, 25700, "DESIGN 11: everything costs 25,700 bob")
	assert_eq(company.money, 0)
	for upgrade: UpgradeDef in _content.upgrades:
		assert_eq(company.upgrade_level(upgrade.id), 3)
		assert_eq(company.next_upgrade_price(upgrade.id), -1)
	for permit: PermitDef in _content.permits:
		assert_true(company.owns_permit(permit.id))


func test_record_brew_fills_the_almanac_once() -> void:
	var company: Company = Company.new(_content)
	assert_true(company.record_brew("squall"))
	assert_true(company.has_brewed("squall"))
	assert_false(company.record_brew("squall"), "a blend already recorded is not added again")
	assert_false(company.record_brew("volcano"), "an unknown blend is not recorded")
	assert_eq(company.almanac.size(), 1)
	assert_true(company.record_brew("haar"))
	assert_true(company.record_brew("sun_shower"))
	assert_eq(company.almanac.size(), 3)
	assert_eq(company.almanac[0], "haar")
	assert_eq(company.almanac[1], "squall")
	assert_eq(company.almanac[2], "sun_shower")
	assert_false(company.has_brewed("hail"))


func test_town_levels_run_from_neglected_to_thriving() -> void:
	var company: Company = Company.new(_content)
	assert_eq(_content.tuning.town.looks, 4, "the number of looks comes from content")
	assert_eq(company.town_level("depot"), 0)
	assert_true(company.set_town_level("depot", 3))
	assert_eq(company.town_level("depot"), 3)
	assert_false(company.set_town_level("depot", 4), "there are four looks: 0 to 3")
	assert_eq(company.town_level("depot"), 3)
	assert_false(company.set_town_level("depot", -1))
	assert_eq(company.town_level("depot"), 3)
	assert_false(company.set_town_level("moon", 1))
	assert_eq(company.town_level("moon"), 0)
	assert_true(company.set_town_level("windmill", 2))
	assert_eq(company.town_level("windmill"), 2)
	assert_eq(company.town_level("pond"), 0)


func test_to_dict_writes_version_1_and_round_trips_every_field() -> void:
	var company: Company = _example()
	var data: Dictionary = company.to_dict()
	assert_eq(data["version"], 1)
	assert_eq(data["money"], 1234)
	var upgrades: Dictionary = data["upgrades"]
	assert_eq(upgrades.size(), 6)
	assert_eq(upgrades["yard"], 2)
	assert_eq(upgrades["still"], 1)
	assert_eq(upgrades["barrow"], 0)
	var permits: Dictionary = data["permits"]
	assert_eq(permits.size(), 6)
	assert_eq(permits["drizzle"], true)
	assert_eq(permits["breeze"], true)
	assert_eq(permits["sun"], true)
	assert_eq(permits["thunder"], true)
	assert_eq(permits["frost"], false)
	var almanac: Array = data["almanac"]
	assert_eq(almanac.size(), 2)
	assert_eq(almanac[0], "haar")
	assert_eq(almanac[1], "squall")
	var town: Dictionary = data["town"]
	assert_eq(town.size(), 12)
	assert_eq(town["depot"], 3)
	assert_eq(town["windmill"], 1)
	assert_eq(town["pond"], 0)
	var counters: Dictionary = data["counters"]
	assert_eq(counters["shifts_worked"], 7)
	assert_eq(counters["inspections_passed"], 2)
	assert_eq(counters["inspections_failed"], 1)
	assert_eq(counters["forms_filed"], 1)
	var load: Company.Load = Company.from_dict(_content, data)
	assert_true(load.is_ok(), "reason %s: %s" % [load.reason_key, load.detail])
	if load.company == null:
		return
	var back: Company = load.company
	assert_eq(back.money, 1234)
	assert_eq(back.upgrade_level("yard"), 2)
	assert_eq(back.upgrade_level("still"), 1)
	assert_eq(back.upgrade_level("barrow"), 0)
	assert_true(back.owns_permit("drizzle"))
	assert_true(back.owns_permit("sun"))
	assert_true(back.owns_permit("thunder"))
	assert_false(back.owns_permit("frost"))
	assert_eq(back.almanac.size(), 2)
	assert_true(back.has_brewed("squall"))
	assert_true(back.has_brewed("haar"))
	assert_false(back.has_brewed("hail"))
	assert_eq(back.town_level("depot"), 3)
	assert_eq(back.town_level("windmill"), 1)
	assert_eq(back.town_level("pond"), 0)
	assert_eq(back.shifts_worked, 7)
	assert_eq(back.inspections_passed, 2)
	assert_eq(back.inspections_failed, 1)
	assert_eq(back.forms_filed, 1)
	assert_eq(JSON.stringify(back.to_dict()), JSON.stringify(data), "to_dict is deterministic and unchanged")


func test_save_problem_names_what_the_reader_would_refuse() -> void:
	var company: Company = _example()
	assert_eq(company.save_problem(), "")
	company.almanac.append("volcano")
	assert_true(company.save_problem().contains("almanac"), company.save_problem())


func test_version_0_sample_migrates_to_version_1() -> void:
	var raw: Variant = _read_fixture(V0_SAMPLE)
	assert_true(typeof(raw) == TYPE_DICTIONARY)
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var sample: Dictionary = raw
	assert_false(sample.has("version"), "the v0 sample is the shape before version was written")
	assert_eq(int(sample["money"]), 480)
	var sample_upgrades: Dictionary = sample["upgrades"]
	assert_eq(sample_upgrades.size(), 2)
	var sample_permits: Array = sample["permits"]
	assert_eq(sample_permits.size(), 3)
	assert_eq(int(sample["shifts_worked"]), 9)
	var load: Company.Load = Company.from_dict(_content, sample)
	assert_true(load.is_ok(), "reason %s: %s" % [load.reason_key, load.detail])
	if load.company == null:
		return
	var company: Company = load.company
	assert_eq(Company.VERSION, 1)
	assert_eq(company.to_dict()["version"], 1)
	assert_eq(company.money, 480)
	assert_eq(company.upgrades.size(), 6)
	assert_eq(company.upgrade_level("yard"), 1)
	assert_eq(company.upgrade_level("still"), 2)
	assert_eq(company.upgrade_level("rope_rack"), 0)
	assert_eq(company.upgrade_level("gramophone"), 0)
	assert_eq(company.upgrade_level("cold_store"), 0)
	assert_eq(company.upgrade_level("barrow"), 0)
	assert_eq(company.permits.size(), 6)
	assert_true(company.owns_permit("drizzle"))
	assert_true(company.owns_permit("breeze"))
	assert_true(company.owns_permit("sun"))
	assert_false(company.owns_permit("frost"))
	assert_false(company.owns_permit("fog"))
	assert_false(company.owns_permit("thunder"))
	assert_eq(company.almanac.size(), 2)
	assert_true(company.has_brewed("squall"))
	assert_true(company.has_brewed("sun_shower"))
	assert_false(company.has_brewed("hail"))
	assert_eq(company.town.size(), 12)
	assert_eq(company.town_level("depot"), 1)
	assert_eq(company.town_level("windmill"), 2)
	assert_eq(company.town_level("glasshouse"), 0)
	assert_eq(company.town_level("harbour_steps"), 0)
	assert_eq(company.shifts_worked, 9)
	assert_eq(company.inspections_passed, 0)
	assert_eq(company.inspections_failed, 0)
	assert_eq(company.forms_filed, 0)
	print("company: company_v0.json -> version %d, money %d, yard %d, still %d, rope_rack %d, sun %s, frost %s, almanac %d, depot %d, windmill %d, shifts_worked %d, inspections %d/%d, forms %d" % [company.to_dict()["version"], company.money, company.upgrade_level("yard"), company.upgrade_level("still"), company.upgrade_level("rope_rack"), company.owns_permit("sun"), company.owns_permit("frost"), company.almanac.size(), company.town_level("depot"), company.town_level("windmill"), company.shifts_worked, company.inspections_passed, company.inspections_failed, company.forms_filed])


func test_version_0_migration_keeps_starts_owned_permits_when_unlisted() -> void:
	var raw: Variant = _read_fixture(V0_SAMPLE)
	if typeof(raw) != TYPE_DICTIONARY:
		assert_true(false, "fixture is an object")
		return
	var sample: Dictionary = raw
	sample["permits"] = ["sun"]
	sample["upgrades"] = {}
	sample["town"] = {}
	var load: Company.Load = Company.from_dict(_content, sample)
	assert_true(load.is_ok(), "reason %s: %s" % [load.reason_key, load.detail])
	if load.company == null:
		return
	assert_true(load.company.owns_permit("drizzle"), "starts_owned keeps drizzle")
	assert_true(load.company.owns_permit("breeze"), "starts_owned keeps breeze")
	assert_true(load.company.owns_permit("sun"), "listed permit is kept")
	assert_false(load.company.owns_permit("frost"))
	assert_eq(load.company.upgrade_level("yard"), 0)
	assert_eq(load.company.town_level("depot"), 0)
	assert_eq(load.company.money, 480)


func test_a_version_1_file_without_its_version_key_keeps_everything() -> void:
	var data: Dictionary = _example().to_dict()
	data.erase("version")
	var load: Company.Load = Company.from_dict(_content, data)
	assert_true(load.is_ok(), "reason %s: %s" % [load.reason_key, load.detail])
	if load.company == null:
		return
	var company: Company = load.company
	assert_eq(company.money, 1234)
	assert_eq(company.upgrade_level("yard"), 2)
	assert_eq(company.upgrade_level("still"), 1)
	assert_true(company.owns_permit("sun"))
	assert_true(company.owns_permit("thunder"))
	assert_false(company.owns_permit("frost"))
	assert_eq(company.almanac.size(), 2)
	assert_eq(company.town_level("depot"), 3)
	assert_eq(company.town_level("windmill"), 1)
	assert_eq(company.shifts_worked, 7)
	assert_eq(company.inspections_passed, 2)
	assert_eq(company.inspections_failed, 1)
	assert_eq(company.forms_filed, 1)
	print("company: version 1 file without its version key -> money %d, shifts_worked %d, inspections %d/%d, forms %d" % [company.money, company.shifts_worked, company.inspections_passed, company.inspections_failed, company.forms_filed])


func test_a_file_from_a_newer_version_is_refused_with_a_reason() -> void:
	var data: Dictionary = _example().to_dict()
	data["version"] = Company.VERSION + 1
	_assert_refused(data, "save.reason.newer_version", "version 2 is newer than 1")
	data["version"] = 7
	_assert_refused(data, "save.reason.newer_version", "version 7 is newer than 1")
	assert_eq(_content.text("save.reason.newer_version"), "The save file was written by a newer version of the game.")


func test_json_that_is_not_an_object_is_refused_with_a_reason() -> void:
	_assert_refused([1, 2, 3], "save.reason.not_an_object", "expected an object")
	_assert_refused("a company", "save.reason.not_an_object", "expected an object")
	_assert_refused(42, "save.reason.not_an_object", "expected an object")
	_assert_refused(null, "save.reason.not_an_object", "expected an object")


func test_data_of_the_wrong_shape_is_refused_with_a_reason() -> void:
	var missing_money: Dictionary = _example().to_dict()
	missing_money.erase("money")
	_assert_refused(missing_money, "save.reason.wrong_shape", "money")

	var bad_money: Dictionary = _example().to_dict()
	bad_money["money"] = "plenty"
	_assert_refused(bad_money, "save.reason.wrong_shape", "money")

	var negative_money: Dictionary = _example().to_dict()
	negative_money["money"] = -5
	_assert_refused(negative_money, "save.reason.wrong_shape", "money")

	var fractional_money: Dictionary = _example().to_dict()
	fractional_money["money"] = 12.5
	_assert_refused(fractional_money, "save.reason.wrong_shape", "money")

	var bad_version: Dictionary = _example().to_dict()
	bad_version["version"] = "one"
	_assert_refused(bad_version, "save.reason.wrong_shape", "version")

	var upgrade_too_high: Dictionary = _example().to_dict()
	var no_upgrades: Dictionary = upgrade_too_high["upgrades"]
	no_upgrades["yard"] = 4
	_assert_refused(upgrade_too_high, "save.reason.wrong_shape", "upgrades.yard")

	var unknown_upgrade: Dictionary = _example().to_dict()
	var extra_upgrade: Dictionary = unknown_upgrade["upgrades"]
	extra_upgrade["volcano"] = 1
	_assert_refused(unknown_upgrade, "save.reason.wrong_shape", "upgrades.volcano")

	var permit_not_bool: Dictionary = _example().to_dict()
	var permit_map: Dictionary = permit_not_bool["permits"]
	permit_map["sun"] = 1
	_assert_refused(permit_not_bool, "save.reason.wrong_shape", "permits.sun")

	var unknown_permit: Dictionary = _example().to_dict()
	var extra_permit: Dictionary = unknown_permit["permits"]
	extra_permit["hail"] = true
	_assert_refused(unknown_permit, "save.reason.wrong_shape", "permits.hail")

	var unknown_blend: Dictionary = _example().to_dict()
	unknown_blend["almanac"] = ["volcano"]
	_assert_refused(unknown_blend, "save.reason.wrong_shape", "almanac")

	var town_too_high: Dictionary = _example().to_dict()
	var town_map: Dictionary = town_too_high["town"]
	town_map["depot"] = 4
	_assert_refused(town_too_high, "save.reason.wrong_shape", "town.depot")

	var missing_counter: Dictionary = _example().to_dict()
	var counters: Dictionary = missing_counter["counters"]
	counters.erase("shifts_worked")
	_assert_refused(missing_counter, "save.reason.wrong_shape", "counters.shifts_worked")

	var empty_object: Dictionary = {}
	_assert_refused(empty_object, "save.reason.wrong_shape", "money")


func test_every_key_a_result_can_return_has_text_in_the_strings_file() -> void:
	assert_eq(Company.REASON_NOT_ENOUGH_MONEY, "company.reason.not_enough_money")
	assert_eq(Company.REASON_UPGRADE_MAXED, "company.reason.upgrade_maxed")
	assert_eq(Company.REASON_PERMIT_OWNED, "company.reason.permit_owned")
	assert_eq(Company.REASON_UNKNOWN_UPGRADE, "company.reason.unknown_upgrade")
	assert_eq(Company.REASON_UNKNOWN_PERMIT, "company.reason.unknown_permit")
	assert_eq(Company.REASON_NOT_AN_OBJECT, "save.reason.not_an_object")
	assert_eq(Company.REASON_NEWER_VERSION, "save.reason.newer_version")
	assert_eq(Company.REASON_WRONG_SHAPE, "save.reason.wrong_shape")
	assert_eq(CompanyStore.REASON_NOT_READABLE, "save.reason.not_readable")
	assert_eq(CompanyStore.REASON_NOT_JSON, "save.reason.not_json")
	assert_eq(CompanyStore.REASON_WRITE_FAILED, "save.reason.write_failed")
	assert_eq(CompanyStore.NOTICE_NEW_COMPANY, "save.notice.new_company")
	assert_eq(CompanyStore.NOTICE_PREVIOUS_COPY, "save.notice.previous_copy")
	var keys: Array[String] = [
		"company.reason.not_enough_money",
		"company.reason.upgrade_maxed",
		"company.reason.permit_owned",
		"company.reason.unknown_upgrade",
		"company.reason.unknown_permit",
		"save.reason.not_an_object",
		"save.reason.newer_version",
		"save.reason.wrong_shape",
		"save.reason.not_readable",
		"save.reason.not_json",
		"save.reason.write_failed",
		"save.notice.new_company",
		"save.notice.previous_copy",
	]
	for key: String in keys:
		assert_true(_content.has_text(key), "missing string %s" % key)
		assert_ne(_content.text(key), "", "empty string %s" % key)
