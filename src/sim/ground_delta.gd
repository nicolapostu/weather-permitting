class_name GroundDelta
extends RefCounted
## The cells a GroundGrid changed since its last take_delta, with their new
## wet, temp and snow. ARCHITECTURE 7 sends one of these per ground message:
## 5 bytes a cell once packed (cell index, wet, temp, snow).

var cells: PackedInt32Array = PackedInt32Array()
var wet: PackedInt32Array = PackedInt32Array()
var temp: PackedInt32Array = PackedInt32Array()
var snow: PackedInt32Array = PackedInt32Array()


## How many cells this delta carries. The four arrays are the same length.
func size() -> int:
	return cells.size()


func is_empty() -> bool:
	return cells.is_empty()
