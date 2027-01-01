class_name WearableDef
extends RefCounted
## One entry of content/wearables.json (ECONOMY 2 and 4). Wearables never affect
## play; they are name, slot and how they are obtained.

const SLOTS: Array[String] = ["umbrella", "hat", "sign"]
const WARNINGS: Array[String] = ["yellow", "amber", "red"]
const SOURCES: Array[String] = ["windfall", "store", "permit"]
const YELLOW_IDS: Array[int] = [1001, 1999]
const AMBER_IDS: Array[int] = [2001, 2999]
const RED_IDS: Array[int] = [3001, 3999]
const STORE_IDS: Array[int] = [4001, 4999]
const PERMIT_IDS: Array[int] = [5001, 5999]

var itemdef_id: int = 0
var id: String = ""
var name_key: String = ""
var tag_key: String = ""
var slot: String = ""
var warning: String = ""
var source: String = ""
var tradable: bool = false
var marketable: bool = false


static func warning_ids(warning_name: String) -> Array[int]:
	match warning_name:
		"yellow":
			return YELLOW_IDS
		"amber":
			return AMBER_IDS
		"red":
			return RED_IDS
		_:
			return []
