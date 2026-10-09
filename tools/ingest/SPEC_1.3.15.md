# RoadGuard TW 1.3.15 — SPEC (research/spec only, no app code)
Owner: DEVtoy · Locked scope: (1) 7320 import quality gate · (2) 臺中 83881 county merge · (3) direction table v2
Sources (downloaded 2026-10-09, Asia/Taipei; all values copied from these files, none invented):
- 7320 live: https://data.gov.tw/dataset/7320 → `dl/npa_7320_live.csv` (1894 rows)
- 13940 國道: https://data.gov.tw/dataset/13940 → `dl/fwy_13940.u8` (177 rows)
- 83881 臺中固定式: https://data.gov.tw/dataset/83881 → `dl/txg_83881.u8` (224 rows, 160 含「超速」)
- Cross-check only (not merged in 1.3.15): 130111 臺北, 25935 桃園, 176549 高雄, 新北 NTPC 固定式
- Generator (scratch, reproducible): `dl/gen_1315.py`

Global rules for all three items
- **Never delete.** Every source row stays in the DB with its original values. The gate only decides HUD visibility (`EXCLUDE_FROM_HUD`, `COLLAPSE_HUD_KEEP_DB`) or adds a flag.
- **HUD impact: none.** Same home screen, same single strip, same voice, same buffers. No new buttons.
- All three artifacts ship as **data files** (CSV in assets, replaceable by a data update) so fixes don't need a release.
- Thresholds (100 m, 30 m, 1 km, ±tolerance) live in the data/config, not hard-coded.

---
## 1. 7320 import quality gate → `build/import_gate_report.csv`
**Goal:** stop known 誤報 sources (broken/out-of-sea coords, stacked duplicates) without losing any official row.

**Columns:** dataset, row_no (1-based data row, after the 2nd header line in 7320), city, name, lat, lng, direct, limit, reason, action, detail, related.

**Reason codes and actions**
| reason | rule | action | rows |
|---|---|---|---|
| BROKEN_NUMBER | lat/lng not a number (limit check also runs; 0 hits) | EXCLUDE_FROM_HUD | 1 (13940 #154 lng `121.6219225.03584`) |
| OUT_OF_TAIWAN | outside 4 boxes: main island 21.85–25.35N/119.95–122.05E, 澎湖, 金門, 馬祖 | EXCLUDE_FROM_HUD | 1 (7320 #230 台1線104.9公里處 26.645304,120.83167) |
| EXACT_DUP | identical lat/lng strings, same dataset | collapse (see below) | 12 lines in 7320, 2 in 13940 |
| NEAR_DUP_30M | 0 < d ≤ 30 m, transitive cluster | collapse (see below) | 33 lines in 7320, 2 in 13940 |
| LOW_PRECISION | lat or lng has ≤3 decimals | FLAG only (HUD unchanged) | 25 |
| COUNTY_MISMATCH_>1KM | same normalized name in a county file, >1 km apart | FLAG only | 16 (1 臺北, 1 高雄, 1 桃園, 13 臺中) |
| COUNTY_POSITION_CONFLICT_83881 | 7320 臺中 row whose same-name 83881 row is >100 m away (item 2) | FLAG only, **both positions HUD-visible** | 28 |

Totals: 120 report lines, 106 distinct rows; **14 distinct rows leave the HUD** (2 excluded [1×7320, 1×13940] + 12 collapsed 7320 dups); 13 of them are 7320 rows. All kept in DB.
13940 scope in 1.3.15: gated and reported only; the HUD keeps using the 7320 國道 rows (168) — merging 13940 needs a cross-dataset dedupe and is out of scope.

**Collapse rule (clusters):** rows in an EXACT/NEAR cluster are grouped only if their directions are compatible (direction table v2: same heading within 90°, or either side BOTH/AMBIGUOUS).
- Compatible group → lowest row_no = `PRIMARY_HUD`, others `COLLAPSE_HUD_KEEP_DB`. HUD alert uses: union of directions; **lowest limit among members that pass the current vehicle filter** (e.g. 中門路與南星路口 快車道 50 / 慢車道 40 → Car filter skips 慢車道 → 50; Motorcycle → 40).
- Opposite one-way headings (e.g. 西濱路、東大路四段口 北上/南下; 園區一路 往東/往西; 建國北路農安街口 北向南 vs 中山北路2段長春路口 南向北) → `KEEP_HUD_OPPOSITE_DIRECTION` (26 lines: 22 in 7320, 4 in 13940): both stay; the shipped direction filter already makes only one alert per travel direction.
- Collapse runs after vehicle filter, before the shipped 250 m 區間/固定桿 one-strip rule.

**Pass log:** rows with FLAG show 「座標待查」 in the parked Pass log detail (not on HUD). 有桿/沒看到/不確定 still works; one 沒看到 never deletes.

**Risks:** collapsing a real second pole (two cameras 20 m apart same direction) → one alert instead of two, but still one alert at the spot (no 漏報). OUT_OF_TAIWAN box too tight → check: 0 Kinmen/Penghu rows excluded (only #230). Play review: none (no new permissions).

---
## 2. 臺中 83881 county merge → `build/taichung_83881_additions.csv`
**Goal:** cut 臺中 漏報 where the city's own list has poles 7320 lacks or has misplaced.

**Input:** 83881 rows whose 取締項目 contains 「超速」 (160). Red-light-only rows are out of scope.
**Dedupe:** if any 7320 point is within 100 m → **7320 wins**, 83881 row not imported (117 rows).
**Result: 43 rows** with no 7320 point within 100 m; **28 of them are >300 m**.
- **All 43 rows: `hud_action=ADD`** (added to the HUD).
  - 15 have no same-name 7320 row (11 of these >300 m).
  - 28 share an exact name with a 7320 臺中 row that sits 102 m–28 km away (e.g. 霧峰區中正路569-9號前 28,247 m; 烏日區環中路八段599號前 26,532 m). **User decision: both positions visible.** The 83881 row is added; the 7320 row stays HUD-visible with gate flag `COUNTY_POSITION_CONFLICT_83881` (flag only). `flag` column = `SAME_NAME_7320_<m>M;COUNTY_POSITION_CONFLICT_83881(both visible)`.
- Columns: hud_action, source_dataset, source_no (設備編號), name, lat, lng, limit, direct, 取締項目, nearest_7320_m, nearest_7320_name, gt_300m, same_name_in_7320, flag.

**Known risk — position conflicts (28):** these may **alert twice**, once at each position (one is likely a misplaced coordinate). Watch them in the Pass log: 有桿/沒看到 at each spot tells which position is real; one 沒看到 never deletes. 7 of the 28 pairs are <250 m apart (min 102 m: 清水區中山路553號前), so riders get two alerts close together; the shipped ~250 m one-strip merge is the 鳳鼻 區間 rule and does not apply here.
**Risks:** borderline rows 107 m / 127 m from a 7320 point (#112/#113 潭子區中彰快速道路19.4K) could double-alert → the 250 m one-strip rule must apply across sources. 83881 updated 2026-08-13 (不定期); re-run the generator on each refresh. Decision recorded 2026-10-09: keep both positions visible for the 28 same-name rows.

---
## 3. Direction table v2 → `build/direction_table_v2.csv`
**Goal:** fix opposite-direction alerts caused by loose parsing of `direct`.

**Columns:** direct_raw (trimmed), heading_class (HEADING / BOTH / AMBIGUOUS), bearing_deg (travel direction, 0 = north), tolerance_deg, alert_mode (ONE_WAY / BOTH_WAYS), pass_log_flag, reason, count_7320, count_13940.
- 147 distinct trimmed 7320 values (all 13940 values also covered).
- Rows: **HEADING 1023 · BOTH 540 · AMBIGUOUS 331** (of 1894).
- Parse: A向B / A往B → bearing of B (北向南 = 180°); 往X(方向) → X; trailing note like 南向北(超速闖紅燈) → parsed; 介壽路往北 → 0°.
- Tolerance: **±60° for N/E/S/W**, **±45° for diagonals** (西南向東北 etc.). Opposite bands never overlap.
- AMBIGUOUS → alert both ways + Pass log flag 「方向未明，雙向提醒」: SINGLE_WORD 156 (南向, 北向, 西向, 東向, 南下車道, 北上車道, 北上方向, 南下方向, 北上, 南下), PLACE_NAME 102 (往長庚, 往大溪方向 …), SECTION_IN_DIRECT 47 (雙向(區間測速) …), AXIS_ONLY 21 (東西向, 南北向, 南北), PER_DIRECTION_LIMIT_TEXT 4 (南向60北向70, 南向50北向60, 南向70北向60), MULTI 1 (多向).
- Lookup: trim whitespace first; unknown future value → AMBIGUOUS (never silent).
- Shipped setting "My direction only" + 12 km/h opposite-silence stay as-is; they now read this table.

**Risks:** 南下/北上 treated as ambiguous per user instruction (costs some both-way alerts on those 39 rows). PLACE_NAME rows stay both-way until someone maps them.

---
## Acceptance tests (real roads, published rows only)
| # | Road / row (exact file values) | Expected |
|---|---|---|
| A1 | 7320 #241 台3線111.8公里處 24.52958,120.916466 北向南 60 + #242 台3線113.5公里處 same coord, 北向南 60 (苗栗) | Driving 北→南: **one** alert; Pass log shows one row; DB still has both |
| A2 | 83881 #39 南屯區環中路四段643號前 24.13112,120.62593 西往東 60 + 7320 #1301 same name 24.12745,120.62967 北向南 60 | Alert at **both** positions: at the 83881 spot when travelling 西→東, and at the 7320 #1301 spot when travelling 北→南 (each per its own direction). Haversine distance **557 m** (>250 m, never merged). Pass log shows two rows with flag COUNTY_POSITION_CONFLICT_83881 |
| A3 | 83881 #72 西屯區中清路二段與環中路一段路口(往大雅區) 24.1996,120.65567 南往北 50 (ADD) | Driving 南→北: **one** alert |
| A4 | 7320 #124 竹北市光明六路東二段與嘉豐南路一段口 24.81272,121.03502 西往東 50. #118 中華路與鳳岡路口南下 stays. #120 中華路與鳳岡路口北上 is not the pair (303 m off 新竹縣 173211 #3). No 新竹市/竹北 rows added in 1.3.15. | 西→東 past #124: **one** alert. 東→西 past #124: silent. Gate: #797 武陵路61巷口 + #798 台68線東大路匝道口 (12 m, both 北向南) = one alert. #774/#775 園區一路近竹村一路口 (往東/往西) = one alert per travel direction. |
| A5 | 7320 #230 台1線104.9公里處 26.645304,120.83167 | Never alerts; visible in DB/report as OUT_OF_TAIWAN |
| R1 | 台15 鳳鼻尾: 172950 hsz-sse-2 24.877896,120.954688 + 7320 #153 台15線鳳鼻隧道 24.87992,120.95467 南北雙向(區間測速) | Still **one strip** 區間測速 (now AMBIGUOUS → both ways, flagged). Gate has 0 rows within 300 m of either 172950 pin |
| R2 | 172950 pins | hsz-sse-1 24.703494,121.047095 and hsz-sse-2 24.877896,120.954688 byte-identical to `build/hsinchu_172950_average_zone_points.json`; zones[] still empty |
| R3 | Counts after import | DB = 1894 (7320) + 43 (83881 additions); HUD-visible = 1937 − 1 OUT_OF_TAIWAN − 12 collapsed = **1924**; 0 rows deleted |

---
## Release note draft (繁中)
1.3.15：依官方公開資料整理測速點座標（重複點合併、異常座標標示），新增臺中市警察局公布的測速點，並改善行車方向判斷。
