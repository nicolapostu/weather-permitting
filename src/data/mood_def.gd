class_name MoodDef
extends RefCounted
## content/weather.json: the mood scale, its bands and what happens at the top.

var min_value: int = 0
var max_value: int = 0
var bands: Array[MoodBandDef] = []
var goes_off_at: int = 0
var release_share: float = 0.0
var release_s: float = 0.0
var thunder_strikes: int = 0
var after_goes_off: int = 0


func band(id: String) -> MoodBandDef:
	for band_def: MoodBandDef in bands:
		if band_def.id == id:
			return band_def
	return null


func band_for(mood: int) -> MoodBandDef:
	for band_def: MoodBandDef in bands:
		if mood >= band_def.low and mood <= band_def.high:
			return band_def
	return null
