# 첫 업로드 안내 / First upload guide (Stefan @boomer2, macOS)

M0가 끝났어요. 지금까지의 작업은 압축 파일 `burnfold-M0-final.zip` 안에 **git 기록(`.git`)째로** 들어 있어요.
아래 순서대로 하면 빈 비공개 저장소를 만들고, 기록을 그대로 올리고, CI가 실제로 도는지까지 확인할 수 있어요.
GitHub 화면의 메뉴 이름은 바뀔 수 있어요. **(화면에서 확인)** 표시가 있는 곳은 비슷한 이름을 찾으면 돼요.

예상 시간: 20~30분. 필요한 것: GitHub 계정 @boomer2, Mac 터미널, git(없으면 `xcode-select --install`), GitHub CLI `gh`(권장, `brew install gh`).

---

## 1. 빈 비공개 저장소 만들기
1. https://github.com/new 를 열어요.
2. Owner: **boomer2**, Repository name: **burnfold** (다른 이름이면 아래 명령과 `.github/ISSUE_TEMPLATE/config.yml`의 주소도 그 이름으로 바꿔요).
3. **Private** 선택.
4. **README, .gitignore, license는 모두 추가하지 않아요.** (체크·선택 없이 비워 두기 — 압축 파일에 이미 있고, 추가하면 첫 푸시가 거절돼요.)
5. **Create repository**.

## 2. Actions 예산 US$0 + 한도에서 중지 (추가 요금 0)
1. https://github.com/settings/billing 를 열어요(계정 설정 → Billing and licensing).
2. **Budgets and alerts** → **New budget**.
3. Budget Type: **Product-level budget**, 제품(Product): **Actions**.
4. Budget scope: 계정 전체(또는 burnfold 저장소만) **(화면에서 확인)**.
5. Budget amount: **0** (US$).
6. **Stop usage when budget limit is reached**를 체크해요(이 옵션이 없으면 그 예산은 원래 한도에서 멈추는 종류예요).
7. (권장) **Receive budget threshold alerts** 체크 → 75%·90%·100%에 메일.
8. **Create budget**.

무료 포함량(비공개 저장소 Linux 약 2,000분/월)은 그대로 쓰고, 넘으면 그달은 CI가 멈춰요. 예상 사용량은 월 약 410분이에요(`README.md` CI 사용량 표).

## 3. 저장소 설정
저장소 페이지 → **Settings**.

**3-1. Actions 권한** — Settings → Actions → General **(화면에서 확인)**
- Actions permissions: 모두 허용하거나, 더 좁게 하려면 "**Allow boomer2, and select non-boomer2, actions and reusable workflows**" + "**Allow actions created by GitHub**" 체크. 우리 워크플로는 GitHub 공식 액션(`actions/checkout`, `setup-python`, `cache`, `upload-artifact`)만 써요.
- Workflow permissions: **Read repository contents and packages permissions**(읽기 전용). "Allow GitHub Actions to create and approve pull requests"는 **체크하지 않아요**.
- Save.

**3-2. 합치기 방식** — Settings → General → Pull Requests **(화면에서 확인)**
- **Allow merge commits**: 끄기
- **Allow squash merging**: 켜기, 기본 커밋 메시지 **Pull request title** **(화면에서 확인)**
- **Allow rebase merging**: 끄기
- **Automatically delete head branches**: 켜기

**3-3. (선택) 이슈 라벨** — Issues → Labels → New label: `task`, `localization` (`bug`는 기본으로 있어요). 이슈 양식이 이 라벨을 붙여요.

보호 브랜치는 GitHub Free 비공개 저장소에서 쓸 수 없어서 설정하지 않아요. 규칙은 `docs/CONTRIBUTING.md` 약속으로 지켜요.

## 4. 압축 풀기와 기록 확인 (Mac 터미널)
압축 파일이 `~/Downloads`에 있다고 가정해요. Finder에서 더블클릭해도 되지만 터미널이 확실해요(`.git`은 숨김 폴더라 Finder에 안 보여요).

```bash
cd ~/Downloads
unzip -q burnfold-M0-final.zip        # burnfold/ 폴더가 생겨요 (.git 포함)
cd burnfold
ls -a                                  # .git 이 보여야 해요
git status                             # "On branch main" + "nothing to commit, working tree clean"
git log --oneline | wc -l              # 15
git log --oneline | head -3            # 맨 위: "M0-15: ..." 그 아래 "M0-02: ...", "M0-14: ..."
git log --format='%h %an %ad %s' --date=short | tail -1   # 맨 처음 커밋: M0-01 (2026-11-19)
git fsck --no-dangling                 # 아무 오류도 없어야 해요
git remote -v                          # 아무것도 안 나와야 해요 (아직 어디에도 연결 안 됨)
git config --local user.name           # 아무것도 안 나와야 해요 (봇 이름이 남아 있지 않음)
```
- 커밋 작성자는 "Burnfold Bot"으로 남아 있어요. GitHub에서는 계정에 연결되지 않은 작성자로 보여요. 기록을 바꾸지 않는 게 안전해서 그대로 둬요. 앞으로의 커밋은 Stefan의 git 설정(`git config --global user.name`, `user.email`)으로 기록돼요.
- 만약 `git status`가 `tools/*.sh`를 "modified"(모드 변경)로 보여 주면: `chmod +x tools/*.sh` 후 다시 `git status`.

## 5. 올리기 (첫 푸시)
**HTTPS + GitHub CLI(권장)**
```bash
gh auth login -s workflow              # GitHub.com → HTTPS → 브라우저 로그인. workflow 권한이 있어야 .github/workflows 파일을 올릴 수 있어요
git remote add origin https://github.com/boomer2/burnfold.git
git push -u origin main
```
이미 `gh`로 로그인돼 있다면 `gh auth refresh -s workflow`로 권한만 추가해요.

**SSH 키를 쓰는 경우**
```bash
git remote add origin git@github.com:boomer2/burnfold.git
git push -u origin main
```

확인:
- 저장소 첫 화면에 README가 보이고, 커밋 수가 **15**.
- `git status` → "Your branch is up to date with 'origin/main'".
- **Actions 탭에 아직 실행이 없는 게 정상이에요.** main 푸시에는 CI가 돌지 않게 정했어요(PR과 야간만).

## 6. 첫 야간 실행을 손으로 한 번
1. 저장소 → **Actions** → 왼쪽 **nightly** → **Run workflow**.
2. Branch: `main`, seeds: `20`, force: 체크 그대로 → **Run workflow**.
3. 2~3분 뒤 초록 체크. 실행 화면 아래 **Artifacts**에 `nightly-sim-1`(시뮬 보고서, 7일 보관).
4. 이 실행이 main에 Godot 캐시를 만들어서, 이후 모든 PR이 캐시를 같이 써요.

이후로는 매일 03:00(한국·일본 시간)에 자동으로 돌고, 26시간 안에 main에 새 커밋이 없으면 1분 안에 끝나요.

## 7. 시험 PR로 체크 두 개 확인
```bash
git switch -c m0-99-ci-smoke
git commit --allow-empty -m "M0-99: CI smoke test"
git push -u origin m0-99-ci-smoke
gh pr create --fill                    # 또는 git push 출력에 나온 링크로 웹에서 PR 만들기
```
- PR 화면에 **ci / validate-data**, **ci / godot-tests** 두 체크가 뜨고 2~3분 안에 초록이 돼요.
- PR 설명란에 PR 템플릿(체크리스트)이 자동으로 채워져 있어야 해요.
- 직접 연 PR이라 CODEOWNERS 리뷰 요청은 생기지 않아요(정상). 에이전트가 연 PR에서는 Stefan에게 리뷰 요청이 가요.
- 확인이 끝나면 합치지 말고 **Close pull request** → **Delete branch**. 로컬에서는:
```bash
git switch main
git branch -D m0-99-ci-smoke
```

## 8. (선택) 에이전트용 토큰
에이전트가 직접 브랜치를 올리고 PR을 열게 하려면 Settings(계정) → Developer settings → Personal access tokens → **Fine-grained tokens** **(화면에서 확인)**:
- Repository access: **Only select repositories → burnfold**
- Permissions: Contents **Read and write**, Pull requests **Read and write**, Issues Read and write(선택), Metadata Read. Administration·Secrets·Workflows는 주지 않아요(CI 작업 때만 Workflows).
- 만료일을 짧게(예: 30~90일). GitHub Free는 이 토큰의 main 푸시를 막을 수 없어서, "main 직접 푸시 금지"는 약속이에요.

## 9. 끝나면
"업로드 끝"이라고 알려 주세요. 다음은 M1 작업 명세(`docs/tasks/_template.md` 형식)부터 시작해요.

---
문제가 생기면 / If something fails
| 증상 | 해결 |
|---|---|
| `push` 가 "rejected ... fetch first" | 1단계에서 README 등을 추가한 경우. 저장소를 지우고 빈 저장소로 다시 만들어요(force push는 쓰지 않기). |
| `refusing to allow an OAuth App to create or update workflow` | `gh auth refresh -s workflow` 후 다시 `git push -u origin main`. |
| Actions가 "budget" 때문에 안 돌아요 | 이번 달 무료 포함량을 다 쓴 경우. 다음 달까지 기다리거나 예산을 조정해요. |
| nightly 수동 실행 버튼이 없어요 | Actions가 꺼져 있는지 3-1 확인. 워크플로 파일은 main에 있어야 해요. |
