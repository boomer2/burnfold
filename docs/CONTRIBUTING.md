# Burnfold 작업 규약 / Contributing (AI 에이전트 필독 · Required reading for AI agents)

> 이 저장소는 GitHub Free 비공개 저장소라 **보호 브랜치가 없어요.** 아래 규칙은 시스템이 아니라 약속으로 지켜요.
> This is a private repo on GitHub Free: **branch protection is not available.** These rules are enforced by convention, not by GitHub.
> 체크리스트: `.github/pull_request_template.md`. 작업 명세: `docs/tasks/_template.md`. 코드 스타일: `docs/STYLE_GDSCRIPT.md`.

## 반드시 지킬 것 / Hard rules
1. **main에 직접 푸시하지 않아요.** Never push to `main`.
2. **모든 변경은 작업 브랜치에서 PR로.** Always open a pull request from a task branch (names below).
3. **CI 초록이면 에이전트가 squash merge 해요.** After CI is green, the agent squash-merges the PR (Stefan 결정, 2026-11-20). **main에는 직접 푸시하지 않아요.** Never push commits directly to `main`.
4. **한 작업 = 한 브랜치 = 한 PR.** One task (id from `docs/M?_spec.md` or an issue) per PR. No drive-by changes.
5. **force push·히스토리 수정 금지(main).** Never force-push or rewrite history on `main`. 작업 브랜치는 쌓인 PR을 리베이스할 때 `--force-with-lease`로만 푸시해요. Work branches may be force-pushed with `--force-with-lease` after a rebase (for example after a stacked PR is squash-merged). Prefer new commits when a rebase is not needed.
6. **확정값을 바꾸지 않아요.** Values marked `confirmed`/`decision` follow the GDD. Change the GDD (Stefan) first.
7. **문자열·숫자 하드코딩 금지.** Text via localization keys only; numbers via `data/*.json` only.
8. **비밀 값을 커밋하지 않아요.** No keys, tokens, or credentials in the repo.
9. **CI 파일(`.github/workflows/`)과 이 규약은 그 작업일 때만 바꿔요.** Change CI or these rules only in a task that is about them.

## 이름 규칙 / Naming
| 무엇 / What | 형식 / Format | 예 / Example |
|---|---|---|
| 브랜치 / Branch | `m<마일스톤>-<번호 2자리>-<slug>` (소문자, 하이픈) | `m1-03-ship-power` |
| 이슈만 있는 수정 / Issue-only fix | `fix-<이슈 번호>-<slug>` | `fix-42-heat-warning-cutoff` |
| 커밋 / Commit | `M1-03: <영어 명령형 요약>` (이슈 수정은 `Fix #42: ...`) | `M1-03: add power allocation to ship systems` |
| PR 제목 / PR title | 커밋과 같은 형식 = squash 커밋 메시지 | `M1-03: ship power allocation` |
| 작업 명세 / Task spec | `docs/tasks/<ID>.md` | `docs/tasks/M1-03.md` |

브랜치 정규식 / Branch regex: `^(m[0-9]+-[0-9]{2}|fix-[0-9]+)-[a-z0-9]+(-[a-z0-9]+)*$`

## 합치기 / Merging (squash only)
- 저장소 설정은 **squash merge만** 허용, 합친 브랜치는 자동 삭제(`docs/UPLOAD_GUIDE.md`).
- squash 커밋 메시지는 PR 제목이에요. 그래서 PR 제목을 위 형식으로 써요. main 기록은 "작업 하나 = 커밋 하나".
- The squash commit message is the PR title, so main history reads one task = one commit.
- **CI가 초록이면 에이전트가 squash merge 해요**(Stefan 결정, 2026-11-20). 제목은 `M1-03: ...`처럼 PR 제목과 같게 둬요.
- 쌓인 PR은 하나를 합친 뒤 다음 PR의 기준을 `main`으로 바꾸고, 작업 브랜치를 새 `main` 위에 리베이스한 다음 `--force-with-lease`로 푸시해요. CI가 다시 초록이 되면 그 PR을 squash merge 해요.
  After each stacked merge, retarget the next PR to `main`, rebase the work branch onto the new `main`, force-push with `--force-with-lease`, wait for CI, then squash-merge.
- **main에 직접 푸시하거나 main을 force-push하거나 저장소 설정을 바꾸거나 토큰을 출력하지 않아요.**
- 합친 뒤 main에서 별도 CI는 돌지 않아요(Stefan 결정). 매일 03:00 KST 야간 실행이 main을 검사해요. 두 PR을 연달아 합쳤다면 다음 날 야간 결과를 확인해요.
  No CI run on main after merging (Stefan's decision); the nightly run checks main.

## PR 열기 전 / Before opening a PR
```bash
python3 tools/validate_data.py --strict          # 오류·경고 0 / 0 errors, 0 warnings
python3 -m unittest discover -s tools/tests       # 검증기·저장소 규칙 / validator + repo rules
GODOT=/path/to/godot tools/run_tests.sh           # GUT 전부 통과 / all GUT tests pass
GODOT=/path/to/godot tools/sim.sh short           # 결정론 확인 / determinism checked
tools/ci_local.sh lint                            # CI·셸을 바꿨다면 / if you touched CI or shell scripts
```
- PR 템플릿 체크리스트를 모두 채워요. Fill in every checklist item of the PR template.
- CI 체크 두 개가 초록이어야 해요: `ci / validate-data`, `ci / godot-tests`. Both checks must be green.
- `data/` 숫자를 바꿨다면 이유(시뮬 결과)를 적어요. Explain any data number change (sim results).
- 시뮬 정답 해시(`tests/fixtures/sim_golden/expected.json`)는 시뮬 코드를 일부러 바꾼 작업에서만 갱신해요.

## 에이전트 권한 / Agent access
- 에이전트용 토큰은 **이 저장소 하나**만, 최소 권한: Contents 읽기·쓰기(작업 브랜치 푸시, `--force-with-lease` 리베이스), Pull requests 읽기·쓰기(squash merge 포함), Issues 읽기·쓰기(선택), Metadata 읽기. Administration·Secrets·Actions 설정 권한은 주지 않아요. Workflows 권한은 CI 작업일 때만. main 푸시·main force-push는 토큰이 허용하더라도 하지 않아요.
- Fine-grained token for this one repo only; never admin. GitHub Free cannot stop a token from pushing to main, so rule 1 is a promise.

## 실수했을 때 / If something goes wrong
- main에 직접 들어간 커밋은 숨기지 말고 Stefan에게 알려요. 되돌리기는 revert PR로.
  Report accidental pushes to `main`; fix with a revert PR, never a force push.

## 리뷰 / Review
- `.github/CODEOWNERS`(@boomer2 = Stefan)가 모든 PR에 Stefan 리뷰를 자동 요청해요(합치기를 막지는 않음). Stefan 자신이 연 PR에는 요청이 생기지 않아요.
  CODEOWNERS auto-requests Stefan's review; it does not block merges on GitHub Free, and is skipped on PRs Stefan opens himself.
- 이슈 양식: 작업, 버그, 번역 문제(`.github/ISSUE_TEMPLATE/`). Issue forms: task, bug, translation.

## 기술 기준 / Tech baseline
- Godot **4.7.2-stable** 고정, **GDScript만**(C# 없음), 정적 타입 필수(타입 없는 선언은 오류). Pinned Godot 4.7.2, GDScript only, static typing enforced.
- 테스트 / Tests: GUT (`tests/unit`), Python unittest (`tools/tests`). 결정론적 RNG만 사용(`game/core/rng.gd`), 전역 `randi()` 금지.
