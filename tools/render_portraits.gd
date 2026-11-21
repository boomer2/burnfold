extends SceneTree
## ISO-4b preview: crew portrait sheet (player looks 1-4 alive / fallen, enemy variants).
## Usage: godot --headless --path . -s res://tools/render_portraits.gd -- --out=PATH.png [--scale=4]


func _arg(prefix: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _init() -> void:
	var out: String = _arg("--out=", "user://portraits.png")
	var s: int = _arg("--scale=", "4").to_int()
	var img: Image = CrewPortraitPainter.sheet()
	img.resize(img.get_width() * s, img.get_height() * s, Image.INTERPOLATE_NEAREST)
	img.save_png(out)
	print("portraits -> ", out)
	quit()
