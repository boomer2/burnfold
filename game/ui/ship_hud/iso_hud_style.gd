class_name IsoHudStyle
extends RefCounted
## ISO-4b HUD frames: our own used-future navy plates for the iso ship screen, painted per size
## into cached images (crisp, 1x pixels). Gunmetal plate, 1px ink rim, lit/shadow bevel,
## chamfered corners, bright steel corner brackets with a rivet, an optional header tab with a
## side accent, an optional hazard-stripe tick, faint CRT rows. Nothing is traced from any game.

const INK: Color = Color8(9, 11, 15)
const FILL: Color = Color8(19, 23, 29)
const FILL_ROW: Color = Color8(16, 20, 25)
const TAB: Color = Color8(33, 39, 48)
const TAB_HI: Color = Color8(52, 60, 70)
const BEVEL_HI: Color = Color8(88, 96, 106)
const BEVEL_LO: Color = Color8(42, 46, 54)
const STEEL: Color = Color8(150, 158, 164)
const RIVET: Color = Color8(196, 200, 196)
const HAZARD_Y: Color = Color8(212, 168, 42)
const GROOVE: Color = Color8(11, 13, 17)
## Side accents: own ship / enemy / neutral.
const OWN: Color = Color8(64, 206, 224)
const FOE: Color = Color8(240, 168, 48)
const NEUTRAL: Color = Color8(120, 130, 140)
const CHAMFER: int = 3

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## opts: "tab" (header tab width, 0 = none), "hazard" (bool), "hollow" (bool: rim only, for
## the board panels), "grooves" (Array of x positions for vertical separators).
static func frame_image(size: Vector2i, accent: Color, opts: Dictionary = {}) -> Image:
	if ItbStyle.enabled:
		return ItbStyle.panel_image(size, accent, opts)
	var key: String = "%d,%d|%s|%s" % [size.x, size.y, accent.to_html(), str(opts)]
	if _cache.has(key):
		return _cache[key]
	var w: int = maxi(8, size.x)
	var h: int = maxi(8, size.y)
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hollow: bool = bool(opts.get("hollow", false))
	for y: int in h:
		for x: int in w:
			if _cut(x, y, w, h):
				continue
			var edge: int = _edge_dist(x, y, w, h)
			if edge == 0:
				img.set_pixel(x, y, INK)
			elif edge == 1:
				var lit: bool = (y <= 1 or x <= 1 or x + y <= CHAMFER + 2) and not (x + (h - 1 - y) <= CHAMFER + 1)
				img.set_pixel(x, y, BEVEL_HI if lit else BEVEL_LO)
			elif edge == 2 and hollow:
				img.set_pixel(x, y, INK)
			elif not hollow:
				img.set_pixel(x, y, FILL_ROW if y % 2 == 1 else FILL)
	# Header tab: a raised strip on the top-left with a slanted end and a 2px accent on its left.
	var tab: int = int(opts.get("tab", 0))
	if tab > 0:
		var th: int = 13
		for y2: int in range(2, th + 2):
			for x2: int in range(2, mini(w - 3, tab + 2 + (th + 2 - y2))):
				if _cut(x2, y2, w, h):
					continue
				var c: Color = TAB_HI if y2 == 2 else TAB
				if x2 <= 3:
					c = accent if x2 >= 2 else c
				img.set_pixel(x2, y2, c)
			var xe: int = mini(w - 3, tab + 2 + (th + 2 - y2))
			if xe < w - 3:
				img.set_pixel(xe, y2, INK)
		for x3: int in range(2, mini(w - 3, tab + 3)):
			img.set_pixel(x3, th + 2, INK)
	# Corner brackets: bright steel L (5px arms) one pixel inside the bevel, rivet in the bend.
	var arm: int = 5
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var sx: int = 1 if corner.x == 0 else -1
		var sy: int = 1 if corner.y == 0 else -1
		var ox: int = 2 if corner.x == 0 else w - 3
		var oy: int = 2 if corner.y == 0 else h - 3
		var chamfered: bool = corner == Vector2i(0, 0) or corner == Vector2i(1, 1)
		var start: int = CHAMFER if chamfered else 0
		for i: int in range(start, arm + start):
			_put(img, ox + sx * i, oy, STEEL)
			_put(img, ox, oy + sy * i, STEEL)
		if chamfered:
			for j: int in CHAMFER:
				_put(img, ox + sx * (CHAMFER - j), oy + sy * j, STEEL)
		_put(img, ox + sx * (1 + start / 2), oy + sy * (1 + start / 2), RIVET)
	# Hazard tick: 14x3 yellow/black diagonal stripes on the top-right.
	if bool(opts.get("hazard", false)) and w > 40:
		for y4: int in range(2, 5):
			for x4: int in range(w - 24, w - 10):
				_put(img, x4, y4, HAZARD_Y if ((x4 + y4) / 2) % 2 == 0 else INK)
	# Vertical grooves (segmented bars like the top bar).
	for gv: Variant in opts.get("grooves", []):
		var gx: int = int(gv)
		if gx <= 3 or gx >= w - 4:
			continue
		for y5: int in range(3, h - 3):
			_put(img, gx, y5, GROOVE)
			_put(img, gx + 1, y5, BEVEL_LO)
	_cache[key] = img
	return img


static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


## Chamfer cut on the top-left and bottom-right corners (transparent outside the diagonal).
static func _cut(x: int, y: int, w: int, h: int) -> bool:
	return x + y < CHAMFER or (w - 1 - x) + (h - 1 - y) < CHAMFER


static func _edge_dist(x: int, y: int, w: int, h: int) -> int:
	var d: int = mini(mini(x, y), mini(w - 1 - x, h - 1 - y))
	d = mini(d, x + y - CHAMFER)
	d = mini(d, (w - 1 - x) + (h - 1 - y) - CHAMFER)
	return d


## Hull/room pips and bars share these 1px-rim shapes.
static func draw_bar(ci: CanvasItem, r: Rect2, ratio: float, col: Color, segments: int = 0) -> void:
	ci.draw_rect(r, INK)
	ci.draw_rect(Rect2(r.position + Vector2(1, 1), r.size - Vector2(2, 2)), BEVEL_LO.darkened(0.3))
	var fw: float = floorf((r.size.x - 2.0) * clampf(ratio, 0.0, 1.0))
	if fw > 0.0:
		ci.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(fw, r.size.y - 2.0)), col)
		ci.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(fw, 1.0)), col.lightened(0.35))
	if segments > 1:
		for q: int in range(1, segments):
			var tx: float = r.position.x + 1.0 + floorf((r.size.x - 2.0) * float(q) / float(segments))
			ci.draw_rect(Rect2(tx, r.position.y + 1.0, 1.0, r.size.y - 2.0), INK)


## Our 3x5 digits for the crew number tags (board + roster).
const DIGITS: Dictionary = {
	"1": ["010", "110", "010", "010", "111"],
	"2": ["110", "001", "010", "100", "111"],
	"3": ["110", "001", "010", "001", "110"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "110", "001", "110"],
	"6": ["011", "100", "110", "101", "010"],
}

## Crew tag colours by roster index (captain gold, then sky, then lime).
const TAG_COLORS: Array[Color] = [Color8(236, 196, 72), Color8(110, 176, 255), Color8(150, 222, 88), Color8(220, 120, 220)]


static func tag_color(i: int) -> Color:
	return TAG_COLORS[posmod(i, TAG_COLORS.size())]


## 7x9 number plate: ink rim, tag colour fill, dark digit. Top-left at `at`.
static func draw_tag(ci: CanvasItem, at: Vector2, n: int, col: Color, dim: bool = false) -> void:
	var c: Color = col.darkened(0.55) if dim else col
	ci.draw_rect(Rect2(at, Vector2(7, 9)), INK)
	ci.draw_rect(Rect2(at + Vector2(1, 1), Vector2(5, 7)), c)
	ci.draw_rect(Rect2(at + Vector2(1, 1), Vector2(5, 1)), c.lightened(0.3))
	var rows: Array = DIGITS.get(str(n), [])
	for y: int in rows.size():
		var row: String = rows[y]
		for x: int in 3:
			if row[x] == "1":
				ci.draw_rect(Rect2(at + Vector2(2 + x, 2 + y), Vector2.ONE), INK)
