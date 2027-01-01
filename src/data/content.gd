class_name Content
extends RefCounted
## Every definition the game reads from content/, already validated by
## ContentLoader. Read it through ContentLoadResult.content when is_ok().

var weather: WeatherDef = null
var blends: Array[BlendDef] = []
var tickets: TicketDefs = null
var addresses: Array[AddressDef] = []
var upgrades: Array[UpgradeDef] = []
var permits: Array[PermitDef] = []
var wearables: Array[WearableDef] = []
var tuning: TuningDef = null
var strings: Dictionary[String, String] = {}
## The same strings as Godot imported them, when the CSV file is not on disk.
## An exported build ships the imported translation and not the CSV, and an
## imported translation can be asked for a key but cannot list its keys.
var imported_strings: Translation = null


## Whether content/strings/en.csv has text for a key.
func has_text(key: String) -> bool:
	if strings.has(key):
		return true
	# Every key in the CSV has text (the loader says so), so no text means no key.
	return imported_strings != null and imported_strings.get_message(key) != ""


## The player-facing text for a key in content/strings/en.csv, or "" if absent.
func text(key: String) -> String:
	if strings.has(key):
		return strings[key]
	if imported_strings != null:
		return imported_strings.get_message(key)
	return ""


func blend(id: String) -> BlendDef:
	for blend_def: BlendDef in blends:
		if blend_def.id == id:
			return blend_def
	return null


func address(id: String) -> AddressDef:
	for address_def: AddressDef in addresses:
		if address_def.id == id:
			return address_def
	return null


func upgrade(id: String) -> UpgradeDef:
	for upgrade_def: UpgradeDef in upgrades:
		if upgrade_def.id == id:
			return upgrade_def
	return null


func permit(id: String) -> PermitDef:
	for permit_def: PermitDef in permits:
		if permit_def.id == id:
			return permit_def
	return null
