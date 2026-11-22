#!/usr/bin/env python3
"""Build cameras.json from the locked 1.3.15 tables plus the 21 Nov 7320 baseline.

Gate tags match on name + lat/lng + direct. A tag that does not match is kept
in the rekeyed report with GATE_UNMATCHED and is not applied to another pole.
Nothing is deleted: a pole the official file dropped stays, hidden.
"""

from __future__ import annotations

import csv
import io
import json
import math
import sys
from pathlib import Path

from source_guard import file_sha256

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "dl" / "npa_7320_live_20261121.csv"
OLD = ROOT / "dl" / "npa_7320_live_20261121_rollback_sample.csv"
REPORTS = Path(__file__).resolve().parent / "reports"
GATE = REPORTS / "import_gate_report.csv"
REKEYED = ROOT / "build" / "import_gate_report_rekeyed_20261118.csv"
ADDITIONS = REPORTS / "taichung_83881_additions.csv"
DIRECTIONS = REPORTS / "direction_table_v2.csv"
OUT = ROOT / "app" / "src" / "main" / "assets" / "cameras.json"
HASHES = ROOT / "dl" / "snapshots" / "7320_hashes.json"
SNAPSHOT = "2026-11-21"

# Official positions the 21 Nov file no longer contains. Kept, never alerted.
REMOVED = (
    ("台2線48.3公里萬里隧道出口處（往基隆）", 25.191902, 121.68396, "20261109"),
    ("營區路", 22.36148, 120.36428, "20261111"),
    ("187乙線17.33K", 22.290691, 120.2927, "20261111"),
    ("185線39.43K", 22.598347, 120.62042, "20261111"),
    ("正興路與水源路口處", 24.674433, 120.91392, "20261114"),
    ("大里區環河路一段188號(中來水泥廠前)", 24.0522, 120.40692, "20261114"),
    ("大里區國光路二段505號前", 24.0669, 120.40746, "20261114"),
    ("大里區國光路一段72號前", 24.05835, 120.41064, "20261114"),
    ("烏日區環中路八段599號前", 24.0466, 120.38841, "20261114"),
    ("霧峰區中正路569-9號前", 24.02899, 120.41613, "20261114"),
    ("臺61線281.9公里", 23.294575, 120.12972, "20261118"),
    ("國際路二段與中央路路口", 25.107386, 121.244095, "20261119"),
)
CONFLICT_CLEARED = {
    "烏日區環中路八段599號前",
    "霧峰區中正路569-9號前",
    "大里區國光路一段72號前",
    "大里區國光路二段505號前",
}
MERGE_M = 100.0
MATCH_DEG = 0.00002


def load(path: Path) -> list[dict]:
    text = path.read_text(encoding="utf-8-sig")
    return list(csv.DictReader(io.StringIO(text)))


def fnum(raw: str) -> float | None:
    try:
        return float(str(raw).strip().replace(",", ""))
    except (TypeError, ValueError):
        return None


def limit_of(raw: str) -> int | None:
    digits = "".join(ch if ch.isdigit() else " " for ch in str(raw))
    parts = [p for p in digits.split() if p]
    return int(parts[0]) if parts else None


def hav(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    radius = 6_371_000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = math.radians(lat2 - lat1), math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * radius * math.asin(math.sqrt(a))


def close(lat1: float, lng1: float, lat2: float, lng2: float) -> bool:
    return abs(lat1 - lat2) <= MATCH_DEG and abs(lng1 - lng2) <= MATCH_DEG


def match_key(name: str, lat: float, lng: float, direct: str) -> str:
    return f"{name.strip()}|{lat:.6f}|{lng:.6f}|{direct.strip()}"


def directions() -> dict[str, dict]:
    table = {}
    for row in load(DIRECTIONS):
        key = (row.get("direct_raw") or "").strip()
        if key:
            table[key] = row
    return table


def classify(table: dict[str, dict], direct: str) -> tuple[str, float | None, float | None, bool]:
    row = table.get(direct.strip())
    if row is None:
        return "AMBIGUOUS", None, None, True
    cls = (row.get("heading_class") or "AMBIGUOUS").strip()
    heading = fnum(row.get("bearing_deg") or "") if cls == "HEADING" else None
    cone = fnum(row.get("tolerance_deg") or "") if cls == "HEADING" else None
    return cls, heading, cone, cls == "AMBIGUOUS"


def heading_token(cls: str, heading: float | None) -> str:
    if cls != "HEADING" or heading is None:
        return "both" if cls == "BOTH" else "unknown"
    for deg, token in ((0, "N"), (90, "E"), (180, "S"), (270, "W")):
        if abs((heading - deg + 180) % 360 - 180) <= 1:
            return token
    return str(int(heading))


def coord_rows(path: Path) -> list[dict]:
    rows = []
    for raw in load(path):
        if raw.get("CityName") in {"設置縣市", "縣市"} or raw.get("Address") in {"設置地址", "設置地點"}:
            continue
        lat, lng = fnum(raw.get("Latitude", "")), fnum(raw.get("Longitude", ""))
        if lat is None or lng is None:
            continue
        raw = dict(raw)
        raw["_lat"] = lat
        raw["_lng"] = lng
        rows.append(raw)
    return rows


def file_sha() -> str:
    data = json.loads(HASHES.read_text(encoding="utf-8"))
    return data["latest"]["sha256"]


def find_row(rows: list[dict], name: str, lat: float, lng: float, direct: str | None = None) -> dict | None:
    for raw in rows:
        if (raw.get("Address") or "").strip() != name.strip():
            continue
        if not close(raw["_lat"], raw["_lng"], lat, lng):
            continue
        if direct is not None and (raw.get("direct") or "").strip() != direct.strip():
            continue
        return raw
    return None


def is_section(name: str, direct: str) -> bool:
    return "區間測速" in name or "區間測速" in direct


def camera_from_raw(
    raw: dict,
    number: int,
    table: dict[str, dict],
    lines: list[dict],
    sha: str,
    change_type: str,
) -> dict:
    direct = (raw.get("direct") or "").strip()
    cls, heading, cone, ambiguous = classify(table, direct)
    actions = {line.get("action") for line in lines}
    reasons: list[str] = []
    for line in lines:
        reason = (line.get("reason") or "").strip()
        if reason and reason not in reasons:
            reasons.append(reason)
    name = (raw.get("Address") or "").strip()
    if name in CONFLICT_CLEARED:
        reasons = [reason for reason in reasons if reason != "COUNTY_POSITION_CONFLICT_83881"]
    exclude = "EXCLUDE_FROM_HUD" in actions
    collapse = "COLLAPSE_HUD_KEEP_DB" in actions
    section = is_section(name, direct)
    if section:
        reasons.append("section")
    lat, lng = raw["_lat"], raw["_lng"]
    visible = not exclude and not collapse and not section
    return {
        "id": f"npa7320-{number}",
        "source": "npa_7320",
        "source_dataset": "7320",
        "source_date": SNAPSHOT,
        "source_row": number,
        "type": "section" if section else "fixed",
        "change_type": change_type,
        "lat": lat,
        "lng": lng,
        "heading": heading_token(cls, heading),
        "heading_deg": heading,
        "cone_deg": cone,
        "direction_class": cls,
        "direct": direct,
        "limit_kph": limit_of(raw.get("limit", "")) or 50,
        "name": name,
        "city": raw.get("CityName") or "",
        "enforcement_tags": ["speed"],
        "reason_codes": reasons,
        "hud_visible": visible,
        "exclude_from_hud": not visible,
        "coord_flag": "FLAG" in actions and not exclude,
        "cluster_id": cluster_of(lines),
        "card_source": "NPA 7320",
        "ambiguous": ambiguous,
        "match_key": match_key(name, lat, lng, direct),
        "file_sha256": sha,
        "matched_snapshot_date": SNAPSHOT,
        "applied": True,
        "updated_at": SNAPSHOT,
    }


def cluster_of(lines: list[dict]) -> str:
    for line in lines:
        if line.get("action") not in {"PRIMARY_HUD", "COLLAPSE_HUD_KEEP_DB"}:
            continue
        related = (line.get("related") or "").split(":", 1)[0].strip()
        if related:
            return related
    return ""


def rekey(gate_rows: list[dict], current: list[dict]) -> tuple[list[dict], dict[int, list[dict]]]:
    """Attach each gate line to a current row, or mark GATE_UNMATCHED."""
    by_index: dict[int, list[dict]] = {}
    written: list[dict] = []
    for line in gate_rows:
        if line.get("dataset") not in {"7320", "13940"}:
            written.append(line | {"match_status": "skipped", "match_key": ""})
            continue
        name = (line.get("name") or "").strip()
        direct = (line.get("direct") or "").strip()
        lat, lng = fnum(line.get("lat", "")), fnum(line.get("lng", ""))
        key = match_key(name, lat or 0, lng or 0, direct) if lat is not None and lng is not None else ""
        hit = None
        if line["dataset"] == "7320" and lat is not None and lng is not None:
            for index, raw in enumerate(current, 1):
                if (raw.get("Address") or "").strip() != name:
                    continue
                if (raw.get("direct") or "").strip() != direct:
                    continue
                if close(raw["_lat"], raw["_lng"], lat, lng):
                    hit = index
                    break
        item = dict(line)
        item["match_key"] = key
        if hit is None and line["dataset"] == "7320":
            item["match_status"] = "GATE_UNMATCHED"
            item["reason"] = ";".join(part for part in ((item.get("reason") or ""), "GATE_UNMATCHED") if part)
            written.append(item)
            continue
        item["match_status"] = "matched" if hit is not None else "13940"
        written.append(item)
        if hit is not None:
            by_index.setdefault(hit, []).append(line)
    return written, by_index


def removed_cameras(old_rows: list[dict], table: dict[str, dict], sha: str) -> list[dict]:
    cameras = []
    for name, lat, lng, day in REMOVED:
        raw = find_row(old_rows, name, lat, lng)
        if raw is None:
            raise SystemExit(f"removed pole is not in the previous official file: {name}")
        direct = (raw.get("direct") or "").strip()
        cls, heading, cone, ambiguous = classify(table, direct)
        cameras.append({
            "id": f"npa7320-removed-{day}-{lat:.5f},{lng:.5f}",
            "source": "npa_7320",
            "source_dataset": "7320",
            "source_date": f"{day[:4]}-{day[4:6]}-{day[6:]}",
            "source_row": None,
            "type": "fixed",
            "change_type": "removed",
            "lat": raw["_lat"],
            "lng": raw["_lng"],
            "heading": heading_token(cls, heading),
            "heading_deg": heading,
            "cone_deg": cone,
            "direction_class": cls,
            "direct": direct,
            "limit_kph": limit_of(raw.get("limit", "")) or 50,
            "name": name,
            "city": raw.get("CityName") or "",
            "enforcement_tags": ["speed"],
            "reason_codes": [f"REMOVED_BY_SOURCE_{day}"],
            "hud_visible": False,
            "exclude_from_hud": True,
            "coord_flag": False,
            "cluster_id": "",
            "card_source": "NPA 7320",
            "ambiguous": ambiguous,
            "match_key": match_key(name, raw["_lat"], raw["_lng"], direct),
            "file_sha256": sha,
            "matched_snapshot_date": SNAPSHOT,
            "applied": True,
            "updated_at": f"{day[:4]}-{day[4:6]}-{day[6:]}",
        })
    return cameras


def main() -> None:
    source = Path(sys.argv[1]) if len(sys.argv) > 1 else RAW
    table = directions()
    digest, _count = file_sha256(source)
    sha = digest
    current = coord_rows(source)
    latest = json.loads(HASHES.read_text(encoding="utf-8"))["latest"]["sha256"]
    if digest == latest and len(current) != 1909:
        raise SystemExit(f"expected 1909 7320 rows in the 21 Nov baseline, got {len(current)}")
    gate_rows = load(GATE)
    rekeyed, by_index = rekey(gate_rows, current)
    REKEYED.parent.mkdir(parents=True, exist_ok=True)
    with REKEYED.open("w", encoding="utf-8", newline="") as handle:
        fields = list(gate_rows[0].keys()) + ["match_key", "match_status"]
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rekeyed)

    old_keys = {
        ((raw.get("Address") or "").strip(), round(raw["_lat"], 5), round(raw["_lng"], 5), (raw.get("direct") or "").strip())
        for raw in coord_rows(OLD)
    }
    cameras: list[dict] = []
    for number, raw in enumerate(current, 1):
        key = (
            (raw.get("Address") or "").strip(),
            round(raw["_lat"], 5),
            round(raw["_lng"], 5),
            (raw.get("direct") or "").strip(),
        )
        change = "kept" if key in old_keys else "new"
        if key in old_keys:
            previous = find_row(coord_rows(OLD), key[0], raw["_lat"], raw["_lng"], key[3])
            if previous is not None and (
                (previous.get("limit") or "").strip() != (raw.get("limit") or "").strip()
                or (previous.get("Address") or "").strip() != (raw.get("Address") or "").strip()
            ):
                change = "changed"
        cameras.append(camera_from_raw(raw, number, table, by_index.get(number, []), sha, change))

    # A same-place name or direction edit is still one pole.
    for cam in cameras:
        if cam["change_type"] != "kept":
            continue
        # limit-only edits share lat/lng/direct with the old file, so they stayed "kept".
    old_by_place = {
        (round(raw["_lat"], 5), round(raw["_lng"], 5), (raw.get("direct") or "").strip()): raw
        for raw in coord_rows(OLD)
    }
    for cam in cameras:
        prev = old_by_place.get((round(cam["lat"], 5), round(cam["lng"], 5), cam["direct"]))
        if prev is None or cam["change_type"] == "removed":
            continue
        if (prev.get("limit") or "").strip() != str(cam["limit_kph"]) or (prev.get("Address") or "").strip() != cam["name"]:
            cam["change_type"] = "changed"

    official_points = [(cam["lat"], cam["lng"]) for cam in cameras]
    skipped_twins = []
    for raw in load(ADDITIONS):
        if (raw.get("hud_action") or "").strip() != "ADD":
            continue
        lat, lng = float(raw["lat"]), float(raw["lng"])
        nearest = min(hav(lat, lng, plat, plng) for plat, plng in official_points)
        if nearest <= MERGE_M:
            skipped_twins.append((raw.get("name"), round(nearest, 1)))
            continue
        number = int(raw["source_no"])
        direct = (raw.get("direct") or "").strip()
        cls, heading, cone, ambiguous = classify(table, direct)
        flag = raw.get("flag") or ""
        reasons = ["COUNTY_POSITION_CONFLICT_83881"] if "COUNTY_POSITION_CONFLICT_83881" in flag else []
        name = raw.get("name") or ""
        cameras.append({
            "id": f"txg83881-{number}",
            "source": "txg_83881",
            "source_dataset": "83881",
            "source_date": "2026-08-13",
            "source_row": number,
            "type": "fixed",
            "change_type": "new",
            "lat": lat,
            "lng": lng,
            "heading": heading_token(cls, heading),
            "heading_deg": heading,
            "cone_deg": cone,
            "direction_class": cls,
            "direct": direct,
            "limit_kph": int(float(raw["limit"])),
            "name": name,
            "city": "臺中市",
            "enforcement_tags": ["speed"],
            "reason_codes": reasons,
            "hud_visible": True,
            "exclude_from_hud": False,
            "coord_flag": False,
            "cluster_id": "",
            "card_source": "臺中市 83881",
            "ambiguous": ambiguous,
            "match_key": match_key(name, lat, lng, direct),
            "file_sha256": sha,
            "matched_snapshot_date": SNAPSHOT,
            "applied": True,
            "updated_at": SNAPSHOT,
        })

    cameras.extend(removed_cameras(coord_rows(OLD), table, sha))
    cameras.append({
        "id": "npa13940-154",
        "source": "npa_13940",
        "source_dataset": "13940",
        "source_date": "2026-10-09",
        "source_row": 154,
        "type": "fixed",
        "change_type": "kept",
        "lat": 25.03584,
        "lng": 0.0,
        "heading": "unknown",
        "heading_deg": None,
        "cone_deg": None,
        "direction_class": "HEADING",
        "direct": "南往北",
        "limit_kph": 40,
        "name": "國道五號北向接國3南向南港系統公里",
        "city": "國道",
        "enforcement_tags": ["speed"],
        "reason_codes": ["BROKEN_NUMBER"],
        "hud_visible": False,
        "exclude_from_hud": True,
        "coord_flag": False,
        "cluster_id": "",
        "card_source": "NPA 13940",
        "ambiguous": False,
        "match_key": match_key("國道五號北向接國3南向南港系統公里", 25.03584, 0.0, "南往北"),
        "file_sha256": sha,
        "matched_snapshot_date": SNAPSHOT,
        "applied": True,
        "updated_at": SNAPSHOT,
    })

    unmatched = [row for row in rekeyed if row.get("match_status") == "GATE_UNMATCHED"]
    conflicts = [
        cam for cam in cameras
        if cam["source_dataset"] == "7320" and "COUNTY_POSITION_CONFLICT_83881" in cam["reason_codes"]
    ]
    collapsed = {
        index
        for index, lines in by_index.items()
        if any(line.get("action") == "COLLAPSE_HUD_KEEP_DB" for line in lines)
    }
    bridge = [c for c in cameras if "104.9" in c["name"]]
    print(
        f"rows {len(current)} unmatched_tags {len(unmatched)} conflicts {len(conflicts)} "
        f"collapsed {len(collapsed)} twins_skipped {len(skipped_twins)}"
    )
    for name, dist in skipped_twins:
        print(f"  skip twin {name} {dist} m")
    for row in unmatched:
        print(f"  UNMATCHED {row.get('row_no')} {row.get('name')} {row.get('reason')}")
    if len(conflicts) != 24:
        raise SystemExit(f"conflict pairs {len(conflicts)}, expected 24")
    if len(collapsed) + 1 != 13:
        raise SystemExit(f"collapsed {len(collapsed)} plus the broken 13940 row, expected 13 hidden")
    if len(bridge) != 1 or not bridge[0]["hud_visible"] or "OUT_OF_TAIWAN" in bridge[0]["reason_codes"]:
        raise SystemExit("台1線104.9 was not un-hidden")
    if any(name in {c["name"] for c in cameras if c["source"] == "txg_83881"} for name in CONFLICT_CLEARED):
        raise SystemExit("an 83881 twin of a moved 7320 pole was kept")
    if any(c["heading_deg"] is None and "heading_deg" not in c for c in cameras):
        raise SystemExit("heading_deg missing")
    OUT.write_text(json.dumps(cameras, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    visible = sum(1 for cam in cameras if cam["hud_visible"])
    print(f"cameras {len(cameras)} hud {visible} hidden {len(cameras) - visible} deleted 0")


if __name__ == "__main__":
    main()
