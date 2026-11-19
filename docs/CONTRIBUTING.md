# Burnfold 작업 규약 / Contributing (AI 에이전트 필독 · Required reading for AI agents)

> 이 저장소는 GitHub Free 비공개 저장소라 **보호 브랜치가 없어요.** 아래 규칙은 시스템이 아니라 약속으로 지켜요.
> This is a private repo on GitHub Free: **branch protection is not available.** These rules are enforced by convention, not by GitHub.

## 반드시 지킬 것 / Hard rules
1. **main에 직접 푸시하지 않아요.** Never push to `main`.
2. **모든 변경은 PR로.** Always open a pull request from a task branch `<task-id>-<slug>` (e.g. `m0-04-data-registry`).
3. **Stefan 승인 전에는 합치지 않아요.** Never merge your own PR. Stefan merges (squash) after CI is green **and** he approves.
4. **한 작업 = 한 PR.** One task (docs/M0_spec.md id) per PR. No drive-by changes.
5. **force push·히스토리 수정 금지(main).** Never force-push or rewrite history on `main`. On your own branch, prefer new commits.
6. **확정값을 바꾸지 않아요.** Values marked `confirmed`/`decision` in `data/*.json` follow the GDD. Change the GDD first.
7. **문자열·숫자 하드코딩 금지.** Text via localization keys only; numbers via `data/*.json` only.
8. **비밀 값을 커밋하지 않아요.** No keys, tokens, or credentials in the repo.

## PR 열기 전 / Before opening a PR
```bash
python3 tools/validate_data.py      # 0 errors
tools/run_tests.sh                  # all GUT tests pass (after M0-03)
```
- PR 템플릿 체크리스트를 모두 채워요. Fill in every checklist item of the PR template.
- CI 체크 두 개가 초록이어야 해요: `ci / validate-data`, `ci / godot-tests`. Both checks must be green.
- `data/` 숫자를 바꿨다면 이유(시뮬 결과)를 적어요. Explain any data number change (sim results).

## 실수했을 때 / If something goes wrong
- main에 직접 들어간 커밋은 숨기지 말고 PR에 적고 Stefan에게 알려요. 되돌리기는 revert PR로.
  Report accidental pushes to `main`; fix with a revert PR, never a force push.

## 리뷰 / Review
- 업로드: M0가 끝날 때까지 로컬 커밋만, 끝나면 Stefan이 한 번에 올려요. Until M0 is done, commits stay local; Stefan pushes once.
- `.github/CODEOWNERS`(@boomer2 = Stefan)가 모든 PR에 Stefan 리뷰를 자동 요청해요(합치기를 막지는 않음). CODEOWNERS auto-requests Stefan's review; it does not block merges on GitHub Free.

## 기술 기준 / Tech baseline
- Godot **4.7.2-stable** 고정, **GDScript만**(C# 없음), 정적 타입 필수. Pinned Godot 4.7.2, GDScript only, static typing.
- 테스트 / Tests: GUT (`tests/unit`, `tests/sim`). 결정론적 RNG만 사용(`game/core/rng.gd`), 전역 `randi()` 금지.
