class_name GlyphCheck
extends RefCounted
## Runtime glyph check (M0-11): are all characters of a language's strings in that language's font?
## Same rule as tools/validate_data.py (fontTools), but uses Godot's own Font.has_char, so it also
## catches import/runtime differences. No screenshots needed.


## Characters of `text` the font cannot draw (tabs/newlines ignored), in order of appearance, unique.
static func missing_chars(text: String, font: Font) -> String:
	var out: String = ""
	for i: int in text.length():
		var c: int = text.unicode_at(i)
		if c == 9 or c == 10 or c == 13:
			continue
		if not font.has_char(c) and out.find(String.chr(c)) == -1:
			out += String.chr(c)
	return out


## Checks a strings CSV (keys,en,ko,ja,zh_Hans) against UiFonts per language.
## Returns ["KEY [locale]: chars (U+XXXX ...)", ...]; empty means every character is drawable.
static func audit_csv(path: String = Localization.STRINGS_CSV) -> PackedStringArray:
	var problems: PackedStringArray = []
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("GlyphCheck: cannot open %s" % path)
		return problems
	var header: PackedStringArray = f.get_csv_line()
	var fonts: Dictionary = {}
	for col: int in range(1, header.size()):
		if header[col] in Localization.SUPPORTED:
			fonts[col] = UiFonts.load_font(header[col])
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() != header.size() or row[0] == "":
			continue
		for col: int in fonts:
			var miss: String = missing_chars(row[col], fonts[col])
			if miss != "":
				var codes: PackedStringArray = []
				for i: int in miss.length():
					codes.append("U+%04X" % miss.unicode_at(i))
				problems.append("%s [%s]: %s (%s)" % [row[0], header[col], miss, " ".join(codes)])
	return problems
