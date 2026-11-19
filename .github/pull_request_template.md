<!-- GitHub Free: 이 체크리스트가 합치기 규칙이에요. 시스템이 강제하지 않아요. / This checklist IS the merge rule (not enforced by GitHub). -->
## 작업 / Task
- id: M0-__
- 요약 / Summary:

## 규약 / Rules (docs/CONTRIBUTING.md)
- [ ] 작업 브랜치에서 PR (main 직접 푸시 없음) / From a task branch, no direct push to main
- [ ] 이 PR은 작업 1개만 / One task only
- [ ] 스스로 합치지 않음, Stefan 승인 대기 / I will not merge; waiting for Stefan

## 완료 조건 / Acceptance
- [ ] docs/M0_spec.md의 이 작업 완료 조건을 모두 충족 / All acceptance criteria met
- [ ] `python3 tools/validate_data.py` 오류 0 / 0 errors
- [ ] GUT 테스트 통과 (추가한 테스트 / tests added: )
- [ ] CI 체크 `ci / validate-data`, `ci / godot-tests` 초록 / both green

## 데이터 변경 / Data changes
- [ ] 없음 / none
- [ ] 있음 — 이유(시뮬 결과 등) / reason:
- [ ] 확정값(confirmed/decision) 변경 없음 / no confirmed values changed

---
합치기 / Merge: CI 초록 + Stefan 승인 → Stefan이 squash merge. Green CI + Stefan's approval → Stefan squash-merges.
