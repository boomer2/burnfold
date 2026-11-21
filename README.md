# Burnfold (가제 / working title)

우주 바운티헌터 커리어 로그라이트 — 함선전(FTL식) × 근접 전술(CQB) × 던전.
A space bounty-hunter career roguelite: FTL-style ship combat × tactical close-quarters boarding × dungeons.

> 상태 / Status: **CQB 시험과 함선전 시험은 부트 화면에서 플레이할 수 있어요.** The CQB and ship-combat test slices are playable from the boot screen. 커리어 런은 아직 없어요. There is no career run yet. 플레이 안내는 `docs/playtests/M2.md`. 첫 업로드 / first upload: `docs/UPLOAD_GUIDE.md`

## 구조 / Layout
| 경로 Path | 내용 Contents |
|---|---|
| `game/core/` | 순수 로직 클래스(데이터, RNG, 시간, 저장, 현지화, 폰트) / pure logic classes |
| `game/autoload/` | 얇은 오토로드(Data, Rng, GameClock, Saves, L10n) / thin autoloads |
| `game/scenes/boot/` | 디버그 부트 화면 / debug boot screen |
| `game/sim/` | 헤드리스 시드 시뮬 / headless seeded sims |
| `data/*.json` | 모든 게임 내용 (숫자는 tuning TBD) / all game content, placeholder numbers |
| `localization/` | `strings.csv` (en/ko/ja/zh_Hans), `glossary.csv`, `display_budgets.json` |
| `fonts/` | Fusion Pixel 12px (SIL OFL 1.1) |
| `tests/unit/`, `tests/fixtures/` | GUT 테스트와 픽스처 / GUT tests and fixtures |
| `tools/` | 검증기, 테스트·시뮬·CI 스크립트, Python 테스트 / validator, scripts, Python tests |
| `docs/M0_spec.md` | M0 작업 명세 (KO) / M0 task breakdown |
| `docs/M1_spec.md` | M1 작업 명세: CQB 그리드 (KO) / M1 task breakdown, per-task specs in `docs/tasks/` |
| `docs/data_schema.md` | 데이터 스키마·번역 규칙 / data schema, localization rules |
| `docs/STYLE_GDSCRIPT.md` | GDScript 스타일 가이드 / style guide |
| `docs/CONTRIBUTING.md` | 작업 규약 (AI 에이전트 필독) / contribution rules (required for AI agents) |
| `docs/tasks/_template.md` | 작업 명세 양식 / task spec template |
| `docs/UPLOAD_GUIDE.md` | 첫 업로드 안내 (Stefan) / first upload steps |
| `.github/ISSUE_TEMPLATE/` | 이슈 양식: 작업·버그·번역 / issue forms |
| `.github/workflows/ci.yml` | PR 체크: `ci / validate-data`, `ci / godot-tests` (테스트 + 짧은 시뮬) / PR checks |
| `.github/workflows/nightly.yml` | 매일 03:00 KST 긴 시뮬 + 수동 실행 / nightly long sim + manual |

## 준비 / Setup
- Godot **4.7.2-stable** (공식 빌드 / official build). 스크립트는 `GODOT=/path/to/godot`로 지정, 없으면 PATH의 `godot`. Linux CI는 `tools/install_godot.sh`(SHA-512 확인).
- Python 3.12+: `pip install -r tools/requirements.txt` (fontTools, 글리프 검사 / glyph check).
- 처음 받은 뒤 한 번 / once after cloning: `GODOT=/path/to/godot tools/import.sh` (첫 가져오기 오류 없이 / error-free first import).
- 내보내기 템플릿은 저장소에 없어요. `tools/export_check.sh`가 공식 4.7.2 파일을 받아 SHA-512를 확인하고 `~/.local/share/godot/export_templates/4.7.2.stable/`에 넣어요. Export templates are not in the repo; the script downloads the official 4.7.2 pack (SHA-512 pinned).

## 실행 / Run
```bash
python3 tools/validate_data.py --strict   # 데이터·번역·글리프·표시 폭 검증 / validate data + strings
python3 -m unittest discover -s tools/tests  # 검증기·저장소 파일 테스트 / validator + repo tests
GODOT=/path/to/godot tools/run_tests.sh   # GUT 9.7.1 헤드리스 테스트 / headless tests
GODOT=/path/to/godot tools/sim.sh short   # 시드 시뮬(PR용, 결정론 확인) / seeded sim, determinism checked
GODOT=/path/to/godot tools/sim.sh long    # 야간용 긴 시뮬 / nightly long sim
tools/ci_local.sh                         # 워크플로를 act로 로컬 실행 / run the workflows locally with act
GODOT=/path/to/godot tools/export_check.sh  # Linux 내보내기 후 데이터 포함 확인 / export Linux and check packed data
GODOT=/path/to/godot tools/export_mac.sh    # macOS universal .app zip, 데이터 포함 확인 / export macOS zip and check packed data
```
엔진 / Engine: Godot **4.7.2-stable 고정 / pinned**, **GDScript만 / GDScript only** (C# 없음, 정적 타입 필수 / static typing required). 테스트 / Tests: GUT 9.7.1. 부트 화면 / boot screen: `godot --path .`

### CI 사용량 / CI minutes
GitHub Free 비공개 저장소는 월 약 2,000분(Linux) 무료예요. 잡마다 분 단위로 올림해서 과금돼요. Free private repos get ~2,000 Linux minutes/month; each job is rounded up to whole minutes.

| 항목 / Item | 계산 / Math | 분 / Min |
|---|---|---|
| PR 실행 / PR runs (`ci.yml`) | PR 60개 × 실행 3회 × 3분(검증 잡 1분, Godot 잡 약 90초 → 2분: GUT에 함선 시뮬·정답 검사가 포함됨) | 540 |
| 야간 / Nightly (`nightly.yml`) | 새 커밋 있는 날 22일 × 약 8분(M1-10 1만 판 + M2-10 함선 100판, 같은 프로세스 재실행 없음·다른 프로세스 비교만, 상자에서 긴 시뮬 365초) + 없는 날 8일 × 1분 | 약 185 |
| **합계 / Total** | | **약 725분 (무료의 약 36%) / ~725 (~36%)** |

로컬 측정(act, 2026-11-19): 검증 잡 단계 합계 약 8초, Godot 잡 약 13초(가져오기 6초, GUT 5초, 시뮬 0.5초). main 푸시 실행은 없애서(PR이 이미 합친 결과를 검사, 야간이 main 검사) 이전 추정 1,350분보다 크게 줄었어요. 실제 GitHub 실행 시간은 저장소 업로드 후 확인. Measured locally with act; real GitHub timings to be confirmed after upload.

> **추가 요금 0 / No extra charges:** 무료 한도에 닿으면 CI가 멈추게 하기로 했어요. **Stefan이 GitHub Settings → Billing and licensing → Budgets and alerts(메뉴 이름은 GitHub 화면에서 확인)에서 Actions 예산을 US$0으로, 한도 도달 시 사용 중지로 직접 설정해야 해요.** 저장소 파일로는 설정할 수 없어요. Stefan must set an Actions budget of $0 with "stop usage when budget limit is reached" in GitHub billing settings himself.

## 규칙 / Rules — `docs/CONTRIBUTING.md`
GitHub Free라 보호 브랜치가 없어요. 규칙은 약속으로 지켜요. No branch protection on GitHub Free; rules are by convention.
- main 직접 푸시 금지, 항상 PR. Never push to main; always open a PR.
- 한 작업 = 한 PR, CI 초록이면 에이전트가 squash merge. 작업 브랜치는 리베이스 후 `--force-with-lease`만. main 직접 푸시·main force-push는 금지. One task per PR; the agent squash-merges when CI is green.
- 코드에 문자열·숫자 하드코딩 금지 — 키와 데이터 파일만. No hardcoded strings or numbers.
- 코드 스타일 / Code style: `docs/STYLE_GDSCRIPT.md`, `.editorconfig`.

## 라이선스 / License
비공개·독점, 모든 권리 보유(`LICENSE`, M0 임시 문구 — Stefan이 나중에 바꿀 수 있음). Private and proprietary, all rights reserved (placeholder).
제3자 / Third party: 폰트 Fusion Pixel은 SIL OFL 1.1 (`fonts/OFL.txt`), GUT는 MIT (`addons/gut/LICENSE.md`).
