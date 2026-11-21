"""ISO-8 playtest readiness: the controls the playtest sheets (docs/playtests) tell Stefan to press
are the ones project.godot binds. Run: python3 -m unittest discover -s tools/tests"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NAMED = {"Enter": 0x400005, "Esc": 0x400001, "Tab": 0x400002, "Space": 0x20,
         "Up": 0x400010, "Down": 0x400012, "Left": 0x40000F, "Right": 0x400011}
# (doc, table row label, action, key)
EXPECT = [
    ("M1.md", "커서 이동", "cqb_cursor_up", "W"), ("M1.md", "커서 이동", "cqb_cursor_right", "D"),
    ("M1.md", "커서 이동", "cqb_cursor_up", "Up"),
    ("M1.md", "확인", "cqb_confirm", "Enter"), ("M1.md", "확인", "cqb_confirm", "J"),
    ("M1.md", "취소", "cqb_cancel", "Esc"), ("M1.md", "취소", "cqb_cancel", "K"),
    ("M1.md", "행동 메뉴", "cqb_action_menu", "Tab"), ("M1.md", "행동 메뉴", "cqb_action_menu", "I"),
    ("M1.md", "이전 / 다음 대원", "cqb_prev_unit", "Q"), ("M1.md", "이전 / 다음 대원", "cqb_next_unit", "E"),
    ("M1.md", "턴 종료", "cqb_end_turn", "Space"), ("M1.md", "턴 종료", "cqb_end_turn", "T"),
    ("M1.md", "자세", "cqb_stance_stealth", "1"), ("M1.md", "자세", "cqb_stance_sprint", "3"),
    ("M1.md", "일시 정지", "pause", "P"),
    ("M2.md", "방 커서", "ship_cursor_up", "W"), ("M2.md", "방 순환", "ship_prev_system", "Q"),
    ("M2.md", "방 순환", "ship_next_system", "E"), ("M2.md", "전력 ±", "ship_power_down", "-"),
    ("M2.md", "전력 ±", "ship_power_up", "="), ("M2.md", "아군/적 전환", "ship_focus", "Tab"),
    ("M2.md", "조준·발사", "ship_fire", "Enter"), ("M2.md", "일시정지 / 재생", "ship_pause", "Space"),
    ("M2.md", "방열판", "ship_radiators", "R"), ("M2.md", "승무원 수리 배치", "ship_crew", "C"),
    ("M2.md", "취소", "ship_cancel", "Esc"),
]


def bindings():
    text = (ROOT / "project.godot").read_text(encoding="utf-8")
    sec = text[text.index("[input]"):]
    out = {}
    for m in re.finditer(r"^(\w+)=\{(.*?)^\}", sec, re.S | re.M):
        keys = {int(k) for k in re.findall(r'"(?:physical_)?keycode":(\d+)', m.group(2))}
        out[m.group(1)] = keys - {0}
    return out


def row(doc, label):
    for line in (ROOT / "docs/playtests" / doc).read_text(encoding="utf-8").splitlines():
        if line.startswith("| " + label):
            return line
    return ""


class PlaytestDocTests(unittest.TestCase):
    def test_documented_keys_are_bound(self):
        b = bindings()
        for doc, label, action, key in EXPECT:
            code = NAMED.get(key, ord(key) if len(key) == 1 else 0)
            self.assertIn(code, b.get(action, set()), f"{action} lacks {key}")
            line = row(doc, label)
            self.assertTrue(line, f"{doc}: no controls row '{label}'")
            token = {"Up": "방향키"}.get(key, key)
            self.assertIn(token, line, f"{doc} row '{label}' does not mention {key}")

    def test_iso_notes_are_in_the_sheets(self):
        m1 = (ROOT / "docs/playtests/M1.md").read_text(encoding="utf-8")
        m2 = (ROOT / "docs/playtests/M2.md").read_text(encoding="utf-8")
        self.assertIn("→ 오른쪽 아래", m1)
        self.assertIn("Burnfold-macos.zip", m2)
        self.assertIn("--placeholder", m2)
        self.assertNotIn("세로 단면", m2)


if __name__ == "__main__":
    unittest.main()
