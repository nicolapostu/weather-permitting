class_name ContentError
extends RefCounted
## One problem found while loading content. It always names the file, the entry
## inside it and the field of that entry, so it can be read without the loader.

var file: String = ""
var entry: String = ""
var field: String = ""
var message: String = ""


func _init(p_file: String = "", p_entry: String = "", p_field: String = "", p_message: String = "") -> void:
	file = p_file
	entry = p_entry
	field = p_field
	message = p_message


func _to_string() -> String:
	return "%s: entry '%s': field '%s': %s" % [file, entry, field, message]
