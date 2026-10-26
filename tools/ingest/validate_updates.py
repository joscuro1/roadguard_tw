#!/usr/bin/env python3
"""Validate camera updates before they touch cameras.json.

Usage:
  python tools/ingest/validate_updates.py bot_output.json
  python tools/ingest/validate_updates.py bot_output.json --outdir review
  python tools/ingest/validate_updates.py dl/npa_7320_diff_20261024.csv
  python tools/ingest/validate_updates.py --full dl/npa_7320_live.csv

Bot JSON writes accepted.json, rejected.json and review_report.csv.
Exit code 1 if a bot row was rejected, 0 if every row was kept.
A rename (removed + new, same place, same direct, same limit) is one
change_type=changed. The pole is not removed.
Nothing is merged into cameras.json.
"""

from __future__ import annotations

import argparse
import csv
import io
import json
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# 1.3.15 boxes. Main island is the locked spec. The other three keep 澎湖,
# 金門, and 連江 (馬祖). 26.645304,120.83167 is outside all four.
BOXES = (
    ("main", 21.85, 25.35, 119.95, 122.05),
    ("penghu", 23.45, 23.75, 119.42, 119.75),
    ("kinmen", 24.35, 24.55, 118.15, 118.50),
    ("lienchiang", 25.90, 26.45, 119.90, 120.55),
)

RENAME_M = 15.0
NEAR_M = 30.0
LIMIT_RANGE = (20, 110)
CHANGE_TYPES = {"new", "removed", "changed"}
TYPES = {"fixed", "section"}
REQUIRED = (
    "source",
    "source_date",
    "name",
    "city",
    "lat",
    "lng",
    "direct",
    "limit_kph",
    "type",
    "change_type",
)
SECTION_TEXT = "section (區間測速): point alert only; check against 172950 rule"
SECTION_RE = re.compile(r"\d+(?:\.\d+)?\s*(?:[kK]|公里)\s*至")
COMPASS_RE = re.compile(r"[NSEW]|both|unknown")

OUT_FIELDS = (
    "source_dataset",
    "source_row",
    "change_type",
    "reason_codes",
    "hud_visible",
    "needs_review",
    "name",
    "lat",
    "lng",
    "direct",
    "limit_kph",
    "old_name",
    "paired_row",
)


def haversine_m(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    radius = 6_371_000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = math.radians(lat2 - lat1), math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * radius * math.asin(math.sqrt(a))


def decimals(raw: str) -> int:
    text = str(raw).strip()
    if not text or "." not in text:
        return 0
    frac = text.split(".", 1)[1]
    frac = frac.split("e", 1)[0].split("E", 1)[0]
    return len(frac)


def decimal_count(value, raw: str | None = None) -> int:
    """Count written decimals. Never use float repr (that flags honest coordinates)."""
    if raw is not None and raw.strip():
        return decimals(raw)
    if isinstance(value, str):
        return decimals(value)
    try:
        text = format(float(value), "f").rstrip("0").rstrip(".")
    except (TypeError, ValueError):
        return 0
    return decimals(text)


def parse_limit(raw) -> int | None:
    if raw is None or isinstance(raw, bool):
        return None
    if isinstance(raw, (int, float)):
        return int(raw)
    match = re.search(r"\d+", str(raw).strip())
    return int(match.group()) if match else None


def in_taiwan(lat: float, lng: float) -> bool:
    return any(south <= lat <= north and west <= lng <= east for _, south, north, west, east in BOXES)


def is_section(name: str, direct: str, kind: str = "") -> bool:
    if kind == "section" or "區間測速" in name or "區間測速" in direct:
        return True
    return SECTION_RE.search(name) is not None


def _cell(row: dict, *names: str) -> str:
    lower = {key.strip().lower(): value for key, value in row.items() if key}
    for name in names:
        if name in row and row[name] is not None:
            return str(row[name]).strip()
        hit = lower.get(name.lower())
        if hit is not None:
            return str(hit).strip()
    return ""


def _coord(raw: str) -> float | None:
    try:
        return float(str(raw).strip().replace(",", ""))
    except (TypeError, ValueError):
        return None


def read_csv(path: Path) -> list[dict]:
    text = path.read_text(encoding="utf-8-sig")
    return list(csv.DictReader(io.StringIO(text)))


def load_rows(path: Path) -> list[dict]:
    """Load a diff CSV or a full 7320 CSV. source_row is 1-based among coordinate rows."""
    loaded: list[dict] = []
    number = 0
    for raw in read_csv(path):
        city = _cell(raw, "city", "CityName", "設置縣市")
        name = _cell(raw, "name", "Address", "設置地址")
        if city in {"設置縣市", "縣市"} or name in {"設置地址", "設置地點"}:
            continue
        lat_text = _cell(raw, "lat", "Latitude", "緯度")
        lng_text = _cell(raw, "lng", "Longitude", "經度")
        lat, lng = _coord(lat_text), _coord(lng_text)
        if lat is None or lng is None:
            continue
        number += 1
        given = _cell(raw, "source_row", "row_no")
        loaded.append(
            {
                "source_dataset": _cell(raw, "source_dataset", "dataset") or "7320",
                "source_row": int(given) if given.isdigit() else number,
                "change_type": _cell(raw, "change_type").lower(),
                "name": name,
                "city": city,
                "lat": lat,
                "lng": lng,
                "lat_text": lat_text,
                "lng_text": lng_text,
                "direct": _cell(raw, "direct", "拍攝方向"),
                "limit_kph": parse_limit(_cell(raw, "limit_kph", "limit", "速限")),
                "type": _cell(raw, "type"),
            }
        )
    return loaded


def blank(row: dict, change_type: str) -> dict:
    return {
        "source_dataset": row.get("source_dataset") or row.get("source") or "7320",
        "source_row": row.get("source_row", ""),
        "change_type": change_type,
        "reason_codes": [],
        "hud_visible": True,
        "needs_review": False,
        "name": row.get("name", ""),
        "lat": row.get("lat"),
        "lng": row.get("lng"),
        "direct": str(row.get("direct") or "").strip(),
        "limit_kph": parse_limit(row.get("limit_kph")),
        "old_name": row.get("old_name") or "",
        "paired_row": row.get("paired_row") or "",
        "lat_text": str(row.get("lat_text") if row.get("lat_text") not in (None, "") else row.get("lat", "")),
        "lng_text": str(row.get("lng_text") if row.get("lng_text") not in (None, "") else row.get("lng", "")),
        "type": row.get("type") or "",
    }


def tag(row: dict, code: str, *, review: bool = False, hud: bool | None = None) -> None:
    if code not in row["reason_codes"]:
        row["reason_codes"].append(code)
    if review:
        row["needs_review"] = True
    if hud is not None:
        row["hud_visible"] = hud


def apply_row_rules(row: dict) -> None:
    """Bounds, precision, and section text. Never deletes the row."""
    if row["lat"] is None or row["lng"] is None or not in_taiwan(float(row["lat"]), float(row["lng"])):
        tag(row, "OUT_OF_TAIWAN", hud=False)
    lat_n = decimal_count(row["lat"], row.get("lat_text"))
    lng_n = decimal_count(row["lng"], row.get("lng_text"))
    if lat_n <= 3 or lng_n <= 3:
        tag(row, "LOW_PRECISION", review=True)
    if is_section(str(row["name"]), str(row["direct"]), str(row.get("type") or "")):
        tag(row, SECTION_TEXT, review=True)


def collapse_duplicates(rows: list[dict]) -> None:
    """Same direct only, within 30 m. Tag, keep every row, one HUD alert at the lowest limit."""
    groups: dict[str, list[int]] = {}
    for index, row in enumerate(rows):
        groups.setdefault(row["direct"], []).append(index)

    for indexes in groups.values():
        father = list(range(len(indexes)))

        def find_pos(pos: int) -> int:
            while father[pos] != pos:
                father[pos] = father[father[pos]]
                pos = father[pos]
            return pos

        def union(a: int, b: int) -> None:
            ra, rb = find_pos(a), find_pos(b)
            if ra != rb:
                father[rb] = ra

        exact_pair: set[int] = set()
        near_pair: set[int] = set()
        for left in range(len(indexes)):
            a = rows[indexes[left]]
            for right in range(left + 1, len(indexes)):
                b = rows[indexes[right]]
                if a["lat"] is None or b["lat"] is None:
                    continue
                same_point = a["lat_text"] == b["lat_text"] and a["lng_text"] == b["lng_text"]
                distance = haversine_m(float(a["lat"]), float(a["lng"]), float(b["lat"]), float(b["lng"]))
                if same_point or distance <= NEAR_M:
                    union(left, right)
                    if same_point or distance < 0.5:
                        exact_pair.add(indexes[left])
                        exact_pair.add(indexes[right])
                    else:
                        near_pair.add(indexes[left])
                        near_pair.add(indexes[right])

        clusters: dict[int, list[int]] = {}
        for pos, row_index in enumerate(indexes):
            clusters.setdefault(find_pos(pos), []).append(row_index)

        for members in clusters.values():
            if len(members) < 2:
                continue
            only_exact = all(index in exact_pair and index not in near_pair for index in members)
            code = "EXACT_DUP" if only_exact else "NEAR_DUP_30M"
            visible = [index for index in members if rows[index]["hud_visible"]]
            pool = visible or members

            def rank(index: int) -> tuple:
                limit = rows[index]["limit_kph"]
                source_row = rows[index]["source_row"]
                try:
                    source_row = int(source_row)
                except (TypeError, ValueError):
                    source_row = 10_000
                return (limit if limit is not None else 10_000, source_row, index)

            primary = min(pool, key=rank)
            for index in members:
                tag(rows[index], code)
                if index != primary:
                    rows[index]["hud_visible"] = False


def pair_renames(rows: list[dict]) -> list[dict]:
    """Pair removed + new before any other check. One changed row, pole stays."""
    removed = [row for row in rows if row.get("change_type") == "removed"]
    fresh = [row for row in rows if row.get("change_type") in {"new", "added"}]
    candidates: list[tuple[float, int, int]] = []
    for i, old in enumerate(removed):
        old_lat, old_lng = _coord(old.get("lat")), _coord(old.get("lng"))
        if old_lat is None or old_lng is None:
            continue
        old_direct = str(old.get("direct") or "").strip()
        old_limit = parse_limit(old.get("limit_kph"))
        for j, new in enumerate(fresh):
            new_lat, new_lng = _coord(new.get("lat")), _coord(new.get("lng"))
            if new_lat is None or new_lng is None:
                continue
            if old_direct != str(new.get("direct") or "").strip():
                continue
            if old_limit != parse_limit(new.get("limit_kph")):
                continue
            distance = haversine_m(old_lat, old_lng, new_lat, new_lng)
            if distance <= RENAME_M:
                candidates.append((distance, i, j))
    candidates.sort()
    used_old: set[int] = set()
    used_new: set[int] = set()
    paired: list[dict] = []
    for _distance, i, j in candidates:
        if i in used_old or j in used_new:
            continue
        used_old.add(i)
        used_new.add(j)
        old, new = removed[i], fresh[j]
        row = blank(new, "changed")
        row["old_name"] = old.get("name", "")
        row["paired_row"] = old.get("source_row", "")
        row["needs_review"] = True
        paired.append(row)

    output = paired
    for i, row in enumerate(removed):
        if i not in used_old:
            output.append(blank(row, "removed") | {"hud_visible": False})
    for j, row in enumerate(fresh):
        if j not in used_new:
            kind = "added" if row.get("change_type") in {"new", "added"} else row.get("change_type")
            output.append(blank(row, "added" if kind in {"new", "added"} else kind))
    for row in output:
        if row["change_type"] != "removed":
            apply_row_rules(row)
    collapse_duplicates([row for row in output if row["change_type"] != "removed"])
    return output


def validate_full(rows: list[dict]) -> list[dict]:
    output = [blank(row, "kept") for row in rows]
    for row in output:
        apply_row_rules(row)
    collapse_duplicates(output)
    return output


def is_diff(path: Path) -> bool:
    header = path.read_text(encoding="utf-8-sig").splitlines()[0].lower()
    return "change_type" in header


def write_report(rows: list[dict], dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    with dest.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=OUT_FIELDS)
        writer.writeheader()
        for row in rows:
            writer.writerow(
                {
                    **{key: row.get(key, "") for key in OUT_FIELDS},
                    "reason_codes": json.dumps(row["reason_codes"], ensure_ascii=False),
                    "hud_visible": "true" if row["hud_visible"] else "false",
                    "needs_review": "true" if row["needs_review"] else "false",
                }
            )


def summarize(rows: list[dict]) -> str:
    counts: dict[str, int] = {}
    for row in rows:
        counts[row["change_type"]] = counts.get(row["change_type"], 0) + 1
    hidden = sum(1 for row in rows if not row["hud_visible"])
    return f"rows={len(rows)} {counts} hud_hidden={hidden}"


def load_table(path: Path) -> dict[str, str]:
    if not path.exists():
        print(f"warning: direction table not found: {path}", file=sys.stderr)
        return {}
    with path.open(encoding="utf-8-sig", newline="") as handle:
        return {
            row["direct_raw"].strip(): (row.get("heading_class") or "").strip()
            for row in csv.DictReader(handle)
            if row.get("direct_raw")
        }


def load_existing(path: Path) -> list[dict]:
    if not path.exists():
        print(f"warning: existing cameras not found: {path}", file=sys.stderr)
        return []
    data = json.loads(path.read_text(encoding="utf-8"))
    return data if isinstance(data, list) else data.get("cameras", [])


def check_bot(
    row: dict,
    table: dict[str, str],
    existing: list[dict],
) -> tuple[list[str], list[str], list[str], bool]:
    """Return errors, review notes, reason codes, hud_visible.

    Errors reject the row. Reason codes never reject: a bad coordinate stays
    in the file with hud_visible false, and a same-direction duplicate is tagged.
    """
    errors: list[str] = []
    notes: list[str] = []
    reasons: list[str] = []
    hud = True

    for key in REQUIRED:
        if key not in row:
            errors.append(f"missing field: {key}")
    if errors:
        return errors, notes, reasons, hud

    if not str(row["source"]).strip():
        errors.append("empty source")
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", str(row["source_date"]).strip()):
        errors.append("source_date must be YYYY-MM-DD")
    if not str(row["name"]).strip():
        errors.append("empty name")
    if row["change_type"] not in CHANGE_TYPES:
        errors.append(f"change_type must be one of {sorted(CHANGE_TYPES)}")
    if row["type"] not in TYPES:
        errors.append(f"type must be one of {sorted(TYPES)}")

    try:
        lat, lng = float(row["lat"]), float(row["lng"])
    except (TypeError, ValueError):
        errors.append("lat/lng are not numbers")
        return errors, notes, reasons, hud
    if not in_taiwan(lat, lng):
        reasons.append("OUT_OF_TAIWAN")
        hud = False

    if decimal_count(row["lat"]) <= 3 or decimal_count(row["lng"]) <= 3:
        reasons.append("LOW_PRECISION")
        notes.append("LOW_PRECISION")

    limit = row["limit_kph"]
    if limit is None:
        notes.append("limit_kph missing")
    elif not isinstance(limit, (int, float)) or isinstance(limit, bool):
        errors.append("limit_kph must be a number or null")
    elif not (LIMIT_RANGE[0] <= limit <= LIMIT_RANGE[1]):
        notes.append(f"limit_kph {limit} outside {LIMIT_RANGE[0]}-{LIMIT_RANGE[1]}")

    direct = str(row["direct"]).strip()
    if not direct:
        notes.append("direct blank: alerts both ways")
    elif COMPASS_RE.fullmatch(direct):
        errors.append("direct must be the official Chinese 拍攝方向 text, not N/S/E/W")
    elif table and direct not in table:
        notes.append(f"direct '{direct}' not in direction_table_v2.csv (alerts both ways)")
    elif table.get(direct) == "AMBIGUOUS":
        notes.append("ambiguous_direction")

    if errors:
        return errors, notes, reasons, hud

    # Same direct only. Opposite carriageways at one spot both stay.
    # A rename is already change_type=changed, so it is not a second pole.
    if row["change_type"] == "new":
        for cam in existing:
            same_dir = str(cam.get("direct") or "").strip() == direct
            if not same_dir:
                continue
            if haversine_m(lat, lng, float(cam["lat"]), float(cam["lng"])) <= NEAR_M:
                if "NEAR_DUP_30M" not in reasons:
                    reasons.append("NEAR_DUP_30M")
                notes.append(f"NEAR_DUP_30M existing {cam.get('id', '')}")
                existing_limit = parse_limit(cam.get("limit_kph"))
                incoming = parse_limit(limit)
                if existing_limit is None or incoming is None or incoming >= existing_limit:
                    hud = False
                else:
                    notes.append("lower limit than the existing pole; one alert, this limit")
                break

    if row["change_type"] in {"removed", "changed"} and existing:
        near = [
            cam
            for cam in existing
            if haversine_m(lat, lng, float(cam["lat"]), float(cam["lng"])) <= RENAME_M
        ]
        if not near:
            notes.append(f"{row['change_type']}: no existing pole within 15 m")

    if is_section(str(row["name"]), direct, str(row["type"])):
        reasons.append(SECTION_TEXT)
        notes.append(SECTION_TEXT)

    return errors, notes, reasons, hud


def _validate_bot_records(rows: list[dict], table: dict[str, str], existing: list[dict]) -> tuple[list, list, list]:
    rows = _pair_bot_raw(rows)
    accepted: list[dict] = []
    rejected: list[dict] = []
    report: list[list] = []
    for index, row in enumerate(rows):
        if not isinstance(row, dict):
            rejected.append({"row": index, "errors": ["not an object"], "data": row})
            report.append([index, "", "REJECT", "not an object"])
            continue
        errors, notes, reasons, hud = check_bot(row, table, existing)
        label = str(row.get("name", ""))[:40]
        if errors:
            rejected.append({"row": index, "errors": errors, "flags": notes, "data": row})
            report.append([index, label, "REJECT", "; ".join(errors + notes)])
            continue
        item = blank(row, row["change_type"])
        item["source_dataset"] = str(row.get("source_dataset") or row.get("source") or "")
        item["source_row"] = row.get("source_row", index)
        item["reason_codes"] = list(reasons)
        item["hud_visible"] = hud and item["change_type"] != "removed"
        item["needs_review"] = bool(notes) or row["change_type"] == "changed"
        item["review_flags"] = notes
        item["type"] = row.get("type", "")
        if item["change_type"] == "removed":
            item["hud_visible"] = False
        accepted.append(item)
        report.append([index, label, "REVIEW" if item["needs_review"] else "OK", "; ".join(notes + reasons)])

    staying = [row for row in accepted if row["change_type"] != "removed"]
    collapse_duplicates(staying)
    return accepted, rejected, report


def _pair_bot_raw(rows: list[dict]) -> list[dict]:
    """Pair removed + new on the original bot objects before schema checks."""
    removed = [i for i, row in enumerate(rows) if isinstance(row, dict) and row.get("change_type") == "removed"]
    fresh = [i for i, row in enumerate(rows) if isinstance(row, dict) and row.get("change_type") == "new"]
    candidates: list[tuple[float, int, int]] = []
    for i in removed:
        old = rows[i]
        old_lat, old_lng = _coord(old.get("lat")), _coord(old.get("lng"))
        if old_lat is None or old_lng is None:
            continue
        for j in fresh:
            new = rows[j]
            new_lat, new_lng = _coord(new.get("lat")), _coord(new.get("lng"))
            if new_lat is None or new_lng is None:
                continue
            if str(old.get("direct") or "").strip() != str(new.get("direct") or "").strip():
                continue
            if parse_limit(old.get("limit_kph")) != parse_limit(new.get("limit_kph")):
                continue
            distance = haversine_m(old_lat, old_lng, new_lat, new_lng)
            if distance <= RENAME_M:
                candidates.append((distance, i, j))
    candidates.sort()
    used: set[int] = set()
    replaced: dict[int, dict] = {}
    for _distance, i, j in candidates:
        if i in used or j in used:
            continue
        used.add(i)
        used.add(j)
        changed = dict(rows[j])
        changed["change_type"] = "changed"
        changed["old_name"] = rows[i].get("name", "")
        changed["paired_row"] = rows[i].get("source_row", i)
        replaced[j] = changed
    output = []
    for index, row in enumerate(rows):
        if index in used and index not in replaced:
            continue
        output.append(replaced.get(index, row))
    return output


def write_bot(accepted: list[dict], rejected: list[dict], report: list[list], outdir: Path) -> None:
    outdir.mkdir(parents=True, exist_ok=True)

    def dump(row: dict) -> dict:
        item = {key: row.get(key, "") for key in OUT_FIELDS}
        item["reason_codes"] = row.get("reason_codes", [])
        item["hud_visible"] = bool(row.get("hud_visible"))
        item["needs_review"] = bool(row.get("needs_review"))
        if row.get("review_flags"):
            item["review_flags"] = row["review_flags"]
        return item

    (outdir / "accepted.json").write_text(
        json.dumps([dump(row) for row in accepted], ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    (outdir / "rejected.json").write_text(
        json.dumps(rejected, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    with (outdir / "review_report.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["row", "name", "status", "notes"])
        writer.writerows(report)


def run_check() -> None:
    diff_path = ROOT / "dl" / "npa_7320_diff_20261024.csv"
    full_path = ROOT / "dl" / "npa_7320_live.csv"
    diff = pair_renames(load_rows(diff_path))
    changed = [row for row in diff if row["change_type"] == "changed"]
    removed = [row for row in diff if row["change_type"] == "removed"]
    added = [row for row in diff if row["change_type"] == "added"]
    if len(changed) != 2 or len(removed) != 3 or len(added) != 2:
        raise SystemExit(f"diff counts changed={len(changed)} removed={len(removed)} added={len(added)}")
    changed_names = " ".join(row["name"] for row in changed)
    if "986巷" not in changed_names or not any("橋南端" in row["name"] for row in changed):
        raise SystemExit(f"rename names missing: {changed_names}")
    removed_names = " ".join(row["name"] for row in removed)
    for needle in ("台61線41.5", "台七乙線12.1", "台66線3k至14.8"):
        if needle not in removed_names:
            raise SystemExit(f"missing removal {needle}")
    if "中興" in removed_names or "986" in removed_names:
        raise SystemExit("a rename was removed")
    added_names = " ".join(row["name"] for row in added)
    if "自強一路" not in added_names or "中園路" not in added_names:
        raise SystemExit(f"missing additions {added_names}")
    if any(row["change_type"] == "removed" and row["paired_row"] for row in diff):
        raise SystemExit("removed row still carries a rename pair")

    full = validate_full(load_rows(full_path))
    miaoli = [row for row in full if abs(float(row["lat"]) - 26.645304) < 1e-6]
    if len(miaoli) != 1 or "OUT_OF_TAIWAN" not in miaoli[0]["reason_codes"]:
        raise SystemExit("苗栗 26.645304 was not tagged OUT_OF_TAIWAN")
    if miaoli[0]["hud_visible"] or miaoli[0]["change_type"] == "rejected":
        raise SystemExit("OUT_OF_TAIWAN row was rejected or left on the HUD")
    if any(row["change_type"] == "rejected" for row in full):
        raise SystemExit("a full-run row was rejected")
    if sum("OUT_OF_TAIWAN" in row["reason_codes"] for row in full) != 1:
        raise SystemExit("OUT_OF_TAIWAN count is not 1")
    if sum("LOW_PRECISION" in row["reason_codes"] for row in full) != 25:
        raise SystemExit("LOW_PRECISION count is not 25")
    island = [row for row in full if float(row["lat"]) < 24.0 or float(row["lng"]) < 119.9]
    if any("OUT_OF_TAIWAN" in row["reason_codes"] for row in island):
        raise SystemExit("澎湖 or 金門 was tagged outside Taiwan")
    bridge = [row for row in full if "111.8" in row["name"] or "113.5" in row["name"]]
    visible = [row for row in bridge if row["hud_visible"]]
    if len(bridge) != 2 or len(visible) != 1 or any("EXACT_DUP" not in row["reason_codes"] for row in bridge):
        raise SystemExit("台3 111.8/113.5 did not collapse to one alert")

    _check_bot()
    print("check ok")
    print("diff", summarize(diff))
    for row in diff:
        print(f"  {row['change_type']:8} {row['source_row']!s:>5} {row['name']}")


def _pole(**kwargs) -> dict:
    base = {
        "source": "7320",
        "source_date": "2026-10-24",
        "name": "pole",
        "city": "桃園市",
        "lat": 24.967031,
        "lng": 121.24411,
        "direct": "雙向",
        "limit_kph": 50,
        "type": "fixed",
        "change_type": "new",
    }
    base.update(kwargs)
    return base


def _check_bot() -> None:
    existing = [
        {
            "id": "bridge",
            "lat": 22.77357,
            "lng": 121.10084,
            "direct": "南北雙向",
            "limit_kph": 60,
        }
    ]
    rows = [
        _pole(
            name="臺9線362.65K(中興陸橋南端)",
            city="臺東縣",
            lat=22.77357,
            lng=121.10084,
            direct="南北雙向",
            limit_kph=60,
            change_type="removed",
        ),
        _pole(
            name="臺東市臺9乙線10.64K(中興陸橋南端)",
            city="臺東縣",
            lat=22.77357,
            lng=121.10084,
            direct="南北雙向",
            limit_kph=60,
            change_type="new",
        ),
        _pole(name="台1線104.9公里處", city="苗栗縣", lat=26.645304, lng=120.83167, direct="南北雙向", limit_kph=70),
        _pole(name="coarse", lat=24.719, lng=121.12345, direct="南北雙向"),
        _pole(name="fine", lat=24.7194, lng=121.12345, direct="南北雙向"),
        _pole(name="range", type="section", direct="雙向(區間測速)", lat=24.8, lng=121.3),
        _pole(name="fast", lat=25.0, lng=121.5, direct="北向南", limit_kph=50),
        _pole(name="slow", lat=25.00012, lng=121.5, direct="北向南", limit_kph=40),
        _pole(name="opposite", lat=25.00012, lng=121.5, direct="南向北", limit_kph=50),
        _pole(name="letter", direct="S"),
    ]
    table = load_table(ROOT / "app" / "src" / "main" / "assets" / "direction_table_v2.csv")
    accepted, rejected, _report = _validate_bot_records(rows, table, existing)
    names = {row["name"]: row for row in accepted}
    if "臺東市臺9乙線10.64K(中興陸橋南端)" not in names:
        raise SystemExit("bot rename was not kept")
    rename = names["臺東市臺9乙線10.64K(中興陸橋南端)"]
    if rename["change_type"] != "changed" or not rename["hud_visible"]:
        raise SystemExit("bot rename was not a visible changed pole")
    if any(row["name"] == "臺9線362.65K(中興陸橋南端)" for row in accepted):
        raise SystemExit("bot rename still has a removed pole")
    outside = names["台1線104.9公里處"]
    if outside["hud_visible"] or "OUT_OF_TAIWAN" not in outside["reason_codes"]:
        raise SystemExit("bot OUT_OF_TAIWAN was not tagged and kept")
    if "LOW_PRECISION" not in names["coarse"]["reason_codes"]:
        raise SystemExit("3-decimal coordinate was not flagged")
    if "LOW_PRECISION" in names["fine"]["reason_codes"]:
        raise SystemExit("4-decimal coordinate was flagged")
    if SECTION_TEXT not in names["range"]["reason_codes"] or not names["range"]["hud_visible"]:
        raise SystemExit("section text missing or the section was hidden")
    if not names["slow"]["hud_visible"] or names["fast"]["hud_visible"]:
        raise SystemExit("same-direction 30 m pair did not keep the lower limit")
    if "NEAR_DUP_30M" not in names["slow"]["reason_codes"]:
        raise SystemExit("duplicate was not tagged NEAR_DUP_30M")
    if not names["opposite"]["hud_visible"] or "NEAR_DUP_30M" in names["opposite"]["reason_codes"]:
        raise SystemExit("opposite carriageway was collapsed")
    if not any(item["data"]["name"] == "letter" for item in rejected):
        raise SystemExit("compass direct was not rejected")
    blob = json.dumps(accepted, ensure_ascii=False)
    if "does not alert" in blob:
        raise SystemExit("section text still tells the reader the app is silent")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("path", nargs="?", help="bot JSON, diff CSV, or full 7320 CSV")
    parser.add_argument("--full", action="store_true", help="treat a CSV as the full 7320 file")
    parser.add_argument("--check", action="store_true", help="run the 24 Oct acceptance checks")
    parser.add_argument("--out", type=Path, help="gate report CSV path")
    parser.add_argument("--existing", type=Path, default=ROOT / "app" / "src" / "main" / "assets" / "cameras.json")
    parser.add_argument("--table", type=Path, default=ROOT / "app" / "src" / "main" / "assets" / "direction_table_v2.csv")
    parser.add_argument("--outdir", type=Path, default=Path("review"))
    args = parser.parse_args(argv)
    if args.check:
        run_check()
        return 0
    if not args.path:
        parser.error("give a JSON or CSV path, or --check")
    path = Path(args.path)
    if path.suffix.lower() == ".json":
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            print(f"cannot read bot output: {exc}", file=sys.stderr)
            return 2
        if isinstance(payload, dict):
            payload = payload.get("poles") or payload.get("cameras") or []
        if not isinstance(payload, list):
            print("bot output must be a JSON array of poles", file=sys.stderr)
            return 2
        accepted, rejected, report = _validate_bot_records(payload, load_table(args.table), load_existing(args.existing))
        write_bot(accepted, rejected, report, args.outdir)
        ok = sum(1 for row in report if row[2] == "OK")
        review = sum(1 for row in report if row[2] == "REVIEW")
        print(
            f"{len(payload)} input rows -> {len(accepted)} kept, {len(rejected)} rejected"
            f" ({ok} ok, {review} need review)"
        )
        print(f"output in {args.outdir}/")
        return 1 if rejected else 0

    rows = load_rows(path)
    if args.full or not is_diff(path):
        report_rows = validate_full(rows)
        default_out = ROOT / "tools" / "ingest" / "reports" / "validate_full_report.csv"
    else:
        report_rows = pair_renames(rows)
        default_out = ROOT / "tools" / "ingest" / "reports" / "validate_diff_report.csv"
    dest = args.out or default_out
    write_report(report_rows, dest)
    print(summarize(report_rows))
    print(dest)
    return 0


if __name__ == "__main__":
    sys.exit(main())
