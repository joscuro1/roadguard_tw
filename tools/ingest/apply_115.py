#!/usr/bin/env python3
"""1.3.15 data fix. Tags rows, never deletes them. HUD stays one strip.

Reads tools/ingest/raw/npa_7320.csv, npa_13940.csv, taichung_83881.csv.
Writes:
  build/import_gate_report.csv
  build/taichung_83881_additions.csv
  build/direction_table_v2.csv
  app/src/main/assets/cameras.json
"""

from __future__ import annotations

import csv
import io
import json
import math
from collections import defaultdict
from datetime import date
from pathlib import Path

INGEST = Path(__file__).resolve().parent
ROOT = INGEST.parents[1]
RAW = INGEST / "raw"
BUILD = ROOT / "build"
OUT = ROOT / "app" / "src" / "main" / "assets" / "cameras.json"
TODAY = date.today().isoformat()
TW_LAT = (21.8, 25.4)
TW_LNG = (118.0, 122.1)

DIRECTION_TABLE = """pattern,match,class,heading_deg,cone_deg
西南向東北,contains,HEADING,45,45
東北向西南,contains,HEADING,225,45
西北向東南,contains,HEADING,135,45
東南向西北,contains,HEADING,315,45
北向南,contains,HEADING,180,60
南向北,contains,HEADING,0,60
西向東,contains,HEADING,90,60
東向西,contains,HEADING,270,60
北往南,contains,HEADING,180,60
南往北,contains,HEADING,0,60
西往東,contains,HEADING,90,60
東往西,contains,HEADING,270,60
往南方向,contains,HEADING,180,60
往北方向,contains,HEADING,0,60
往東方向,contains,HEADING,90,60
往西方向,contains,HEADING,270,60
南下方向,contains,HEADING,180,60
北上方向,contains,HEADING,0,60
南下車道,contains,HEADING,180,60
北上車道,contains,HEADING,0,60
南北,contains,BOTH,,
東西,contains,BOTH,,
雙向,contains,BOTH,,
南向60北向,contains,AMBIGUOUS,,
北向60南向,contains,AMBIGUOUS,,
南向,contains,AMBIGUOUS,,
北向,contains,AMBIGUOUS,,
南下,contains,AMBIGUOUS,,
北上,contains,AMBIGUOUS,,
往,contains,AMBIGUOUS,,
多向,contains,AMBIGUOUS,,
區間,contains,AMBIGUOUS,,
N,exact,HEADING,0,60
S,exact,HEADING,180,60
E,exact,HEADING,90,60
W,exact,HEADING,270,60
both,exact,BOTH,,
unknown,exact,BOTH,,
"""


def load_csv(path: Path) -> list[dict]:
    raw = path.read_bytes()
    text = None
    for enc in ("utf-8-sig", "utf-8", "big5", "cp950"):
        try:
            text = raw.decode(enc)
            break
        except UnicodeDecodeError:
            continue
    if text is None:
        text = raw.decode("utf-8", errors="replace")
    rows = list(csv.DictReader(io.StringIO(text.lstrip("\ufeff"))))
    return [{(k or "").strip().lstrip("\ufeff"): (v or "").strip() for k, v in row.items()} for row in rows]


def fnum(raw: str) -> float | None:
    try:
        return float(str(raw).replace(",", "").strip())
    except ValueError:
        return None


def hav(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    radius = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = math.radians(lat2 - lat1), math.radians(lng2 - lng1)
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * radius * math.atan2(math.sqrt(h), math.sqrt(1 - h))


def decimals(raw: str) -> int:
    text = str(raw).strip()
    if "." not in text:
        return 0
    return len(text.split(".", 1)[1])


def parse_limit(raw: str) -> int | None:
    digits = "".join(ch if ch.isdigit() else " " for ch in str(raw))
    parts = [p for p in digits.split() if p]
    return int(parts[0]) if parts else None


def rules() -> list[dict]:
    return list(csv.DictReader(io.StringIO(DIRECTION_TABLE.strip())))


def classify(direct: str) -> tuple[str, float | None, float | None]:
    text = (direct or "").strip()
    if not text or text.lower() == "unknown":
        return "BOTH", None, None
    if "區間" in text:
        return "AMBIGUOUS", None, None
    if "南向" in text and "北向" in text and any(ch.isdigit() for ch in text):
        return "AMBIGUOUS", None, None
    for rule in rules():
        pattern = rule["pattern"]
        if rule["match"] == "exact":
            if text != pattern:
                continue
        elif pattern not in text:
            continue
        heading = float(rule["heading_deg"]) if rule["heading_deg"] else None
        cone = float(rule["cone_deg"]) if rule["cone_deg"] else None
        return rule["class"], heading, cone
    return "BOTH", None, None


def heading_token(cls: str, heading: float | None) -> str:
    if cls != "HEADING" or heading is None:
        return "both" if cls == "BOTH" else "unknown"
    targets = ((0, "N"), (90, "E"), (180, "S"), (270, "W"))
    for deg, token in targets:
        delta = abs((heading - deg + 180) % 360 - 180)
        if delta <= 1:
            return token
    return str(int(heading))


def tags(text: str) -> list[str]:
    out = []
    if "超速" in text:
        out.append("speed")
    if "闖紅燈" in text or "紅燈" in text:
        out.append("redlight")
    if "行人" in text:
        out.append("pedestrian")
    if "標線" in text or "標誌" in text:
        out.append("lane")
    if not out:
        out.append("speed")
    return out


def in_taiwan(lat: float, lng: float) -> bool:
    return TW_LAT[0] <= lat <= TW_LAT[1] and TW_LNG[0] <= lng <= TW_LNG[1]


def write_csv(path: Path, rows: list[dict], fields: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)


def main() -> None:
    rows_7320 = load_csv(RAW / "npa_7320.csv")
    rows_13940 = load_csv(RAW / "npa_13940.csv") if (RAW / "npa_13940.csv").exists() else []
    taichung_path = RAW / "taichung_83881.csv"
    rows_tc = load_csv(taichung_path)

    numbered: list[dict] = []
    report: list[dict] = []
    n = 0
    for raw in rows_7320:
        lat = fnum(raw.get("Latitude", ""))
        lng = fnum(raw.get("Longitude", ""))
        if lat is None or lng is None:
            report.append({
                "dataset": "7320",
                "source_row": "",
                "name": raw.get("Address", ""),
                "reason_codes": "BROKEN_NUMBER",
                "hud_visible": "false",
            })
            continue
        n += 1
        reasons: list[str] = []
        visible = True
        if not in_taiwan(lat, lng):
            reasons.append("OUT_OF_TAIWAN")
            visible = False
        if decimals(raw.get("Latitude", "")) <= 3 or decimals(raw.get("Longitude", "")) <= 3:
            reasons.append("LOW_PRECISION")
        item = {
            "dataset": "7320",
            "source_row": n,
            "name": raw.get("Address", ""),
            "city": raw.get("CityName", ""),
            "direct": raw.get("direct", ""),
            "limit": parse_limit(raw.get("limit", "")),
            "lat": lat,
            "lng": lng,
            "reasons": reasons,
            "hud_visible": visible,
        }
        numbered.append(item)

    # Same-direction points within 30 m, or the exact same coordinate: one HUD row.
    cell = 0.0006
    grid: dict[tuple[int, int], list[int]] = defaultdict(list)
    for i, item in enumerate(numbered):
        if not item["hud_visible"]:
            continue
        grid[(int(item["lat"] / cell), int(item["lng"] / cell))].append(i)

    parent = list(range(len(numbered)))

    def find(i: int) -> int:
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    def union(a: int, b: int) -> None:
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[rb] = ra

    for i, item in enumerate(numbered):
        if not item["hud_visible"]:
            continue
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                for j in grid[(int(item["lat"] / cell) + dy, int(item["lng"] / cell) + dx)]:
                    if j <= i or not numbered[j]["hud_visible"]:
                        continue
                    other = numbered[j]
                    dist = hav(item["lat"], item["lng"], other["lat"], other["lng"])
                    same_dir = (item["direct"] or "") == (other["direct"] or "")
                    exact = abs(item["lat"] - other["lat"]) < 1e-7 and abs(item["lng"] - other["lng"]) < 1e-7
                    if same_dir and (dist <= 30 or exact):
                        union(i, j)

    groups: dict[int, list[int]] = defaultdict(list)
    for i, item in enumerate(numbered):
        if item["hud_visible"]:
            groups[find(i)].append(i)
    for members in groups.values():
        if len(members) < 2:
            continue
        def rank(i: int) -> tuple:
            limit = numbered[i]["limit"]
            return (limit if limit is not None else 10_000, numbered[i]["source_row"])
        winner = min(members, key=rank)
        exact = len({(round(numbered[i]["lat"], 5), round(numbered[i]["lng"], 5)) for i in members}) == 1
        code = "EXACT_DUP" if exact else "NEAR_DUP_30M"
        for i in members:
            if code not in numbered[i]["reasons"]:
                numbered[i]["reasons"].append(code)
            if i != winner:
                numbered[i]["hud_visible"] = False

    cameras: list[dict] = []
    for item in numbered:
        cls, heading, cone = classify(item["direct"])
        cameras.append({
            "id": f"npa7320-{item['source_row']}",
            "source": "npa_7320",
            "source_dataset": "7320",
            "source_row": item["source_row"],
            "type": "fixed",
            "lat": item["lat"],
            "lng": item["lng"],
            "heading": heading_token(cls, heading),
            "heading_deg": heading,
            "cone_deg": cone,
            "direction_class": cls,
            "direct": item["direct"],
            "limit_kph": item["limit"] if item["limit"] is not None else 50,
            "name": item["name"],
            "city": item["city"],
            "enforcement_tags": ["speed"],
            "reason_codes": item["reasons"],
            "hud_visible": item["hud_visible"],
            "card_source": "NPA 7320",
            "updated_at": TODAY,
        })
        report.append({
            "dataset": "7320",
            "source_row": item["source_row"],
            "name": item["name"],
            "reason_codes": "|".join(item["reasons"]),
            "hud_visible": "true" if item["hud_visible"] else "false",
        })

    # 13940 stays in the DB and off the HUD.
    for index, raw in enumerate(rows_13940, start=1):
        lat = fnum(raw.get("座標緯度", ""))
        lng = fnum(raw.get("座標經度", ""))
        reasons = ["REPORT_ONLY"]
        if lat is None or lng is None or not in_taiwan(lat, lng):
            reasons.append("BROKEN_NUMBER")
            lat = lat or 0
            lng = lng or 0
        direct = raw.get("拍攝方向", "")
        cls, heading, cone = classify(direct)
        cameras.append({
            "id": f"npa13940-{index}",
            "source": "npa_13940",
            "source_dataset": "13940",
            "source_row": index,
            "type": "fixed",
            "lat": lat,
            "lng": lng,
            "heading": heading_token(cls, heading),
            "heading_deg": heading,
            "cone_deg": cone,
            "direction_class": cls,
            "direct": direct,
            "limit_kph": parse_limit(raw.get("速限", "")) or 0,
            "name": raw.get("設置地點", "") or raw.get("設置區域描述", ""),
            "city": raw.get("縣市", ""),
            "enforcement_tags": tags(raw.get("取締項目", "")),
            "reason_codes": reasons,
            "hud_visible": False,
            "card_source": "NPA 13940",
            "updated_at": TODAY,
        })
        if "BROKEN_NUMBER" in reasons:
            report.append({
                "dataset": "13940",
                "source_row": index,
                "name": raw.get("設置地點", ""),
                "reason_codes": "BROKEN_NUMBER",
                "hud_visible": "false",
            })

    visible_7320 = [c for c in cameras if c["source"] == "npa_7320" and c["hud_visible"]]
    cell2 = 0.002
    g2: dict[tuple[int, int], list[dict]] = defaultdict(list)
    by_name: dict[str, list[dict]] = defaultdict(list)
    for cam in visible_7320:
        g2[(int(cam["lat"] / cell2), int(cam["lng"] / cell2))].append(cam)
        by_name[cam["name"]].append(cam)

    def nearest(lat: float, lng: float) -> float:
        best = 1e12
        for dy in range(-3, 4):
            for dx in range(-3, 4):
                for cam in g2[(int(lat / cell2) + dy, int(lng / cell2) + dx)]:
                    best = min(best, hav(lat, lng, cam["lat"], cam["lng"]))
        return best

    additions: list[dict] = []
    for raw in rows_tc:
        if "超速" not in raw.get("取締項目", ""):
            continue
        lat = fnum(raw.get("座標緯度", ""))
        lng = fnum(raw.get("座標經度", ""))
        if lat is None or lng is None:
            continue
        dist = nearest(lat, lng)
        action = "SKIP_100M" if dist <= 100 else "ADD"
        name = raw.get("設置地點", "")
        conflict = action == "ADD" and name in by_name
        reasons = ["COUNTY_POSITION_CONFLICT_83881"] if conflict else []
        direct = raw.get("拍攝方向", "")
        cls, heading, cone = classify(direct)
        row = {
            "dataset": "83881",
            "source_row": raw.get("設備編號", ""),
            "name": name,
            "city": "臺中市",
            "district": raw.get("行政區", ""),
            "direct": direct,
            "limit_kph": parse_limit(raw.get("速限", "")) or 50,
            "lat": lat,
            "lng": lng,
            "nearest_7320_m": round(dist, 1) if dist < 1e11 else "",
            "hud_action": action,
            "reason_codes": "|".join(reasons),
        }
        additions.append(row)
        if action != "ADD":
            continue
        cameras.append({
            "id": f"txg83881-{raw.get('設備編號', '')}",
            "source": "txg_83881",
            "source_dataset": "83881",
            "source_row": int(raw.get("設備編號", "0") or 0),
            "type": "fixed",
            "lat": lat,
            "lng": lng,
            "heading": heading_token(cls, heading),
            "heading_deg": heading,
            "cone_deg": cone,
            "direction_class": cls,
            "direct": direct,
            "limit_kph": row["limit_kph"],
            "name": name,
            "city": "臺中市",
            "enforcement_tags": tags(raw.get("取締項目", "")),
            "reason_codes": reasons,
            "hud_visible": True,
            "card_source": "臺中市 83881",
            "updated_at": TODAY,
        })

    BUILD.mkdir(parents=True, exist_ok=True)
    (BUILD / "direction_table_v2.csv").write_text(DIRECTION_TABLE.lstrip(), encoding="utf-8")
    asset_dir = ROOT / "app" / "src" / "main" / "assets"
    (asset_dir / "direction_table_v2.csv").write_text(DIRECTION_TABLE.lstrip(), encoding="utf-8")
    write_csv(
        BUILD / "import_gate_report.csv",
        report,
        ["dataset", "source_row", "name", "reason_codes", "hud_visible"],
    )
    write_csv(
        BUILD / "taichung_83881_additions.csv",
        additions,
        ["dataset", "source_row", "name", "city", "district", "direct", "limit_kph", "lat", "lng", "nearest_7320_m", "hud_action", "reason_codes"],
    )
    OUT.write_text(json.dumps(cameras, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    hud = sum(1 for c in cameras if c["hud_visible"])
    hidden = sum(1 for c in cameras if not c["hud_visible"])
    added = sum(1 for row in additions if row["hud_action"] == "ADD")
    conflict = sum(1 for row in additions if row["reason_codes"])
    print(f"cameras {len(cameras)} hud {hud} hidden {hidden} taichung_add {added} name_conflict {conflict}")


if __name__ == "__main__":
    main()
