#!/usr/bin/env python3
"""Map fetched CSVs + overrides into app/src/main/assets/cameras.json."""

from __future__ import annotations

import csv
import io
import json
import re
from datetime import date, datetime
from pathlib import Path

INGEST = Path(__file__).resolve().parent
ROOT = INGEST.parents[1]
RAW = INGEST / "raw"
OVERRIDES = INGEST / "overrides.json"
OUT = ROOT / "app" / "src" / "main" / "assets" / "cameras.json"
SOURCES = INGEST / "sources.yml"

LAT_KEYS = ("座標緯度", "Latitude", "lat", "緯度")
LNG_KEYS = ("座標經度", "Longitude", "lng", "經度")
NAME_KEYS = ("設置地點_路口或路段", "Address", "name", "設置地址")
CITY_KEYS = ("縣市", "CityName", "city")
DIR_KEYS = ("拍攝方向", "direct", "heading")
LIMIT_KEYS = ("速限", "limit", "limit_kph")
ITEM_KEYS = ("取締項目",)
FORM_KEYS = ("型式",)
ID_KEYS = ("設備編號",)


def _parse_sources(text: str) -> list[dict]:
    sources: list[dict] = []
    cur: dict | None = None
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].rstrip()
        if not line.strip() or line.startswith("sources:"):
            continue
        m = re.match(r"^\s+-\s+key:\s+(\S+)\s*$", line)
        if m:
            cur = {"key": m.group(1)}
            sources.append(cur)
            continue
        m = re.match(r"^\s+([A-Za-z0-9_]+):\s+(.+?)\s*$", line)
        if m and cur is not None:
            val = m.group(2).strip().strip("'\"")
            cur[m.group(1)] = int(val) if re.fullmatch(r"\d+", val) else val
    return sources


def decode_csv(path: Path) -> list[dict]:
    raw = path.read_bytes()
    text = None
    for enc in ("utf-8-sig", "utf-8", "big5", "cp950", "big5hkscs"):
        try:
            text = raw.decode(enc)
            break
        except UnicodeDecodeError:
            continue
    if text is None:
        text = raw.decode("utf-8", errors="replace")
    return list(csv.DictReader(io.StringIO(text)))


def cell(row: dict, keys: tuple[str, ...]) -> str:
    lower = {k.strip().lower(): v for k, v in row.items() if k}
    for key in keys:
        if key in row and row[key] is not None:
            return str(row[key]).strip()
        if key.lower() in lower and lower[key.lower()] is not None:
            return str(lower[key.lower()]).strip()
    return ""


def parse_float(raw: str) -> float | None:
    s = raw.strip().replace(",", "")
    if not s:
        return None
    try:
        v = float(s)
    except ValueError:
        return None
    if v == 0:
        return None
    return v


def parse_limit(raw: str) -> int | None:
    s = raw.strip().upper()
    if not s or s in {"X", "-", "NA", "N/A", "無"}:
        return None
    m = re.search(r"\d+", s)
    return int(m.group()) if m else None


def map_heading(raw: str) -> str:
    t = raw.strip()
    if not t:
        return "unknown"
    if any(tok in t for tok in ("雙向", "南北", "東西")):
        return "both"
    if "北向南" in t or "北往南" in t:
        return "S"
    if "南向北" in t or "南往北" in t:
        return "N"
    if "西向東" in t or "西往東" in t:
        return "E"
    if "東向西" in t or "東往西" in t:
        return "W"
    if re.search(r"北上|往北|北向|北上車", t):
        return "N"
    if re.search(r"南下|往南(?!桃園)|南向|南下車", t):
        return "S"
    if re.search(r"往東|東向", t):
        return "E"
    if re.search(r"往西|西向", t):
        return "W"
    if t in {"N", "S", "E", "W", "both", "unknown"}:
        return t
    return "unknown"


def tags_and_type(item: str, form: str, name: str, direction: str) -> tuple[str, list[str]]:
    blob = f"{item} {form} {name} {direction}"
    tags: list[str] = []
    if "超速" in blob:
        tags.append("speed")
    if "闖紅燈" in blob or "紅燈" in blob:
        tags.append("redlight")
    if "行人" in blob:
        tags.append("pedestrian")
    if "標線" in blob or "標誌" in blob:
        tags.append("lane")
    if "停車" in blob or "違停" in blob:
        tags.append("parking")
    if "噪音" in blob or "音量" in blob:
        tags.append("noise")
    if "匝道" in blob or "交流道" in blob:
        tags.append("ramp")

    if "區間" in blob:
        kind = "section"
    elif "流動" in blob:
        kind = "mobile"
    elif "常發生" in blob or "經常" in blob:
        kind = "frequent"
    elif "行人" in blob and "超速" not in blob:
        kind = "tech"
    elif "闖紅燈" in blob and "超速" not in blob:
        kind = "redlight"
    else:
        kind = "fixed"
    seen: list[str] = []
    for t in tags:
        if t not in seen:
            seen.append(t)
    if kind == "fixed" and "speed" not in seen and "超速" in blob:
        seen.insert(0, "speed")
    return kind, seen


def file_updated(path: Path) -> str:
    ts = datetime.utcfromtimestamp(path.stat().st_mtime).date().isoformat()
    return ts


def camera_id(source: str, lat: float, lng: float, heading: str, raw_id: str) -> str:
    if raw_id:
        return f"{source}:{raw_id}"
    return f"{source}:{lat:.5f},{lng:.5f},{heading}"


def dedup_key(cam: dict) -> tuple:
    return (round(cam["lat"], 4), round(cam["lng"], 4), cam["heading"])


def map_row(row: dict, source: str, updated_at: str, city_default: str) -> dict | None:
    lat = parse_float(cell(row, LAT_KEYS))
    lng = parse_float(cell(row, LNG_KEYS))
    if lat is None or lng is None:
        return None
    if not (21.5 <= lat <= 26.5 and 118.0 <= lng <= 122.5):
        return None
    name = cell(row, NAME_KEYS)
    city = cell(row, CITY_KEYS) or city_default
    direction = cell(row, DIR_KEYS)
    heading = map_heading(direction)
    item = cell(row, ITEM_KEYS)
    form = cell(row, FORM_KEYS)
    kind, tags = tags_and_type(item, form, name, direction)
    if source == "npa_7320" and "speed" not in tags:
        tags.insert(0, "speed")
    if kind == "section" and "speed" not in tags:
        tags.insert(0, "speed")
    raw_id = cell(row, ID_KEYS)
    return {
        "id": camera_id(source, lat, lng, heading, raw_id),
        "source": source,
        "type": kind,
        "lat": round(lat, 6),
        "lng": round(lng, 6),
        "heading": heading,
        "limit_kph": parse_limit(cell(row, LIMIT_KEYS)),
        "name": name,
        "city": city or "桃園市",
        "enforcement_tags": tags,
        "updated_at": updated_at,
    }


def load_overrides() -> list[dict]:
    if not OVERRIDES.exists():
        return []
    data = json.loads(OVERRIDES.read_text(encoding="utf-8"))
    if not isinstance(data, list):
        raise SystemExit("overrides.json must be a list")
    return data


def main() -> None:
    sources = {s["key"]: s for s in _parse_sources(SOURCES.read_text(encoding="utf-8"))}
    by_key: dict[tuple, dict] = {}
    today = date.today().isoformat()

    for key in ("npa_7320", "ty_speed"):
        path = RAW / f"{key}.csv"
        if not path.exists():
            raise SystemExit(f"missing {path}; run fetch.py first")
        meta = sources.get(key, {})
        city_filter = meta.get("city_filter")
        field = meta.get("city_filter_field", "CityName")
        updated = file_updated(path)
        kept = 0
        for row in decode_csv(path):
            if city_filter:
                if (row.get(field) or row.get("縣市") or "").strip() != city_filter:
                    continue
            cam = map_row(row, key, updated, meta.get("city") or "桃園市")
            if cam is None:
                continue
            by_key[dedup_key(cam)] = cam
            kept += 1
        print(f"mapped {key}: {kept} rows")

    for cam in load_overrides():
        cam = dict(cam)
        cam["source"] = cam.get("source") or "override"
        if "lat" not in cam or "lng" not in cam:
            continue
        cam.setdefault("updated_at", today)
        cam.setdefault("city", "桃園市")
        cam.setdefault("enforcement_tags", [])
        cam.setdefault("heading", "unknown")
        cam.setdefault("type", "fixed")
        cam.setdefault("name", "")
        cam.setdefault("limit_kph", None)
        cam.setdefault("id", camera_id("override", cam["lat"], cam["lng"], cam["heading"], ""))
        by_key[dedup_key(cam)] = cam

    cameras = sorted(by_key.values(), key=lambda c: (c["city"], c["name"], c["id"]))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(cameras, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {len(cameras)} cameras -> {OUT}")


if __name__ == "__main__":
    main()
