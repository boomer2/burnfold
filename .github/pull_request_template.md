<!-- GitHub Free: 이 체크리스트가 합치기 규칙이에요. 시스템이 강제하지 않아요. / This checklist IS the merge rule (not enforced by GitHub). -->
<!-- PR 제목 / Title: `M1-03: <요약>` (squash 커밋 메시지가 돼요 / becomes the squash commit message) -->
## 작업 / Task
- id: M?-??  (명세 / spec: docs/tasks/M?-??.md 또는 이슈 / or issue #)
- 브랜치 / Branch: `m?-??-<slug>`
- 요약 / Summary:

## 규약 / Rules (docs/CONTRIBUTING.md)
- [ ] 작업 브랜치에서 PR (main 직접 푸시 없음) / From a task branch, no direct push to main
- [ ] 이 PR은 작업 1개만 / One task only
- [ ] 스스로 합치지 않음, Stefan 승인 대기 / I will not merge; waiting for Stefan
- [ ] 문자열은 키로, 숫자는 data로 / text via keys, numbers via data
- [ ] 비밀 값 없음 / no secrets

## 완료 조건 / Acceptance
- [ ] 명세의 완료 조건을 모두 충족 / All acceptance criteria met
- [ ] `python3 tools/validate_data.py --strict` 오류·경고 0 / 0 errors, 0 warnings
- [ ] `python3 -m unittest discover -s tools/tests` 통과 / pass
- [ ] GUT 통과 — 전 / before: ___ → 후 / after: ___ (추가한 테스트 / added: )
- [ ] `tools/sim.sh short` 통과, summary_hash 변화: 없음 / 있음(이유) — hash changed? no / yes (why)
- [ ] CI 체크 `ci / validate-data`, `ci / godot-tests` 초록 / both green

## 데이터·번역 변경 / Data and string changes
- [ ] 없음 / none
- [ ] 데이터 숫자 변경 — 이유(시뮬 결과 등) / data numbers changed — reason:
- [ ] 새 문자열 4개 언어 + 표시 폭 통과 / new strings in 4 languages, within budgets
- [ ] 확정값(confirmed/decision) 변경 없음 / no confirmed values changed

## 화면 / Screens
- [ ] 화면 변화 없음 / no visible change
- [ ] 스크린샷 첨부(640×360 기준) / screenshots attached

## 확인하지 못한 것 / Not verified
-

---
합치기 / Merge: CI 초록 + Stefan 승인 → Stefan이 squash merge(브랜치 자동 삭제). Green CI + Stefan's approval → Stefan squash-merges.
