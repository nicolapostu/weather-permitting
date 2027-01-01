class_name ContentLoadResult
extends RefCounted
## What ContentLoader returns. When errors is empty, content holds every
## definition. When it is not, content is partial: read the errors, not the data.

var content: Content = null
var errors: Array[ContentError] = []


func is_ok() -> bool:
	return errors.is_empty()


func messages() -> Array[String]:
	var out: Array[String] = []
	for error: ContentError in errors:
		out.append(str(error))
	return out
