extends Control
## Minimal debug boot scene (M0-01). Full debug boot screen is M0-16.

const ENGINE_PIN: String = "4.7.2"

@onready var _title: Label = $Title


func _ready() -> void:
	var info: Dictionary = Engine.get_version_info()
	var ver: String = "%d.%d.%d" % [info["major"], info["minor"], info["patch"]]
	_title.text = tr("UI_GAME_TITLE")
	print("[boot] Burnfold M0 boot OK | Godot %s (pin %s) | viewport %s" % [
		ver, ENGINE_PIN, get_viewport_rect().size])
	if ver != ENGINE_PIN:
		push_warning("[boot] Godot version %s differs from pinned %s" % [ver, ENGINE_PIN])
