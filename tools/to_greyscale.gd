extends SceneTree
## P2.2 helper: writes a greyscale copy of a PNG so the six ground states can
## be named by luminance alone.
## Run: godot --headless --path . -s res://tools/to_greyscale.gd -- <in.png> <out.png>
## Each pixel becomes Rec.709 luma (0.2126 R + 0.7152 G + 0.0722 B) in R, G and
## B; the alpha channel is kept as it was.


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: -- <in.png> <out.png>")
		quit(1)
		return
	var in_path: String = _resolve(args[0])
	var out_path: String = _resolve(args[1])
	var image: Image = Image.new()
	var err: Error = image.load(in_path)
	if err != OK:
		printerr("greyscale: cannot load '%s': %s" % [in_path, error_string(err)])
		quit(1)
		return
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var width: int = image.get_width()
	var height: int = image.get_height()
	var source: PackedByteArray = image.get_data()
	var grey: PackedByteArray = PackedByteArray()
	grey.resize(source.size())
	for pixel: int in width * height:
		var offset: int = pixel * 4
		var luma: int = clampi(roundi(0.2126 * float(source[offset]) + 0.7152 * float(source[offset + 1]) + 0.0722 * float(source[offset + 2])), 0, 255)
		grey[offset] = luma
		grey[offset + 1] = luma
		grey[offset + 2] = luma
		grey[offset + 3] = source[offset + 3]
	var out_image: Image = Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, grey)
	err = out_image.save_png(out_path)
	if err != OK:
		printerr("greyscale: cannot save '%s': %s" % [out_path, error_string(err)])
		quit(1)
		return
	print("greyscale: %s -> %s (%dx%d)" % [in_path, out_path, width, height])
	quit(0)


func _resolve(path: String) -> String:
	if path.is_absolute_path() or path.contains(":"):
		return path
	return ProjectSettings.globalize_path("res://").path_join(path)
