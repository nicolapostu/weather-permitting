class_name TuningFile
extends RefCounted
## P2.9: reads the text of content/tuning.json as a JSON document and lists
## every numeric leaf with its path ("cloud_sizes[1].radius_m") and the exact
## character span of that number in the text. Replacing one number returns a
## new text with only that span changed: nothing is re-serialised, so git diff
## shows one value. Node-free.

const MAX_DECIMALS: int = 3


class Leaf:
	extends RefCounted
	## One numeric leaf of the JSON text.

	## Property path: object keys joined by dots, array elements in brackets.
	var path: String = ""
	## Character span of the number in the source text: start inclusive, end exclusive.
	var start: int = 0
	var end: int = 0
	## The number exactly as it appears in the text.
	var text: String = ""
	## True when the token has no fraction and no exponent: it stays whole.
	var is_integer: bool = false
	var value: float = 0.0


class Edit:
	extends RefCounted
	## The outcome of replacing one number. On refusal, ok is false, text is the
	## source text unchanged and message says why.

	var ok: bool = false
	var text: String = ""
	var message: String = ""

var _source: String = ""
var _leaves: Array[Leaf] = []
var _index: int = 0
var _ok: bool = true


func _init(p_source: String = "") -> void:
	_source = p_source
	_scan()


## The text this file was made from.
func source() -> String:
	return _source


## True when the whole text scanned as JSON. When it did not, leaves() is empty.
func is_valid() -> bool:
	return _ok


## Every numeric leaf, in file order.
func leaves() -> Array[Leaf]:
	return _leaves


## The leaf at path, or null when the path is not a numeric leaf.
func leaf(path: String) -> Leaf:
	for item: Leaf in _leaves:
		if item.path == path:
			return item
	return null


## A new text with the number at path replaced by value, refused with the text
## unchanged for an unknown path or a value that is not finite.
func replace(path: String, value: float) -> Edit:
	var found: Leaf = leaf(path)
	if found == null:
		return _refused("unknown path '%s'" % path)
	return replace_span(found.start, found.end, value)


## A new text with the number in span start..end (end exclusive) replaced by
## value, refused with the text unchanged when the span no longer holds one of
## the numeric leaves of this text.
func replace_span(start: int, end: int, value: float) -> Edit:
	var target: Leaf = null
	for item: Leaf in _leaves:
		if item.start == start and item.end == end:
			target = item
			break
	if target == null or start < 0 or end > _source.length() or end <= start:
		return _refused("span %d..%d no longer holds a number" % [start, end])
	if not is_number_token(_source.substr(start, end - start)):
		return _refused("span %d..%d no longer holds a number" % [start, end])
	if not is_finite(value):
		return _refused("value for '%s' is not a finite number" % target.path)
	var replacement: String = format_number(value, target.is_integer)
	var out: Edit = Edit.new()
	out.ok = true
	out.text = _source.substr(0, start) + replacement + _source.substr(end)
	return out


## The text for a new value: an integer leaf stays whole with no decimal point
## added, a float leaf keeps a decimal point and at most three decimals.
static func format_number(value: float, is_integer: bool) -> String:
	if is_integer:
		return str(int(roundf(value)))
	var shown: float = value
	if shown == 0.0:
		shown = 0.0
	var out: String = ("%." + str(MAX_DECIMALS) + "f") % shown
	var dot: int = out.find(".")
	if dot >= 0:
		while out.length() > dot + 2 and out.ends_with("0"):
			out = out.substr(0, out.length() - 1)
	return out


## True when the whole text is one JSON number token (sign, fraction and
## exponent allowed).
static func is_number_token(token: String) -> bool:
	if token == "":
		return false
	return number_end(token, 0) == token.length()


## The index just past the JSON number starting at start, or -1 when no JSON
## number starts there.
static func number_end(text: String, start: int) -> int:
	var index: int = start
	var total: int = text.length()
	if index >= total:
		return -1
	if text[index] == "-":
		index += 1
	if index >= total:
		return -1
	var ch: String = text[index]
	if ch == "0":
		index += 1
	elif is_digit(ch):
		index += 1
		while index < total and is_digit(text[index]):
			index += 1
	else:
		return -1
	if index < total and text[index] == ".":
		index += 1
		if index >= total or not is_digit(text[index]):
			return -1
		while index < total and is_digit(text[index]):
			index += 1
	if index < total and (text[index] == "e" or text[index] == "E"):
		index += 1
		if index < total and (text[index] == "+" or text[index] == "-"):
			index += 1
		if index >= total or not is_digit(text[index]):
			return -1
		while index < total and is_digit(text[index]):
			index += 1
	return index


static func is_digit(ch: String) -> bool:
	return "0123456789".contains(ch)


static func is_hex(ch: String) -> bool:
	return "0123456789abcdefABCDEF".contains(ch)


func _refused(message: String) -> Edit:
	var out: Edit = Edit.new()
	out.ok = false
	out.text = _source
	out.message = message
	return out


func _scan() -> void:
	_leaves.clear()
	_index = 0
	_ok = true
	_skip_space()
	if _index >= _source.length():
		_ok = false
		return
	_parse_value("")
	_skip_space()
	if _index != _source.length():
		_ok = false
	if not _ok:
		_leaves.clear()


func _skip_space() -> void:
	var total: int = _source.length()
	while _index < total:
		var ch: String = _source[_index]
		if ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
			_index += 1
		else:
			return


func _parse_value(path: String) -> void:
	_skip_space()
	var total: int = _source.length()
	if _index >= total:
		_ok = false
		return
	var ch: String = _source[_index]
	if ch == "{":
		_parse_object(path)
	elif ch == "[":
		_parse_array(path)
	elif ch == "\"":
		_parse_string()
	elif ch == "-" or is_digit(ch):
		_parse_number(path)
	elif ch == "t" or ch == "f" or ch == "n":
		_parse_literal()
	else:
		_ok = false


func _parse_object(path: String) -> void:
	_index += 1
	_skip_space()
	var total: int = _source.length()
	if _index < total and _source[_index] == "}":
		_index += 1
		return
	while _index < total:
		_skip_space()
		if _index >= total or _source[_index] != "\"":
			_ok = false
			return
		var key: String = _parse_string()
		if not _ok:
			return
		_skip_space()
		if _index >= total or _source[_index] != ":":
			_ok = false
			return
		_index += 1
		var child_path: String = key if path == "" else path + "." + key
		_parse_value(child_path)
		if not _ok:
			return
		_skip_space()
		if _index >= total:
			_ok = false
			return
		var ch: String = _source[_index]
		if ch == ",":
			_index += 1
		elif ch == "}":
			_index += 1
			return
		else:
			_ok = false
			return
	_ok = false


func _parse_array(path: String) -> void:
	_index += 1
	_skip_space()
	var total: int = _source.length()
	if _index < total and _source[_index] == "]":
		_index += 1
		return
	var element: int = 0
	while _index < total:
		_parse_value("%s[%d]" % [path, element])
		if not _ok:
			return
		element += 1
		_skip_space()
		if _index >= total:
			_ok = false
			return
		var ch: String = _source[_index]
		if ch == ",":
			_index += 1
		elif ch == "]":
			_index += 1
			return
		else:
			_ok = false
			return
	_ok = false


func _parse_string() -> String:
	_index += 1
	var out: String = ""
	var total: int = _source.length()
	while _index < total:
		var ch: String = _source[_index]
		if ch == "\"":
			_index += 1
			return out
		if ch == "\\":
			_index += 1
			if _index >= total:
				_ok = false
				return out
			var escape: String = _source[_index]
			_index += 1
			if escape == "\"" or escape == "\\" or escape == "/":
				out += escape
			elif escape == "b":
				out += String.chr(8)
			elif escape == "f":
				out += String.chr(12)
			elif escape == "n":
				out += "\n"
			elif escape == "r":
				out += "\r"
			elif escape == "t":
				out += "\t"
			elif escape == "u":
				if _index + 4 > total:
					_ok = false
					return out
				var hex: String = _source.substr(_index, 4)
				if not is_hex(hex[0]) or not is_hex(hex[1]) or not is_hex(hex[2]) or not is_hex(hex[3]):
					_ok = false
					return out
				out += String.chr(hex.hex_to_int())
				_index += 4
			else:
				_ok = false
				return out
		else:
			out += ch
			_index += 1
	_ok = false
	return out


func _parse_literal() -> void:
	var words: Array[String] = ["true", "false", "null"]
	for word: String in words:
		if _source.substr(_index, word.length()) == word:
			_index += word.length()
			return
	_ok = false


func _parse_number(path: String) -> void:
	var start: int = _index
	var end: int = number_end(_source, start)
	if end < 0:
		_ok = false
		return
	var token: String = _source.substr(start, end - start)
	var parsed: Variant = JSON.parse_string(token)
	var found: Leaf = Leaf.new()
	found.path = path
	found.start = start
	found.end = end
	found.text = token
	found.is_integer = token.find(".") < 0 and token.find("e") < 0 and token.find("E") < 0
	found.value = float(parsed)
	_leaves.append(found)
	_index = end
