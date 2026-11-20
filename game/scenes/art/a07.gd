extends "res://game/scenes/art/a03.gd"
## Art-07 enemy character sprites over the A-03c warship room.
## Troopers keep their places; the east firer and the walker become a station guard and a
## bounty target, and a syndicate thug and a Turgan bruiser join the room.
##   godot --path . res://game/scenes/art/a07.tscn -- --screenshot=/abs.png --screenshot-scale=N
## Not wired to the playable CQB screen (that swap is A-09).


func _build_ui() -> void:
	super._build_ui()
	# Retitle so a screenshot of this scene is not labelled as A-03.
	for n: Node in get_children():
		if n is Label and (n as Label).text == tr("UI_A03_TITLE"):
			(n as Label).text = tr("UI_A07_TITLE")


func _build_diorama() -> void:
	super._build_diorama()
	var origin: Vector2 = Vector2(48, 120)
	# East firer -> station guard, still shooting west across the cover.
	_rebind(_firers[1], "station_guard", 270.0, "fire")
	# Walker along the east wall -> bounty target (yellow scarf).
	_rebind(_walker, "bounty_target_c", 0.0, "walk")
	# New hostiles, south of the mid-room cover so they read in the 1x frame.
	var thug: CharacterSprite = _unit("syndicate_thug", origin + Vector2(2.2 * TILE, 5.7 * TILE))
	thug.set_facing_yaw(90.0)
	thug.play("idle")
	var bruiser: CharacterSprite = _unit("turgan_bruiser", origin + Vector2(11.2 * TILE, 5.55 * TILE))
	bruiser.set_facing_yaw(270.0)
	bruiser.play("walk", true)
	# Restart the guard's fire so the muzzle flash follows the new sheet.
	_start_fire(_firers[1])
	if _flashes.size() >= 2:
		_flashes[1].position = _firers[1].position + _firers[1].muzzle_offset()


func _rebind(spr: CharacterSprite, sheet: String, yaw: float, anim: String) -> void:
	spr.setup(sheet, true)
	spr.light_mask = UNIT_LIGHT_LAYER
	spr.set_facing_yaw(yaw)
	spr.play(anim, true)
