# M?-??: <작업 이름 / task name>

> 복사해서 `docs/tasks/<id>.md`로 저장하고 채워요. 에이전트는 시작 전에 [`docs/CONTRIBUTING.md`](../CONTRIBUTING.md)와
> [`docs/STYLE_GDSCRIPT.md`](../STYLE_GDSCRIPT.md)를 읽어요. 이 파일 하나 = 브랜치 하나 = PR 하나.
> Copy to `docs/tasks/<id>.md`. Agents read CONTRIBUTING and the style guide first. One spec = one branch = one PR.

| 항목 / Field | 값 / Value |
|---|---|
| 작업 id / Task id | M?-?? |
| 브랜치 / Branch | `m?-??-<slug>` (소문자·하이픈 / lowercase, hyphens) |
| PR 제목 / PR title | `M?-??: <영어 명령형 요약 / imperative summary>` (squash 커밋 메시지가 돼요) |
| 선행 작업 / Depends on | |
| 추정 / Estimate | 0.5일 / days |
| 기획서 근거 / GDD reference | 기획서 n장 / section |

## 목표 / Goal
끝나면 무엇이 되나요? 한두 문장. What exists when this is done?

## 배경 / Context
- 관련 결정(확정값은 바꾸지 않음): / Related decisions (confirmed values are not changed here):
- 관련 파일: / Relevant files:

## 범위 / Scope
- 할 것 / In:
- 하지 않을 것 / Out:

## 완료 조건 / Acceptance criteria
- [ ] (확인 가능한 항목 / testable item)
- [ ] 새 테스트: `tests/unit/test_<...>.gd` (또는 `tools/tests/`) / new tests
- [ ] 새 문자열은 4개 언어 + 표시 폭 통과 / new strings in 4 languages, within display budgets
- [ ] 새 숫자는 `data/*.json`에(tuning: TBD 표시) / new numbers in data files
- [ ] 시뮬 결과가 바뀌면 이유를 PR에 적고, 의도한 변경일 때만 `tools/sim.sh golden`으로 정답 갱신 / explain sim changes

## 로컬 확인 / Local checks (PR 전에 모두 통과 / all must pass)
```bash
python3 tools/validate_data.py --strict
python3 -m unittest discover -s tools/tests
GODOT=/path/to/godot tools/run_tests.sh
GODOT=/path/to/godot tools/sim.sh short
```

## 결과 보고 / Report back (PR 설명에 / in the PR description)
- 바꾼 파일과 이유, 테스트 수(전·후), 시뮬 해시 변화 여부, 확인하지 못한 것.
- Files changed and why, test counts before/after, whether the sim hash changed, anything unverified.
