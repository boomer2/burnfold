extends Node
## Autoload `Data`: loads res://data/*.json once at startup through DataRegistry (M0-04).
## Every validation error is printed with push_error ("file: key: reason"). In debug builds the
## game stops at boot so broken data never reaches play; headless runs (CI) exit with code 1. Logic lives in game/core/data_registry.gd.

const DATA_DIR: String = "res://data"

var registry: DataRegistry = DataRegistry.new()


func _ready() -> void:
	if not registry.load_dir(DATA_DIR):
		for e: String in registry.errors:
			push_error("[Data] " + e)
		if DisplayServer.get_name() == "headless":
			# CI / headless boot: exit non-zero so the job turns red.
			get_tree().quit.call_deferred(1)
		# A failed assert stops this function in debug builds, so keep it last.
		assert(false, "[Data] %d data error(s) in %s, see log" % [registry.errors.size(), DATA_DIR])
	else:
		print("[Data] loaded %d categories from %s" % [registry.categories().size(), DATA_DIR])


func get_item(category: String, id: String) -> Dictionary:
	return registry.get_item(category, id)


func has_item(category: String, id: String) -> bool:
	return registry.has_item(category, id)


func ids(category: String) -> Array[String]:
	return registry.ids(category)
