class_name Company
extends RefCounted
## P1.8: everything that is saved (DESIGN 9) and the rules to buy it.
## Pure: no file access, no clock and no randomness. Prices, ids and the
## starting permits come from Content. CompanyStore reads and writes it.
##
## A save carries the version it was written with. Migrations are small
## functions from version n to n+1; a file from a newer version than VERSION is
## refused, never migrated down.

## The save schema this build writes.
const VERSION: int = 1
## Larger than any whole number a save can carry with float precision.
const MAX_WHOLE: float = 1.0e15

## Purchase refusals; each is a key in content/strings/en.csv.
const REASON_NOT_ENOUGH_MONEY: String = "company.reason.not_enough_money"
const REASON_UPGRADE_MAXED: String = "company.reason.upgrade_maxed"
const REASON_PERMIT_OWNED: String = "company.reason.permit_owned"
const REASON_UNKNOWN_UPGRADE: String = "company.reason.unknown_upgrade"
const REASON_UNKNOWN_PERMIT: String = "company.reason.unknown_permit"
## Refusals from from_dict; each is a key in content/strings/en.csv.
const REASON_NOT_AN_OBJECT: String = "save.reason.not_an_object"
const REASON_NEWER_VERSION: String = "save.reason.newer_version"
const REASON_WRONG_SHAPE: String = "save.reason.wrong_shape"

## Bob the company has banked.
var money: int = 0
## Level of each depot upgrade, 0 to the upgrade's price count (3 in DESIGN 9).
var upgrades: Dictionary[String, int] = {}
## Whether each permit is owned; the starting permits come from starts_owned.
var permits: Dictionary[String, bool] = {}
## The Almanac: blend ids brewed at least once, sorted.
var almanac: Array[String] = []
## The town: level of each address, 0 neglected to the last look, thriving.
var town: Dictionary[String, int] = {}
## Counters the rules of DESIGN 9 grow: shifts worked in total, inspections
## passed and failed, and how many times Form 1 has been filed.
var shifts_worked: int = 0
var inspections_passed: int = 0
var inspections_failed: int = 0
var forms_filed: int = 0

var _content: Content = null


## What buy_upgrade and buy_permit return. When ok is false, reason_key is a key
## into content/strings/en.csv; cost is the bob paid, 0 when refused.
class Purchase:
	extends RefCounted

	var ok: bool = false
	var reason_key: String = ""
	var cost: int = 0


## What from_dict returns: the company, or reason_key and a technical detail
## saying why the data is not one. reason_key is a key into
## content/strings/en.csv.
class Load:
	extends RefCounted

	var company: Company = null
	var reason_key: String = ""
	var detail: String = ""

	func is_ok() -> bool:
		return company != null


## A new company: no money, every upgrade at 0, the permits with starts_owned,
## an empty Almanac and every address at level 0.
func _init(p_content: Content) -> void:
	assert(p_content != null, "Company needs Content")
	assert(p_content.tuning != null and p_content.tuning.town != null, "Company needs the town tuning from Content")
	_content = p_content
	for upgrade: UpgradeDef in _content.upgrades:
		upgrades[upgrade.id] = 0
	for permit: PermitDef in _content.permits:
		permits[permit.id] = permit.starts_owned
	for address: AddressDef in _content.addresses:
		town[address.id] = 0


## Banks pay handed in as a whole number of bob. P1.7's ShiftModel computes the
## pay; the company only keeps the total. A company never goes into debt: a
## negative amount, fines beyond a shift's pay, takes what there is and no more.
func pay_in(amount: int) -> void:
	money = maxi(0, money + amount)


## Level of an upgrade, or 0 for an unknown id.
func upgrade_level(id: String) -> int:
	return upgrades.get(id, 0)


## Price in bob of the next level of an upgrade, or -1 when the upgrade is
## unknown or already at its last level.
func next_upgrade_price(id: String) -> int:
	var def: UpgradeDef = _content.upgrade(id)
	if def == null:
		return -1
	var level: int = upgrades.get(id, 0)
	if level >= def.prices.size():
		return -1
	return def.prices[level]


## Buys the next level of upgrade id when the money is enough. Refuses with a
## reason key otherwise and changes nothing.
func buy_upgrade(id: String) -> Purchase:
	var result: Purchase = Purchase.new()
	var def: UpgradeDef = _content.upgrade(id)
	if def == null:
		result.reason_key = REASON_UNKNOWN_UPGRADE
		return result
	var level: int = upgrades.get(id, 0)
	if level >= def.prices.size():
		result.reason_key = REASON_UPGRADE_MAXED
		return result
	var price: int = def.prices[level]
	if money < price:
		result.reason_key = REASON_NOT_ENOUGH_MONEY
		return result
	money -= price
	upgrades[id] = level + 1
	result.ok = true
	result.cost = price
	return result


## Whether a permit is owned; false for an unknown id.
func owns_permit(id: String) -> bool:
	return permits.get(id, false)


## Buys a permit the company does not own when the money is enough. Refuses
## with a reason key otherwise and changes nothing.
func buy_permit(id: String) -> Purchase:
	var result: Purchase = Purchase.new()
	var def: PermitDef = _content.permit(id)
	if def == null:
		result.reason_key = REASON_UNKNOWN_PERMIT
		return result
	if permits.get(id, false):
		result.reason_key = REASON_PERMIT_OWNED
		return result
	var price: int = def.price
	if money < price:
		result.reason_key = REASON_NOT_ENOUGH_MONEY
		return result
	money -= price
	permits[id] = true
	result.ok = true
	result.cost = price
	return result


## Whether the Almanac records this blend.
func has_brewed(blend_id: String) -> bool:
	return almanac.has(blend_id)


## Records a blend in the Almanac. Returns true when it was not there before;
## false for an unknown blend or one already recorded.
func record_brew(blend_id: String) -> bool:
	if _content.blend(blend_id) == null:
		return false
	if almanac.has(blend_id):
		return false
	almanac.append(blend_id)
	almanac.sort()
	return true


## Level of an address in the town, or 0 for an unknown id.
func town_level(address_id: String) -> int:
	return town.get(address_id, 0)


## Sets an address's look from 0 to the last one, tuning.town.looks - 1. Returns
## false, changing nothing, for an unknown address or a level out of range.
func set_town_level(address_id: String, level: int) -> bool:
	if _content.address(address_id) == null:
		return false
	if level < 0 or level >= _content.tuning.town.looks:
		return false
	town[address_id] = level
	return true


## The company as save data: version 1, every id in content order, the Almanac
## sorted, so the same company always writes the same JSON.
func to_dict() -> Dictionary:
	var upgrades_out: Dictionary = {}
	for upgrade: UpgradeDef in _content.upgrades:
		upgrades_out[upgrade.id] = int(upgrades.get(upgrade.id, 0))
	var permits_out: Dictionary = {}
	for permit: PermitDef in _content.permits:
		permits_out[permit.id] = bool(permits.get(permit.id, false))
	var town_out: Dictionary = {}
	for address: AddressDef in _content.addresses:
		town_out[address.id] = int(town.get(address.id, 0))
	var almanac_out: Array[String] = []
	for blend_id: String in almanac:
		almanac_out.append(blend_id)
	almanac_out.sort()
	var counters: Dictionary = {}
	counters["shifts_worked"] = shifts_worked
	counters["inspections_passed"] = inspections_passed
	counters["inspections_failed"] = inspections_failed
	counters["forms_filed"] = forms_filed
	var data: Dictionary = {}
	data["version"] = VERSION
	data["money"] = money
	data["upgrades"] = upgrades_out
	data["permits"] = permits_out
	data["almanac"] = almanac_out
	data["town"] = town_out
	data["counters"] = counters
	return data


## Why this company could not be saved, or "" when its data would load again.
## The store writes nothing unless the reader would accept it.
func save_problem() -> String:
	var check: Load = from_dict(_content, to_dict())
	if check.is_ok():
		return ""
	return check.detail


## Reads the shape written by an earlier build: no version, no counters object,
## permits as an array of owned ids, and only the upgrades and addresses that
## were not 0. shifts_worked moves into counters; the other counters start at 0.
## A version 1 file that lost its version key keeps the counters it carries.
static func _migrate_0_to_1(content: Content, data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	out["version"] = 1
	out["money"] = data.get("money", null)
	var upgrades_in: Variant = data.get("upgrades", null)
	if typeof(upgrades_in) == TYPE_DICTIONARY:
		var source: Dictionary = upgrades_in
		var upgrades_out: Dictionary = {}
		for upgrade: UpgradeDef in content.upgrades:
			upgrades_out[upgrade.id] = source.get(upgrade.id, 0)
		for key: Variant in source.keys():
			if not upgrades_out.has(key):
				upgrades_out[key] = source[key]
		out["upgrades"] = upgrades_out
	else:
		out["upgrades"] = upgrades_in
	var permits_in: Variant = data.get("permits", null)
	if typeof(permits_in) == TYPE_ARRAY:
		var listed: Array = permits_in
		var permits_out: Dictionary = {}
		for permit: PermitDef in content.permits:
			permits_out[permit.id] = permit.starts_owned or listed.has(permit.id)
		out["permits"] = permits_out
	else:
		out["permits"] = permits_in
	out["almanac"] = data.get("almanac", null)
	var town_in: Variant = data.get("town", null)
	if typeof(town_in) == TYPE_DICTIONARY:
		var source_town: Dictionary = town_in
		var town_out: Dictionary = {}
		for address: AddressDef in content.addresses:
			town_out[address.id] = source_town.get(address.id, 0)
		for key: Variant in source_town.keys():
			if not town_out.has(key):
				town_out[key] = source_town[key]
		out["town"] = town_out
	else:
		out["town"] = town_in
	var counters: Dictionary = {}
	var counters_in: Variant = data.get("counters", null)
	if typeof(counters_in) == TYPE_DICTIONARY:
		var source_counters: Dictionary = counters_in
		counters["shifts_worked"] = source_counters.get("shifts_worked", 0)
		counters["inspections_passed"] = source_counters.get("inspections_passed", 0)
		counters["inspections_failed"] = source_counters.get("inspections_failed", 0)
		counters["forms_filed"] = source_counters.get("forms_filed", 0)
	else:
		counters["shifts_worked"] = data.get("shifts_worked", 0)
		counters["inspections_passed"] = 0
		counters["inspections_failed"] = 0
		counters["forms_filed"] = 0
	out["counters"] = counters
	return out


## The company a save file holds, or reason_key and detail saying why the data
## is not one. A file from a newer version is refused, never migrated down.
static func from_dict(content: Content, data: Variant) -> Load:
	var result: Load = Load.new()
	assert(content != null, "Company.from_dict needs Content")
	assert(content.tuning != null and content.tuning.town != null, "Company.from_dict needs the town tuning from Content")
	if typeof(data) != TYPE_DICTIONARY:
		return _fail(result, REASON_NOT_AN_OBJECT, "expected an object, got %s" % type_string(typeof(data)))
	var migrated: Dictionary = data
	var version: int = 0
	if migrated.has("version"):
		version = _whole(migrated["version"], 0)
		if version < 0:
			return _fail(result, REASON_WRONG_SHAPE, "version: expected a whole number of 0 or more, got %s" % str(migrated["version"]))
	if version > VERSION:
		return _fail(result, REASON_NEWER_VERSION, "version %d is newer than %d" % [version, VERSION])
	while version < VERSION:
		match version:
			0:
				migrated = _migrate_0_to_1(content, migrated)
			_:
				return _fail(result, REASON_WRONG_SHAPE, "no migration from version %d" % version)
		version += 1
	return _from_v1(content, migrated, result)


static func _from_v1(content: Content, data: Dictionary, result: Load) -> Load:
	var version: int = _whole(data.get("version", null), 1)
	if version != VERSION:
		return _fail(result, REASON_WRONG_SHAPE, "version: expected %d, got %s" % [VERSION, str(data.get("version", null))])
	if not data.has("money"):
		return _fail(result, REASON_WRONG_SHAPE, "money: missing")
	var money_value: int = _whole(data["money"], 0)
	if money_value < 0:
		return _fail(result, REASON_WRONG_SHAPE, "money: expected a whole number of 0 or more, got %s" % str(data["money"]))
	var upgrades_in: Variant = data.get("upgrades", null)
	if typeof(upgrades_in) != TYPE_DICTIONARY:
		return _fail(result, REASON_WRONG_SHAPE, "upgrades: expected an object, got %s" % str(upgrades_in))
	var source_upgrades: Dictionary = upgrades_in
	var levels: Dictionary[String, int] = {}
	for upgrade: UpgradeDef in content.upgrades:
		if not source_upgrades.has(upgrade.id):
			return _fail(result, REASON_WRONG_SHAPE, "upgrades.%s: missing" % upgrade.id)
		var level: int = _whole(source_upgrades[upgrade.id], 0)
		if level < 0 or level > upgrade.prices.size():
			return _fail(result, REASON_WRONG_SHAPE, "upgrades.%s: expected a whole number from 0 to %d, got %s" % [upgrade.id, upgrade.prices.size(), str(source_upgrades[upgrade.id])])
		levels[upgrade.id] = level
	for key: Variant in source_upgrades.keys():
		if content.upgrade(str(key)) == null:
			return _fail(result, REASON_WRONG_SHAPE, "upgrades.%s: unknown upgrade" % str(key))
	var permits_in: Variant = data.get("permits", null)
	if typeof(permits_in) != TYPE_DICTIONARY:
		return _fail(result, REASON_WRONG_SHAPE, "permits: expected an object, got %s" % str(permits_in))
	var source_permits: Dictionary = permits_in
	var owned: Dictionary[String, bool] = {}
	for permit: PermitDef in content.permits:
		if not source_permits.has(permit.id):
			return _fail(result, REASON_WRONG_SHAPE, "permits.%s: missing" % permit.id)
		if typeof(source_permits[permit.id]) != TYPE_BOOL:
			return _fail(result, REASON_WRONG_SHAPE, "permits.%s: expected true or false, got %s" % [permit.id, str(source_permits[permit.id])])
		owned[permit.id] = bool(source_permits[permit.id])
	for key: Variant in source_permits.keys():
		if content.permit(str(key)) == null:
			return _fail(result, REASON_WRONG_SHAPE, "permits.%s: unknown permit" % str(key))
	var almanac_in: Variant = data.get("almanac", null)
	if typeof(almanac_in) != TYPE_ARRAY:
		return _fail(result, REASON_WRONG_SHAPE, "almanac: expected an array, got %s" % str(almanac_in))
	var source_almanac: Array = almanac_in
	var brewed: Array[String] = []
	for item: Variant in source_almanac:
		if typeof(item) != TYPE_STRING:
			return _fail(result, REASON_WRONG_SHAPE, "almanac: expected blend ids, got %s" % str(item))
		var blend_id: String = item
		if content.blend(blend_id) == null:
			return _fail(result, REASON_WRONG_SHAPE, "almanac: unknown blend '%s'" % blend_id)
		if brewed.has(blend_id):
			return _fail(result, REASON_WRONG_SHAPE, "almanac: duplicate blend '%s'" % blend_id)
		brewed.append(blend_id)
	brewed.sort()
	var town_in: Variant = data.get("town", null)
	if typeof(town_in) != TYPE_DICTIONARY:
		return _fail(result, REASON_WRONG_SHAPE, "town: expected an object, got %s" % str(town_in))
	var source_town: Dictionary = town_in
	var looks: Dictionary[String, int] = {}
	for address: AddressDef in content.addresses:
		if not source_town.has(address.id):
			return _fail(result, REASON_WRONG_SHAPE, "town.%s: missing" % address.id)
		var look: int = _whole(source_town[address.id], 0)
		if look < 0 or look >= content.tuning.town.looks:
			return _fail(result, REASON_WRONG_SHAPE, "town.%s: expected a whole number from 0 to %d, got %s" % [address.id, content.tuning.town.looks - 1, str(source_town[address.id])])
		looks[address.id] = look
	for key: Variant in source_town.keys():
		if content.address(str(key)) == null:
			return _fail(result, REASON_WRONG_SHAPE, "town.%s: unknown address" % str(key))
	var counters_in: Variant = data.get("counters", null)
	if typeof(counters_in) != TYPE_DICTIONARY:
		return _fail(result, REASON_WRONG_SHAPE, "counters: expected an object, got %s" % str(counters_in))
	var source_counters: Dictionary = counters_in
	var counter_names: Array[String] = ["shifts_worked", "inspections_passed", "inspections_failed", "forms_filed"]
	var counters: Dictionary[String, int] = {}
	for name: String in counter_names:
		if not source_counters.has(name):
			return _fail(result, REASON_WRONG_SHAPE, "counters.%s: missing" % name)
		var count: int = _whole(source_counters[name], 0)
		if count < 0:
			return _fail(result, REASON_WRONG_SHAPE, "counters.%s: expected a whole number of 0 or more, got %s" % [name, str(source_counters[name])])
		counters[name] = count
	var company: Company = Company.new(content)
	company.money = money_value
	company.upgrades = levels
	company.permits = owned
	company.almanac = brewed
	company.town = looks
	company.shifts_worked = counters["shifts_worked"]
	company.inspections_passed = counters["inspections_passed"]
	company.inspections_failed = counters["inspections_failed"]
	company.forms_filed = counters["forms_filed"]
	result.company = company
	result.reason_key = ""
	result.detail = ""
	return result


static func _fail(result: Load, reason_key: String, detail: String) -> Load:
	result.company = null
	result.reason_key = reason_key
	result.detail = detail
	return result


## A whole number of at least minimum as an int, or -1 when value is not one.
static func _whole(value: Variant, minimum: int) -> int:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return -1
	var number: float = float(value)
	if not is_finite(number) or number != floor(number) or number < float(minimum) or number > MAX_WHOLE:
		return -1
	return int(number)
