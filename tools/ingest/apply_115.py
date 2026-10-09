#!/usr/bin/env python3
"""Build cameras.json from the locked 1.3.15 tables. Never deletes a row."""

from __future__ import annotations

import csv
import io
import json
from collections import defaultdict
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RAW = Path(__file__).resolve().parent / "raw" / "npa_7320.csv"
REPORTS = Path(__file__).resolve().parent / "reports"
GATE = REPORTS / "import_gate_report.csv"
ADDITIONS = REPORTS / "taichung_83881_additions.csv"
DIRECTIONS = REPORTS / "direction_table_v2.csv"
OUT = ROOT / "app" / "src" / "main" / "assets" / "cameras.json"
ASSET_DIR = OUT.parent
TODAY = date.today().isoformat()


def load(path: Path) -> list[dict]:
    text = path.read_text(encoding="utf-8-sig")
    return list(csv.DictReader(io.StringIO(text)))


def fnum(raw: str) -> float | None:
    try:
        return float(str(raw).strip().replace(",", ""))
    except ValueError:
        return None


def limit_of(raw: str) -> int | None:
    digits = "".join(ch if ch.isdigit() else " " for ch in str(raw))
    parts = [p for p in digits.split() if p]
    return int(parts[0]) if parts else None


def directions() -> dict[str, dict]:
    table = {}
    for row in load(DIRECTIONS):
        key = (row.get("direct_raw") or "").strip()
        if not key:
            continue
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


def gate_index() -> dict[tuple[str, int], list[dict]]:
    grouped: dict[tuple[str, int], list[dict]] = defaultdict(list)
    for row in load(GATE):
        if row.get("dataset") not in {"7320", "13940"}:
            continue
        try:
            number = int(row["row_no"])
        except ValueError:
            continue
        grouped[(row["dataset"], number)].append(row)
    return grouped


def cluster_of(lines: list[dict]) -> str:
    for line in lines:
        if line.get("action") not in {"PRIMARY_HUD", "COLLAPSE_HUD_KEEP_DB"}:
            continue
        related = (line.get("related") or "").split(":", 1)[0].strip()
        if related:
            return related
    return ""


def main() -> None:
    table = directions()
    gate = gate_index()
    raw_rows = load(RAW)
    numbered = []
    n = 0
    for raw in raw_rows:
        lat = fnum(raw.get("Latitude", ""))
        lng = fnum(raw.get("Longitude", ""))
        if lat is None or lng is None:
            continue
        n += 1
        numbered.append((n, raw, lat, lng))
    if n != 1894:
        raise SystemExit(f"expected 1894 7320 rows, got {n}")

    cameras: list[dict] = []
    for number, raw, lat, lng in numbered:
        lines = gate.get(("7320", number), [])
        actions = {line.get("action") for line in lines}
        reasons = []
        for line in lines:
            reason = line.get("reason") or ""
            if reason and reason not in reasons:
                reasons.append(reason)
        exclude = "EXCLUDE_FROM_HUD" in actions
        collapse = "COLLAPSE_HUD_KEEP_DB" in actions
        flagged = "FLAG" in actions
        direct = raw.get("direct") or ""
        cls, heading, cone, ambiguous = classify(table, direct)
        cameras.append({
            "id": f"npa7320-{number}",
            "source": "npa_7320",
            "source_dataset": "7320",
            "source_row": number,
            "type": "fixed",
            "lat": lat,
            "lng": lng,
            "heading": heading_token(cls, heading),
            "heading_deg": heading,
            "cone_deg": cone,
            "direction_class": cls,
            "direct": direct.strip(),
            "limit_kph": limit_of(raw.get("limit", "")) or 50,
            "name": raw.get("Address") or "",
            "city": raw.get("CityName") or "",
            "enforcement_tags": ["speed"],
            "reason_codes": reasons,
            "hud_visible": not exclude and not collapse,
            "exclude_from_hud": exclude,
            "coord_flag": flagged,
            "cluster_id": cluster_of(lines),
            "card_source": "NPA 7320",
            "ambiguous": ambiguous,
            "updated_at": TODAY,
        })

    for raw in load(ADDITIONS):
        if (raw.get("hud_action") or "").strip() != "ADD":
            continue
        number = int(raw["source_no"])
        direct = raw.get("direct") or ""
        cls, heading, cone, ambiguous = classify(table, direct)
        flag = raw.get("flag") or ""
        reasons = ["COUNTY_POSITION_CONFLICT_83881"] if "COUNTY_POSITION_CONFLICT_83881" in flag else []
        cameras.append({
            "id": f"txg83881-{number}",
            "source": "txg_83881",
            "source_dataset": "83881",
            "source_row": number,
            "type": "fixed",
            "lat": float(raw["lat"]),
            "lng": float(raw["lng"]),
            "heading": heading_token(cls, heading),
            "heading_deg": heading,
            "cone_deg": cone,
            "direction_class": cls,
            "direct": direct.strip(),
            "limit_kph": int(float(raw["limit"])),
            "name": raw.get("name") or "",
            "city": "臺中市",
            "enforcement_tags": ["speed"],
            "reason_codes": reasons,
            "hud_visible": True,
            "exclude_from_hud": False,
            "coord_flag": False,
            "cluster_id": "",
            "card_source": "臺中市 83881",
            "ambiguous": ambiguous,
            "updated_at": TODAY,
        })

    broken = gate.get(("13940", 154), [])
    if broken:
        cameras.append({
            "id": "npa13940-154",
            "source": "npa_13940",
            "source_dataset": "13940",
            "source_row": 154,
            "type": "fixed",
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
            "updated_at": TODAY,
        })

    visible = sum(1 for cam in cameras if cam["hud_visible"])
    hidden = sum(1 for cam in cameras if not cam["hud_visible"])
    if visible != 1924 or hidden != 14 or len(cameras) != 1938:
        raise SystemExit(f"count mismatch visible={visible} hidden={hidden} total={len(cameras)}")
    OUT.write_text(json.dumps(cameras, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"cameras {len(cameras)} hud {visible} hidden {hidden} deleted 0")


if __name__ == "__main__":
    main()
