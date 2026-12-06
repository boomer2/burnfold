extends Control
## M2-09 / A-08 ship-combat screen. Mutates combat only through ShipCombat.apply (T1).
##   --seed=N  --locale=ko  --screenshot=/abs/path.png  --screenshot-scale=N --screenshot-window
##   --cursor=room --aim=room   view-only room cursors for shots
##   --demo-battle  --screenshot-ticks=N   mid-battle snapshot (visual only; sim numbers unchanged for play)
##   --tip-at=x,y   force a HUD tooltip at a screen point (screenshots)
##   --radiators=on|off   view-only shots (fins out/in)
##   --crew=ID   ISO-4b: crew member picked in the roster (view only)

const ACTIONS: Array[String] = [
	"ship_cursor_up", "ship_cursor_down", "ship_cursor_left", "ship_cursor_right",
	"ship_power_up", "ship_power_down", "ship_next_system", "ship_prev_system",
	"ship_focus", "ship_fire", "ship_pause", "ship_radiators", "ship_crew", "ship_cancel",
	"pause",
]

var combat: ShipCombat
var player_cursor: String = "bridge"
var aim_cursor: String = "fold"
var focus_enemy: bool = false
## ISO-4b: crew member picked in the roster (empty = none). Crew assignment prefers them.
var selected_crew: String = ""
var live: bool = true
var auto_transition: bool = true
var last_apply: Dictionary = {}
var log_lines: Array[String] = []
## SH-UI3: visual playback rate (1, 2 or 3). Sim ticks are the same; only wall-clock speed changes.
var playback_speed: int = 1

var _accum: float = 0.0
var _stick_cool: float = 0.0
var _map: ShipMapView
var _hud: Label
var _log: Label
var _prompt: Label
var _paused_badge: Label
var _ship_hud: ShipHud
var _backdrop: ShipBackdrop


func _ready() -> void:
	_build()
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n != null and l10n.has_signal("locale_changed"):
		l10n.locale_changed.connect(func(_l: String) -> void: refresh())
	if combat == null:
		var reg: DataRegistry = _registry()
		if reg != null:
			var seed_value: int = _arg("--seed=").to_int() if _arg("--seed=") != "" else ShipPlay.seed_value
			start_combat(reg, ShipPlay.PLAYER_ID, ShipPlay.ENEMY_ID, seed_value)
	if combat != null and (_has_arg("--demo-battle") or _arg("--screenshot-ticks=") != ""):
		var ticks: int = 20
		if _arg("--screenshot-ticks=") != "":
			ticks = maxi(0, _arg("--screenshot-ticks=").to_int())
		prepare_demo_battle(ticks)
	# Screenshot-only view flags (A-10): which room each panel has selected.
	if combat != null and _arg("--cursor=") != "" and combat.player.rooms.has(_arg("--cursor=")):
		player_cursor = _arg("--cursor=")
		refresh()
	if combat != null and combat.enemy != null and _arg("--aim=") != "" and combat.enemy.rooms.has(_arg("--aim=")):
		aim_cursor = _arg("--aim=")
		refresh()
	# A-12 screenshot-only: show both ships with radiators deployed (visual check of the fins).
	if combat != null and (_arg("--radiators=") == "on" or _arg("--radiators=") == "off"):
		var out: bool = _arg("--radiators=") == "on"
		combat.player_heat.radiators_deployed = out
		if combat.enemy_heat != null:
			combat.enemy_heat.radiators_deployed = out
		refresh()
	# SH-FURN screenshot-only: --fx-demo=flight|impact freezes a mid-volley frame (all three weapon kinds).
	if _map != null and _arg("--fx-demo=") != "":
		_map.demo_fx = _arg("--fx-demo=")
	# ISO-2 screenshot-only: light fires / open breaches, e.g. --hazards=player:life:fire,enemy:reactor:breach
	if combat != null and _arg("--hazards=") != "":
		for spec: String in _arg("--hazards=").split(","):
			var parts: PackedStringArray = spec.split(":")
			if parts.size() != 3:
				continue
			var hz: ShipHazards = combat.enemy_hazards if parts[0] == "enemy" else combat.player_hazards
			if hz == null:
				continue
			if parts[2] == "fire":
				hz.ignite(parts[1])
			elif parts[2] == "breach":
				hz.breach(parts[1])
		refresh()
	# ISO-4 screenshot-only: lock the first enemy gun on a player room (shows the danger marker).
	if combat != null and combat.enemy_weapons != null and _arg("--danger=") != "" and combat.player.rooms.has(_arg("--danger=")):
		var ids: Array[String] = combat.enemy_weapons.mount_ids()
		if not ids.is_empty():
			var cap: int = int(combat.enemy.rooms[ids[0]].get("power_cap", 1))
			combat.enemy.reactor_power += cap  # screenshot only: spare power so the gun can lock
			combat.enemy.set_power(ids[0], cap)
			combat.enemy_weapons.begin_charge(ids[0], _arg("--danger="))
		refresh()
	# ISO-4b screenshot-only: a crew member picked in the roster, e.g. --crew=crew_b
	if combat != null and _arg("--crew=") != "":
		select_crew(_arg("--crew="))
	var shot: String = _arg("--screenshot=")
	if _ship_hud != null and _arg("--tip-at=") != "":
		var parts: PackedStringArray = _arg("--tip-at=").split(",")
		if parts.size() == 2:
			_ship_hud.debug_hover = Vector2(parts[0].to_float(), parts[1].to_float())
			_ship_hud.queue_redraw()
	if DevScript.attach(self):  # SR-10 dev tools: --dump-state / --script=; paused, no auto-transition
		live = false
		auto_transition = false
	if shot != "":
		live = false
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()), _has_arg("--screenshot-window"))


func start_combat(reg: DataRegistry, player_id: String = "sparrow", enemy_id: String = "smuggler_runner", seed_value: int = 5) -> void:
	combat = ShipCombat.create(reg, player_id, enemy_id, seed_value)
	if combat == null:
		return
	combat.apply({"op": "pause"})
	ShipPlay.seed_value = seed_value
	player_cursor = _first_room(combat.player, "bridge")
	aim_cursor = _first_room(combat.enemy, "fold")
	focus_enemy = false
	log_lines.clear()
	last_apply = {}
	_accum = 0.0
	refresh()


func _registry() -> DataRegistry:
	var node: Node = get_node_or_null("/root/Data")
	if node != null and node.get("registry") != null:
		return node.registry as DataRegistry
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	return reg


func _build() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # else the root swallows clicks before _unhandled_input
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.05, 0.07)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_backdrop = ShipBackdrop.new()
	add_child(_backdrop)
	_map = ShipMapView.new()
	_map.set_anchors_preset(PRESET_FULL_RECT)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_map)
	_ship_hud = ShipHud.new()
	add_child(_ship_hud)
	# Hidden labels stay updated so existing HUD-string tests keep working.
	_paused_badge = _make_label(Vector2(8, 4), Vector2(200, 16))
	_hud = _make_label(Vector2(168, 4), Vector2(280, 16))
	_log = _make_label(Vector2(8, 292), Vector2(400, 44))
	_prompt = _make_label(Vector2(412, 292), Vector2(220, 44))


func _make_label(pos: Vector2, size: Vector2) -> Label:
	var l: Label = Label.new()
	l.position = pos
	l.size = size
	l.add_theme_font_size_override("font_size", 12)
	var loc: String = "en"
	if get_node_or_null("/root/L10n") != null:
		loc = Localization.match_supported(TranslationServer.get_locale())
	var font: FontFile = UiFonts.load_font(loc)
	if font != null:
		l.add_theme_font_override("font", font)
		if _map != null:
			_map.font = font
		if _ship_hud != null:
			_ship_hud.font = font
	l.visible = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _process(delta: float) -> void:
	if _stick_cool > 0.0:
		_stick_cool = maxf(0.0, _stick_cool - delta)
	if not live or combat == null or combat.paused or combat.is_resolved():
		return
	_accum += delta
	var step_s: float = 1.0 / float(maxi(1, combat.tick_hz) * clampi(playback_speed, 1, 3))
	var stepped: bool = false
	while _accum >= step_s and not combat.paused and not combat.is_resolved():
		_accum -= step_s
		combat.step(1)
		stepped = true
	if stepped:
		refresh()
		_maybe_finish()


func _unhandled_input(event: InputEvent) -> void:
	if handle_event(event):
		get_viewport().set_input_as_handled()


func handle_event(event: InputEvent) -> bool:
	if combat == null:
		return false
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		return _click((event as InputEventMouseButton).position)
	if event is InputEventJoypadMotion:
		return _stick(event as InputEventJoypadMotion)
	if not event.is_pressed() or event.is_echo():
		return false
	if event.is_action("ship_pause") or event.is_action("pause"):
		return _toggle_pause()
	if event.is_action("ship_cursor_up"):
		return _move_cursor(Vector2i(0, -1))
	if event.is_action("ship_cursor_down"):
		return _move_cursor(Vector2i(0, 1))
	if event.is_action("ship_cursor_left"):
		return _move_cursor(Vector2i(-1, 0))
	if event.is_action("ship_cursor_right"):
		return _move_cursor(Vector2i(1, 0))
	if event.is_action("ship_power_up"):
		return _nudge_power(1)
	if event.is_action("ship_power_down"):
		return _nudge_power(-1)
	if event.is_action("ship_next_system"):
		return _cycle_system(1)
	if event.is_action("ship_prev_system"):
		return _cycle_system(-1)
	if event.is_action("ship_focus"):
		focus_enemy = not focus_enemy
		refresh()
		return true
	if event.is_action("ship_fire"):
		return _fire_or_charge()
	if event.is_action("ship_radiators"):
		return _toggle_radiators()
	if event.is_action("ship_crew"):
		return _assign_crew()
	if event.is_action("ship_cancel"):
		focus_enemy = false
		refresh()
		return true
	return false


func _toggle_pause() -> bool:
	if combat.paused:
		last_apply = combat.apply({"op": "resume"})
	else:
		last_apply = combat.apply({"op": "pause"})
	_note("UI_SHIP_LOG_PAUSE" if combat.paused else "UI_SHIP_LOG_RESUME")
	refresh()
	return true


func _nudge_power(delta_power: int) -> bool:
	if focus_enemy:
		return false
	var ship: ShipState = combat.player
	if ship == null or not ship.rooms.has(player_cursor):
		return false
	var room: Dictionary = ship.rooms[player_cursor]
	var want: int = clampi(int(room["power"]) + delta_power, 0, int(room["power_cap"]))
	last_apply = combat.apply({"op": "set_power", "ship": "player", "room": player_cursor, "amount": want})
	_note("UI_SHIP_LOG_POWER")
	refresh()
	return bool(last_apply.get("ok", false))


func _fire_or_charge() -> bool:
	var guns: ShipWeapons = combat.player_weapons
	if guns == null:
		return false
	var mount: String = _selected_mount()
	if mount == "":
		return false
	if guns.is_charged(mount):
		last_apply = combat.apply({"op": "fire", "ship": "player", "room": mount})
		_note("UI_SHIP_LOG_FIRE")
	elif not guns.is_charging(mount):
		last_apply = combat.apply({
			"op": "begin_charge", "ship": "player", "room": mount, "target": aim_cursor
		})
		_note("UI_SHIP_LOG_AIM")
	else:
		return false
	refresh()
	return bool(last_apply.get("ok", false))


func _toggle_radiators() -> bool:
	if combat.player_heat == null:
		return false
	var want: bool = not combat.player_heat.radiators_deployed
	last_apply = combat.apply({"op": "set_radiators", "ship": "player", "deployed": want})
	_note("UI_SHIP_LOG_RADIATORS")
	refresh()
	return bool(last_apply.get("ok", false))


func _assign_crew() -> bool:
	if combat.player_crew == null:
		return false
	var crew_id: String = _idle_crew()
	if crew_id == "":
		return false
	last_apply = combat.apply({
		"op": "assign_crew", "ship": "player", "crew": crew_id, "task": "repair", "room": player_cursor
	})
	_note("UI_SHIP_LOG_CREW")
	refresh()
	return bool(last_apply.get("ok", false))


## ISO-4b: pick a crew member from the roster; the room cursor jumps to where they are.
func select_crew(cid: String) -> bool:
	if combat == null or combat.player_crew == null:
		return false
	var m: Dictionary = combat.player_crew.member(cid)
	if m.is_empty():
		return false
	selected_crew = cid
	focus_enemy = false
	var room: String = str(m.get("room", ""))
	if combat.player.rooms.has(room):
		player_cursor = room
	refresh()
	return true


func _idle_crew() -> String:
	if selected_crew != "":
		var sm: Dictionary = combat.player_crew.member(selected_crew)
		if not sm.is_empty() and bool(sm.get("alive", true)):
			return selected_crew
	var st: Dictionary = combat.player_crew.state_dict()
	var members: Array = st.get("members", [])
	for m_v: Variant in members:
		var m: Dictionary = m_v
		if bool(m.get("alive", true)) and str(m.get("task", "idle")) == "idle":
			return str(m.get("id", ""))
	return ""


func _selected_mount() -> String:
	var guns: ShipWeapons = combat.player_weapons
	if guns == null:
		return ""
	if guns.mount_ids().has(player_cursor):
		return player_cursor
	for rid: String in guns.mount_ids():
		return rid
	return ""


func _move_cursor(dir: Vector2i) -> bool:
	var ship: ShipState = combat.enemy if focus_enemy else combat.player
	if ship == null:
		return false
	var cur: String = aim_cursor if focus_enemy else player_cursor
	var nxt: String = _neighbor(ship, cur, dir)
	if nxt == "":
		return false
	if focus_enemy:
		aim_cursor = nxt
	else:
		player_cursor = nxt
	refresh()
	return true


func _cycle_system(step: int) -> bool:
	var ship: ShipState = combat.enemy if focus_enemy else combat.player
	if ship == null:
		return false
	var ids: Array[String] = []
	for rid: String in ship.rooms.keys():
		ids.append(rid)
	ids.sort()
	var cur: String = aim_cursor if focus_enemy else player_cursor
	var idx: int = ids.find(cur)
	if idx < 0:
		idx = 0
	var nxt: String = ids[(idx + step + ids.size()) % ids.size()]
	if focus_enemy:
		aim_cursor = nxt
	else:
		player_cursor = nxt
	refresh()
	return true


## Next room in `dir` on the one-deck floor plan: a linked room first (doors are the paths), else
## the nearest room of any kind in that direction. Empty when the cursor is already at the edge.
func _neighbor(ship: ShipState, room_id: String, dir: Vector2i) -> String:
	if not ship.rooms.has(room_id) or _map == null:
		return ""
	# ISO-1: centres are on screen, so arrows follow the screen (diagonal on the iso plan).
	var layout: Dictionary = _map.room_centers(ship, ship != combat.player)
	if not layout.has(room_id):
		return ""
	var here: Vector2 = layout[room_id]
	var linked: Array = ship.rooms[room_id].get("links", [])
	var best: String = ""
	var best_score: float = 1.0e9
	for pass_linked: bool in [true, false]:
		for rid: String in ship.rooms.keys():
			if rid == room_id or not layout.has(rid) or (pass_linked and not (rid in linked)):
				continue
			var delta: Vector2 = (layout[rid] as Vector2) - here
			var along: float = delta.x * float(dir.x) + delta.y * float(dir.y)
			var across: float = absf(delta.y) if dir.x != 0 else absf(delta.x)
			if along < 2.0 or across > along * 2.0:
				continue  # behind, or too far off the axis
			var score: float = along + across * 2.0
			if score < best_score or (is_equal_approx(score, best_score) and rid < best):
				best_score = score
				best = rid
		if best != "":
			return best
	return ""


func set_playback_speed(mult: int) -> bool:
	playback_speed = clampi(mult, 1, 3)
	refresh()
	return true


func _click(pos: Vector2) -> bool:
	if _ship_hud != null:
		var sp: String = _ship_hud.speed_at(pos)
		if sp == "pause":
			return _toggle_pause()
		if sp == "1" or sp == "2" or sp == "3":
			return set_playback_speed(sp.to_int())
		var room: String = _ship_hud.alert_at(pos)
		if room != "":
			player_cursor = room
			focus_enemy = false
			refresh()
			return true
	if _ship_hud != null:
		var cid: String = _ship_hud.crew_at(pos)
		if cid != "":
			return select_crew(cid)
	if _ship_hud != null:
		var sys: String = _ship_hud.system_at(pos)
		if sys != "":
			player_cursor = sys
			focus_enemy = false
			refresh()
			return true
	if _map == null:
		return false
	var hit: Dictionary = _map.room_at(pos)
	if hit.is_empty():
		return false
	if str(hit["ship"]) == "enemy":
		aim_cursor = str(hit["room"])
		focus_enemy = true
	else:
		player_cursor = str(hit["room"])
		focus_enemy = false
	refresh()
	return true


func _stick(ev: InputEventJoypadMotion) -> bool:
	if _stick_cool > 0.0:
		return false
	if ev.axis == 0 and ev.axis_value <= -0.5:
		_stick_cool = 0.18
		return _move_cursor(Vector2i(-1, 0))
	if ev.axis == 0 and ev.axis_value >= 0.5:
		_stick_cool = 0.18
		return _move_cursor(Vector2i(1, 0))
	if ev.axis == 1 and ev.axis_value <= -0.5:
		_stick_cool = 0.18
		return _move_cursor(Vector2i(0, -1))
	if ev.axis == 1 and ev.axis_value >= 0.5:
		_stick_cool = 0.18
		return _move_cursor(Vector2i(0, 1))
	return false


func aim_preview() -> Dictionary:
	var guns: ShipWeapons = combat.player_weapons if combat != null else null
	if guns == null:
		return {}
	var mount: String = _selected_mount()
	if mount == "":
		return {}
	return guns.preview(mount, aim_cursor)


func refresh() -> void:
	if _map != null:
		_map.combat = combat
		_map.player_cursor = player_cursor
		_map.aim_cursor = aim_cursor
		_map.focus_enemy = focus_enemy
		_map.selected_crew = selected_crew
		_map.queue_redraw()
	if combat == null:
		return
	if _paused_badge != null:
		_paused_badge.text = tr("UI_PAUSE") if combat.paused else ""
	if _hud != null:
		_hud.text = _hud_line()
	if _log != null:
		_log.text = "\n".join(log_lines)
	if _prompt != null:
		_prompt.text = tr("UI_SHIP_PROMPT")
	var loc: String = Localization.match_supported(TranslationServer.get_locale())
	var font: FontFile = UiFonts.load_font(loc)
	if font != null:
		if _map != null:
			_map.font = font
		if _ship_hud != null:
			_ship_hud.font = font
	if _ship_hud != null:
		_ship_hud.combat = combat
		_ship_hud.iso_layout = _map != null and _map.iso_layout()
		_ship_hud.player_cursor = player_cursor
		_ship_hud.aim_cursor = aim_cursor
		_ship_hud.focus_enemy = focus_enemy
		_ship_hud.selected_crew = selected_crew
		_ship_hud.log_lines = PackedStringArray(log_lines)
		_ship_hud.playback_speed = clampi(playback_speed, 1, 3)
		_ship_hud.queue_redraw()


func _hud_line() -> String:
	var hull: int = combat.player.hull if combat.player != null else 0
	var ehull: int = combat.enemy.hull if combat.enemy != null else 0
	var heat: int = combat.player_heat.heat_points() if combat.player_heat != null else 0
	var range_u: int = int(combat.pursuit.range_milli / 1000) if combat.pursuit != null else 0
	return "%s  %s" % [
		tr("UI_SHIP_HUD_HULL").format({"hp": str(hull), "max_hp": str(ehull)}),
		tr("UI_SHIP_HUD_RANGE_HEAT").format({"delta": str(range_u), "pct": str(heat)}),
	]


func _note(key: String) -> void:
	log_lines.append(tr(key))
	if log_lines.size() > 3:
		log_lines.pop_front()


func _first_room(ship: ShipState, preferred: String) -> String:
	if ship == null:
		return ""
	if ship.rooms.has(preferred):
		return preferred
	var ids: Array = ship.rooms.keys()
	ids.sort()
	return str(ids[0]) if not ids.is_empty() else ""



func pack_result() -> Dictionary:
	if combat == null:
		return {}
	return ShipPlay.pack(combat, ShipPlay.seed_value)


func present_result() -> Control:
	pack_result()
	var r: Control = load(ShipPlay.RESULT).instantiate()
	add_child(r)
	return r


func force_resolve(kind: String) -> Dictionary:
	if combat == null:
		return {}
	if kind == "destroyed" and combat.enemy != null:
		combat.apply({"op": "damage_hull", "ship": "enemy", "amount": combat.enemy.hull})
	elif kind == "player_defeated" and combat.player != null:
		combat.apply({"op": "damage_hull", "ship": "player", "amount": combat.player.hull})
	elif kind == "disabled" and combat.enemy != null:
		for rid: String in combat.enemy.rooms.keys():
			var room: Dictionary = combat.enemy.rooms[rid]
			var sys: String = str(room["system"])
			if sys == "fold_drive" or sys == "railgun_mount" or sys == "torpedo_bay":
				combat.apply({"op": "damage_room", "ship": "enemy", "room": rid, "amount": int(room["level"])})
	combat.step(1)
	refresh()
	return pack_result()


func _maybe_finish() -> void:
	if combat == null or not combat.is_resolved():
		return
	pack_result()
	if not auto_transition or _arg("--screenshot=") != "":
		return
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().change_scene_to_file(ShipPlay.RESULT)

## Steps a mid-battle snapshot for screenshots. Play remains paused at start; this
## path is opt-in via --demo-battle / --screenshot-ticks and does not change sim rules.
func prepare_demo_battle(ticks: int = 20) -> void:
	if combat == null or combat.player == null:
		return
	combat.apply({"op": "resume"})
	combat.apply({"op": "set_auto_pause", "enabled": false})
	for rid: String in ["rail_a", "pdc", "reactor", "drive"]:
		if combat.player.rooms.has(rid):
			var cap: int = int(combat.player.rooms[rid].get("power_cap", 0))
			if cap > 0:
				combat.apply({"op": "set_power", "room": rid, "amount": cap})
	combat.apply({"op": "set_radiators", "deployed": true})
	var ph: int = maxi(1, combat.player.hull / 4)
	combat.apply({"op": "damage_hull", "ship": "player", "amount": ph})
	if combat.enemy != null:
		var eh: int = maxi(1, combat.enemy.hull / 3)
		combat.apply({"op": "damage_hull", "ship": "enemy", "amount": eh})
		if combat.enemy.rooms.has("drive"):
			combat.apply({"op": "damage_room", "ship": "enemy", "room": "drive", "amount": 1})
	if combat.player.rooms.has("drive"):
		combat.apply({"op": "damage_room", "ship": "player", "room": "drive", "amount": 1})
	if combat.player_heat != null:
		combat.player_heat.add_heat(45.0)
	var rail: String = "rail_a" if combat.player.rooms.has("rail_a") else ""
	if rail != "":
		combat.apply({"op": "begin_charge", "room": rail, "target": aim_cursor})
	combat.apply({"op": "assign_crew", "crew": "crew_a", "task": "repair", "room": "drive"})
	if combat.player.rooms.has("life"):
		player_cursor = "life"
	elif combat.player.rooms.has("reactor"):
		player_cursor = "reactor"
	if ticks > 0:
		combat.step(ticks)
	combat.apply({"op": "pause"})
	_note("UI_SHIP_LOG_POWER")
	_note("UI_SHIP_LOG_RADIATORS")
	_note("UI_SHIP_LOG_CREW")
	refresh()


func _take_screenshot(path: String, scale: int, whole_window: bool) -> void:
	for _i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = null
	if whole_window:
		var screen: Image = DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
		if screen != null and not screen.is_empty():
			img = screen.get_region(Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()))
	else:
		img = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[ship] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[ship] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


## SR-10 dev tools (see DevScript, docs/DEV_TOOLS.md): read-only state for agents, plus a few script commands.
func dev_kind() -> String:
	return "ship"


func dev_state() -> Dictionary:
	if combat == null:
		return {"summary": "ship (no combat)"}
	var hud: Array[String] = [_hud_line(), tr("UI_SHIP_PROMPT")]
	if combat.paused:
		hud.append(tr("UI_PAUSE"))
	return {
		"summary": "ship tick=%d seed=%d paused=%s outcome=%s cursor=%s aim=%s focus=%s crew=%s" % [
			combat.ticks, combat.seed, str(combat.paused), str(combat.outcome), player_cursor, aim_cursor,
			"enemy" if focus_enemy else "player", selected_crew],
		"tick": combat.ticks, "seed": combat.seed, "paused": combat.paused, "outcome": combat.outcome,
		"selected_room": player_cursor, "aim_room": aim_cursor, "focus_enemy": focus_enemy,
		"selected_crew": selected_crew, "playback_speed": playback_speed,
		"hud": hud, "log": log_lines.duplicate(),
		"last_apply": last_apply.duplicate(true), "state": combat.state_dict(),
	}


## "" = ok, else an error. select_room <id> [enemy] | select_crew <id> | focus player|enemy | tick <n> | demo [ticks]
func dev_command(cmd: String, args: PackedStringArray) -> String:
	if combat == null:
		return "no combat running"
	match cmd:
		"speed":
			if args.size() < 1:
				return "usage: speed 1|2|3"
			return "" if set_playback_speed(args[0].to_int()) else "bad speed"
		"select_room":
			if args.size() < 1:
				return "usage: select_room <id> [enemy]"
			var on_enemy: bool = args.size() > 1 and args[1] == "enemy"
			var ship: ShipState = combat.enemy if on_enemy else combat.player
			if ship == null or not ship.rooms.has(args[0]):
				return "no such room '%s'" % args[0]
			if on_enemy:
				aim_cursor = args[0]
			else:
				player_cursor = args[0]
			focus_enemy = on_enemy
			refresh()
			return ""
		"select_crew":
			return "" if args.size() > 0 and select_crew(args[0]) else "no such crew member"
		"focus":
			focus_enemy = args.size() > 0 and args[0] == "enemy"
			refresh()
			return ""
		"tick":
			var was_paused: bool = combat.paused
			if was_paused:
				combat.apply({"op": "resume"})
			combat.step(maxi(1, args[0].to_int() if args.size() > 0 else 1))
			if was_paused and not combat.paused:
				combat.apply({"op": "pause"})
			refresh()
			return ""
		"demo":
			prepare_demo_battle(maxi(0, args[0].to_int()) if args.size() > 0 else 20)
			return ""
	return "unknown command '%s'" % cmd


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _has_arg(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()
