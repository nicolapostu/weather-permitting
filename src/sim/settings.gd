class_name Settings
extends RefCounted
## P2.7b: the player's settings (DESIGN 4 and 13): the input device, the
## hearing sensitivity and whether clouds listen to voices. Pure data: no
## engine singletons, no file access. SettingsStore reads and writes it.

const MIN_SENSITIVITY: float = 0.5
const MAX_SENSITIVITY: float = 2.0
const DEFAULT_DEVICE: String = ""
const DEFAULT_SENSITIVITY: float = 1.0
const DEFAULT_LISTEN_TO_VOICES: bool = true

## The saved input device name; empty means the system default.
var device: String = DEFAULT_DEVICE
## Multiplies the tracker's relative level before the clouds and the meter
## hear it, clamped to MIN_SENSITIVITY..MAX_SENSITIVITY.
var sensitivity: float = DEFAULT_SENSITIVITY
## When false, no voice leaves Hearing: the clouds still hear pats and hums.
var listen_to_voices: bool = DEFAULT_LISTEN_TO_VOICES


## The plain dictionary written to settings.json.
func to_dict() -> Dictionary:
	return {
		"device": device,
		"sensitivity": sensitivity,
		"listen_to_voices": listen_to_voices,
	}


## Builds settings from parsed JSON data. A field of the wrong type falls back
## to its default, sensitivity is clamped to the allowed range, and a key that
## is not a setting is ignored. Data that is not a dictionary gives defaults.
static func from_dict(data: Variant) -> Settings:
	var settings: Settings = Settings.new()
	if not (data is Dictionary):
		return settings
	var dict: Dictionary = data as Dictionary
	var device_value: Variant = dict.get("device", null)
	if device_value is String:
		settings.device = device_value as String
	var sensitivity_value: Variant = dict.get("sensitivity", null)
	if sensitivity_value is float or sensitivity_value is int:
		var number: float = float(sensitivity_value)
		if is_finite(number):
			settings.sensitivity = clampf(number, MIN_SENSITIVITY, MAX_SENSITIVITY)
	var listen_value: Variant = dict.get("listen_to_voices", null)
	if listen_value is bool:
		settings.listen_to_voices = bool(listen_value)
	return settings
