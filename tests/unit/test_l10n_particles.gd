extends GutTest
## A-03e: Korean particle selection and word/kinsoku wrapping.


func _width(s: String) -> float:
	return float(s.length())


func _wrap(text: String, width: float, locale: String) -> PackedStringArray:
	return Localization.wrap_text(text, width, _width, locale)


func test_hangul_batchim_particles() -> void:
	# 하린 (ㄴ 받침) / 아나 (없음)
	assert_eq(Localization.apply_particles("하린이(가) 이동."), "하린이 이동.")
	assert_eq(Localization.apply_particles("아나가(이) 이동."), "아나가(이) 이동.")  # unknown form left
	assert_eq(Localization.apply_particles("아나이(가) 이동."), "아나가 이동.")
	assert_eq(Localization.apply_particles("하린을(를) 빗나감."), "하린을 빗나감.")
	assert_eq(Localization.apply_particles("아나을(를) 빗나감."), "아나를 빗나감.")
	assert_eq(Localization.apply_particles("하린은(는) 대기."), "하린은 대기.")
	assert_eq(Localization.apply_particles("아나은(는) 대기."), "아나는 대기.")
	assert_eq(Localization.apply_particles("하린과(와) 함께."), "하린과 함께.")
	assert_eq(Localization.apply_particles("아나와(과) 함께."), "아나와 함께.")
	# (이)가 / (을)를 written the other way around
	assert_eq(Localization.apply_particles("하린(이)가"), "하린이")
	assert_eq(Localization.apply_particles("아나(을)를"), "아나를")


func test_eu_ro_and_rieul_exception() -> void:
	# 부산 (ㄴ) -> 으로; 서울 (ㄹ) and 아나 (없음) -> 로
	assert_eq(Localization.apply_particles("부산(으)로"), "부산으로")
	assert_eq(Localization.apply_particles("서울(으)로"), "서울로")
	assert_eq(Localization.apply_particles("아나(으)로"), "아나로")
	assert_eq(Localization.apply_particles("길로(으로)"), "길로(으로)")  # unknown form left
	assert_eq(Localization.apply_particles("길(으)로"), "길로")


func test_digit_table() -> void:
	# 1 일 (ㄹ), 2 이 (없음), 3 삼 (ㅁ), 4 사 (없음), 7 칠 (ㄹ), 10 십 (받침), 12 십이 (없음)
	assert_eq(Localization.apply_particles("대원 1이(가)"), "대원 1이")
	assert_eq(Localization.apply_particles("대원 2이(가)"), "대원 2가")
	assert_eq(Localization.apply_particles("3을(를)"), "3을")
	assert_eq(Localization.apply_particles("4을(를)"), "4를")
	assert_eq(Localization.apply_particles("7(으)로"), "7로")
	assert_eq(Localization.apply_particles("6(으)로"), "6으로")
	assert_eq(Localization.apply_particles("10(으)로"), "10으로")
	assert_eq(Localization.apply_particles("12이(가)"), "12가")
	assert_eq(Localization.apply_particles("11이(가)"), "11이")
	assert_eq(Localization.apply_particles("0은(는)"), "0은")


func test_latin_fallback() -> void:
	# w / vowel -> open; k / n -> closed; l / r -> ㄹ
	assert_eq(Localization.apply_particles("Crew이(가)"), "Crew가")
	assert_eq(Localization.apply_particles("Rick이(가)"), "Rick이")
	assert_eq(Localization.apply_particles("Ann은(는)"), "Ann은")
	assert_eq(Localization.apply_particles("Bell(으)로"), "Bell로")
	assert_eq(Localization.apply_particles("EVA이(가)"), "EVA가")


func test_unfilled_placeholder_is_left_alone() -> void:
	assert_eq(Localization.apply_particles("{name}이(가) {target}을(를) 빗나감."),
			"{name}이(가) {target}을(를) 빗나감.")


func test_format_applies_particles() -> void:
	var s: String = Localization.format("{name}이(가) {target}을(를) 빗나감.",
			{"name": "대원 2", "target": "정거장 경비"})
	assert_eq(s, "대원 2가 정거장 경비를 빗나감.")
	var s2: String = Localization.format("{name}이(가) {target}에게 {damage} 피해.",
			{"name": "대원 1", "target": "정거장 경비", "damage": 3})
	assert_eq(s2, "대원 1이 정거장 경비에게 3 피해.")


func test_wrap_korean_breaks_on_spaces_not_mid_word() -> void:
	var text: String = "대원 2가 경비병을 빗나감."
	var lines: PackedStringArray = _wrap(text, 8.0, "ko")
	# 어절 stay together: never "빗나" / "감."
	var joined: String = " ".join(lines)
	assert_eq(joined, text)
	for ln: String in lines:
		assert_false(ln.ends_with("빗나") or ln.begins_with("감."),
				"broke mid-word in '%s' of %s" % [ln, lines])
	assert_gte(lines.size(), 2)
	# A single 어절 wider than the line may break by character.
	var forced: PackedStringArray = _wrap("빗나감.", 3.0, "ko")
	assert_gte(forced.size(), 2)
	assert_eq("".join(forced), "빗나감.")


func test_wrap_cjk_per_character_with_kinsoku() -> void:
	# Closing punctuation hangs with the previous line instead of starting the next.
	var lines: PackedStringArray = _wrap("ABCDEFG。HI", 7.0, "ja")
	assert_eq(lines[0], "ABCDEFG。")
	assert_eq(lines[1], "HI")
	# Opening mark should not end a line: "ABCD「EFGH" width 5 -> "ABCD" + "「EFGH"
	var open: PackedStringArray = _wrap("ABCD「EFGH", 5.0, "zh_Hans")
	assert_false(open[0].ends_with("「"), "opening mark ended a line: %s" % [open])
	assert_eq("".join(open), "ABCD「EFGH")


func test_has_batchim_helper() -> void:
	assert_true(Localization.has_batchim("하린"))
	assert_false(Localization.has_batchim("아나"))
	assert_true(Localization.has_batchim("1"))
	assert_false(Localization.has_batchim("2"))
	assert_true(Localization.has_batchim("서울"))  # ㄹ
