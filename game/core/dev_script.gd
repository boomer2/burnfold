class_name DevScript
extends RefCounted
## SR-10 dev-only tools for the ship and CQB screens (never active in a normal run):
##   --dump-state[=brief]   print the screen state to stdout once the screen is ready, then quit
##                          (unless --screenshot is also given, which quits after its own shot).
##   --script=path.txt      run a command script against the screen, then quit (exit 1 on any error).
## `click` goes through the real GUI pipeline (like a mouse); `tap` hands the press straight to the screen's
## handle_event(), skipping Control hit-testing (see docs/DEV_TOOLS.md "Known gap" for why both exist).
## Needs no display for dump / click / key / tick; `shot` needs a display (xvfb-run), like --screenshot.
## The host screen provides: dev_kind() -> String, dev_state() -> Dictionary,
## dev_command(cmd: String, args: PackedStringArray) -> String ("" = ok, else an error message),
## dev_settle() (optional, before a capture). Docs: docs/DEV_TOOLS.md.

const STATE_PREFIX: String = "DEV_STATE "

var host: Control
var failures: int = 0
var scale: int = 1


## Called at the end of a screen's _ready(). Returns true when a dev tool took over (the screen
## then runs paused and never auto-transitions, so scripts stay deterministic).
static func attach(screen: Control) -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var script_path: String = ""
	var dump: String = ""
	var scale_arg: int = 1
	for a: String in args:
		if a.begins_with("--script="):
			script_path = a.substr("--script=".length())
		elif a == "--dump-state":
			dump = "full"
		elif a.begins_with("--dump-state="):
			dump = a.substr("--dump-state=".length())
		elif a.begins_with("--screenshot-scale="):
			scale_arg = maxi(1, a.substr("--screenshot-scale=".length()).to_int())
	if script_path == "" and dump == "":
		return false
	var dev: DevScript = DevScript.new()
	dev.host = screen
	dev.scale = scale_arg
	screen.set_meta("dev_script", dev)  # keeps the RefCounted alive until the screen goes
	dev._run.call_deferred(script_path, dump, args)
	return true


## "click 10 20 # note" lines -> [{"line": 1, "cmd": "click", "args": ["10", "20"]}]; blanks and # skipped.
static func parse(text: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = 0
	for raw: String in text.split("\n"):
		n += 1
		var line: String = raw.strip_edges()
		var hash_at: int = line.find(" #")
		if hash_at >= 0:
			line = line.substr(0, hash_at).strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var parts: PackedStringArray = line.split(" ", false)
		var rest: PackedStringArray = PackedStringArray()
		for i: int in range(1, parts.size()):
			rest.append(parts[i])
		out.append({"line": n, "cmd": parts[0].to_lower(), "args": rest})
	return out


func _run(script_path: String, dump: String, argv: PackedStringArray) -> void:
	var quit_after: bool = true
	for a: String in argv:
		if a.begins_with("--screenshot="):
			quit_after = false  # that screenshot path quits by itself
	if script_path == "":
		_dump(dump == "brief")
		if quit_after:
			host.get_tree().quit(0)
		return
	if dump != "":
		_dump(dump == "brief")
	var f: FileAccess = FileAccess.open(script_path, FileAccess.READ)
	if f == null:
		push_error("[dev] cannot read script %s" % script_path)
		host.get_tree().quit(1)
		return
	var cmds: Array[Dictionary] = parse(f.get_as_text())
	for c: Dictionary in cmds:
		var msg: String = await _exec(str(c["cmd"]), c["args"] as PackedStringArray)
		if msg != "":
			failures += 1
			push_error("[dev] line %d (%s): %s" % [int(c["line"]), str(c["cmd"]), msg])
		if not host.is_inside_tree():
			return
		await host.get_tree().process_frame
	print("[dev] script done: %d commands, %d failed" % [cmds.size(), failures])
	host.get_tree().quit(1 if failures > 0 else 0)


## Returns "" on success, else an error message.
func _exec(cmd: String, args: PackedStringArray) -> String:
	match cmd:
		"wait":
			for _i: int in maxi(1, args[0].to_int() if args.size() > 0 else 1):
				await host.get_tree().process_frame
			return ""
		"click":
			if args.size() < 2:
				return "usage: click <x> <y> [right]"
			_click(Vector2(args[0].to_float(), args[1].to_float()), MOUSE_BUTTON_RIGHT if args.size() > 2 and args[2] == "right" else MOUSE_BUTTON_LEFT)
			return ""
		"tap":
			if args.size() < 2 or not host.has_method("handle_event"):
				return "usage: tap <x> <y> (screen needs handle_event)"
			var tap: InputEventMouseButton = InputEventMouseButton.new()
			tap.position = Vector2(args[0].to_float(), args[1].to_float())
			tap.global_position = tap.position
			tap.button_index = MOUSE_BUTTON_LEFT
			tap.pressed = true
			host.call("handle_event", tap)
			return ""
		"key":
			return _key(args[0]) if args.size() > 0 else "usage: key <action|KeyName>"
		"dump":
			_dump(args.size() > 0 and args[0] == "brief")
			return ""
		"shot":
			if args.size() < 1:
				return "usage: shot <path.png> [scale]"
			return await _shot(args[0], maxi(1, args[1].to_int()) if args.size() > 1 else scale)
		"echo":
			print("[dev] ", " ".join(args))
			return ""
		"quit":
			host.get_tree().quit(args[0].to_int() if args.size() > 0 else failures)
			return ""
		_:
			return str(host.call("dev_command", cmd, args))


func _click(pos: Vector2, button: MouseButton) -> void:
	var vp: Viewport = host.get_viewport()
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	vp.push_input(move, true)
	for pressed: bool in [true, false]:
		var ev: InputEventMouseButton = InputEventMouseButton.new()
		ev.position = pos
		ev.global_position = pos
		ev.button_index = button
		ev.pressed = pressed
		vp.push_input(ev, true)


## An InputMap action name (ship_fire, cqb_confirm, ...) or a keyboard key name (Space, Enter, A).
func _key(name: String) -> String:
	var vp: Viewport = host.get_viewport()
	var ev: InputEvent
	if InputMap.has_action(name):
		var act: InputEventAction = InputEventAction.new()
		act.action = name
		act.pressed = true
		ev = act
	else:
		var code: Key = OS.find_keycode_from_string(name)
		if code == KEY_NONE:
			return "unknown action or key '%s'" % name
		var k: InputEventKey = InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = true
		ev = k
	vp.push_input(ev)
	return ""


func _shot(path: String, shot_scale: int) -> String:
	for _i: int in 3:
		await host.get_tree().process_frame
	if host.has_method("dev_settle"):
		host.call("dev_settle")
	await RenderingServer.frame_post_draw
	var img: Image = host.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return "shot needs a display (run under xvfb-run); headless has no image"
	if shot_scale > 1:
		img.resize(img.get_width() * shot_scale, img.get_height() * shot_scale, Image.INTERPOLATE_NEAREST)
	var dir: String = path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var err: Error = img.save_png(path)
	print("[dev] shot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	return "" if err == OK else "could not save %s" % path


## Short text lines, then one `DEV_STATE {json}` line (sorted keys, compact) for tools to parse.
func _dump(brief: bool) -> void:
	var state: Dictionary = snapshot(brief)
	for line: String in text_lines(state):
		print("[dump] ", line)
	print(STATE_PREFIX, JSON.stringify(state, "", true))


func snapshot(brief: bool) -> Dictionary:
	var s: Dictionary = host.call("dev_state")
	var out: Dictionary = {"screen": str(host.call("dev_kind")), "locale": TranslationServer.get_locale()}
	var vp: Vector2 = host.get_viewport().get_visible_rect().size
	out["viewport"] = [int(vp.x), int(vp.y)]
	for k: String in s.keys():
		if brief and k == "state":
			continue
		out[k] = s[k]
	out["labels"] = labels(host)
	return out


static func text_lines(state: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	out.append(str(state.get("summary", "")))
	var hud_lines: Array = state.get("hud", [])
	for h: Variant in hud_lines:
		out.append("hud: " + str(h))
	var log_lines: Array = state.get("log", [])
	for l: Variant in log_lines:
		out.append("log: " + str(l))
	return out


## Visible Label / Button texts under `root` (custom-drawn HUDs are not Labels; the host adds those as "hud").
static func labels(root: Node) -> Array[String]:
	var out: Array[String] = []
	_collect(root, out)
	return out


static func _collect(n: Node, out: Array[String]) -> void:
	if n is Label and (n as Label).is_visible_in_tree() and (n as Label).text != "":
		out.append("%s: %s" % [n.name, (n as Label).text])
	elif n is Button and (n as Button).is_visible_in_tree() and (n as Button).text != "":
		out.append("%s: %s" % [n.name, (n as Button).text])
	for c: Node in n.get_children():
		_collect(c, out)
