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
GODOT=/path/to/godot tools/sim.sh short   # 시드 시뮬(PR용, 결정론 확인) / seeded sim, determinism checked
GODOT=/path/to/godot tools/sim.sh long    # 야간용 긴 시뮬 / nightly long sim
tools/ci_local.sh                         # 워크플로를 act로 로컬 실행 / run the workflows locally with act
```
엔진 / Engine: Godot **4.7.2-stable 고정 / pinned**, **GDScript만 / GDScript only** (C# 없음). 테스트 / Tests: GUT 9.x.

### CI 사용량 / CI minutes
GitHub Free 비공개 저장소는 월 약 2,000분(Linux) 무료예요. 잡마다 분 단위로 올림해서 과금돼요. Free private repos get ~2,000 Linux minutes/month; each job is rounded up to whole minutes.

| 항목 / Item | 계산 / Math | 분 / Min |
|---|---|---|
| PR 실행 / PR runs (`ci.yml`) | PR 60개 × 실행 3회 × 2분(잡 2개, 각 1분 미만 → 1분) | 360 |
| 야간 / Nightly (`nightly.yml`) | 새 커밋 있는 날 22일 × 2분 + 없는 날 8일 × 1분 | 52 |
| **합계 / Total** | | **약 410분 (무료의 약 20%) / ~410 (~20%)** |

로컬 측정(act, 2026-11-19): 검증 잡 단계 합계 약 8초, Godot 잡 약 13초(가져오기 6초, GUT 5초, 시뮬 0.5초). main 푸시 실행은 없애서(PR이 이미 합친 결과를 검사, 야간이 main 검사) 이전 추정 1,350분보다 크게 줄었어요. 실제 GitHub 실행 시간은 저장소 업로드 후 확인. Measured locally with act; real GitHub timings to be confirmed after upload.

> **추가 요금 0 / No extra charges:** 무료 한도에 닿으면 CI가 멈추게 하기로 했어요. **Stefan이 GitHub Settings → Billing and licensing → Budgets and alerts(메뉴 이름은 GitHub 화면에서 확인)에서 Actions 예산을 US$0으로, 한도 도달 시 사용 중지로 직접 설정해야 해요.** 저장소 파일로는 설정할 수 없어요. Stefan must set an Actions budget of $0 with "stop usage when budget limit is reached" in GitHub billing settings himself.

## 규칙 / Rules — `docs/CONTRIBUTING.md`
GitHub Free라 보호 브랜치가 없어요. 규칙은 약속으로 지켜요. No branch protection on GitHub Free; rules are by convention.
- main 직접 푸시 금지, 항상 PR. Never push to main; always open a PR.
- 한 작업 = 한 PR, CI 초록 + Stefan 승인 후 Stefan이 squash merge. One task per PR; Stefan merges after green CI + approval.
- 코드에 문자열·숫자 하드코딩 금지 — 키와 데이터 파일만. No hardcoded strings or numbers.

## 라이선스 / License
비공개 저장소, 모든 권리 보유. Private, all rights reserved. 폰트 Fusion Pixel은 SIL OFL 1.1 (`fonts/OFL.txt`).
