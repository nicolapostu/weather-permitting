class_name WeatherDef
extends RefCounted
## content/weather.json: the six elements and the cloud mood scale.

var elements: Array[ElementDef] = []
var mood: MoodDef = null


func element(id: String) -> ElementDef:
	for element_def: ElementDef in elements:
		if element_def.id == id:
			return element_def
	return null
