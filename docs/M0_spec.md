# Burnfold — M0 작업 명세 (초안 v1.1, 2026-11-19 · Stefan M0 결정 반영)

> 기획서: 게임 기획서 v1.2 (캔버스). 이 문서는 M0(기반 공사) 단계만 다뤄요.
> 숫자 중 `tuning: TBD`로 표시된 값은 모두 자리표시 값이에요. M1~M2에서 헤드리스 시뮬로 맞춰요.
> 저장소는 Stefan이 직접 만들어요. 이 폴더는 그대로 첫 커밋할 수 있게 준비한 초안이에요.

## 0. 진행 상황 (2026-11-19 기준)

| 작업 | 상태 | 메모 |
|---|---|---|
| M0-01 프로젝트 골격 | **완료(로컬)** | Godot 4.7.2-stable 공식 Linux 빌드(SHA-512 일치)로 헤드리스 가져오기·부팅 오류 0 확인 |
| M0-02 저장소 기본 파일 | **완료(로컬)** | `.editorconfig`(GDScript 탭, LF, UTF-8), `docs/STYLE_GDSCRIPT.md`, `LICENSE`(독점·모든 권리 보유 임시 문구 + 폰트 OFL·GUT MIT 안내), README 정리(구조·준비·실행 명령), `.gitattributes` 점검(CRLF로 저장돼 있던 CSV 2개를 LF로 정리). 정적 타입 누락을 경고 → **오류**로(`untyped_declaration=2`, 일부러 넣은 타입 없는 변수에서 실패 확인). 작업 명세 템플릿은 M0-15에서. Python 9개 |
| M0-03 GUT·헤드리스 러너 | **완료(로컬)** | GUT 9.7.1, `tools/run_tests.sh`, 스모크 테스트 5개 통과, 실패 시 종료 코드 1 확인 |
| M0-04 데이터 레지스트리 | **완료(로컬)** | `game/core/data_registry.gd` + `Data` 오토로드, 테스트 11개(픽스처 4종), 헤드리스 부팅 시 데이터 오류면 종료 코드 1 |
| M0-06 결정론적 RNG | **완료(로컬)** | `SeededRng`(game/core/rng.gd), 스트림 6개, 상태 JSON 저장·복원, 전역 randi() 금지 검사 테스트. 테스트 10개 |
| M0-07 게임 시간 유틸 | **완료(로컬)** | `GameTime`(game/core/time.gd), 턴 길이는 cqb_rules.json에서 읽음, 일시 정지, 상태 저장. 테스트 7개 |
| M0-08 저장 시스템 스텁 | **완료(로컬)** | `SaveService`(game/core/save_service.gd) + `Saves` 오토로드(user://saves/slot_N.json). 원자적 쓰기, 전투 중 `UI_SAVE_BLOCKED_COMBAT`, 버전 다르면 마이그레이션 훅, 아이언맨 플래그 자리. 테스트 9개 |
| M0-09 현지화 파이프라인 | **완료(로컬)** | strings.csv → Godot Translation 4개 등록(project.godot), `Localization`(game/core/localization.gd) + `L10n` 오토로드(언어 선택을 user://settings.cfg에 저장, 처음엔 OS 언어), 영어 대체, 누락 키 검출, `{name}` 치환, 씬·코드 표시 문자열 금지 검사. 테스트 10개 |
| M0-12 Fusion Pixel 폰트·기본 테마 | **완료(로컬)** | 공식 릴리스 2026.11.10의 12px proportional OTF 4개(latin·ko·ja·zh_hans, 원본 그대로) + `fonts/OFL.txt`·`fonts/LICENSES/`·`fonts/README.md`(출처·SHA-256). 프로젝트 테마 기본 폰트 12px, 안티앨리어싱·힌팅·서브픽셀·시스템 대체 끔. 언어 바꾸면 폰트도 교체. 부트 화면에 4개 언어 줄. 테스트 7개 |
| M0-11 글리프 검사 | **완료(로컬)** | `validate_data.py`가 strings.csv·glossary.csv의 모든 글자를 언어별 폰트 cmap으로 검사(fontTools 4.65.0, `tools/requirements.txt`), Godot `GlyphCheck`가 `Font.has_char`로 같은 검사. 폰트에 없는 글자 1개(U+20000) 픽스처에서 둘 다 실패. CI·야간에 `--strict`로 실행. 검증기 경고 0. GUT 5개 + Python 3개 |
| M0-05 데이터 검증 이중화 | **완료(로컬)** | `tools/data_rules.py`(Python)가 `DataRegistry`(Godot)와 같은 규칙·같은 오류 문장. 정답 목록 `tests/fixtures/expected_errors.json`(8가지 경우)과 두 쪽이 정확히 같은지 테스트. 규칙 추가: `_meta.schema`, id·키 형식, enum, power_per_level 길이, 외계 종족 25%. 새 픽스처 2개(확정값 변경, 스키마 위반). GUT 2개 + Python 4개 |
| M0-10 현지화 자동 검사 | **완료(로컬)** | 누락 키(데이터 키 포함)·빈 번역·키 형식·자리표시자 불일치·깨진 자리표시자·용어집(고정 감탄사, 번역 용어)·표시 폭을 전부 오류로. 폭은 언어별 폰트로 실제 픽셀을 잼(`localization/display_budgets.json`, Python + Godot). 일부러 깨뜨린 경우 11가지가 각각 정확히 그 오류만 냄. Python 2개 + GUT 4개 |
| 번역 키 | 보강 | 데이터 이름·설명 키 36개를 4개 언어로 추가(AI 번역), 검증 경고는 글리프 검사 생략 1개만 |
| M0-16 디버그 부트 화면 | **완료(로컬)** | 부트 화면에 빌드·버전(0.1.0-m0)·렌더러, 창 크기→640×360 정수 배율, 데이터 상태(파일 8개·항목 수 또는 오류 수), 커리어 시드 + 새 시드, 저장 슬롯 상태 + 저장·불러오기 테스트, 언어 버튼 4개(각 언어 이름은 그 언어 폰트로), 폰트 미리보기. 모든 글자는 현지화 키. `DisplayScale`, `SaveService.peek`. 1280×720·1280×800(Steam Deck, 위아래 40px 검은 띠)에서 픽셀 단위 정확한 2배 확인. GUT 9개 |
| M0-13 헤드리스 시뮬 러너 | **완료(로컬)** | `game/sim/`(SimRunner·ContractSim·sim_cli). 인자 `--mode=short|long`, `--seed`, `--seeds`, `--runs`, `--days`, `--scenario`, `--out`, `--check-determinism`. 짧은 모드(시드 5개 × 계약 50건 + 10일 경제) 0.01초, 긴 모드(시드 20개 × 1000건 + 100일) 0.3초. 같은 시드면 JSON 보고서가 바이트 단위로 같음(같은 프로세스·다른 프로세스 둘 다). 고정 데이터 복사본으로 정답 해시 비교(다른 컴퓨터에서도 같은지). GUT 13개 |
| M0-14 GitHub Actions CI | **완료(로컬 검증)** | `ci.yml`(PR: validate-data → godot-tests, 이름 고정) + `nightly.yml`(03:00 KST, 새 커밋 없으면 건너뜀) 확정. `tools/install_godot.sh`(4.7.2 고정 + SHA-512 확인), Godot·pip 캐시, 같은 PR 이전 실행 취소, 아티팩트 7일, 권한 읽기 전용. actionlint·shellcheck 통과, act로 PR·야간(예약·건너뜀·수동) 실제 실행 통과, 데이터를 깨뜨리면 빨간색 확인. 월 예상 약 410분/2,000분. Python 6개 |
| M0-15 작업 규약·템플릿 | **완료(로컬)** | `docs/CONTRIBUTING.md` 개정(브랜치 `m1-03-slug`·`fix-42-slug`, 커밋·PR 제목 `M1-03: ...`, squash merge만, 합친 뒤 main CI 없음 = Stefan 결정, 에이전트 토큰 최소 권한), PR 템플릿 보강(브랜치·테스트 수 전후·시뮬 해시·화면·미확인 항목), 이슈 양식 3개(작업·버그·번역) + 빈 이슈 끔, `docs/tasks/_template.md`(CONTRIBUTING·스타일 가이드 링크), `docs/UPLOAD_GUIDE.md`. `.github/CODEOWNERS`(`* @boomer2`). Python 8개 |
| **M0 전체** | **완료(로컬)** | 16개 작업 모두 완료. GUT 92개 + Python 32개 통과, 검증기 `--strict` 오류·경고 0, CI는 act로 로컬 실행 통과. 업로드는 Stefan이 `docs/UPLOAD_GUIDE.md`대로 |

### M0 완료 요약 (2026-11-19, 로컬)
- **무엇이 생겼나:** Godot 4.7.2(GDScript만, 정적 타입 오류) 프로젝트 골격, 데이터 8종을 읽고 검사하는 레지스트리(Python·Godot 이중 검증, 같은 오류 문장), 시드 RNG 스트림 6개, 게임 시간(CQB 1턴 = 2초), 저장 기본형(원자적 쓰기, 버전 이전), 4개 언어 현지화 + Fusion Pixel 12px + 글리프·표시 폭 검사, 디버그 부트 화면(640×360 정수 배율), 결정론 시뮬 러너(짧은·긴 모드, 정답 해시), CI(PR 체크 2개 + 야간), 저장소 규칙·템플릿.
- **숫자:** 로컬 커밋 15개(작업당 1개, Burnfold Bot), GUT 92개 + Python 32개, 시뮬 짧은 모드 0.01초·긴 모드 약 0.3초, CI 예상 월 약 410분/2,000분.
- **확정된 운영 결정:** M0 끝까지 로컬, 업로드는 Stefan이 한 번에. main 푸시 CI는 빼고 PR + 야간만(Stefan 확인). 합치기는 squash만, Stefan 승인 후 Stefan이.
- **확인하지 못한 것:** GitHub에서의 실제 CI 실행(캐시·아티팩트·체크 표시), Windows·macOS에서 같은 시드 = 같은 해시, 실제 화면과 Steam Deck 실물, 에디터로 처음 열기, AI 번역 품질(원어민 검수 없음 결정).
- **다음:** 업로드(`docs/UPLOAD_GUIDE.md`) → M1 작업 명세(`docs/tasks/_template.md`).
- **업로드 후(2026-11-19):** Stefan이 `boomer2/burnfold`(비공개)에 올림(맨 위 `e161552`), 야간 수동 실행 GitHub에서 성공(35초). M1 명세는 `docs/M1_spec.md`. 앞으로 AI 커밋 작성자는 `Burnfold Bot <37128068+boomer2@users.noreply.github.com>`(기존 커밋 15개는 그대로, Stefan 결정).

저장소 업로드: Stefan 결정(2026-11-19)으로 **M0가 끝날 때까지 로컬 커밋만**, 끝나면 한 번에 올려요.

Godot 실행 파일은 저장소 밖(`/workspace/tools/godot/`, AI 어시스턴트 컴퓨터)에 둬요. 로컬에서는 `GODOT=<경로> tools/run_tests.sh`.

## 1. M0의 목표

게임 내용이 아니라 **AI 코딩 에이전트가 안전하게 작업할 수 있는 바닥**을 깔아요.

1. Godot 프로젝트가 헤드리스로 열리고, 테스트·시뮬·데이터 검증이 한 명령으로 돌아가요.
2. 모든 게임 내용(시스템, 무기, 종족, 계약, 세력, 규칙)은 `data/*.json`에 있고, 코드는 그걸 읽기만 해요.
3. 4개 언어(ko/en/ja/zh_Hans) 문자열이 키로만 화면에 나오고, 번역 누락·자리표시자 불일치·용어집 위반·글자 넘침·폰트에 없는 글자를 CI가 잡아요.
4. 같은 시드면 같은 결과가 나와요(결정론적 RNG). 시뮬과 버그 재현의 기반이에요.
5. 저장 시스템의 뼈대(버전 필드, 전투 중 저장 금지)가 있어요.
6. 변경 요청(PR)마다 CI가 돌고, 통과 + Stefan 승인이 있어야 main에 합쳐져요.

## 2. 범위

| 포함 | 제외(M1 이후) |
|---|---|
| 프로젝트 골격, 폴더 구조, 오토로드 | 함선전·CQB·던전 실제 플레이 |
| 데이터 로더와 검증 | 밸런스 수치 확정 |
| 현지화 파이프라인과 자동 검사 | 최종 번역 품질 |
| 헤드리스 테스트(GUT), 시뮬 러너 골격 | 실제 밸런스 시뮬 시나리오 |
| 결정론적 RNG, 시간 변환(1턴 = 2초) | 아트(플레이스홀더만) |
| 저장 스텁, 디버그 부트 화면 | Steam 연동 |
| GitHub Actions, 브랜치·PR 규칙 | 스토어 페이지 |

## 3. 기술 결정 (M0 기준, 근거 포함)

| 항목 | 결정 | 근거 |
|---|---|---|
| 엔진 버전 | **Godot 4.7.2-stable 고정** (Stefan 확정 2026-11-19) | 2026-11-19 기준 최신 안정판(godotengine.org 다운로드 아카이브). 4.8은 아직 beta4. 4.8 정식이 나오면 별도 작업으로 올림 |
| 스크립트 언어 | **GDScript만, C# 없음** (Stefan 확정 2026-11-19) | 헤드리스 CI가 단순(.NET SDK 불필요), 에이전트 예제가 많음, GUT와 바로 맞음 |
| 테스트 프레임워크 | **GUT 9.x** (Godot 4.7용 버전은 설치 시 README 표에서 확인) | GDScript만으로 동작, 명령줄 스크립트 하나(`gut_cmdln.gd`)로 헤드리스 실행·실패 시 종료 코드 1, JUnit XML 출력, MIT. gdUnit4도 좋지만 C# 지원·자체 도구가 많아 우리 규모엔 과함 |
| 데이터 형식 | **JSON** (`data/*.json`) | 에이전트가 읽고 쓰기 쉬움, diff가 깔끔, Python으로도 검증 가능. `.tres`는 Godot 전용이라 외부 검증·리뷰가 어려움 |
| 번역 형식 | **CSV** (`localization/strings.csv`) → Godot Translation 가져오기 | 4개 언어가 한 줄에 있어 누락이 바로 보임. 복수형이 필요해지면 PO로 옮김 |
| 중국어 로케일 코드 | `zh_Hans` (M0-09에서 TranslationServer 동작 확인, 안 되면 `zh_CN`) | 간체 표기 |
| 데이터 검증 | `tools/validate_data.py` (Python 3, 의존성 없음) | Godot 없이 1초 안에 돌아 PR 게이트로 가장 쌈. 런타임 검증은 Godot 쪽에서 한 번 더 |

### 3-1. Stefan 확정 결정 (2026-11-19, 기획서 v1.2.1)

| # | 결정 | 이 문서에 미치는 영향 |
|---|---|---|
| D1 | 스크립트는 **GDScript만**(C# 없음) | .NET SDK·C# 빌드 없음. CI는 표준 Linux 빌드만 받음. 모든 코드는 정적 타입 GDScript |
| D2 | Godot **4.7.2-stable 고정** | CI·로컬 모두 같은 버전. 버전 올리기는 Stefan 승인 후 별도 PR 1건 |
| D3 | **GitHub Free**, 합치기 규칙은 **약속**(시스템 강제 없음) | 보호 브랜치·필수 리뷰·규칙 세트 사용 불가. 대신 `docs/CONTRIBUTING.md` 규약, PR 템플릿 체크리스트, 항상 같은 이름의 CI 체크, 선택형 CODEOWNERS로 지킴(M0-14, M0-15) |
| D4 | CI: **PR마다 테스트 + 짧은 시뮬**, **긴 시뮬은 매일 밤** | `ci.yml`(PR, 수동. M0-14에서 main 푸시 실행은 뺌, 야간이 main 검사. Stefan 확인 2026-11-19) + `nightly.yml`(cron + 수동 실행). 예상 사용량은 6장 |

## 4. 폴더 구조 (M0 끝 기준)

```
burnfold/
  project.godot
  game/
    core/        규칙 로직만 (씬·노드 의존 없음): rng.gd, time.gd, data_registry.gd, save_service.gd
    sim/         헤드리스 시뮬 진입점: sim_runner.gd
    scenes/      boot/ (디버그 부트 화면)
    ui/          테마, 폰트 설정
  data/          JSON 원본 (이 폴더의 파일들)
  localization/  strings.csv, glossary.csv
  fonts/         Fusion Pixel 12px + OFL.txt
  tests/
    unit/        test_*.gd (GUT)
    sim/         시뮬 스모크 테스트
  tools/         validate_data.py 등 Python 도구
  docs/          M0_spec.md, data_schema.md, tasks/, decisions/
  addons/gut/    GUT (버전 고정, 커밋에 포함)
  .github/workflows/ci.yml, nightly.yml, pull_request_template.md, CODEOWNERS(선택)
  docs/CONTRIBUTING.md  AI 에이전트·사람 공통 작업 규약
```

규칙: `game/core/`는 `Node`·씬을 참조하지 않아요. 그래야 시뮬과 단위 테스트가 화면 없이 돌아요.

## 5. 작업 목록 (에이전트용 이슈 단위)

추정은 AI 에이전트 1명 + Stefan 리뷰 기준이에요. 한 작업 = 한 PR.

### M0-01 Godot 4.7.2 프로젝트 골격
- 설명: `project.godot` 생성, 4장 폴더 구조, 기본 해상도 640×360·정수 배율 스트레치, 픽셀 아트용 텍스처 필터 Nearest.
- 완료 조건: `godot --headless --path . --quit`가 오류 없이 종료. 폴더가 4장과 같음. `.gitignore`가 `.godot/`를 제외.
- 구현 메모(2026-11-19 완료): 렌더러 GL Compatibility(2D·Steam Deck), 스트레치 viewport + integer + keep, 창 1280×720, 2D 픽셀 스냅. 오토로드 자리 4개(`Data`, `Rng`, `GameClock`, `Saves` → `game/autoload/`, 실제 구현은 M0-04/06/07/08). `localization/glossary.csv`는 번역으로 가져오지 않도록 `importer="keep"`.
- 의존: 없음 · 추정: 0.25일

### M0-02 저장소 기본 파일
- 설명: README, `.gitignore`, `.editorconfig`, GDScript 스타일 가이드(정적 타입 필수, `class_name` 규칙), `docs/tasks/_template.md`.
- 완료 조건: 파일이 있고 README에 로컬 실행 명령 3개(테스트·시뮬·데이터 검증)가 적혀 있음.
- 의존: M0-01 · 추정: 0.25일
- 구현 메모(2026-11-19, 완료): `tools/tests/test_repo_files.py`가 필수 파일, LF·파일 끝 줄바꿈, 줄 끝 공백, GDScript 탭 들여쓰기, 정적 타입 오류 설정, 오토로드에 class_name 없음, LICENSE 안내, README 명령 3개, git에 CRLF로 저장된 파일 없음을 검사(addons·fonts 제외). 파일 끝 줄바꿈이 없던 픽스처 4개 보정(검사 결과 변화 없음).

### M0-03 GUT 설치와 헤드리스 테스트 러너
- 설명: GUT를 `addons/gut/`에 고정 버전으로 추가. `tools/run_tests.sh` 작성. 예제 테스트 1개.
- 완료 조건: `tools/run_tests.sh`가 헤드리스로 돌고, 실패 테스트가 있으면 종료 코드 1. JUnit XML이 `reports/`에 생성.
- 의존: M0-01 · 추정: 0.5일

### M0-04 데이터 레지스트리(DataRegistry)
- 설명: `game/core/data_registry.gd`. 시작 시 `data/*.json`을 읽어 id로 조회(`get_item("weapons", "rail_light")`). `_meta.schema_version` 확인.
- 완료 조건: 8개 데이터 파일을 모두 읽음. 없는 id 조회 시 명확한 오류. 단위 테스트 5개 이상.
- 구현 메모(2026-11-19 완료): `DataRegistry`(RefCounted, Node 의존 없음)가 파일 존재·JSON 파싱·`_meta.schema_version`·필수 필드·중복 id·참조(무기→시스템, 발주처→세력, 특성→종족)·확정값(계약 배율, 영입 가능 종족, 1턴 = 2초, 빈사 2턴, 비콘 250cr)을 검사. 오류 형식 `파일: 키: 이유`. 조회: `get_item`, `has_item`, `ids`, `get_doc`, 분류별 `weapon()`·`ship_system()`·`species()`·`crew_trait()`·`contract()`·`faction()`·`cqb_rules()`·`notoriety_rules()`. `Data` 오토로드는 시작 시 `res://data`를 읽고 오류를 `push_error`로 출력, 디버그에서는 assert로 멈추고 헤드리스(CI)에서는 종료 코드 1. 테스트 픽스처는 `tests/fixtures/`(Godot 가져오기 제외용 `.gdignore`). 내보내기 빌드에서 `data/*.json`을 포함하는 설정은 M1 내보내기 작업에서 확인.
- 의존: M0-03 · 추정: 0.5일

### M0-05 데이터 검증 이중화
- 설명: `tools/validate_data.py`(초안 있음)를 `docs/data_schema.md`에 맞춰 보강. Godot 런타임에서도 필수 필드·참조 검사.
- 완료 조건: 필수 필드 누락·중복 id·잘못된 참조·확정값(계약 배율, 1턴 = 2초, 빈사 2턴, 비콘 250cr) 변경을 둘 다 오류로 잡음. 일부러 깨뜨린 픽스처 테스트 포함.
- 구현 메모(2026-11-19 완료): 규칙을 한 곳에서 생성하는 대신 두 구현을 정답 목록으로 묶음(Python은 CI에서 Godot 없이 빨리 돌고, Godot은 게임 시작 시 검사). 오류 문장이 글자 단위로 같아야 하고, JSON 문법 오류의 줄 번호만 비교에서 뺌. data_schema.md의 enum 값을 실제 데이터에 맞게 고침(category `system/subsystem/hull`, weapon `emp_torpedo`, speech 5종, polarity `flavor`). 검증기 옵션 `--data`·`--data-overlay`.
- 의존: M0-04 · 추정: 0.5일

### M0-06 결정론적 RNG 서비스
- 설명: `game/core/rng.gd`. 커리어 시드 1개에서 용도별 스트림(galaxy, contracts, combat, cqb, loot, events)을 파생. 전역 `randi()` 사용 금지.
- 완료 조건: 같은 시드 → 같은 수열(스트림별 1000개 비교 테스트). 한 스트림을 더 써도 다른 스트림이 안 바뀜. 상태 저장·복원 가능.
- 구현 메모(2026-11-19 완료): 클래스 이름은 `SeededRng`(전역 `randi()` 등과 이름이 겹치지 않게 메서드는 `next_int`·`next_float`·`int_range`·`float_range`·`chance_pct`·`pick`·`weighted_index`·`shuffled`). 스트림 시드 = 커리어 시드 XOR 고정 솔트(바꾸면 모든 커리어가 달라지니 변경 금지). 64비트 시드·상태는 JSON에서 정밀도가 깨지지 않게 문자열로 저장. 같은 시드 결정성은 고정된 Godot 4.7.2(PCG32) 기준. `Rng` 오토로드의 `new_career(seed)`. `tests/unit/test_rng.gd`가 game/ 안의 전역 `randi()`·`randf()`·`randomize()` 등 호출을 찾으면 실패.
- 의존: M0-03 · 추정: 0.5일

### M0-07 게임 시간 유틸
- 설명: `game/core/time.gd`. CQB 턴 ↔ 함선 초 변환(1턴 = 2.0초, `cqb_rules.json`에서 읽음), 일시 정지 상태.
- 완료 조건: 변환 단위 테스트, 값이 데이터 파일에서 옴(하드코딩 금지).
- 구현 메모(2026-11-19 완료): 클래스 이름 `GameTime`(Godot 내장 `Time`과 구분). `configure(cqb_rules)`로 턴 길이를 받고, 없으면 오류. `turns_to_seconds`·`seconds_to_turns`·`whole_turns_in`(내림), `advance(delta)`는 일시 정지 중 멈춤, `step_cqb_turn()`은 일시 정지와 무관하게 함선 시간을 한 턴만큼 진행. `GameClock` 오토로드가 `Data`에서 설정(오토로드 순서 Data → GameClock). 테스트에서 3.0초 규칙을 넣으면 변환이 바뀌는 것으로 하드코딩이 없음을 확인.
- 의존: M0-04 · 추정: 0.25일

### M0-08 저장 시스템 스텁
- 설명: `game/core/save_service.gd`. JSON 저장(`save_version`, 시드, RNG 상태, 날짜). 전투 중 저장 차단 플래그, 아이언맨 플래그 자리.
- 완료 조건: 저장 → 불러오기 왕복 테스트, 전투 중 저장 시 `UI_SAVE_BLOCKED_COMBAT` 반환, 버전이 다르면 마이그레이션 훅 호출.
- 구현 메모(2026-11-19 완료): 저장 파일 필드는 `save_version`·`saved_at`(UTC, 테스트용으로 바꿔 끼울 수 있음)·`ironman`·`career_seed`(문자열)·`rng_state`·`time_state`·`payload`. 임시 파일에 쓴 뒤 이름 바꾸기로 저장(중간에 꺼져도 기존 저장 보존). 불러오기: 같은 버전은 그대로, 옛 버전은 `migration_hook(data, from_version)` 호출(결과 버전이 현재와 다르면 실패), 더 새 버전은 거부. 내부 오류 코드(`save_io_failed` 등)의 화면 문구는 저장/불러오기 화면을 만들 때 추가. 아이언맨 규칙(슬롯 1개, 종료 시만 저장 등)은 아직 미정이라 플래그만 저장.
- 의존: M0-06 · 추정: 0.5일

### M0-09 현지화 파이프라인
- 설명: `strings.csv`를 Godot Translation으로 가져오기. 설정에서 언어 전환. 코드·씬에 문자열 직접 쓰기 금지(키만).
- 완료 조건: 4개 로케일 전환이 헤드리스 테스트로 확인됨. `zh_Hans` 코드 동작 확인(안 되면 `zh_CN`으로 바꾸고 문서 갱신). 자리표시자 `{name}` 형식 치환 유틸.
- 구현 메모(2026-11-19 완료): `zh_Hans` 코드는 Godot 4.7.2에서 그대로 동작(바꿀 필요 없음). OS 언어 `zh_CN`·`zh`·`zh_TW`도 `zh_Hans`로, `ko_KR`→`ko`, 지원하지 않는 언어(fr 등)는 `en`. CSV 빈 칸은 가져오기에서 빠지고 영어로 대체됨. 없는 키는 키 이름이 그대로 보이고 경고 1회. 지원 언어 이외로 바꾸면 오류, 언어는 그대로. `L10n.locale_changed` 신호는 M0-12 폰트 교체가 씀. 테스트가 game/ 안의 .tscn `text = "..."`와 .gd `.text = "..."`에 키가 아닌 문장이 있으면 실패.
- 의존: M0-01 · 추정: 0.5일

### M0-10 현지화 자동 검사
- 설명: 검증기에 누락 키(데이터의 `name_key`·`desc_key`가 strings.csv에 없음), 자리표시자 불일치, 용어집(고정 감탄사는 4개 언어 동일, 번역 용어 일관성), 표시 폭 예산(전각 = 2) 검사를 오류 수준으로 올림.
- 완료 조건: 각 검사마다 일부러 깨뜨린 픽스처로 실패 확인. 예산표가 `docs/data_schema.md`에 있음.
- 구현 메모(2026-11-19 완료): 폭 예산을 글자 수가 아니라 픽셀로 재도록 바꿈(단위 = 6px, 전각 = 12px). 자리표시자는 가장 긴 예시 값으로 채워서 잼. 깨뜨린 경우는 픽스처 파일을 통째로 복사하는 대신 `tests/fixtures/loc_cases/cases.json`에 '어느 키의 어느 언어를 무엇으로 바꾸면 어떤 오류가 나야 하는지'로 적어 둠(원본이 바뀌어도 픽스처가 낡지 않음). 검증기 옵션 `--glossary`·`--budgets`. 이제 경고는 하나도 없어서 `--strict`와 결과가 같음.
- 의존: M0-05, M0-09 · 추정: 0.5일

### M0-11 글리프(폰트에 없는 글자) 검사
- 설명: Fusion Pixel 12px 폰트 파일 기준으로 strings.csv 4개 언어 전체 문자가 폰트에 있는지 검사(fontTools). Godot 런타임에서도 화면 스크린샷 없이 `Font.has_char` 검사.
- 완료 조건: 폰트에 없는 글자 1개를 넣은 픽스처에서 실패. CI에서 실행.
- 구현 메모(2026-11-19 완료): 언어마다 그 언어 폰트 파일로 검사(Python `LANG_FONT`와 Godot `UiFonts.FONT_BY_LOCALE`가 같은지 테스트가 확인). 폰트 파일이 없거나 fontTools가 없으면 경고가 아니라 오류. 검증기 옵션 `--strings 경로`·`--fonts 폴더`(픽스처용). 픽스처: `tests/fixtures/loc_missing_glyph/strings.csv`. 검증기 자체 테스트: `python3 -m unittest discover -s tools/tests`.
- 새로 복제한 폴더의 첫 가져오기 오류 대응(2026-11-19): project.godot이 가져온 뒤에야 생기는 파일(번역 4개, 테마 폰트)을 가리켜서 첫 `--import` 때 "Cannot open file" 오류가 약 20줄 나옴(한 번만, 동작에는 영향 없음). `tools/import.sh`가 처음 한 번은 그 두 설정을 뺀 project.godot으로 가져온 뒤 원본을 되돌림(override.cfg는 가져오기 단계에서 무시돼서 쓸 수 없음). CI·야간·`run_tests.sh`가 이 스크립트를 씀. 편집기로 새 복제본을 처음 열 때는 같은 오류가 한 번 보일 수 있음.
- 의존: M0-12 · 추정: 0.5일

### M0-12 Fusion Pixel 폰트와 기본 테마
- 설명: Fusion Pixel 12px(OFL 1.1) 추가, `fonts/OFL.txt` 포함, UI 테마 기본 폰트 지정. 글자를 고친 파생본은 다른 이름을 붙여야 함(OFL 예약 이름).
- 완료 조건: 부트 화면에서 4개 언어가 모두 보임. 라이선스 파일 포함.
- 구현 메모(2026-11-19 완료): 언어별 파일(한자 지역 글자 모양이 다름)을 쓰고 `UiFonts`(game/core/ui_fonts.gd)가 언어 → 파일을 정함. 4개 파일 모두 같은 글자 38,213개. 폰트 4개로 저장소 +20MB. 파일을 고치거나 글자를 줄이면(서브셋) 이름을 바꿔야 함(예: Burnfold Pixel). 스크린샷: `xvfb-run -a godot --path . --rendering-driver opengl3 -- --screenshot=/절대/경로.png --screenshot-scale=3`(헤드리스는 이미지 없음). 확인 결과 글자 색이 2가지뿐(안티앨리어싱 없음).
- 의존: M0-01 · 추정: 0.25일

### M0-13 헤드리스 시뮬 러너 골격
- 설명: `game/sim/sim_runner.gd`. `--seed`, `--runs`, `--scenario` 인자. 지금은 더미 시나리오(계약 1000건 생성 후 보상 분포 출력).
- 완료 조건: 같은 시드 두 번 실행 시 결과 JSON이 바이트 단위로 같음. 30초 안에 끝남.
- 의존: M0-04, M0-06 · 추정: 0.5일
- 구현 메모(2026-11-19, 완료):
  - 실행: `godot --headless --path . -s res://game/sim/sim_cli.gd -- --mode=short` 또는 `tools/sim.sh short|long|golden`. 종료 코드 0 정상, 1 데이터 오류·쓰기 실패·시간 초과·결과 불일치, 2 인자 오류.
  - 보고서(`reports/sim/<mode>.json`): report_version, engine, data_sha256(데이터 파일 8개), params, 시드별 계약 결과(보상 분포 min/p10/p50/p90/max/평균, 결과·종류·등급별 건수), 경제 결과(최종·최저 크레딧, 파산일, 면허, 악명), 전체 요약, summary_hash(보고서 자체의 sha256). 정수와 문자열만 써서 CPU가 달라도 같은 글자. 걸린 시간은 보고서에 넣지 않음(로그에만).
  - 더미 시나리오 숫자(등급 비율, 실패 확률, 시작 크레딧 300, 하루 유지비 25 등)는 모두 tuning: TBD. 계약 배율·악명 증감은 data에서 읽음.
  - 시드마다 독립: 시드 3 결과는 시드 1~5를 함께 돌려도, 3만 돌려도 같음.
  - 정답 해시: `tests/fixtures/sim_golden/`(데이터 8개 고정 복사본 + expected.json). 시뮬 코드나 RNG를 일부러 바꿨을 때만 `tools/sim.sh golden`으로 새 값을 받아 갱신. 실패 확률을 1%p 바꾸면 이 테스트가 실패하는 것 확인.
  - `.gitattributes`(줄 끝 LF 고정) 추가: Windows에서 받아도 데이터 해시가 같게.

### M0-14 GitHub Actions CI (PR + 야간)
- 설명: `ci.yml`(초안, 미검증)과 `nightly.yml`(초안, 미검증)을 실제로 동작하게. `ci.yml`은 PR과 main 푸시에서 데이터 검증 → Godot 4.7.2 가져오기 → GUT → 짧은 시뮬(시드 5개 × 50회). `nightly.yml`은 매일 03:00 한국 시간(cron `0 18 * * *` UTC)과 수동 실행(workflow_dispatch)으로 긴 시뮬(시드 20개 × 계약 1000건, 100일 경제). 그날 main에 새 커밋이 없으면 건너뜀.
- GitHub Free 대응: 보호 브랜치가 없으므로 체크 이름을 **항상 같게** 유지(`ci / validate-data`, `ci / godot-tests`)해서 PR 화면에서 "필수 체크처럼" 보이게 함. 체크가 빨간색이면 Stefan은 합치지 않는 것이 규약.
- 완료 조건: PR에서 두 체크가 자동 실행·실패 시 빨간 표시. Godot 바이너리 캐시 적중 시 PR 1회 5분 이하. 야간 실행이 결과 JSON을 아티팩트로 7일 보관. Godot 다운로드 URL이 4.7.2-stable로 고정. 월 예상 사용량을 6장 표와 비교해 README에 기록.
- 예산 상한(Stefan 결정 2026-11-19): **무료 한도에서 중지, 추가 요금 0**. Stefan이 GitHub Settings → Billing and licensing → Budgets and alerts(메뉴 이름은 GitHub 화면에서 확인)에서 Actions 예산 US$0 + 한도 도달 시 사용 중지를 직접 설정해야 해요(저장소 파일로는 설정 불가).
- 의존: M0-03, M0-05, M0-13 · 추정: 0.5일
- 구현 메모(2026-11-19, 로컬 검증 완료, GitHub 실제 실행은 업로드 후):
  - 액션 버전: checkout@v7, setup-python@v7(Python 3.12), cache@v6, upload-artifact@v7(2026-11-19 최신 주 버전).
  - main 푸시 실행을 뺐어요(사용량 약 1/3 절약). PR 실행이 이미 "main + PR을 합친 결과"를 검사하고, 야간이 main을 매일 검사해요. 두 PR을 연달아 합칠 때 생기는 틈은 야간이 다음 날 잡아요.
  - 야간 건너뛰기: 마지막 main 커밋이 26시간보다 오래되면 체크아웃 후 바로 끝(예약 실행이 늦게 시작해도 커밋을 놓치지 않게 24시간 + 여유 2시간).
  - 수동 실행 입력(seeds)은 env로만 스크립트에 넘겨요(스크립트 주입 방지, 테스트로 확인).
  - `tools/ci_local.sh`: actionlint + shellcheck → HEAD를 새로 복제 → act로 `ci.yml`(pull_request)·`nightly.yml`(schedule, workflow_dispatch)을 이 컴퓨터에서 실행. 로컬에서만 다른 점 2가지: act의 아티팩트 서버가 v7 방식을 몰라서 복제본에서만 upload-artifact@v4로 바꿈, Python 3.12는 uv로 받은 공식 CPython.
  - `tools/tests/test_workflows.py`: 체크 이름 고정, Godot 버전이 부트 화면·두 워크플로·설치 스크립트에서 같음, SHA-512 확인, 사용량 절약 설정(취소·needs·캐시·시간 제한·main 푸시 없음), cron, 아티팩트 7일, 스크립트 주입 금지.

### M0-15 작업 규약(약속 기반 합치기 규칙)과 템플릿
- 설명: GitHub Free라 시스템이 막아 주지 않으므로 규약을 문서와 템플릿으로 고정해요.
  - `docs/CONTRIBUTING.md`(초안 있음): AI 에이전트 필수 규칙(main에 직접 푸시 금지, 항상 PR, Stefan 승인 전 합치기 금지, 한 작업 = 한 PR, force push 금지, 확정값 변경 금지).
  - `.github/pull_request_template.md`(초안 있음): 작업 id, 완료 조건, 로컬 검증 결과, CI 체크 두 개 초록 확인, 데이터 변경 이유 체크리스트.
  - `.github/CODEOWNERS`(`* @boomer2`, Stefan 결정으로 사용. 2026-11-19 생성, 계정 확인 필요). Free 비공개 저장소에서는 리뷰 요청 자동화 정도만 기대하고, 강제 효과는 없다고 문서에 명시(Stefan 저장소 생성 후 확인).
  - 에이전트에게 주는 저장소 권한은 가능한 한 좁게(작업 브랜치 푸시 + PR 생성).
- 완료 조건: 템플릿이 PR 화면에 뜸. CONTRIBUTING에 "테스트 통과 + Stefan 승인 후 Stefan이 squash merge"가 명시됨. 에이전트 작업 명세 템플릿(`docs/tasks/_template.md`)이 CONTRIBUTING을 링크.
- 의존: M0-02 · 추정: 0.25일
- 구현 메모(2026-11-19, 완료): `tools/tests/test_conventions.py`가 브랜치 정규식(문서의 예시 명령 포함), squash·승인 문구, PR 템플릿의 체크 이름 = ci.yml 잡 이름, 작업 템플릿의 링크·명령, 커밋 형식 예시, 이슈 양식 4개 파일(id 중복 없음, 빈 이슈 끔), CODEOWNERS를 검사. 이슈 양식 YAML은 PyYAML로도 읽어 확인. "템플릿이 PR 화면에 뜸"은 업로드 후 UPLOAD_GUIDE 7단계에서 확인.

### M0-16 디버그 부트 화면
- 설명: 실행하면 데이터 개수, 현재 시드, 언어 전환 버튼, 저장 테스트 버튼이 보이는 화면.
- 완료 조건: 4개 언어 전환 시 글자가 깨지지 않음. Steam Deck 해상도(1280×800)에서 정수 배율 확인.
- 의존: M0-08, M0-09, M0-12 · 추정: 0.5일
- 구현 메모(2026-11-19, 완료):
  - 장면 `game/scenes/boot/boot.tscn` + `boot.gd`. 줄마다 고유 이름 노드(`%Build`, `%Data`, `%SeedLabel` 등)라 테스트가 직접 읽음.
  - 언어 버튼을 누르면 `L10n.set_locale`(설정 저장) → 테마 폰트 교체 → 화면 전체 다시 그림. 저장 상태 문구도 새 언어로 다시 씀.
  - 저장 테스트는 디버그 슬롯 1(테스트는 96)에 현재 RNG 상태를 저장, 불러오기는 시드를 되돌림. 슬롯 정보는 `SaveService.peek`로 게임 상태를 바꾸지 않고 읽음.
  - 실행 인자(`--` 뒤): `--seed=N`, `--locale=ko`(이번 실행만), `--screenshot=경로`, `--screenshot-scale=N`, `--screenshot-window`(창 전체 캡처, 검은 띠 포함).
  - 테스트(`tests/unit/test_debug_boot.gd`): 빌드·데이터·시드 표시, 새 시드, 저장→불러오기 왕복, 빈 슬롯 불러오기 실패 문구, 4개 언어 전환 후 모든 글자가 그 폰트에 있음 + 최소 크기 640×360 이내, 언어 이름 폰트, 정수 배율 표(1280×720→2, 1280×800→2 + 40px 띠, 1920×1080→3, 2560×1600→4, 800×600→1), peek, 쓰인 키가 모두 strings.csv에 있음.
  - 스크린샷: `/workspace/burnfold-M0-16-boot.png`(영어, 화면 2배), `burnfold-M0-16-boot-1280x720.png`(창), `burnfold-M0-16-boot-1280x800-ko.png`(Steam Deck 해상도, 한국어). 2×2 픽셀 블록이 전부 같은 색인지 검사해 정수 배율 확인.

**합계 추정: 약 6.5일**(에이전트 작업 기준, Stefan 리뷰 시간 별도). 기획서의 M0 4~6일보다 약간 길어요. 현지화 검사·글리프 검사를 M0로 당겼기 때문이에요.

### 의존 관계 요약

```
M0-01 ─┬─ M0-02 ── M0-15
       ├─ M0-03 ─┬─ M0-04 ─┬─ M0-05 ─┐
       │         │         ├─ M0-07  ├─ M0-10
       │         ├─ M0-06 ─┼─ M0-08  │
       │         │         └─ M0-13 ─┴─ M0-14
       ├─ M0-09 ───────────────────────┘(M0-10)
       └─ M0-12 ── M0-11
M0-08 + M0-09 + M0-12 ── M0-16
```

## 6. GitHub Actions 계획 (D3·D4 반영, M0-14에서 확정)

| 워크플로 | 언제 | 하는 일 | 1회 과금(분) |
|---|---|---|---|
| `ci.yml` | PR 열기·업데이트, 수동 | `validate-data`: 데이터·번역·글리프·표시 폭 검증(`--strict`) + 검증기 자체 테스트 → `godot-tests`: Godot 4.7.2 설치(캐시, SHA-512 확인) → 가져오기 → 헤드리스 부팅 → GUT → 짧은 시뮬(결정론 확인) → 보고서 아티팩트 7일 | 2분(잡 2개, 각 1분 미만) |
| `nightly.yml` | 매일 03:00 한국·일본 시간(18:00 UTC), 수동 | main에 26시간 안 새 커밋이 없으면 바로 끝. 있으면 검증 → 가져오기 → GUT → 긴 시뮬(시드 20개 × 계약 1000건 + 100일 경제, 결정론 확인) → 보고서 아티팩트 7일 | 2분(건너뛰면 1분) |

**월 예상 사용량(가정: 한 달에 PR 60개, PR당 실행 3회)**

| 항목 | 계산 | 분 |
|---|---|---|
| PR 실행 | 60 × 3회 × 2분 | 360 |
| 야간 | 22일 × 2분 + 8일 × 1분 | 52 |
| **합계** | | **약 410분 / 무료 약 2,000분(약 20%)** |

- 로컬 측정(act 0.2.98, 이 컴퓨터, 2026-11-19): 검증 잡 단계 합계 약 8초, Godot 잡 약 13초(캐시 없을 때 Godot 내려받기 + 확인 4초 추가). GitHub 러너는 잡 준비 시간이 더 붙지만 잡마다 1분 안쪽으로 예상(업로드 후 실제 확인 필요).
- 이전 추정(1,350분)보다 줄어든 이유: main 푸시 실행 삭제(-300), 잡당 5분 → 1분(실측), 야간 15분 → 2분(긴 시뮬 0.3초), 야간 잡 하나로 합침.
- 사용량을 더 줄이는 방법(필요할 때만): 문서만 바꾼 PR은 건너뛰기(`paths-ignore`), PR 짧은 시뮬을 시드 3개로. 2배 사용(PR 120개)이어도 약 770분이에요.
- 무료 한도(2026-11-19 GitHub 문서 확인): GitHub Free 개인 계정은 비공개 저장소에 월 US$12어치 Actions 사용량이 포함돼요. ubuntu-latest 기준 약 2,000분이에요(분당 요금 환산은 외부 자료 기준). 한도를 넘으면 과금되니 Billing에서 예산 US$0 + "한도 도달 시 중지"를 설정하세요.
- 같은 PR에 새 커밋이 오면 이전 실행 취소(`concurrency`). 데이터 검증이 실패하면 Godot 잡은 돌지 않음(`needs`).
- 캐시: Godot 바이너리(`actions/cache`, 키 `godot-4.7.2-linux-x86_64`), pip. main에서 만든 캐시는 모든 PR이 같이 써요(야간이 main에서 캐시를 만듦).
- 로컬 확인: `tools/ci_local.sh`(actionlint 1.7.12 + shellcheck 0.11.0 + act 0.2.98로 두 워크플로를 이 컴퓨터에서 실제로 실행).

## 7. 브랜치·PR 규칙 (GitHub Free: 약속으로 지킴)

전체 규약은 `docs/CONTRIBUTING.md`예요. 요점:

1. `main`에 직접 푸시 금지. 모든 변경은 PR로. (시스템이 막지 않으니 에이전트 작업 지시에 매번 넣어요.)
2. 작업 브랜치 이름: `m0-04-data-registry`처럼 `<작업id>-<짧은설명>`.
3. 한 작업 = 한 PR. PR 본문은 템플릿 체크리스트를 모두 채워요.
4. 합치는 조건: **CI 체크 두 개 초록 + Stefan 승인**. 합치기는 Stefan이 squash merge로. 에이전트는 스스로 합치지 않아요.
5. `data/` 숫자를 바꾸는 PR은 이유(시뮬 결과)를 함께 적어요.
6. 확정값(기획서 확정 결정 표)을 바꾸려면 먼저 기획서를 고쳐요.
7. 실수로 main에 직접 들어간 커밋은 Stefan에게 알리고 되돌리기 PR로 처리해요(force push 금지).
8. 참고(2026-11-19 GitHub 문서 확인): Free 비공개 저장소에서는 보호 브랜치·규칙 세트·필수 리뷰를 쓸 수 없어요. 나중에 Pro로 바꾸면 위 규칙을 그대로 시스템 규칙으로 옮길 수 있어요.

## 8. M0 완료 기준(Definition of Done)

- [ ] 새로 받은 저장소에서 README의 명령 3개(검증·테스트·시뮬)가 모두 통과
- [ ] `data/*.json` 8개가 Python 검증기와 Godot 런타임 검증을 모두 통과
- [ ] 4개 언어 전환이 되고, 현지화 검사 5종(누락 키, 자리표시자, 용어집, 표시 폭, 글리프)이 CI에서 오류 수준으로 동작
- [ ] 같은 시드의 시뮬 결과가 두 번 실행해도 바이트 단위로 같음
- [ ] 저장 → 불러오기 왕복 테스트 통과, 전투 중 저장 차단
- [ ] PR에서 CI가 자동으로 돌고 5분 이하로 끝남, 야간 워크플로가 한 번 이상 성공
- [ ] `docs/CONTRIBUTING.md` 규약과 PR 템플릿이 저장소에 있음
- [ ] 단위 테스트 30개 이상, 전부 통과
- [ ] 이 문서의 작업 16개가 모두 합쳐짐
