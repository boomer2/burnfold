# Burnfold (가제 / working title)

우주 바운티헌터 커리어 로그라이트 — 함선전(FTL식) × 근접 전술(CQB) × 던전.
A space bounty-hunter career roguelite: FTL-style ship combat × tactical close-quarters boarding × dungeons.

> 상태 / Status: **M0 (기반 공사 / foundation)** — 게임은 아직 플레이할 수 없어요. Not playable yet.

## 구조 / Layout
| 경로 Path | 내용 Contents |
|---|---|
| `docs/M0_spec.md` | M0 작업 명세 (KO) / M0 task breakdown |
| `docs/data_schema.md` | 데이터 스키마 / data schema |
| `data/*.json` | 모든 게임 내용 (숫자는 tuning TBD) / all game content, placeholder numbers |
| `localization/` | `strings.csv` (en/ko/ja/zh_Hans), `glossary.csv` |
| `tools/validate_data.py` | 데이터·현지화 검증 / data + localization validator |
| `docs/CONTRIBUTING.md` | 작업 규약 (AI 에이전트 필독) / contribution rules (required for AI agents) |
| `.github/workflows/ci.yml` | PR·main 푸시: 테스트 + 짧은 시뮬 (초안, 미검증) / PR + main: tests + short sim (draft, untested) |
| `.github/workflows/nightly.yml` | 매일 03:00 KST 긴 시뮬 + 수동 실행 (초안, 미검증) / nightly long sims + manual (draft, untested) |

## 실행 / Run
```bash
python3 tools/validate_data.py          # 데이터·번역 검증 / validate data + strings
GODOT=/path/to/godot tools/run_tests.sh # GUT 9.7.1 헤드리스 테스트 / headless tests
godot --headless --path . -- --sim --seed 1 --runs 100   # 시뮬 (M0-13 이후) / sim (after M0-13)
```
엔진 / Engine: Godot **4.7.2-stable 고정 / pinned**, **GDScript만 / GDScript only** (C# 없음). 테스트 / Tests: GUT 9.x.

CI 예산 / CI budget: GitHub Free 비공개 저장소 월 약 2,000분 중 예상 약 1,350분 (PR 1회 약 5분, 야간 약 15분). ~1,350 of ~2,000 free minutes/month estimated.

> **추가 요금 0 / No extra charges:** 무료 한도에 닿으면 CI가 멈추게 하기로 했어요. **Stefan이 GitHub Settings → Billing and licensing → Budgets and alerts(메뉴 이름은 GitHub 화면에서 확인)에서 Actions 예산을 US$0으로, 한도 도달 시 사용 중지로 직접 설정해야 해요.** 저장소 파일로는 설정할 수 없어요. Stefan must set an Actions budget of $0 with "stop usage when budget limit is reached" in GitHub billing settings himself.

## 규칙 / Rules — `docs/CONTRIBUTING.md`
GitHub Free라 보호 브랜치가 없어요. 규칙은 약속으로 지켜요. No branch protection on GitHub Free; rules are by convention.
- main 직접 푸시 금지, 항상 PR. Never push to main; always open a PR.
- 한 작업 = 한 PR, CI 초록 + Stefan 승인 후 Stefan이 squash merge. One task per PR; Stefan merges after green CI + approval.
- 코드에 문자열·숫자 하드코딩 금지 — 키와 데이터 파일만. No hardcoded strings or numbers.

## 라이선스 / License
비공개 저장소, 모든 권리 보유. Private, all rights reserved. 폰트 Fusion Pixel은 SIL OFL 1.1 (`fonts/OFL.txt`).
