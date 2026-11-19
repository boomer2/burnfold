extends GutTest
## M0-01/M0-03 smoke tests: project settings match docs/M0_spec.md.


func test_engine_is_pinned_version() -> void:
	var info: Dictionary = Engine.get_version_info()
	assert_eq("%d.%d.%d" % [info["major"], info["minor"], info["patch"]], "4.7.2")


func test_base_resolution_is_640x360() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 640)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 360)


func test_integer_scaling_and_nearest_filter() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/stretch/scale_mode"), "integer")
	assert_eq(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter"), 0)


func test_autoload_placeholders_exist() -> void:
	for name: String in ["Data", "Rng", "GameClock", "Saves"]:
		assert_true(ProjectSettings.has_setting("autoload/" + name), "autoload " + name)


func test_boot_scene_loads() -> void:
	var scene: PackedScene = load("res://game/scenes/boot/boot.tscn")
	assert_not_null(scene)
