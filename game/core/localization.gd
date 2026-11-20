class_name Localization
extends RefCounted
## Localization helpers (M0-09). Strings live in localization/strings.csv (keys,en,ko,ja,zh_Hans);
## Godot's CSV importer turns each column into a Translation registered in project.godot.
## Code and scenes use keys only (UI_..., SYS_...), never display text. Fallback language: en.
## Uses TranslationServer only (no Node dependencies).

const SUPPORTED: PackedStringArray = ["en", "ko", "ja", "zh_Hans"]
const FALLBACK: String = "en"
const STRINGS_CSV: String = "res://localization/strings.csv"

## Keys that were asked for but have no text in any language (key -> times asked).
var missing_keys: Dictionary = {}


## Best supported locale for any OS/user locale ("ko_KR" -> "ko", "zh_CN" -> "zh_Hans"); "" if none.
static func match_supported(locale: String) -> String:
	var best: String = ""
	var best_score: int = 0
	for s: String in SUPPORTED:
		var score: int = TranslationServer.compare_locales(locale, s)
		if score > best_score:
			best_score = score
			best = s
	return best


## Locale to use on first start: the OS language if supported, otherwise English.
static func default_for_os(os_locale: String) -> String:
	var m: String = match_supported(os_locale)
	return m if m != "" else FALLBACK


## Switches the game language. Returns the applied locale, or "" (and push_error) if unsupported.
func set_locale(locale: String) -> String:
	var m: String = match_supported(locale)
	if m == "":
		push_error("Localization: unsupported locale '%s' (supported: %s)" % [locale, ", ".join(SUPPORTED)])
		return ""
	TranslationServer.set_locale(m)
	return m


func current_locale() -> String:
	return match_supported(TranslationServer.get_locale())


## Translates `key` and fills {placeholders} from `params`. A missing key is recorded in
## missing_keys, reported once with push_warning, and returned as-is so it is visible on screen.
func text(key: String, params: Dictionary = {}) -> String:
	var s: String = String(TranslationServer.translate(key))
	if s == key and not has_key(key, FALLBACK):
		if not missing_keys.has(key):
			push_warning("Localization: missing key '%s'" % key)
		missing_keys[key] = int(missing_keys.get(key, 0)) + 1
	return format(s, params)


## Text for `key` in exactly `locale` (not the current one), falling back to English, then the key.
## Used where several languages are shown at once (boot language check).
static func text_in(key: String, locale: String) -> String:
	for l: String in [locale, FALLBACK]:
		for t: Translation in TranslationServer.find_translations(l, true):
			if t.locale == l:
				var m: String = String(t.get_message(key))
				if m != "":
					return m
	return key


## Replaces {name}-style placeholders, then resolves Korean particle forms such as 이(가).
## Unknown placeholders stay as they are.
static func format(template: String, params: Dictionary) -> String:
	var s: String = template.format(params) if not params.is_empty() else template
	return apply_particles(s)


## True if the registered translation for exactly `locale` has text for `key` (no fallback).
static func has_key(key: String, locale: String) -> bool:
	for t: Translation in TranslationServer.find_translations(locale, true):
		if t.locale == locale and String(t.get_message(key)) != "":
			return true
	return false


## Keys from `keys` that have no text in `locale` (exact locale, no fallback).
static func missing_in(locale: String, keys: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for k: String in keys:
		if not has_key(k, locale):
			out.append(k)
	return out


## All keys in strings.csv (first column, header skipped).
static func csv_keys(path: String = STRINGS_CSV) -> PackedStringArray:
	var out: PackedStringArray = []
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Localization: cannot open %s" % path)
		return out
	f.get_csv_line()  # header
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() > 1 and row[0] != "":
			out.append(row[0])
	return out


## Every supported locale -> keys with no text there. Empty arrays mean complete.
static func audit(keys: PackedStringArray) -> Dictionary:
	var report: Dictionary = {}
	for l: String in SUPPORTED:
		report[l] = missing_in(l, keys)
	return report


## ---------------------------------------------------------------------------
## Korean particles and line wrapping (A-03e).
## Placeholders 이(가) / (이)가, 을(를), 은(는), 와(과)/과(와), (으)로 pick a form from
## the preceding noun's last Hangul batchim (or a digit / Latin fallback).
## wrap_text breaks Korean/English on spaces (어절), and Japanese/Chinese per
## character with basic kinsoku, never mid-word unless one unit is wider than the line.

enum Ending { OPEN, LIEUL, CLOSED }

## Sino-Korean last-digit endings: 영/일/이/삼/사/오/육/칠/팔/구.
## true = has batchim. Index 1, 7, 8 are ㄹ (일, 칠, 팔).
const DIGIT_CLOSED: Array[bool] = [true, true, false, true, false, false, true, true, true, false]
const DIGIT_LIEUL: Array[bool] = [false, true, false, false, false, false, false, true, true, false]

## Latin letters whose usual Korean transcription ends in a batchim (and ㄹ for l/r).
const LATIN_LIEUL: String = "lrLR"
const LATIN_CLOSED: String = "mMnNgGkKbBdDtTpP"

## CJK line-start / line-end kinsoku (punctuation should not begin or end a line).
const KINSOKU_START: String = ")]}〉》」』】〕、，。．.,!?;:！？；：—…･・゛゜ーぁぃぅぇぉゃゅょっァィゥェォャュョッ々〟"
const KINSOKU_END: String = "([{〈《「『【〔“‘"


## Resolves 이(가)/(이)가, 을(를), 은(는), 와(과)/과(와), (으)로 in `text`.
## Leaves a placeholder alone when the noun is still an unfilled {name} token.
static func apply_particles(text: String) -> String:
	if text.is_empty() or not text.contains("("):
		return text
	var re: RegEx = RegEx.new()
	re.compile("이\\(가\\)|\\(이\\)가|을\\(를\\)|\\(을\\)를|은\\(는\\)|\\(은\\)는|와\\(과\\)|\\(와\\)과|과\\(와\\)|\\(과\\)와|\\(으\\)로|으\\(로\\)|\\(로\\)으로")
	var out: String = ""
	var pos: int = 0
	for m: RegExMatch in re.search_all(text):
		var start: int = m.get_start()
		var raw: String = m.get_string()
		out += text.substr(pos, start - pos)
		var noun: String = out.strip_edges()
		if noun.ends_with("}") or noun.contains("{"):
			# Still a template ({name}이(가) …): do not resolve yet.
			out += raw
		else:
			out += _particle_form(raw, ending_of(noun))
		pos = m.get_end()
	out += text.substr(pos)
	return out


static func _particle_form(raw: String, ending: int) -> String:
	match raw:
		"이(가)", "(이)가":
			return "이" if ending != Ending.OPEN else "가"
		"을(를)", "(을)를":
			return "을" if ending != Ending.OPEN else "를"
		"은(는)", "(은)는":
			return "은" if ending != Ending.OPEN else "는"
		"와(과)", "(와)과", "과(와)", "(과)와":
			return "과" if ending != Ending.OPEN else "와"
		"(으)로", "으(로)", "(로)으로":
			return "로" if ending == Ending.OPEN or ending == Ending.LIEUL else "으로"
		_:
			return raw


## Ending of the last meaningful character of `noun` (punctuation is skipped).
static func ending_of(noun: String) -> int:
	var i: int = noun.length() - 1
	while i >= 0 and _is_trailing_ignore(noun.unicode_at(i)):
		i -= 1
	if i < 0:
		return Ending.OPEN
	var code: int = noun.unicode_at(i)
	# Trailing digit run: read the whole number (12 = 십이, 10 = 십).
	if code >= 48 and code <= 57:
		var j: int = i
		while j >= 0 and noun.unicode_at(j) >= 48 and noun.unicode_at(j) <= 57:
			j -= 1
		return _ending_for_number(int(noun.substr(j + 1, i - j)))
	# Hangul syllable.
	if code >= 0xAC00 and code <= 0xD7A3:
		var jong: int = (code - 0xAC00) % 28
		if jong == 0:
			return Ending.OPEN
		if jong == 8:
			return Ending.LIEUL
		return Ending.CLOSED
	# Latin letter fallback.
	if _is_latin_letter(code):
		var ch: String = char(code)
		if LATIN_LIEUL.contains(ch):
			return Ending.LIEUL
		if LATIN_CLOSED.contains(ch):
			return Ending.CLOSED
		return Ending.OPEN
	return Ending.OPEN


static func has_batchim(noun: String) -> bool:
	return ending_of(noun) != Ending.OPEN


static func _ending_for_number(n: int) -> int:
	if n < 0:
		n = -n
	if n == 0:
		return Ending.CLOSED  # 영 / 공
	var last: int = n % 10
	if last == 0:
		return Ending.CLOSED  # 십, 백, 천, 만…
	if DIGIT_LIEUL[last]:
		return Ending.LIEUL
	return Ending.CLOSED if DIGIT_CLOSED[last] else Ending.OPEN


static func _is_trailing_ignore(code: int) -> bool:
	# Spaces and common punctuation / quotes / brackets, not letters or digits or Hangul.
	if code <= 32:
		return true
	var s: String = char(code)
	return ".,!?;:)]}〉》」』】〕\"'…·。、，．！？；：、”’".contains(s)


static func _is_latin_letter(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)


## Wrap `text` to `max_width`. `width_of` is a Callable(String) -> float (px).
## Korean and English break on spaces (어절 / words). Japanese and Chinese break
## per character, honouring basic kinsoku for punctuation. A single unit that is
## itself wider than the line is broken by grapheme as a last resort.
static func wrap_text(text: String, max_width: float, width_of: Callable, locale: String) -> PackedStringArray:
	if text.is_empty():
		return PackedStringArray([""])
	if max_width <= 0.0:
		return PackedStringArray([text])
	var loc: String = locale
	if loc.begins_with("ja") or loc.begins_with("zh"):
		return _wrap_cjk(text, max_width, width_of)
	return _wrap_words(text, max_width, width_of)


static func _wrap_words(text: String, max_width: float, width_of: Callable) -> PackedStringArray:
	var words: PackedStringArray = text.split(" ", false)
	var lines: PackedStringArray = []
	var current: String = ""
	for word: String in words:
		if word.is_empty():
			continue
		var trial: String = word if current.is_empty() else current + " " + word
		if float(width_of.call(trial)) <= max_width:
			current = trial
			continue
		if not current.is_empty():
			lines.append(current)
			current = ""
		if float(width_of.call(word)) <= max_width:
			current = word
		else:
			var parts: PackedStringArray = _break_graphemes(word, max_width, width_of)
			for i: int in parts.size() - 1:
				lines.append(parts[i])
			current = parts[parts.size() - 1] if parts.size() > 0 else ""
	if not current.is_empty():
		lines.append(current)
	return lines if lines.size() > 0 else PackedStringArray([""])


static func _break_graphemes(word: String, max_width: float, width_of: Callable) -> PackedStringArray:
	var lines: PackedStringArray = []
	var current: String = ""
	for i: int in word.length():
		var ch: String = word.substr(i, 1)
		var trial: String = current + ch
		if not current.is_empty() and float(width_of.call(trial)) > max_width:
			lines.append(current)
			current = ch
		else:
			current = trial
	if not current.is_empty():
		lines.append(current)
	return lines if lines.size() > 0 else PackedStringArray([word])


static func _wrap_cjk(text: String, max_width: float, width_of: Callable) -> PackedStringArray:
	var chars: PackedStringArray = []
	for i: int in text.length():
		chars.append(text.substr(i, 1))
	# First pass: greedy per character. Closing punctuation may hang past the
	# width so it does not start the next line (basic kinsoku).
	var raw: PackedStringArray = []
	var current: String = ""
	for ch: String in chars:
		var trial: String = current + ch
		if not current.is_empty() and float(width_of.call(trial)) > max_width:
			if KINSOKU_START.contains(ch):
				current = trial
			else:
				raw.append(current)
				current = ch
		else:
			current = trial
	if not current.is_empty():
		raw.append(current)
	# Kinsoku: punctuation should not start a line, opening marks should not end one.
	var lines: PackedStringArray = []
	var i: int = 0
	while i < raw.size():
		var line: String = raw[i]
		if i + 1 < raw.size():
			var nxt: String = raw[i + 1]
			# Pull leading no-start chars onto this line if they fit.
			while nxt.length() > 0 and KINSOKU_START.contains(nxt.substr(0, 1)):
				var take: String = nxt.substr(0, 1)
				if float(width_of.call(line + take)) <= max_width or line.is_empty():
					line += take
					nxt = nxt.substr(1)
				else:
					break
			raw[i + 1] = nxt
			# Push a trailing no-end char onto the next line.
			while line.length() > 1 and KINSOKU_END.contains(line.substr(line.length() - 1, 1)):
				var last: String = line.substr(line.length() - 1, 1)
				line = line.substr(0, line.length() - 1)
				raw[i + 1] = last + raw[i + 1]
		if not line.is_empty():
			lines.append(line)
		# Drop an emptied next line.
		if i + 1 < raw.size() and raw[i + 1].is_empty():
			raw.remove_at(i + 1)
		i += 1
	return lines if lines.size() > 0 else PackedStringArray([""])
