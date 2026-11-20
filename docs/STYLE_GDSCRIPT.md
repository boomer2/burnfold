# GDScript 스타일 가이드 / GDScript style guide (M0-02)

Burnfold는 **Godot 4.7.2 + GDScript만** 써요(C# 없음). 이 문서는 사람과 AI 에이전트 모두 따라요.
Godot 공식 스타일 가이드를 기본으로 하고, 아래 규칙이 우선이에요.
Burnfold uses Godot 4.7.2 and GDScript only. Godot's official style guide applies; the rules below win.

## 1. 자동으로 막히는 것 / Enforced automatically
| 규칙 Rule | 어디서 Where |
|---|---|
| 정적 타입 필수: 타입 없는 변수·인자·반환은 **오류** / untyped declarations are **errors** | `project.godot` `gdscript/warnings/untyped_declaration=2` |
| 탭 들여쓰기, LF, 파일 끝 줄바꿈, 줄 끝 공백 없음 / tabs, LF, final newline, no trailing spaces | `.editorconfig`, `tools/tests/test_repo_files.py` |
| 화면 문장 직접 쓰기 금지(키만) / no literal UI text, keys only | `tests/unit/test_localization.gd` |
| 전역 `randi()`·`randf()`·`randomize()` 금지(SeededRng만) / no global RNG | `tests/unit/test_rng.gd` |
| 데이터 숫자는 `data/*.json`에서만 / numbers from data | 리뷰 + 검증기 / review + validator |

## 2. 이름 / Naming
- 파일·폴더: `snake_case.gd`, `snake_case.tscn`. Files and folders: snake_case.
- 클래스: `class_name PascalCase`. 다른 스크립트가 쓰는 로직 클래스(`game/core/`, `game/cqb/`, `game/sim/`, `game/ship/`)에만 붙여요. 오토로드 스크립트(`game/autoload/`)에는 붙이지 않아요(오토로드 이름과 충돌).
  `class_name` only on reusable logic classes in `game/core/`, `game/cqb/` (M1), `game/sim/`, and `game/ship/` (M2); never on autoload scripts.
- 함수·변수: `snake_case`. 비공개는 `_` 접두사. 상수·enum 값: `UPPER_SNAKE`. 시그널: 과거형 `snake_case`(`locale_changed`).
- 번역 키: `UPPER_SNAKE`, 접두사 목록은 `docs/data_schema.md`. 데이터 id: `lower_snake`.

## 3. 파일 구조 / File layout
순서 / Order: `class_name` → `extends` → `##` 문서 주석(무엇을, 어느 작업 id) → 시그널 → enum → 상수 → `@export` → 공개 변수 → 비공개 변수 → `@onready` → `_init`/`_ready` → 공개 함수 → 비공개 함수.

```gdscript
class_name GameTime
extends RefCounted
## Game time utility (M0-07). Ship combat runs in seconds; CQB runs in turns.

signal turn_advanced(turn: int)

const STATE_VERSION: int = 1

var paused: bool = false
var _turn: int = 0


func advance_turn() -> int:
	_turn += 1
	turn_advanced.emit(_turn)
	return _turn
```

## 4. 타입 / Typing
- 모든 선언에 타입을 적어요: `var hp: int = 10`, `func f(a: String) -> void`. `:=` 추론은 허용하지만 읽기 쉬우면 명시가 좋아요.
- 컨테이너도 타입: `Array[String]`, `Dictionary[String, int]`(필요할 때). JSON에서 읽은 숫자는 `float`이니 `int()`로 바꿔요.
- `Variant`는 JSON·시그널 경계에서만.

## 5. 구조 원칙 / Architecture
- 로직은 `game/core/`(순수 클래스, 노드 없이 테스트 가능), 오토로드는 얇게(`game/autoload/`는 core를 감싸기만).
- 결정론: 난수는 `SeededRng` 스트림으로만, 시간은 `GameTime`으로만. 시뮬(`game/sim/`)은 오토로드에 기대지 않아요.
- 오류는 `push_error("Class: file: key: reason")` 형식, 테스트에서는 `assert_push_error`로 기대해요.
- 문서 주석 `##`에 작업 id(예: M1-03)를 적어 추적해요.

## 6. 테스트 / Tests
- GUT 9.7.1, `tests/unit/test_<대상>.gd`, 함수 이름 `test_<무엇이_어떻게>()`.
- 새 기능 = 새 테스트. 버그 수정 = 그 버그를 재현하는 테스트 먼저.
- 픽스처는 `tests/fixtures/`(Godot 가져오기 제외, `.gdignore`).

## 7. Python·셸 / Python and shell tools
- Python 3.12 기준, 4칸 들여쓰기, 표준 라이브러리 + `tools/requirements.txt`만. 테스트는 `tools/tests/`(unittest).
- 셸: `#!/usr/bin/env bash` + `set -euo pipefail`, shellcheck 통과(`tools/ci_local.sh lint`).
