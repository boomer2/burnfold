# Burnfold 인수인계 문서 (HANDOFF)

> 작성: 2026-12-05 00:05 JST, 기준 커밋 `0b736d1` (main, PR #71까지 합침).
> 대상: 맥락 없이 처음 이 저장소를 맡는 개발 에이전트.
> 이 문서는 **이미 있는 규칙과 결정만 모은 것**이에요. 새 규칙은 없어요. 규칙이 서로 다르면 더 최근 날짜의 Stefan 결정을 따르고, 애매하면 Stefan에게 물어요.
> **[미확인]** 표시는 확인하지 못한 내용이에요. 추측으로 채우지 말고 확인한 뒤 쓰세요.

---

## 0. 먼저 읽을 것 (요약 10줄)

1. 저장소: `github.com/boomer2/burnfold` (비공개, GitHub Free, 소유자 Stefan = `@boomer2`). **에이전트마다 이 저장소에 대한 자기 GitHub 접근 권한이 필요해요.** 토큰·비밀값은 이 문서에도 저장소에도 넣지 않아요.
2. 엔진: **Godot 4.7.2-stable 고정, GDScript만(정적 타입 필수)**, 테스트는 GUT 9.7.1 + Python unittest.
3. 화면: 640×360으로 그리고 정수 배율 2배(1280×720)로 키워요.
4. **main에 직접 푸시 금지, main force-push 금지, 저장소 설정 변경 금지, 토큰 출력 금지.** 항상 작업 브랜치 → PR → CI 초록 → **squash merge**.
5. **새 번호 규칙을 더하는 PR은 draft로 두고 Stefan 승인 전까지 합치지 않아요.** 새 규칙이 없고 CI가 초록이면 에이전트가 직접 squash merge 해도 돼요.
6. 그래픽만 바꾸는 PR은 골든 `summary_hash`를 **바꾸면 안 돼요**: `a05b7729bd3e8872357f279a8c9173b04b9ad3d533792fba8ed3d12b7c6f613d` (`tools/sim.sh golden`으로 확인).
7. **모든 아트는 우리가 직접(대부분 코드로) 그린 원본이에요.** 다른 게임의 자산을 복사·트레이싱·추출·재채색하지 않아요. 참고 스크린샷은 저장소에 넣지 않아요.
8. 스타일 작업 전에는 **실제 참고 스크린샷을 먼저 봐요**(기억으로 그리지 않음). 아트는 **시안(목업) 먼저**, 승인 뒤 구현.
9. Stefan은 **한국어**로 소통해요. 보고도 한국어로, 한 묶음 작업 → 이미지 포함 보고 한 번.
10. **지금 진행할 일:** 보병전(CQB)을 위에서 보는 16px 칸 시점으로 바꾸는 구현(Art-QM-1, 2026-12-05 승인). §7 참조.

---

## 1. 게임 비전

출처: Stefan 2026-11-28 비전(PR #63 문서 §0), 2026-12-03·12-05 결정, `README.md`.

- **장르:** 우주 바운티헌터 커리어 로그라이트. "함선전(FTL식) × 근접 전술(CQB) × 던전".
- **함선 항해·전투:** FTL의 게임 메커니즘(방마다 시스템, 격벽·문, 승무원 개인·종족 특성, 은하 탐험) + 《익스펜스》식 하드 SF.
  - **방어막 없음.** 방어는 PDC·장갑·회피·ECM 네 겹(Ship-FTL-6 제안).
  - 무기: 실탄(키네틱, 레일건)·레이저·미사일/어뢰(+EMP 탄두). FTL식 빔은 넣지 않아요.
  - 열 관리(방열판), 파공·감압·화재, 거리·Δv·점프 한계선이 하드 SF 특색이에요.
- **보병전(CQB):** Quasimorph처럼 닫힌 공간의 총격전이에요. 신체 부위별 부상, 아이템 파밍이 들어가요. 함선 승선·침입 이벤트와 행성·정거장 착륙 때 시작돼요(전환 훅은 Ship-FTL-15 제안).
- **스토리:** 주인공(함장)이 용병 승무원과 함께 수배자를 체포·사살하는 바운티 헌터 일을 하며 우주를 탐험해요. 계약은 체포만 / 생사불문 / 사살만(`data/contracts.json`), 의뢰 세력(`data/factions.json`), 악명(`data/notoriety.json`).
- **항성계:** 실제 우주와 같게(태양계부터, 안드로메다 등). 계 사이는 접힘 드라이브, 계 안은 Δv·항해 시간. **아직 설계·구현 전이에요.**
- **로그라이트 구조:** 커리어 런(탐험 → 수배자 추적 → 함선전 또는 승선·착륙 CQB → 체포/사살 → 보상·악명). **커리어 런은 아직 없어요**(README 상태 문구). 세부 런 구조는 **[미확인]**: 기획서 캔버스에 있고 저장소에는 없어요.
- **기획서(GDD):** Stefan의 캔버스 "게임 기획서 v1.2.x"(M1 명세는 v1.2.7·v1.2.9, M2 명세는 v1.2.15~v1.2.19 인용)예요. **저장소에 없어요.** 명세의 "확정(confirmed)" 값은 기획서를 따르므로 바꾸지 않아요(CONTRIBUTING 규칙 6).

---

## 2. 지금 구현된 게임 시스템

### 2-1. 함선전 (M2, `game/ship/`, 명세 `docs/M2_spec.md`)

- 로직은 순수 `RefCounted` 스크립트예요. 화면은 상태를 직접 바꾸지 않고 `ShipCombat.apply` / `step`만 불러요.
- **고정 틱 10Hz**(0.1초, `ship_rules.tick_hz: 10`). 2.0초 = 20틱(CQB 1턴 = 2초와 맞춤). 결정론 리플레이: 로그 항목 `{tick, action}`.
- 한 판: 부트 화면 **함선전 시험** = 스패로(`data/ships/sparrow.json`, 방 11개, 승무원 3명) 대 밀수선(`smuggler_runner.json`, 방 8개). 기본 시드 5. 일시정지 상태로 시작하고 전력은 모두 0이에요.
- **시스템 17종**(`data/ship_systems.json`): bridge, reactor, main_drive, radiators, pdc, armor, ecm, railgun_mount, torpedo_bay, sensors, life_support, medbay, boarding_tube, grapple_harpoon, fold_drive, brig, escape_pod. 승선용(튜브·하푼·구금실)은 데이터만 있고 쓰지 않아요.
- **전력:** 원자로 칸이 공용 풀이에요. 합은 `reactor_power`를 넘지 못해요. 손상된 칸은 한도에서 빠져요.
- **무기**(`data/weapons.json`): `rail_light`, `rail_heavy`, `torpedo_std`, `torpedo_emp`. 레일건은 1틱 뒤 명중하고 PDC로 못 막아요. 어뢰는 3초 비행하고 PDC가 요격해요. 명중 기본 80%이고 5~95%로 잘라요. 장갑은 피해를 빼고, ECM은 잠금을 늦추고 유도탄 명중을 줄여요. EMP는 2초 동안 전력 0이에요. **레이저는 아직 없어요**(비전·Ship-FTL-7에만 있음).
- **충전:** 경레일 충전은 12.5초예요(도주 저지 튜닝).
- **열:** 원자로·방·점프 충전·고G·발사에서 열이 나요. 방열판 전개는 냉각을 높이지만 피격 면적이 1.25배가 돼요. 100%에 닿으면 시스템이 하나씩 꺼지고, 90% 아래로 내려가면 다시 켤 수 있어요.
- **추격:** 한 축 거리 모델이에요. 시작 거리 40, 점프 한계 0, 1G/3G/6G 단계가 있어요. 6G에서는 10초마다 앉지 않은 대원이 피해 2를 받아요(투르간은 1).
- **화재·파공:** 화재는 공기가 있는 방에서만 나고 4초마다 이웃 방으로 번져요. 파공은 선체 1 피해를 주고 그 방을 4초 안에 진공으로 만들어요(화재 소멸). 봉쇄 뒤 생명유지가 재가압해요.
- **승무원 작업:** 자동으로 화재 → 파공 → 시스템 수리 순서예요. 이동 1초, 진화·봉쇄 4초, 칸 수리 8초.
- **적 AI·도주:** 선체 50% 이하이거나 엔진·점프 드라이브가 손상되면 도주를 시작해요. 결과는 `escaped` / `destroyed` / `disabled` / `player_defeated` / `timeout`(180초)예요. 봇 시뮬 도주 저지율은 약 50%예요.
- 결과 화면: 같은 시드로 다시 / 새 시드 / 부트로.
- 입력: WASD·클릭으로 방 커서, Q/E 순환, `-`/`=` 전력, Tab 아군·적 전환, Enter 조준·발사, Space·P 일시정지, R 방열판, C 수리 배치, Esc 취소. 패드도 지원해요.
- **승선은 M3예요.** 아직 없어요.

### 2-2. CQB 보병전 (M1, `game/cqb/`, 명세 `docs/M1_spec.md`)

- 턴제 그리드예요. 1턴 = 함선 시간 2.0초(확정). 맵은 `data/cqb_maps/m1_three_rooms.json` 하나(30×8셀, 방 3개, 적 3명)예요. 부트에서 플레이할 수 있어요.
- **유닛·AP:** 자세(은밀·보통·질주), AP, 아군 → 적 순서예요. `CqbBattle.apply()` 한 곳에서만 상태가 바뀌고, `replay`는 결정론이에요.
- **시야·소음** (`CqbVision`): 정수 직선이라 대칭이에요. 벽·닫힌 문이 막고, 시야는 8칸이에요(정전 시 2칸). 소음은 방 단위로 퍼져요.
- **사격** (`CqbCombat`): 명중 % = 무기 + 거리 + 엄폐 + 자세 + 특성 + 부상이고, 5~95%로 잘라요. 탄약과 재장전이 있어요. 화기는 `data/cqb_weapons.json`의 pistol, carbine, shotgun, stun_pistol이에요.
- **부위 부상** (`CqbInjuries`): 부위 6개, 부상은 출혈·골절 2종이에요. 출혈은 매 턴 HP -1, 골절은 부위별 효과(머리·몸통·팔·다리)가 있어요. 응급처치 키트는 분대 공용 3개예요. 함장·승무원은 HP 0이면 빈사(두 턴 뒤 사망)가 되고, 적은 바로 죽어요. 함장이 죽으면 `captain_dead`예요.
- **생포:** 항복·결박·호송이 있어요(`cqb_capture.gd`).
- **적 AI:** 기본 AI가 있어요(`cqb_ai.gd`). 적 원형은 `data/cqb_enemies.json`의 syndicate_thug, station_guard, turgan_bruiser, bounty_target_c예요.
- **지금 화면:** 2:1 등각(ISO-5/6/8)이에요. 벽 잘라 보이기, y정렬, 안개 겹(`cqb_map_fog.gd`)이 있어요. 화면 파일은 `game/scenes/cqb/` (`cqb_iso_board.gd`, `iso_cqb_painter.gd`, `cqb_map_view.gd`), HUD는 `game/ui/cqb_hud/`예요. **Art-QM-1에 따라 위에서 보는 시점으로 바뀔 예정이에요**(§3-4, §7).
- **아직 없는 것:** 파밍·인벤토리 본편(그리드 UI 조각만 있음), 임플란트, 진공·브리칭(M3), 함선전 ↔ CQB 전환(M3).

### 2-3. 은하 지도·이벤트

- **아직 구현되지 않았어요.** 은하 지도, 항성계, 이벤트 시스템이 없어요.
- 있는 것은 계약·경제 헤드리스 시뮬(`game/sim/contract_sim.gd`)과 계약·세력·악명 데이터뿐이에요.
- 이벤트는 백로그의 "Ink 이벤트 프로토타입"이에요(§7). 이것이 inkle의 ink 스크립트를 뜻하는지는 **[미확인]**이에요.

### 2-4. 승무원·종족

- **종족** (`data/crew_species.json`): human, turgan, vask, silik, karmak, pell. 외계 종족 비율은 25% 이하예요. MVP 종족은 human·turgan·vask예요.
- **투르간**(확정 v1.2.9):
  - 고G 부담 0.5배
  - CQB에서 교전마다 첫 부위 부상 1회 무시
  - AP당 이동 칸 -1
  - 감탄사 대사(`INTJ_TURGAN_*`)
  - 외형: 회녹색 거구에 위험 줄무늬 갑옷(2026-11-21 Stefan 선택)
- **특성** (`data/crew_traits.json`): steady_hands, grease_monkey, g_hardened, vacuum_trained, ex_admin, debt_runner, jittery, chatterbox.
- **함선 승무원 그림**(PR #70/#71):
  - 자리마다 색이 다른 작업복을 입어요: 함장 주황빛 금색 (228,140,36), 갑판원 하늘색 (70,142,230), 투르간 초록 (76,178,70), 4번째 보라 (190,92,196).
  - 가늘고 작은 맨머리 사람 모양이고, 피부·머리색·머리 모양은 HUD 초상화와 같아요.

### 2-5. 데이터 파일과 검증기

- 모든 게임 내용과 숫자는 `data/*.json`에 있어요. 숫자 대부분은 `tuning: TBD` 자리표시예요. **코드에 문자열·숫자를 하드코딩하지 않아요**(문자열은 현지화 키, 숫자는 데이터).
- 스키마는 `docs/data_schema.md`에 있어요(schema_version 1, cqb_rules 2).
- 검증은 두 갈래예요: Python `tools/validate_data.py --strict`(데이터·번역·글리프·표시 폭; 경고도 실패)와 Godot `DataRegistry`(부트 때 잘못된 데이터면 exit 1). 공통 골든 목록을 써요.
- 검증기 자체 시험은 `python3 -m unittest discover -s tools/tests`예요(현재 68개). 깨진 픽스처는 반드시 실패해야 하고, 저장소 규칙(브랜치 이름 예시, 파일 끝 줄바꿈 등)도 검사해요.

### 2-6. 현지화

- `localization/strings.csv`는 en / ko / ja / zh_Hans 네 언어예요. 빠진 키는 en으로 대체돼요.
- `glossary.csv`는 용어집이에요. `display_budgets.json`은 표시 픽셀 폭 예산이에요.
- 글꼴은 Fusion Pixel 12px(언어별 otf, SIL OFL 1.1, 수정하지 않음)예요. 글리프 검사를 해요.
- 함선 HUD는 네 언어 모두 잘린 글자 0이에요(`ShipHud.cut_count`, `tests/unit/test_sh_ui2.gd`).
- JA/ZH 원어민 검수는 아직이에요(백로그).

### 2-7. 골든 리플레이·`summary_hash`

- `tools/sim.sh short|long|golden`은 시드 헤드리스 시뮬이에요. short는 5시드 × 계약 50 + 경제 10일 + CQB 100판 + 함선전 20판이고 결정론을 확인해요. long은 야간용이에요.
- `tools/sim.sh golden`은 `tests/fixtures/sim_golden/`로 시뮬을 돌려 `summary_hash`를 출력해요. 기대값은 `tests/fixtures/sim_golden/expected.json`이고, GUT에서도 검사해요.
- **무엇을 지키나:** 규칙·데이터·시뮬 결과(계약·경제·CQB·함선전)가 바뀌지 않았다는 것이에요. 그래서 그래픽·UI만 바꾼 PR은 해시가 같아야 해요.
- 시뮬 코드를 **일부러** 바꾼 작업에서만 해시를 갱신하고, 그 경우 Stefan OK가 필요해요(예: Ship-FTL 5~11 구현, D2 추천안).

---

## 3. 아트 방향

전체 기록은 `docs/ART_DIRECTION.md`(약 1,600줄)에 있어요. 아래는 지금 유효한 것만 모은 거예요.

### 3-1. 원칙 (항상)

- **원본 아트만** 써요. 다른 게임의 자산을 복사·트레이싱·추출·재채색하지 않고, 측정할 수 있는 규칙(외곽선, 명암 단계, 배치 언어)만 참고해요.
- **참고 스크린샷은 저장소 밖**(`/workspace/...` 작업 폴더)에만 둬요. 비교 이미지도 저장소에 넣지 않아요.
- 스타일 작업 전에 **실제 스크린샷을 찾아 봐요**(2026-11-28 Stefan 지적: Space Haven·Quasimorph 둘 다).
- **시안 먼저:** 목표 목업 PNG → Stefan 승인 → 구현 순서예요. 구현 뒤에는 dev 도구로 찍어 시안과 나란히 비교해요.
- 분위기는 《익스펜스》·《BSG》의 현실적이고 낡은 미래 우주 해군이에요. 분위기만 참고하고 디자인은 오리지널이에요(A-03b).
- **CQB 동적 조명·시야 안개는 허용**돼요(2026-12-03 Stefan). 이 결정이 예전 "동적 조명 없음"(ISO 규칙 11)을 대체해요.

### 3-2. 아트 방향의 역사 (왜 지금 모습인가)

1. **Art-00~03 (11-20):** 스프라이트 스태킹 + 하드 SF "찬 신호(Cold Signal)" 팔레트, 고정 카메라, 하이브리드(환경은 스택, 캐릭터는 2D 8방향), EVA 돌격병.
2. **A-05~A-12 (11-21):** FTL식 함선전 배치(PR #43)와 함선 단면·외형.
3. **ISO-1~8 (11-21):** 함선전·CQB 모두 2:1 등각으로 바꿈. `--topdown` 렌더러는 ISO-7에서 은퇴.
4. **ITB(Into the Breach) 시험 (11-28, PR #64):** Stefan이 "전혀 Into The Breach 같지 않다"고 해서 v2·v3까지 갔지만 **버려짐**. 합치지 않아요.
5. **Space Haven v2 (12-03 승인, 12-04 구현 PR #67~#71):** 지금의 함선 화면 기본 스타일이에요.
6. **Quasimorph풍 CQB (12-04 시안, 12-05 Art-QM-1..8 승인):** 다음 구현 대상이에요.

> 참고: PR #63 문서의 비전 5번 "그래픽은 ITB 완전 오마주"는 그 뒤의 Space Haven(함선)·Quasimorph(CQB) 결정으로 대체됐어요.
> 참고: A-03b의 "탄도 화기만, 레이저·네온 없음"은 11-28 비전(레이저 포함)보다 오래된 규칙이에요. 레이저 무기를 그릴 때의 시각 규칙은 **[미확인]**이라 Stefan에게 확인하세요.

### 3-3. 함선 화면 — Space Haven v2 (승인, 기본 스타일)

- 목표 시안: `/workspace/art-dir/spacehaven-style/target-mockup-v2.png`(저장소 밖, 1280×720, 2:1 등각). 비교 이미지는 같은 폴더의 `compare-*.png`예요.
- **Art-SH-1..12** (`docs/ART_DIRECTION.md` "Art-SH" 절, Stefan 2026-12-04 승인 후 PR #67로 합침). 그 절의 제목은 아직 "검토 중"으로 남아 있지만 승인된 상태예요.
  1. 팔레트는 `PAL_SH_PLAYER`(어두운 남색 강철 + 청록 띠)와 `PAL_SH_ENEMY`(자주 강철 + 호박 띠)예요. CQB는 예전 밝은 `PAL_PLAYER`·`PAL_ENEMY`를 계속 써요.
  2. 시스템별 어두운 바닥(`SYSTEM_FLOOR` / `_ENEMY`)에 이음매·안쪽 테두리·반점을 넣어요.
  3. 방마다 굽힌 환경광(`SYSTEM_GLOW`, 가운데로 최대 22%)을 넣어요. 동적 조명이 아니에요.
  4. 키 큰 바깥 헐 벽, 앞쪽 낮은 턱, 청록 조명 띠, 반 칸 높이 칸막이.
  5. 뒤 벽을 따라 빽빽한 장식 장비를 둬요(칸 해시로 고정). 고르기와 시뮬은 무시해요.
  6. 판 옆면에 밝은 줄과 호박 운항등을 넣어요.
  7. 엔진 고리와 후광(칸 폭 0.45배 이하).
  8. 문기둥 호박 등 2px.
  9. 기계 10종의 실루엣은 유지하고 강철색만 바꿔요.
  10. 외장 색을 어둡게 눌러요.
  11. 칸·배치·고르기·포탑·화재/파공·커서 표시는 바꾸지 않아요.
  12. 검증은 `tools/dev_script.sh ship <script> --demo-battle`로 찍어 시안과 비교해요.
- **HUD 배치**(PR #68·#69, `game/ui/ship_hud/ship_hud_layout.gd`, 640×360 좌표):
  - `ISO_TOP (0,0,640,16)`: 위쪽 띠 16px
  - `ISO_PLAYER (0,16,474,284)`: 아군 함선 판, 32px 칸
  - 오른쪽 열: `ISO_ENEMY (476,16,164,116)` 적 함선(16px 칸, 상자 없이 모서리 표시), `ISO_TARGET (476,134,164,88)` 조준 정보, `ISO_LOG (476,224,164,76)` 기록
  - 아래 띠: `ISO_ROSTER (0,302,268,58)` 승무원 카드 3장, `ISO_WEAPONS (270,302,226,58)` 무기 아이콘 카드(레일 A/B, PDC; `ShipWeaponIcons`가 코드로 그림), `ISO_SYS (498,302,142,58)` 나머지 시스템 칩
  - 테두리 그림은 쓰지 않아요. 반투명 어두운 판 하나에 얇은 강조선 하나예요(`ShipHud._plate`).
- **승무원**(PR #70·#71, 새 규칙 없음):
  - 작업복 색은 `IsoCrewPainter.WORK_SUIT_BASE`이고, 자리별 변형은 `work_suit_variant(slot, look)`(`"suit_N_look"`)예요.
  - 가는 몸은 `_slim_parts`, 피부·머리는 `SLIM_LOOKS`, 키는 `body_h_v`예요.
  - 초상화는 `CrewPortraitPainter._paint_bare_head`로 그려요.
  - 선택하면 청록 고리와 셰브런 표시가 나와요.
  - 함장색은 노란 커서(`ShipMapView.ISO_PLAYER_CURSOR`)와 색상 차이가 0.03보다 커야 해요(테스트가 확인).
  - CQB 모습, 적 승무원, 기본 초상화는 바뀌지 않아요(테스트가 확인).

### 3-4. CQB — Quasimorph풍 (Art-QM-1..8, **2026-12-05 00:01 JST Stefan 승인**)

시안 파일(저장소 밖, `/workspace/art-dir/quasimorph-style/`):
- `qm-target-mockup.png`(640×360), `qm-target-mockup-2x.png`(1280×720): 어두운 화물선 복도와 화물칸의 승선전
- `cqb-char-8dir-sheet.png`(1x + 4x), `cqb-char-8dir-1x.png`: 부위 교체 8방향 캐릭터 7종
- `qm-sector-palettes.png`: 화물선·거주지·채굴기지 섹터 색
- `compare-qm-mockup.png`: 참고(Quasimorph) 대 우리 시안. 저장소에 넣지 않아요.
- 생성 스크립트: `qm_parts.py`(부위·팔레트 표, 슬라이스 쌓기 렌더러), `make_sheet.py`, `make_mockup.py`
- 참고 스크린샷: `/workspace/scratch/qm-ref/`(저장소에 넣지 않아요)

승인된 규칙(구현 PR에서 `docs/ART_DIRECTION.md`에 옮겨 적어요):
1. **Art-QM-1:** CQB는 위에서 보는 16px 칸 격자이고, 캐릭터는 슬라이스를 쌓은 3/4 모습이에요. 2:1 등각을 대체해요. 640×360에 약 40×22칸이 들어가요.
2. **Art-QM-2:** 빛은 픽셀마다 계산하고 벽·닫힌 문이 막아요. 밝기는 7단계와 순서 디더로 나눠요.
3. **Art-QM-3:** 안개는 보임 / 기억함 / 모름 세 단계예요. 유닛은 보이고 밝은 곳에만 그려요. 기억한 곳은 타일·흔적만 회색에 섹터 색조를 입혀 보여 줘요.
4. **Art-QM-4:** 아군마다 손전등 원뿔이 있어요. 아군은 60%, 적은 30% 밑으로 어두워지지 않아요.
5. **Art-QM-5:** 섹터마다 팔레트가 있어요(바닥·벽·헐·강조·환경광·비상등·조명띠·기억 색조).
6. **Art-QM-6:** CQB 캐릭터는 부위·팔레트 표의 한 줄이에요(body / skin / hair·hair_style / suit / gear / weapon, 선택적 gloves·helmet). 새 캐릭터는 부위나 색만 바꿔 만들어요. 헌터 작업복 색은 함선 승무원 색과 같아요.
7. **Art-QM-7:** 흔적(피·그을음·잔해·탄피·시체)은 지워지지 않고 기억한 곳에도 보여요.
8. **Art-QM-8:** HUD는 네 모서리의 얇은 인광 초록 반투명 판이에요. 턴·AP, 유닛·무기·탄약, 섹터·현상금, 기록, 분대 체력, 부위 상태 미니 패널, 임플란트 칸이 들어가요.

Godot 4.7 구현 메모(시안 보고 때 제안, 확정 아님):
- 조명: 광원마다 `PointLight2D`(손전등은 원뿔 텍스처), TileMap 차폐 레이어의 `LightOccluder2D`, 어두운 환경광은 `CanvasModulate`, 단계·디더는 작은 셰이더.
- 안개: GDScript 시야 계산 결과를 칸당 1픽셀 `ImageTexture`에 쓰고, 셰이더가 디더로 덮어요.
- 캐릭터: `qm_parts.py`의 구조를 GDScript 페인터로 옮겨, 부위 조합 × 8방향 텍스처를 로드 때 미리 그리고 캐시해요(함선 `IsoCrewPainter`와 같은 방식).
- 시뮬 규칙(`CqbVision` 등)은 그대로 둬요. 그래픽 전환이라 **골든 해시는 같아야 해요.**

시안 대비 남은 차이: 임플란트 전체 화면 없음(미니 패널만), 안개 너머 불빛 표시, 걷기 동작 없음, HUD 글꼴이 12px라 Quasimorph보다 큼.

---

## 4. 기술

### 4-1. 기반

- Godot **4.7.2-stable** 고정(일반 빌드, .NET 아님). GDScript만 쓰고 정적 타입이 필수예요(타입 없는 선언은 오류).
- 결정론 RNG만 써요(`game/core/rng.gd` 스트림). 전역 `randi()`는 금지예요.
- `project.godot`: viewport 640×360, 창 1280×720, stretch `viewport` / aspect `keep` / scale `integer`.
- Python 3.12+ (`pip install -r tools/requirements.txt`). 처음 받은 뒤 `GODOT=... tools/import.sh`를 한 번 돌려요.

### 4-2. 저장소 구조와 주요 파일

| 경로 | 내용 |
|---|---|
| `game/core/` | 순수 로직(데이터 레지스트리, RNG, 시간, 저장, 현지화, 글꼴, `iso.gd`, `ship_layout.gd`, `dev_script.gd`) |
| `game/autoload/` | Data, Rng, GameClock, Saves, L10n |
| `game/cqb/` | CQB 규칙(`cqb_battle`, `cqb_grid`, `cqb_pathfinder`, `cqb_vision`, `cqb_combat`, `cqb_injuries`, `cqb_capture`, `cqb_ai`, `cqb_unit`, `cqb_action`) |
| `game/ship/` | 함선전 규칙(`ship_combat`, `ship_state`, `ship_weapons`, `ship_hazards`, `ship_heat`, `ship_pursuit`, `ship_crew`, `ship_ai`) |
| `game/sim/` | 헤드리스 시뮬(`sim_runner`, `sim_cli`, `cqb_sim`, `ship_sim`, `contract_sim`) |
| `game/scenes/boot/` | 디버그 부트 화면(시험 시작, 언어 전환, 시드) |
| `game/scenes/ship/` | 함선 화면: `ship_screen.gd`, **`ship_map_view.gd`**(판·커서·승무원 배치), **`iso_ship_painter.gd`**(판 그림, SH 팔레트), **`iso_crew_painter.gd`**(승무원 3D 광선 그림, 작업복·가는 몸), `iso_crew_sprite.gd`(CQB와 공유, 고리·태그 층), `iso_fx_painter.gd`, `ship_shot_fx.gd`, `ship_backdrop.gd`, `ship_exterior.gd`, `ship_result.gd` |
| `game/ui/ship_hud/` | **`ship_hud_layout.gd`**(영역 상수), **`ship_hud.gd`**(HUD 그림, `cut_count`), **`ship_weapon_icons.gd`**(`ShipWeaponIcons`), **`crew_portrait_painter.gd`**(초상화), `iso_hud_style.gd` |
| `game/scenes/cqb/`, `game/ui/cqb_hud/` | CQB 등각 화면과 HUD(Art-QM로 바뀔 대상) |
| `data/` | 모든 내용(§2-5) |
| `localization/`, `fonts/` | §2-6 |
| `tests/unit/` | GUT 테스트 스크립트 59개, `tests/fixtures/`(골든 포함) |
| `tools/` | 검증기, 실행 스크립트, 렌더·스크린샷 도구, `tools/tests`(Python) |
| `docs/` | 명세(M0/M1/M2), `ART_DIRECTION.md`, `ISO_PLAN.md`, `DEV_TOOLS.md`, `CONTRIBUTING.md`, `data_schema.md`, `STYLE_GDSCRIPT.md`, `playtests/M1.md`·`M2.md`, `tasks/` |
| `art/` | `placeholder/`, `ship_bg/`, `units/`, `source_ai/`(초기 Art-01 실험 원화. 지금 쓰는지는 **[미확인]**, `docs/STEAM_AI_DISCLOSURE.md` 참조) |

### 4-3. 알아 둘 함정

- **함선 화면 루트 `Control`은 `mouse_filter = IGNORE`를 유지해야 해요**(PR #66). 기본값 STOP이면 실제 마우스 클릭을 삼켜서 `tap`만 되고 `click`은 안 돼요.
- **파일 끝 줄바꿈:** CI 검증기 자체 시험이 확인해요. PR #69 첫 CI가 `ship_hud.gd` 끝 줄바꿈이 없어 실패했어요. 푸시 전에 확인하세요.
- **크기·위치 상수를 바꾸면** 오래된 테스트(예: `test_iso3.gd`, `test_iso4b.gd`)가 옛 값을 기대할 수 있어요. 바뀐 값을 따르게 고쳐요(예: `IsoCrewPainter.body_h_v(tw, variant)`).
- **`IsoCrewSprite`는 CQB와 공유해요.** 함선 전용 변경은 `variant`(작업복)처럼 함선 화면에서만 요청되게 해서 CQB가 그대로이게 해요.
- `dev_script.sh`는 `GODOT`가 없으면 **조용히 실패**해요. 꼭 `GODOT=/path/to/godot`을 지정하세요.

### 4-4. dev 도구 (`docs/DEV_TOOLS.md`)

```bash
GODOT=/path/to/godot tools/dev_script.sh ship <script.txt|--dump> --demo-battle [--locale=ko]
GODOT=/path/to/godot tools/dev_script.sh cqb  <script.txt|--dump> --cqb-preview
```
- 스크립트 명령(한 줄에 하나, 좌표는 **640×360 화면 픽셀**):
  - `wait N`, `click x y [right]`(실제 GUI 경로), `tap x y`(화면 `handle_event`로 바로), `key <action|Key>`
  - `dump [brief]`, `shot path.png [scale]`
  - `select_room`, `select_crew <id>`, `focus player|enemy`, `tick n`, `demo`
  - `select_unit`, `cursor`, `click_cell`
- dump는 `DEV_STATE {json}` 한 줄을 출력해요(이미지 없이 화면 상태 확인).
- 예시 스크립트: `tools/scripts/ship_demo.txt`, `tools/scripts/cqb_demo.txt`. `shot`에는 디스플레이가 필요해요(`xvfb-run`을 자동으로 사용).

### 4-5. 테스트·검사

```bash
python3 tools/validate_data.py --strict          # 오류·경고 0
python3 -m unittest discover -s tools/tests       # 68개
GODOT=/path/to/godot tools/run_tests.sh           # GUT 전체 (현재 466개), 실패는 reports/junit.xml
$GODOT --headless --path . -s addons/gut/gut_cmdln.gd -gselect=<file>.gd -gdir=res://tests/unit -gexit   # 파일 하나만
GODOT=/path/to/godot tools/sim.sh short           # 결정론
GODOT=/path/to/godot tools/sim.sh golden          # summary_hash 출력
tools/ci_local.sh lint                            # CI·셸 스크립트를 바꿨을 때
```
- 사용량 절약 관례: GUT 전체는 끝에 한 번 돌리고, 실패한 파일만 다시 돌려요.

### 4-6. CI

- `.github/workflows/ci.yml`(PR에서만 실행):
  - `ci / validate-data`: 검증기 + 자체 시험(줄바꿈 검사 포함)
  - `ci / godot-tests`: Godot 설치(SHA-512 확인) → import → 헤드리스 부트 → GUT → short 시뮬
- `nightly.yml`: 매일 03:00 KST 긴 시뮬(새 커밋이 있을 때)이에요. main 푸시 때는 CI가 돌지 않아요(Stefan 결정).
- 무료 Actions 분을 아껴요(README에 추정치가 있어요). 불필요한 재실행을 줄이세요.

### 4-7. Mac 빌드

- 프리셋은 `export_presets.cfg`에 있어요(PR #40). `GODOT=... tools/export_mac.sh`가 macOS universal `.app` zip을 만들고 데이터 포함 여부를 확인해요. 내보내기 템플릿은 `tools/export_check.sh`가 공식 4.7.2 파일을 받아 SHA-512로 확인해요.
- 서명·공증이 없는 테스트 빌드라서 열 때 `xattr -dr com.apple.quarantine Burnfold.app` 또는 "그래도 열기"가 필요해요. 안내는 `docs/playtests/M2.md`에 있어요(약 69MB, 2026-11-21 기준 내용).
- Stefan은 Mac 플레이 테스트를 **그래픽이 어느 정도 될 때까지 미뤘어요**(11-21에 두 번 건너뜀).

---

## 5. Stefan의 작업 규칙

출처: `docs/CONTRIBUTING.md`와 세션 결정.

1. **새 규칙에는 번호를 붙여요**(예: Art-SH-1..12, Art-QM-1..8, Ship-FTL-1..15). 구현 PR은 규칙 번호를 인용해요.
2. **새 번호 규칙이 있는 PR은 draft**로 두고, Stefan 승인 전까지 합치지 않아요. 새 규칙이 없고 CI가 초록이면 에이전트가 squash merge 해요(Stefan: "앞으로도 CI 통과한 PR은 네가 머지하고 작업 브랜치 force-push도 허락해").
3. **squash merge만** 해요. PR 제목이 곧 main 커밋 메시지예요(`SH-UI2: ...`처럼 작업 ID로 시작).
4. **main에 직접 푸시하거나 main을 force-push하지 않아요.** 작업 브랜치는 리베이스 뒤 `--force-with-lease`로만 force-push해요. **저장소 설정은 바꾸지 않아요. 토큰을 출력하거나 커밋하지 않아요.** 실수로 main에 들어간 커밋은 숨기지 말고 알린 뒤 revert PR로 고쳐요.
5. 한 작업 = 한 브랜치 = 한 PR. 상관없는 변경을 끼워 넣지 않아요. CI 파일과 규약은 그 작업일 때만 바꿔요.
6. **그래픽만 바꾸는 PR은 골든 해시를 유지해요.** 시뮬을 바꾸는 PR은 Stefan OK 뒤 해시를 갱신해요.
7. **아트는 시안 먼저**, **실제 참고 스크린샷 먼저**, 원본 아트만 써요(§3-1).
8. **한 묶음 작업 → 이미지가 들어간 보고 한 번:** PR 링크, 합침 상태, CI, 테스트 수, 해시, 바뀐 것, 이미지 경로, 새 규칙, 남은 차이를 적어요. 보고 끝에는 다음 선택지를 주고 추천안에 "(추천)"을 붙이는 게 관례예요.
9. **사용량 절약:**
   - 한 번에 범위가 분명한 한 걸음만 해요.
   - 다시 읽기, 반복 빌드, 병렬 서브에이전트를 피해요.
   - 반복 작업(루틴)은 평일 낮에만, 되도록 드물게 돌려요.
   - 사용량 기준(50%가 넘으면 Stefan 확인, 80%에서 멈춤)은 이 봇의 구독 기준이에요. 다른 에이전트는 자기 사용량 기준을 Stefan에게 확인하세요.
10. **Stefan은 한국어로 소통해요.** 보고와 문서는 한국어로 쓰고, 기술 식별자·경로·규칙 ID는 원문 그대로 둬요. 시간은 JST(Asia/Tokyo)로 적어요.
11. 브랜치 이름: CONTRIBUTING의 정규식은 `^(m[0-9]+-[0-9]{2}|fix-[0-9]+)-[a-z0-9]+(-[a-z0-9]+)*$`예요. 최근 작업 브랜치는 `sh-crew-slim`, `itb-style-pilot`처럼 이 형식을 따르지 않았어요. 도구는 문서 예시만 검사하고 실제 브랜치는 검사하지 않아요. 새 브랜치에 어느 형식을 쓸지는 **[미확인]**이에요. 소문자 하이픈 형식을 권장해요.
12. 커밋·PR 본문에 백틱이 들어가면 셸에서 실행되지 않게 따옴표 친 heredoc(`<<'EOF'`)을 써요.

---

## 6. 현재 상태 (2026-12-05 기준)

### 6-1. 합친 PR (main 기록 순, 한 줄씩)

- **M0 (기반):** M0-07 GameTime, M0-08 SaveService, M0-09 현지화, M0-12 Fusion Pixel·테마, M0-11 글리프 검사, M0-05 이중 데이터 검증, M0-10 현지화 자동 검사, M0-16 디버그 부트, M0-13 시드 시뮬·summary_hash, M0-14 CI, M0-02 저장소 기본, M0-15 작업 규약
- **M1 (CQB):**
  - #2 데이터 스키마 v2, #3 그리드·경로, #4 유닛·AP·턴, #5 시야·소음, #6 사격·재장전
  - #7 부위 부상·빈사, #8 생포, #9 적 AI, #10 봇 시뮬
  - #11 CQB 화면·입력, #12 세 방 한 판, #13 내보내기 프리셋·검사
- **M2 (함선전):**
  - #14 명세, #15 16px 자리표시 타일, #16 함선 규칙·배치, #17 방·시스템·전력
  - #18 열·고G·추격, #19 레일·어뢰·PDC·장갑·ECM, #20 화재·파공·수리, #21 일시정지·고정 틱·리플레이
  - #22 적 AI·도주, #23 함선 봇 시뮬, #24 도주 저지 튜닝(30~50%), #25 함선전 화면, #26 스패로 대 밀수선 한 판
- **Art (11-20~21):**
  - #27 스프라이트 스태킹 하드 SF, #28 하이브리드 품질 목표, #29 CQB 32px 타일셋, #30 사격·재장전·빈사
  - #31 EVA 돌격병 군함 톤, #32 슈트 색·조준·빈사, #33 CQB HUD 1, #34 대기·걷기, #35 CQB HUD 2
  - #36 완장·줄바꿈·S/N 걷기, #37 걷기 정리, #38 함선 평면도 데이터, #39 적 스프라이트
  - #40 macOS 프리셋, #41 본편에 실아트, #42 함선 방·헐 스택, #43 FTL식 함선전 배치
  - #44 함선 그래픽 품질, #45 한 층 함선, #46 함선 실루엣
- **ISO (11-21~28):**
  - #48 등각 렌더러, #49 함선 판 실아트, #50 판 크기·배치, #51 승무원 유닛, #52 더 굵은 승무원
  - #53 HUD 프레임·초상화, #54 CQB 등각 렌더러, #55 CQB 아트·HUD, #56 탑다운 렌더러 은퇴
  - #57 CQB 다듬기, #58 함선 판 다듬기, #59 네 언어 HUD·플레이테스트 준비·Mac zip
  - #60 사격 효과(ISO-8d): 제목은 "do not merge"였지만 main에 들어가 있어요. 경위는 **[미확인]**.
  - #62 적 함선 판 정리(ISO-8e): #60과 같은 상황, **[미확인]**.
- **SR (도구·수정):** #65 dev 화면 상태 dump·입력 스크립트(SR-10), #66 함선 화면 마우스 클릭 수정(루트 `mouse_filter = IGNORE`)
- **SH (Space Haven, 12-04):**
  - #67 함선 판 아트, 규칙 Art-SH-1..12
  - #68 큰 함선 판 + 얇은 HUD
  - #69 테두리 없는 HUD·무기 아이콘 카드·잘린 글자 0
  - #70 색 작업복 승무원
  - #71 가는 맨머리 승무원·맨머리 초상화·주황빛 금색 함장
- 테스트: **GUT 466개**(PR #71 기준), Python 68개. 골든 해시는 `a05b7729…f613d`.

### 6-2. 열려 있는 PR (모두 draft)

- **#63 SR-6** 함선전 FTL+익스펜스 재설계 문서(`docs/decisions/ship-combat-ftl-redesign.md`, 브랜치 `ship-ftl-redesign-doc`):
  - 규칙 Ship-FTL-1..15는 아직 확정 전이에요. 루프, 전력, 무기 슬롯, 목표 지정·자동 발사, 피해 모델, 하드 SF 방어 4겹, 무기 계열, 회피, 승무원, 문·배기·산소, 점프·도주, 일시정지, 하드 SF 특색, 읽기 쉬움, 승선 → CQB 훅을 다뤄요.
  - **D2(점프 한계선·거리 추격을 첫 전투에 넣을지)는 미정이에요.** 추천안은 "첫 전투는 한계선에서 시작하고, 추격 코드는 유지"예요. 이 안은 `range.start`를 바꿔서 골든 해시가 바뀌어요.
  - 문서 자체는 합치지 않는다고 적혀 있어요.
- **#61 ISO-9** 복셀 모델 시험(PDC·원자로, 9b 하이브리드 PDC): **합치지 않아요.** 판에 연결하지 않았고 Stefan 검토를 기다려요.
- **#64 SR-7** ITB 스타일 시험(`--style=itb`): **버려졌어요.** Stefan 없이는 합치지 않아요.

---

## 7. 열린 결정과 백로그 (우선순위 순)

1. **[진행할 일] CQB 위에서 보는 시점 전환 구현** (Art-QM-1, 2026-12-05 승인. Stefan: "위에서 보는 시점으로 바꾸는 것부터 보병전에 구현해 줘")
   - 이 문서 작성 시점에는 시작하지 않았어요.
   - 16px 칸 탑다운 판, 3/4 슬라이스 캐릭터, 기존 CQB 규칙·시뮬은 그대로이고 해시도 같아야 해요.
   - 이어서 할 것: 조명·안개(QM-2..4), 섹터 팔레트(QM-5), 부위 교체 캐릭터(QM-6), 흔적(QM-7), 얇은 HUD(QM-8).
   - 2:1 등각 CQB 렌더러(`cqb_iso_board.gd`, `iso_cqb_painter.gd`)를 어떻게 정리할지(대체 / 보존)는 **[미확인]**이에요. 구현 PR에서 제안하세요.
2. **#63 D2 결정**과 Ship-FTL-1..15 확정. 확정되면 #63 §7의 작은 PR 순서(전력 HUD부터)로 구현해요.
3. **함선 UI가 시안과 다른 점:**
   - 승무원 카드가 아래에 있음(시안은 위)
   - 무기 아이콘이 작음
   - 적 함선이 상자 칸 안에 있음(시안은 옆에 나란히)
   - 1x/2x/3x 속도 버튼·아이콘 버튼 없음
   - 기록이 오른쪽 아래에 있음
   - 화재·파공 경고 상자 없음
   - 방 가운데 침대·책상 없음
   - 시안의 큰 엔진 3개가 함선 데이터와 맞지 않음
   - 무기 발사 효과·레이저·어뢰 그림 없음
4. **승무원 머리:** 시안은 머리가 몸에 비해 더 크고 각져요.
5. **백로그:**
   - Ink 이벤트 프로토타입(**[미확인]** 범위)
   - 데일리 시드(**[미확인]** 범위)
   - JA/ZH 원어민 검수
   - #61 검토
   - kega 엔진 아이디어 후속(선택; dev 도구의 "상태를 글로, 스크립트 입력" 아이디어를 빌려옴, 코드는 쓰지 않음)
6. **Mac 플레이 테스트:** Stefan이 그래픽이 준비될 때까지 미뤘어요. M1+M2 합동 세션 체크리스트는 `docs/playtests/M1.md`·`M2.md`(추천 시드 5, 89, 6, 162)에 있어요.
7. 기타: M3(승선·CQB 전환, 진공·브리칭), 은하 지도·항성계, 커리어 런은 설계 전이에요.

---

## 8. 여러 에이전트가 함께 일할 때

- **영역을 나눠요.** 한 에이전트는 한 영역만 맡아요.
  - **CQB 에이전트:** `game/scenes/cqb/`, `game/ui/cqb_hud/`, 새 CQB 페인터, `tests/unit/test_cqb*`·새 테스트. Art-QM 구현.
  - **함선 UI 에이전트:** `game/ui/ship_hud/`, `game/scenes/ship/ship_map_view.gd`, `iso_ship_painter.gd`. §7-3 차이.
  - **함선 규칙 에이전트**(#63 확정 뒤): `game/ship/`, `data/ship_*.json`, `data/weapons.json`. 해시가 바뀌므로 Stefan OK가 필요해요.
  - 문서·현지화는 따로 맡거나, 각 PR이 자기 키만 더해요.
- **충돌이 잦은 공유 파일**: `localization/strings.csv`(줄 끝에만 더하고 정렬을 바꾸지 않음), `docs/ART_DIRECTION.md`(자기 절만 끝에 더함), `game/scenes/ship/iso_crew_sprite.gd`·`iso_crew_painter.gd`(CQB·함선 공유), `game/core/iso.gd`, `project.godot`(입력 맵), `tests/fixtures/sim_golden/`. 이 파일을 건드리기 전에 다른 열린 PR을 확인하고, 작은 PR로 빨리 합쳐요.
- **브랜치:** 영역 접두사 + 작업 ID 소문자 하이픈 형식을 써요(예: `qm-1-topdown-board`, `sh-ui3-speed-buttons`; 정확한 형식은 §5-11 [미확인]). 한 작업 = 한 브랜치 = 한 PR이에요. 오래 살아 있는 브랜치는 피하고, 합친 뒤 다음 PR은 새 main 위에 리베이스(`--force-with-lease`)해요.
- **골든 해시:** 그래픽·UI 에이전트는 항상 `tools/sim.sh golden`이 `a05b7729…f613d`인지 확인해요. 해시를 바꾸는 작업은 동시에 하나만, Stefan OK 뒤에 하고, 다른 에이전트에게 알려요.
- **규칙 번호:** 새 규칙 묶음은 영역 접두사로 번호를 매겨 겹치지 않게 해요(Art-QM-9부터, Ship-FTL는 #63 확정 뒤 등).
- **CI·사용량:** CI 분은 공유 자원이에요. 로컬에서 검사한 뒤 푸시하고, 불필요한 푸시와 재실행을 피해요.
- **보고:** 모든 에이전트가 같은 보고 형식(§5-8)을 쓰고, Stefan에게 한국어로 한 번에 보고해요. 승인 대기 중인 규칙은 draft PR로만 둬요.
- **이미지 작업물:** 시안·비교·참고 이미지는 저장소 밖 `/workspace/art-dir/<주제>/`에 둬요. 참고 스크린샷은 절대 커밋하지 않아요.
