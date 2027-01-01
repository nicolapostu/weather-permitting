class_name BlendDef
extends RefCounted
## Two elements in the Still make one blend (DESIGN 10).

var id: String = ""
var name_key: String = ""
var quirk_key: String = ""
var elements: Array[String] = []
var launch: bool = false


func has_element(element_id: String) -> bool:
	return elements.has(element_id)
