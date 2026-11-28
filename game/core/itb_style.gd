class_name ItbStyle
extends RefCounted
## SR-7 art pilot: the "ITB-like" look as a switchable palette/painter variant. Off by default;
## `--style=itb` (or user://settings.cfg [art] style="itb") turns it on. Visual only: nothing here
## touches the simulation. The look follows measurable *rules* (docs/ART_DIRECTION.md Art-ITB-1..):
## one near-black outline, flat 4/5-step ramps with a hue shift (cool shadows, warm lights), a muted
## base against a few saturated accents, a lit top-left rim and dark seams, sparse clustered
## speckle instead of per-pixel noise, and dark navy panels with a thin steel-blue border.
## Every colour below is Burnfold's own; no pixel, sprite, tile, font or palette file of any other
## game is used, traced or recoloured.

## Silhouette outline: the darkest colour in the palette (a hair of blue so it is not pure black).
const OUTLINE: Color = Color8(7, 8, 12)

## Ramps run deep -> dark -> mid -> light -> hi. Shadows lean blue-violet, lights lean warm.
const STEEL: Array[Color] = [Color8(20, 25, 37), Color8(38, 47, 66), Color8(64, 78, 102), Color8(100, 116, 140), Color8(150, 163, 182)]
const FLOOR: Array[Color] = [Color8(30, 37, 50), Color8(50, 61, 78), Color8(76, 90, 108), Color8(108, 123, 140), Color8(144, 157, 170)]
const RUST: Array[Color] = [Color8(32, 23, 26), Color8(60, 44, 42), Color8(94, 72, 62), Color8(132, 107, 86), Color8(178, 152, 120)]
const RUST_FLOOR: Array[Color] = [Color8(38, 29, 30), Color8(66, 51, 47), Color8(98, 80, 68), Color8(132, 110, 90), Color8(166, 142, 114)]

## Accents: dark / mid / light each. These are the only saturated colours on the board.
const ACCENTS: Dictionary = {
	"orange": [Color8(140, 66, 34), Color8(236, 134, 58), Color8(255, 192, 112)],
	"red": [Color8(92, 28, 34), Color8(204, 66, 58), Color8(246, 122, 102)],
	"blue": [Color8(34, 66, 120), Color8(80, 140, 212), Color8(152, 200, 242)],
	"green": [Color8(38, 92, 60), Color8(86, 176, 102), Color8(164, 230, 152)],
	"yellow": [Color8(146, 106, 28), Color8(234, 192, 66), Color8(255, 236, 152)],
	"cyan": [Color8(28, 116, 128), Color8(92, 208, 222), Color8(180, 240, 246)],
	"violet": [Color8(66, 40, 108), Color8(150, 102, 222), Color8(208, 172, 252)],
	"rust": [Color8(70, 38, 28), Color8(132, 76, 48), Color8(184, 120, 76)],
}
const WHITES: Array[Color] = [Color8(188, 194, 204), Color8(238, 241, 246)]

## UI language: dark navy panel, one thin steel-blue border, cut top-left corner.
const UI_BG: Color = Color8(22, 23, 28)
const UI_FILL: Color = Color8(11, 14, 21)
const UI_FILL_2: Color = Color8(16, 20, 30)
const UI_BORDER: Color = Color8(72, 91, 124)
const UI_BORDER_HI: Color = Color8(108, 130, 168)
const UI_TAB: Color = Color8(46, 60, 86)
const UI_TEXT: Color = Color8(238, 241, 246)
const UI_TEXT_DIM: Color = Color8(132, 142, 160)
const UI_POWER: Color = Color8(241, 139, 78)
const UI_HEALTH: Color = Color8(86, 214, 98)
const UI_THREAT: Color = Color8(224, 82, 66)

static var enabled: bool = false
static var _palette: Array[Color] = []
static var _snap_cache: Dictionary = {}
static var _panel_cache: Dictionary = {}


## Switch the variant. Painter caches are keyed without the style, so they are cleared here.
static func set_enabled(on: bool) -> void:
	Iso.itb = on
	if on == enabled:
		return
	enabled = on
	_snap_cache.clear()
	_panel_cache.clear()
	IsoShipPainter.clear_cache()
	IsoShipPainter.clear_turret_cache()


## Reads --style=itb from the user args and [art] style from settings.cfg (args win).
static func init_from_env() -> void:
	var want: bool = false
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		want = str(cfg.get_value("art", "style", "")) == "itb"
	for a: String in OS.get_cmdline_user_args():
		if a == "--style=itb":
			want = true
		elif a == "--style=default":
			want = false
	set_enabled(want)
	Iso.itb = enabled  # ship view only; CQB resets it to 2:1


## Art-ITB-21: bold UI text. Two OFL pixel fonts (Pixelify Sans, Jersey 10) were tried at 12-14 px
## and rejected: their letter forms break up at HUD sizes (G/B/6/8 merge) and they lack CJK. The
## HUD keeps Fusion Pixel (OFL, already shipped, all four languages) and draws each line twice, one
## pixel apart, for a heavy blocky stroke. Rendering effect only; the font file is untouched.
const BOLD_DX: float = 1.0


static func palette() -> Array[Color]:
	if _palette.is_empty():
		_palette.append(OUTLINE)
		for ramp: Array in [STEEL, FLOOR, RUST, RUST_FLOOR, WHITES]:
			for c: Variant in ramp:
				_palette.append(c)
		for k: Variant in ACCENTS.keys():
			for c2: Variant in ACCENTS[k]:
				_palette.append(c2)
	return _palette


## Painter palettes with the same keys as IsoShipPainter.PAL_PLAYER / PAL_ENEMY.
static func ship_palette(is_enemy: bool) -> Dictionary:
	var s: Array[Color] = RUST if is_enemy else STEEL
	var f: Array[Color] = RUST_FLOOR if is_enemy else FLOOR
	return {
		"deck_a": s[3], "deck_b": s[3],
		"floor_a": f[4], "floor_b": f[4], "seam": f[1],
		"slab_l": s[2], "slab_r": s[1], "rim": f[4],
		"wall_y": s[2], "wall_x": s[1], "cap": s[4],
		"cut": s[1], "armor": s[1],
		"hi": WHITES[0], "lo": f[1], "deep": s[0],
	}


## Nearest palette colour (weighted RGB, green counts most). Cached per input colour.
static func snap(c: Color) -> Color:
	var key: int = (c.r8 << 16) | (c.g8 << 8) | c.b8
	if _snap_cache.has(key):
		return _snap_cache[key]
	var best: Color = OUTLINE
	var best_d: int = 1 << 30
	for p: Color in palette():
		var dr: int = c.r8 - p.r8
		var dg: int = c.g8 - p.g8
		var db: int = c.b8 - p.b8
		var d: int = dr * dr * 3 + dg * dg * 4 + db * db * 2
		if d < best_d:
			best_d = d
			best = p
	_snap_cache[key] = best
	return best


## Snap every opaque pixel of an RGBA8 byte buffer to the palette (alpha stays 0 or 255).
static func snap_bytes(data: PackedByteArray) -> void:
	var n: int = data.size() / 4
	for i: int in n:
		var j: int = i * 4
		if data[j + 3] == 0:
			continue
		var s: Color = snap(Color8(data[j], data[j + 1], data[j + 2]))
		data[j] = s.r8
		data[j + 1] = s.g8
		data[j + 2] = s.b8
		data[j + 3] = 255


## 9-slice-free panel image: 1px steel border, navy fill, 2px cut top-left corner, optional header
## tab (slanted right end, `accent` as a 2px tick on its left) and a small bottom-right notch.
## opts: "tab" (header width, 0 = none), "hollow" (border only, for board panels).
static func panel_image(size: Vector2i, accent: Color, opts: Dictionary = {}) -> Image:
	var key: String = "%d,%d|%s|%s" % [size.x, size.y, accent.to_html(), str(opts)]
	if _panel_cache.has(key):
		return _panel_cache[key]
	var w: int = maxi(8, size.x)
	var h: int = maxi(8, size.y)
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hollow: bool = bool(opts.get("hollow", false))
	for y: int in h:
		for x: int in w:
			if x + y < 2:
				continue  # cut corner
			var border: bool = x == 0 or y == 0 or x == w - 1 or y == h - 1 or x + y == 2
			if border:
				img.set_pixel(x, y, UI_BORDER)
			elif x == 1 or y == 1:
				if not hollow:
					img.set_pixel(x, y, UI_BORDER.darkened(0.55))
			elif not hollow:
				img.set_pixel(x, y, UI_FILL_2 if (y % 2 == 1) else UI_FILL)
	var tab: int = int(opts.get("tab", 0))
	if tab > 0:
		var th: int = 12
		for y2: int in range(1, th + 1):
			var xe: int = mini(w - 2, tab + 3 + (th - y2) / 2)
			for x2: int in range(1, xe):
				img.set_pixel(x2, y2, UI_BORDER_HI if y2 == 1 else UI_TAB)
			if xe < w - 1:
				img.set_pixel(xe, y2, UI_BORDER)
			img.set_pixel(1, y2, accent)
			img.set_pixel(2, y2, accent)
		for x3: int in range(1, mini(w - 1, tab + 3 + 1)):
			img.set_pixel(x3, th + 1, UI_BORDER)
	# Small notch on the bottom-right: a 5x2 border-coloured tab hanging off the frame.
	if w > 40 and h > 24:
		for i: int in 5:
			img.set_pixel(w - 7 + i, h - 2, UI_BORDER)
	_panel_cache[key] = img
	return img


## Pip row (power-grid / health style): `filled` of `total` pips, each 5x8 with a 1px dark rim.
## Art-ITB-20: chunky segmented bar (ink frame, `segs` 3px-gap cells, lit top row), like the ITB
## power-grid strip. `frac` 0..1 fills whole segments from the left (a partial one rounds up).
static func draw_segbar(ci: CanvasItem, r: Rect2, frac: float, col: Color, segs: int = 8) -> void:
	ci.draw_rect(r, OUTLINE)
	var inner: Rect2 = r.grow(-1.0)
	var gap: float = 1.0
	var cw: float = floorf((inner.size.x - gap * float(segs - 1)) / float(segs))
	var lit: int = ceili(clampf(frac, 0.0, 1.0) * float(segs) - 0.001)
	for i: int in segs:
		var cr: Rect2 = Rect2(inner.position.x + float(i) * (cw + gap), inner.position.y, cw, inner.size.y)
		ci.draw_rect(cr, col if i < lit else UI_FILL_2)
		if i < lit:
			ci.draw_rect(Rect2(cr.position, Vector2(cr.size.x, 1.0)), col.lightened(0.4))


static func draw_pips(ci: CanvasItem, at: Vector2, filled: int, total: int, col: Color) -> float:
	var x: float = at.x
	for i: int in total:
		var on: bool = i < filled
		ci.draw_rect(Rect2(Vector2(x, at.y), Vector2(5, 8)), OUTLINE)
		ci.draw_rect(Rect2(Vector2(x + 1, at.y + 1), Vector2(3, 6)), col if on else UI_FILL)
		if on:
			ci.draw_rect(Rect2(Vector2(x + 1, at.y + 1), Vector2(3, 1)), col.lightened(0.35))
		x += 6.0
	return x - at.x
