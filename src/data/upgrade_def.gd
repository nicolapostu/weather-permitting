class_name UpgradeDef
extends RefCounted
## One of the six depot upgrades. prices holds one bob price per level (DESIGN 9).

var id: String = ""
var name_key: String = ""
var does_key: String = ""
var prices: Array[int] = []
