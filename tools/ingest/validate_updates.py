#!/usr/bin/env python3
"""Check a 7320 update against the 1.3.15 import gate.

Renames are one pole: a removed row and a new row within 15 m, with the
same direct and the same limit, become a single change_type=changed.
Nothing in this script writes cameras.json.

Diff input columns: change_type (removed|new), lat, lng, direct, limit_kph.
Full input is the official 7320 CSV (Chinese header row skipped).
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
# 金門, and 連江 (馬祖) in the database. 26.645304,120.83167 is outside all four.
BOXES = (
    ("main", 21.85, 25.35, 119.95, 122.05),
    ("penghu", 23.45, 23.75, 119.42, 119.75),
    ("kinmen", 24.35, 24.55, 118.15, 118.50),
    ("lienchiang", 25.90, 26.45, 119.90, 120.55),
)

RENAME_M = 15.0
NEAR_M = 30.0
SECTION_TEXT = "section (區間測速): point alert only; check against 172950 rule"
SECTION_RE = re.compile(r"\d+(?:\.\d+)?\s*(?:[kK]|公里)\s*至")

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
    text = raw.strip()
    if "." not in text:
        return 0
    frac = text.split(".", 1)[1]
    frac = frac.split("e", 1)[0].split("E", 1)[0]
    return len(frac)


def parse_limit(raw: str) -> int | None:
    match = re.search(r"\d+", raw.strip())
    return int(match.group()) if match else None


def in_taiwan(lat: float, lng: float) -> bool:
    return any(south <= lat <= north and west <= lng <= east for _, south, north, west, east in BOXES)


def is_section(name: str, direct: str) -> bool:
    if "區間測速" in name or "區間測速" in direct:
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
        return float(raw.strip().replace(",", ""))
    except ValueError:
        return None


def read_csv(path: Path) -> list[dict]:
    text = path.read_text(encoding="utf-8-sig")
    return list(csv.DictReader(io.StringIO(text)))


def load_rows(path: Path) -> list[dict]:
    """Load either a diff CSV or a full 7320 CSV. source_row is 1-based among coordinate rows."""
    raw_rows = read_csv(path)
    loaded: list[dict] = []
    number = 0
    for raw in raw_rows:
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
            }
        )
    return loaded


def blank(row: dict, change_type: str) -> dict:
    return {
        "source_dataset": row["source_dataset"],
        "source_row": row["source_row"],
        "change_type": change_type,
        "reason_codes": [],
        "hud_visible": True,
        "needs_review": False,
        "name": row["name"],
        "lat": row["lat"],
        "lng": row["lng"],
        "direct": row["direct"],
        "limit_kph": row["limit_kph"],
        "old_name": "",
        "paired_row": "",
        "lat_text": row["lat_text"],
        "lng_text": row["lng_text"],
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
    if not in_taiwan(row["lat"], row["lng"]):
        tag(row, "OUT_OF_TAIWAN", hud=False)
    if decimals(row["lat_text"]) <= 3 or decimals(row["lng_text"]) <= 3:
        tag(row, "LOW_PRECISION", review=True)
    if is_section(row["name"], row["direct"]):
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
                same_point = a["lat_text"] == b["lat_text"] and a["lng_text"] == b["lng_text"]
                distance = haversine_m(a["lat"], a["lng"], b["lat"], b["lng"])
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
            code = "EXACT_DUP" if all(index in exact_pair and index not in near_pair for index in members) else "NEAR_DUP_30M"
            if any(index in exact_pair for index in members) and any(index in near_pair for index in members):
                code = "NEAR_DUP_30M"
            visible = [index for index in members if rows[index]["hud_visible"]]
            pool = visible or members

            def rank(index: int) -> tuple:
                limit = rows[index]["limit_kph"]
                return (limit if limit is not None else 10_000, rows[index]["source_row"], index)

            primary = min(pool, key=rank)
            for index in members:
                tag(rows[index], code)
                if index != primary:
                    rows[index]["hud_visible"] = False


def pair_renames(rows: list[dict]) -> list[dict]:
    """Pair removed + new before any other check. One changed row, pole stays."""
    removed = [row for row in rows if row["change_type"] == "removed"]
    fresh = [row for row in rows if row["change_type"] in {"new", "added"}]
    candidates: list[tuple[float, int, int]] = []
    for i, old in enumerate(removed):
        for j, new in enumerate(fresh):
            if old["direct"] != new["direct"] or old["limit_kph"] != new["limit_kph"]:
                continue
            distance = haversine_m(old["lat"], old["lng"], new["lat"], new["lng"])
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
        row["old_name"] = old["name"]
        row["paired_row"] = old["source_row"]
        row["needs_review"] = True
        paired.append(row)

    output = paired
    output.extend(blank(row, "removed") | {"hud_visible": False} for i, row in enumerate(removed) if i not in used_old)
    output.extend(blank(row, "added") for j, row in enumerate(fresh) if j not in used_new)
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
    # The two renames do not change the pole count.
    if any(row["change_type"] == "removed" and row["paired_row"] for row in diff):
        raise SystemExit("removed row still carries a rename pair")

    full = validate_full(load_rows(full_path))
    miaoli = [row for row in full if abs(row["lat"] - 26.645304) < 1e-6]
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
    island = [row for row in full if row["lat"] < 24.0 or row["lng"] < 119.9]
    if any("OUT_OF_TAIWAN" in row["reason_codes"] for row in island):
        raise SystemExit("澎湖 or 金門 was tagged outside Taiwan")
    bridge = [row for row in full if "111.8" in row["name"] or "113.5" in row["name"]]
    visible = [row for row in bridge if row["hud_visible"]]
    if len(bridge) != 2 or len(visible) != 1 or any("EXACT_DUP" not in row["reason_codes"] for row in bridge):
        raise SystemExit("台3 111.8/113.5 did not collapse to one alert")
    joined = json.dumps(diff + full, ensure_ascii=False)
    if "does not alert" in joined:
        raise SystemExit("section text still tells the reader the app is silent")
    print("check ok")
    print("diff", summarize(diff))
    for row in diff:
        print(f"  {row['change_type']:8} {row['source_row']:>5} {row['name']}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate a 7320 update against the 1.3.15 gate.")
    parser.add_argument("csv", nargs="?", help="diff CSV or full 7320 CSV")
    parser.add_argument("--full", action="store_true", help="treat the CSV as the full 7320 file")
    parser.add_argument("--check", action="store_true", help="run the 24 Oct acceptance checks")
    parser.add_argument("--out", type=Path, help="report CSV path")
    args = parser.parse_args(argv)
    if args.check:
        run_check()
        return 0
    if not args.csv:
        parser.error("give a CSV path, or --check")
    path = Path(args.csv)
    rows = load_rows(path)
    if args.full or not is_diff(path):
        report = validate_full(rows)
        default_out = ROOT / "tools" / "ingest" / "reports" / "validate_full_report.csv"
    else:
        report = pair_renames(rows)
        default_out = ROOT / "tools" / "ingest" / "reports" / "validate_diff_report.csv"
    dest = args.out or default_out
    write_report(report, dest)
    print(summarize(report))
    print(dest)
    return 0


if __name__ == "__main__":
    sys.exit(main())
