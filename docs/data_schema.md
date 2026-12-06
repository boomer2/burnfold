# Burnfold — 데이터 스키마 (schema_version 1, cqb_rules 2 — M0 초안 + M1-01 + M2-02)

모든 게임 내용은 `data/*.json`과 `localization/*.csv`에 있어요. 코드는 이 파일을 읽기만 하고 숫자를 하드코딩하지 않아요.
검증: `python3 tools/validate_data.py` (Python, CI) + Godot `DataRegistry`(게임 시작 시). 두 검증기는 같은 오류를 내야 해요(아래 '검증 규칙').

## 공통 규칙

| 규칙 | 내용 |
|---|---|
| 파일 머리 | 모든 JSON은 `_meta` 객체로 시작: `schema`(문자열), `schema_version`(정수), `tuning`(`"TBD"` 또는 확정 범위 설명), 선택 `note` |
| 목록형 파일 | 항목은 `items` 배열. 각 항목은 `id`(소문자 snake_case, 파일 안에서 유일) |
| 표시 문자열 | 데이터에 문장을 쓰지 않음. `name_key`·`desc_key`로 `strings.csv` 키를 가리킴 |
| 키 이름 | 대문자 snake_case, 접두사로 분류: `UI_`, `SYS_`, `WPN_`, `SPECIES_`, `TRAIT_`, `CONTRACT_`, `FACTION_`, `EVT_`, `CQB_`, `INTJ_`(감탄사, 용어집) |
| 단계 표시 | `mvp`(불리언). MVP가 아니면 `phase`(`"vertical_slice"` 등) 또는 `post_mvp: true` |
| 확정값 | 기획서에서 확정된 값은 `confirmed: "v0.x"` 또는 `decision: "v1.x"`를 붙임. 검증기가 값 변경을 막음 |
| 자리표시 숫자 | `_meta.tuning`이 `TBD`이면 숫자는 전부 임시값 |
| 시간 단위 | 함선전은 초(`_sec`)와 10Hz 틱(`ship_rules.tick_hz`, 확정 v1.2.15). CQB는 턴. 1턴 = 2.0초 = 20틱 |

## 검증 규칙 (M0-05, 두 검증기 공통)

`tools/data_rules.py`(Python)와 `game/core/data_registry.gd`(Godot)가 같은 규칙을 한 줄씩 따라 써요. 오류 형식은 둘 다 `파일.json: 키: 이유`.
`tests/fixtures/expected_errors.json`에 픽스처마다 나와야 하는 오류 목록(정답)이 있고, 두 쪽 테스트가 모두 이 목록과 정확히 같은지 확인해요. 한쪽에만 규칙을 추가하면 테스트가 실패해요.

| 규칙 | 오류 예 |
|---|---|
| 파일 없음·JSON 문법·최상위 객체 | `weapons.json: (file): invalid JSON at line 3` |
| `_meta.schema_version` = 1(`cqb_rules`만 2), `_meta.schema` = 파일별 이름 | `notoriety.json: _meta.schema: expected 'notoriety_rules', got 'notoriety'` |
| 필수 필드, 중복 id, id는 소문자 snake_case | `factions.json: quiet_hand: missing field 'kind'` |
| enum 값(위 표) | `weapons.json: rail_light.type: 'laser' not one of emp_torpedo, railgun, torpedo` |
| `name_key`·`desc_key`는 대문자 snake_case | `crew_traits.json: steady_hands.name_key: ... must be UPPER_SNAKE_CASE` |
| `power_per_level` 길이 = `max_level` | `ship_systems.json: ecm.power_per_level: length 2 != max_level 3` |
| 규칙 파일 필수 블록 | `cqb_rules.json: downed: missing block` |
| 참조: 무기→시스템, 발주처→세력, 특성→종족, CQB 적→종족·개인 화기, 맵 스폰→CQB 적 | `weapons.json: rail_light.system: unknown ship_systems id 'x'` |
| 확정값: 계약 배율, 1턴 = 2.0초, 빈사 2턴, 비콘 250cr, 영입 종족 4개, 분대 1~4인, 자세표·8방향·투르간 특성(v1.2.9), 부위 6개, 함선전 10Hz·자동 일시정지 기본 켜짐·결과 3종·스패로 시작 스탯(v1.2.15) | `cqb_rules.json: recall_beacon.cost_cr: must be 250 (confirmed v0.4)` |
| 외계 종족 등장 비중 25% 이하 | `crew_species.json: spawn_weight: aliens are 33% of spawns, max 25% (GDD v0.8)` |

## ship_systems.json — 함선 시스템 (`schema: ship_system`)

| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id | string | ✔ | 예: `reactor`, `pdc`, `fold_drive` |
| name_key | string | ✔ | `SYS_*_NAME` |
| category | enum | ✔ | `system` / `subsystem` / `hull` (M0-05: 데이터에 맞춰 정리) |
| replaces_ftl | string\|null |  | 대응하는 FTL 시스템(참고용) |
| max_level | int | ✔ | 최대 레벨 |
| mvp_max_level | int |  | MVP에서의 상한(예: ECM 2) |
| power_per_level | int[] | ✔ | 레벨별 전력 소모, 길이 = max_level |
| heat_per_sec_per_level | number |  | 레벨당 초당 열 |
| effects | object |  | 시스템별 효과. 값이 배열이면 레벨별 |
| cqb_room | object |  | CQB에서 이 방의 오브젝트와 점령 시 효과(`object`, `on_captured`) |
| mvp | bool | ✔ | |
| decision | string |  | 결정 버전(예: `v1.1`) |

## weapons.json — 함선 무기 (`schema: weapon`)

| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id | string | ✔ | `rail_light`, `torpedo_emp` 등 |
| name_key | string | ✔ | `WPN_*_NAME` |
| type | enum | ✔ | `railgun` / `torpedo` / `emp_torpedo` |
| system | ref | ✔ | `ship_systems.id` (예: `railgun_mount`, `torpedo_bay`) |
| power | int | ✔ | 필요 전력 |
| charge_sec | number | ✔ | 장전 시간(초) |
| damage | int | ✔ | 선체 피해 |
| armor_pierce | int |  | 장갑 관통 |
| pdc_interceptable | bool | ✔ | PDC가 요격 가능한가(어뢰 true, 레일건 false) |
| ammo_per_shot | int |  | 탄약 소모(어뢰) |
| heat_per_shot | number |  | 발사당 열 |
| on_hit | object[] |  | 명중 효과(예: EMP의 시스템 정지) |
| capture_friendly | bool |  | 생포 계약에 안전한가(EMP 어뢰) |
| price_cr | int |  | 상점 가격 |
| mvp | bool | ✔ | |

## crew_species.json — 종족 (`schema: crew_species`)

| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id | string | ✔ | `human`, `turgan`, `vask`, `silik`, `karmak`, `pell` |
| name_key | string | ✔ | `SPECIES_*_NAME` |
| recruitable | bool | ✔ | 영입 가능(human, turgan, silik, karmak만 true. 검증기가 확인) |
| mvp | bool | ✔ | MVP 종족: human, turgan, vask |
| post_mvp | bool |  | MVP 이후 추가 |
| spawn_weight | int | ✔ | 등장 가중치. 외계 종족 합계 25% 이하 |
| speech | enum | ✔ | `common` / `common_with_interjections` / `common_no_humor` / `interjection_only` / `pictograph_only` |
| interjection_ids | ref[] | ✔ | `glossary.csv`의 `INTJ_*` (4개 언어 같은 표기) |
| pictograph_set | string |  | 그림문자 세트 id(바스크) |
| modifiers | object |  | `max_hp`, `high_g_strain_mult`(투르간 0.5), `zero_g_move_penalty`, `vent_movement` 등 |
| roles | enum[] |  | `crew` / `target` / `npc` / `merchant` |

## crew_traits.json — 승무원 특성 (`schema: crew_trait`)

| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id | string | ✔ | `steady_hands` 등 |
| name_key / desc_key | string | ✔ | `TRAIT_*_NAME` / `TRAIT_*_DESC` |
| polarity | enum | ✔ | `positive` / `negative` / `mixed` / `flavor` |
| effects | object | ✔ | 수치 효과(예: `cqb_accuracy_pct`) |
| species_allowed | string[] | ✔ | `["*"]` 또는 종족 id 목록 |
| mvp | bool | ✔ | |

## contracts.json — 계약 (`schema: contract_type`)

`items`(계약 형태), `tiers`(등급), `issuers`(발주처) 세 부분이에요.

**items**
| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id | enum | ✔ | `capture_only` / `dead_or_alive` / `kill_only` |
| name_key | string | ✔ | `CONTRACT_*_NAME` |
| outcome_multipliers | object | ✔ | `capture`, `kill`, `destroy` 보상 배율. **확정**: 생포 전용 생포 ×1.5 / 생사 무관 생포 ×1.5·사살 ×1.0·격침 ×0.6 / 사살 전용 사살 ×1.2 |
| on_kill / on_capture | string |  | 계약 위반 처리 |
| notoriety_on_breach | int |  | 위반 시 악명 증가 |
| mvp | bool | ✔ | |

**tiers**: `tier`(C/B/A/S), `base_reward_cr`([최소, 최대]), `deadline_jumps`, `license_required` — 전부 TBD

**issuers**: `faction`(ref `factions.id`), `contract_tag`(`warrant` / `black_contract`), `notoriety_change_on_success`(행정청 수배 계약 -3, v1.2)

## factions.json — 세력 (`schema: faction`)

| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id | string | ✔ | `administration`, `reclaimers_guild`, `malek_concern`, `quiet_hand`, `pier_seven_union` |
| name_key | string | ✔ | `FACTION_*_NAME` |
| kind | enum | ✔ | `government` / `guild` / `syndicate` |
| issues | string[] |  | 내는 계약 종류 |
| hostile_at_notoriety | int |  | 이 악명부터 적대(행정청 50) |
| controls_jump_registry | bool |  | 점프 좌표 등록 통제(행정청) |
| broker_fee_pct | int |  | 중개 수수료(길드) |
| player_member | bool |  | 플레이어 소속 여부 |
| focus | string |  | 신디케이트 성격 |
| mvp | bool | ✔ | |

신디케이트별 평판 게이지는 없어요(아웃로즈와 차별화).

## notoriety.json — 악명 규칙 (`schema: notoriety_rules`)

| 필드 | 형식 | 설명 |
|---|---|---|
| range | [int,int] | 0–100 |
| stages[] | `id`, `min`, `max`, `effects` | clean 0–24 / watched 25–49 / warned 50–74 / bounty_listed 75–99 / public_enemy 100 |
| increases[] | `id`, `delta`, `mvp`, 선택 `also`, `decision` | 미등록 점프 +1과 다음 성계 검문 확률 +20%p(v1.1) 등 |
| decreases[] | `id`, `delta` 또는 `cost_cr_per_point`, `mvp`, `phase`, `decision` | 행정청 계약 성공 -3(v1.2, MVP), 뇌물 기록 세탁 1점당 20cr(v1.2, 버티컬 슬라이스), 사면 계약 -15, 라이벌 인계 -10 |
| inspection | `base_chance_pct`, `registered_jump_add_pct`, `per_notoriety_point_add_pct`, `max_chance_pct` | 검문 확률 공식 |

## cqb_rules.json — CQB 규칙 (`schema: cqb_rules`, schema_version 2, M1-01)

| 블록 | 주요 필드 | 상태 |
|---|---|---|
| time | `ship_seconds_per_cqb_turn` = 2.0 | 확정 v0.2 |
| squad | `min_size` 1, `max_size` 4, `captain_can_join`, `threat_budget_pct`(1~4인: 50/80/100/120), `elite_extra_at_size` 4, `solo_focus`(3턴마다 +1AP), `captain_field_command`(교전당 1회 +1AP, 2인 이상) | 인원 확정, 나머지 TBD |
| grid | `cell_px` 16, `ship_tile_px` 64, `max_map_cells` [40, 22], `legend`(`#` wall, `.` floor, `D` door, `c` cover, `E` exit), `walkable`(floor·door·exit), `blocks_sight`(wall·닫힌 door), `door_start_state` closed(M1-02) | 셀 크기 확정, 나머지 TBD |
| movement | `diagonal` true, `corner_cutting` false, `diagonal_cost_cells` 1 | 확정 v1.2.9 (Q4) |
| unit | `base_hp` | TBD |
| stances | `default`, `change_only_at_turn_start`, `items[]`: id, name_key, `ap_per_turn`, `cells_per_ap`, `detect_mult_pct`, `accuracy_pct`, `allows_interact`, `interact_ap_free` | AP·칸 확정 v1.2.9 (Q1: 은밀 2/1, 보통 3/2, 질주 4/3) |
| action_costs | `reload`, `first_aid`, `restrain`, `interact`, `door_toggle`, `hack`, `wait` (사격은 무기 `ap_cost`) | TBD |
| vision · noise | `range_cells`, `blackout_range_cells` · `shot_rooms`, `explosion_rooms`, `door_rooms`(방 단위 반경, 0 = 소리 난 방만, 문 칸은 양쪽 방), `closed_door_blocks` true(닫힌 문은 소음을 막음, M1-04) | TBD |
| accuracy | `min_pct` 5, `max_pct` 95, `low_cover_pct`, `range_penalty_pct_per_cell` | TBD |
| body_parts | 6개(head, torso, left/right_arm, left/right_leg): `hit_weight`, `injury` 효과 | 부위 6개 확정(9장), 수치 TBD |
| injuries | `types` [bleed, fracture], `chance_pct_per_damage`, `bleed_hp_per_turn` | M1 범위 2종 |
| capture | `hp_threshold_pct` 25(기절: HP - 기절 피해 ≤ 최대 HP의 25%), `surrender_base_pct`, `surrender_low_hp_bonus_pct`·`surrender_per_adjacent_pct`(M1-07), `restrain_ap` 2, `escape_check_pct`, `capture_only_warning_hp_pct` | TBD(25%·2AP는 기획서 값) |
| downed | `turns_before_death` = 2, `applies_to` [captain, crew](적은 빈사 없이 사망), `first_aid_kits_per_squad` 3, `revive_hp` 1(M1-06) | 2턴은 확정 v0.4, 나머지 TBD |
| ai (M1-08, 선택) | `min_hit_pct` {aggressive 25, cautious 45, target 40}(이 이상이면 사격), `max_actions_per_unit` 6, `patrol_ap_per_turn` 1(M1-10: 순찰은 턴당 1AP만 걷기), `score_line_of_fire` 1000, `score_cover` {aggressive 100, cautious 400, target 400}, `score_per_cell_off_range` 10(무기 최적 거리에서 벗어난 칸당 감점), `time_budget_ms_per_unit` 50 | TBD |
| bot_sim (M1-10, 선택) | `map` m1_three_rooms, `contract` dead_or_alive, `max_turns` 30(넘으면 timeout), `threat_tiers` [low 40, standard 60, high 80, extreme 100](적 예산 = 기본 예산 × `squad.threat_budget_pct`[인원] / 100), `elite_extra_enemy` turgan_bruiser(4인 추가 정예), `patrol_points_per_enemy` 2, `captain_weapon` stun_pistol, `crew_weapons` [carbine, pistol, shotgun], `bot` {`min_shot_pct` 20, `lethal_on_target_within_exit_cells` 4, `max_actions_per_unit` 8, `position_profile` cautious, `captain_follow_cells` 2, `give_up_turn` 20}, `balance_gap_limit_permille` 100(표시만) | TBD |
| recall_beacon | `cost_cr` = 250 | 확정 v0.4 |
| breach · decompression · vacuum_suit | 진입 2종, 감압 2턴, 슈트 1종 | MVP, **M3에서 사용**(Q3) |
| zero_g · high_g_combat | 무중력, 6G 이상 | 버티컬 슬라이스 |

v1 → v2: `action_points` 블록 삭제(자세표로 대체), 위 블록 추가.

## cqb_weapons.json — 개인 화기 (`schema: cqb_weapon`, M1-01)

| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id, name_key | string | ✔ | `CQB_WPN_*_NAME` |
| class | enum | ✔ | `pistol` / `carbine` / `shotgun` / `stun` |
| accuracy_pct | int | ✔ | 기본 명중 % |
| optimal_range, max_range | int | ✔ | 셀 |
| damage, ap_cost, mag | int | ✔ | 피해, 사격 AP, 탄창 |
| nonlethal, two_handed, mvp | bool | ✔ | 비살상(기절 피해), 양손 |

## cqb_enemies.json — CQB 적 원형 (`schema: cqb_enemy`, M1-01)

| 필드 | 형식 | 필수 | 설명 |
|---|---|---|---|
| id, name_key | string | ✔ | `CQB_ENEMY_*_NAME` |
| species | string | ✔ | `crew_species.id` |
| weapon | string | ✔ | `cqb_weapons.id` |
| max_hp, threat_cost | int | ✔ | 위협 예산 비용 |
| ai_profile | enum | ✔ | `aggressive` / `cautious` / `target` / `turret` |
| is_target, mvp | bool | ✔ | 현상금 목표 여부 |
| kind | string |  | `"turret"`이면 고정 포탑(R21, `docs/rules/CQB_TURRETS.md`). 맵 스폰은 `facing`(0..15)과 `requires: "turrets"`(스위치 R22)를 쓸 수 있어요 |

## cqb_maps/*.json — CQB 맵 (`schema: cqb_map`, M1-01)

파일 하나 = 맵 하나, `id`는 파일 이름과 같아야 해요. 셀 좌표는 `[x, y]`, 왼쪽 위가 원점.

| 필드 | 설명 | 검사 |
|---|---|---|
| rows | 셀 문자열 행(`cqb_rules.grid.legend`) | 행 길이 같음, 크기 ≤ `max_map_cells`, 모르는 글자 없음, 테두리 벽, 탈출구 ≥1, 걸을 수 있는 셀이 모두 이어짐 |
| rooms | `[{id, rect: [x, y, w, h]}]`(내부 영역) | 맵 안쪽 |
| spawns | `player: [[x, y]...]`, `enemies: [{enemy, cell, patrol: [[x, y]...]}]` | 걸을 수 있는 셀, 적 id 존재, 같은 셀 중복 금지 |


## ship_rules.json — 함선전 규칙 (`schema: ship_rules`, M2-02)

한 파일, `items` 없음. `tick_hz`는 10으로 고정(확정 v1.2.15, 2.0초 = 20틱). `auto_pause.default_on`은 true, `outcomes`는 `escaped`·`destroyed`·`disabled` 세 키를 가져야 해요. 나머지 숫자는 `_meta.tuning: TBD`.

| 필드 | 설명 | 검사 |
|---|---|---|
| tick_hz | 시뮬·전투 틱 주파수 | 반드시 10 |
| heat, gee, range, fire, breach, depressurize | 열·G·거리·화재·파공·감압 임시값 | 블록 존재 |
| auto_pause | `default_on`, `weapon_charged`, `fire_started`, `torpedo_incoming` (불리언) | 네 플래그 모두 존재, `default_on`은 true |
| outcomes | 세 결과의 설명 문자열 | `escaped`, `destroyed`, `disabled` 필수. 승선은 M3 |

## ships/*.json — 함선 배치 (`schema: ship`, M2-02)

파일 하나 = 함선 하나, `id`는 파일 이름과 같아야 해요. 방은 한 층짜리 위에서 본 평면이에요(A-05, A-11). A-11에서 갑판(`deck`)과 해치가 없어졌고, `deck` 필드를 넣으면 오류예요. 승선 튜브·하푼은 데이터에만 넣을 수 있고 M2에서는 쓰지 않아요.

| 필드 | 설명 | 검사 |
|---|---|---|
| hull, reactor_power, crew_capacity, weapon_slots, brig_berths | 선체·원자로 출력·정원·무기 슬롯·구금 자리 | 스패로(`sparrow`)는 20, 6, 3, 2, 1 (기획서 14장, 확정 v1.2.15) |
| grid | `{w, h}` 함선 전체의 칸 수(32px 칸) | 정수, w 1..20, h 1..10 (A-05) |
| rooms | `[{id, name_key, x, y, w, h, system, max_hp, links}]` | id 유일, 링크는 있는 방이어야 하고 서로 가리켜야 함, 그래프가 하나로 이어져야 함, `system`은 `ship_systems` id. A-05: `x,y`(≥0)와 `w,h`(≥1)는 칸 단위 정수, 격자 안, 서로 겹치지 않음, 모든 링크는 벽을 한 칸 이상 공유(문이 들어감). A-11: `deck` 필드는 제거됨(있으면 오류). 플레이어 쪽 배는 뱃머리가 오른쪽, 적 쪽 배는 왼쪽(데이터에 구워 둠) |
| systems | `[{room, system, level}]` | 방·시스템 id 존재, 방마다 시스템 하나, level은 1..max_level |
| loadout | `[{room, weapon}]` | 무기·방 id 존재, 방의 시스템이 무기의 `system`과 같음, 개수 ≤ `weapon_slots` |
| exterior (선택, A-12) | `{livery, outline, modules}` 배 바깥 모양. 칸 단위(소수 허용), 평면도와 같은 좌표. **그래픽 전용**이라 시뮬레이션은 읽지 않음. 없으면 방 칸으로 선체를 그리는 예전 방식 | 아래 표 |

**exterior (A-12).** `outline`은 선체 외곽 폴리곤 `[[x, y], ...]`이고 점이 3개 이상이어야 하며, 모든 방(모서리와 중심)을 덮어야 해요(`does not cover room 'X'`). 점과 모듈은 격자에서 6칸 넘게 벗어나면 오류예요. `livery`는 `#rrggbb` 색이에요. `modules`는 바깥 부품 목록이에요.

| kind | 필드 | 그림 |
|---|---|---|
| nacelle | x, y, w, h | 엔진 나셀(원통 음영, 리버리 줄) |
| truss | x, y, w, h | 격자 트러스(나셀과 선체 사이) |
| engine | x, y, w, h, dir(n/s/e/w) | 엔진 노즐. `dir`이 분사 방향 |
| turret | x, y(중심), r, len, dir, barrels(1..4), system | 외장 포대와 포신. `system`은 색만 정함 |
| radiator | x, y, w, h(접은 상태), dir, reach | 방열판. 전개하면 `dir` 쪽으로 `reach`칸 펼쳐짐 |
| pod | x, y, w, h, struts(1..4) | 화물 포드(컨테이너 줄무늬, 지지대가 가까운 선체로) |
| armor | x, y, w, h | 선체 판을 두꺼운 장갑 무늬로(외곽은 안 늘림) |
| patch | x, y, w, h, tone(rust/primer/bare/navy) | 색이 다른 땜질 패널 |
| livery | x, y, w, h, style(band/hazard) | 리버리 띠 / 경고 줄무늬 |
| antenna | x, y, x2, y2 | 안테나(끝에 표시등) |
| crate | x, y, w, h | 묶어 둔 상자 |

크기(w, h, r, len, reach)는 0보다 커야 하고, 모르는 `kind`는 오류예요. 두 검증기(`tools/data_rules.py`, `DataRegistry`)가 같은 메시지를 내요.

시작 함선: `sparrow`(스패로). 적 시험 함선: `smuggler_runner`(밀수선). 방 배치와 밀수선 숫자는 임시값.

## localization/strings.csv — 번역 문자열

- 헤더: `keys,en,ko,ja,zh_Hans` (Godot CSV 번역 형식, 첫 열 이름은 `keys`)
- UTF-8, 쉼표 구분, 쉼표·따옴표가 있으면 큰따옴표로 감쌈
- 자리표시자: `{소문자_이름}`. 4개 언어의 자리표시자 집합이 같아야 함
- 빈 칸 금지. 아직 번역이 없으면 영어를 넣지 말고 PR에서 막음
- 키 이름: 대문자 snake_case, 접두사 `UI_`·`SYS_`·`WPN_`·`SPECIES_`·`TRAIT_`·`CONTRACT_`·`FACTION_`·`EVT_`·`CQB_` 중 하나(M0-10 오류)
- 데이터의 `name_key`·`desc_key`가 strings.csv에 없으면 오류(M0-10)
- 자리표시자 형식이 깨지면(`{value`, `{Value}`) 오류
- 표시 폭 예산(M0-10, `localization/display_budgets.json`): 1단위 = 6px(전각 1글자 = 2단위 = 12px). 각 언어 문장을 **그 언어 폰트로 실제 픽셀 폭을 재서** 예산을 넘으면 오류. 자리표시자는 가장 긴 예시 값으로 채운 뒤 잼(`{amount}` = `9,999,999`, `{name}`·`{captain}` = `Annabel Okonkwo`, `{interj}` = `Kikirr!` 등). 키마다 규칙이 하나는 맞아야 함. Python(fontTools 글자 폭)과 Godot(`Font.get_string_size`) 둘 다 검사.

| 키 규칙(먼저 맞는 것 적용) | 단위 | 픽셀 | 쓰이는 곳 |
|---|---|---|---|
| `UI_MENU_` | 24 | 144 | 메인 메뉴 버튼 |
| `UI_DEBUG_` | 100 | 600 | 디버그 부트 화면 한 줄 |
| `UI_` (기타) | 48 | 288 | HUD·대화 한 줄 |
| `CONTRACT_*_NAME` | 32 | 192 | 계약 목록 |
| `CONTRACT_` (기타) | 48 | 288 | 계약 상세 줄 |
| `FACTION_` | 28 | 168 | 세력 이름 |
| `SPECIES_` | 20 | 120 | 승무원 카드 |
| `SYS_` | 24 | 144 | 시스템 패널 |
| `WPN_` | 24 | 144 | 무기 슬롯 |
| `TRAIT_*_NAME` | 24 | 144 | 승무원 카드 |
| `TRAIT_*_DESC` | 80 | 480 | 툴팁(줄바꿈) |
| `CQB_` | 60 | 360 | CQB 기록 한 줄 |
| `EVT_` | 120 | 720 | 이벤트 대화(2줄로 줄바꿈) |

2026-11-19 실측: 지금 문자열 70개 × 4개 언어 모두 예산 안(가장 빠듯한 것: `UI_HEAT_WARNING` 일본어 252px / 288px).

## localization/glossary.csv — 용어집

| 필드 | 설명 |
|---|---|
| term_id | `TERM_*` 또는 `INTJ_*` |
| type | `translate`(언어별 지정 번역) / `fixed`(4개 언어 같은 표기: 외계 감탄사, Δv) |
| en, ko, ja, zh_Hans | 언어별 표기 |
| note | 번역 메모 |

검사(M0-10부터 전부 오류): `fixed`는 4개 언어가 같아야 함. `INTJ_`(외계 감탄사)는 반드시 `fixed`. 영어 문장에 `fixed` 용어가 있으면 다른 언어 문장에도 그대로 있어야 함. `translate`는 영어 문장에 용어가 있으면 다른 언어 문장에도 지정 번역이 있어야 함. 종족의 `interjection_ids`는 용어집의 `fixed` 항목이어야 함. 일부러 깨뜨린 경우 11가지: `tests/fixtures/loc_cases/cases.json`.
