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
NAME_KEYS = ("設置地點", "設置地點_路口或路段", "Address", "name", "設置地址")
CITY_KEYS = ("縣市", "CityName", "city")
DIR_KEYS = ("拍攝方向", "direct", "heading")
LIMIT_KEYS = ("速限", "limit", "limit_kph")
ITEM_KEYS = ("取締項目",)
FORM_KEYS = ("型式",)
ID_KEYS = ("設備編號",)
TW_LAT = (21.8, 25.4)
TW_LNG = (118.0, 122.1)
ID_PREFIX = {"npa_7320": "npa7320", "npa_13940": "npa13940", "override": "override"}
TAG_RULES = (
    ("speed", ("超速",)),
    ("redlight", ("闖紅燈", "紅燈")),
    ("pedestrian", ("行人",)),
    ("lane", ("標線", "標誌")),
    ("parking", ("停車", "違停")),
    ("noise", ("噪音", "音量")),
    ("ramp", ("匝道",)),
)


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
    if any(tok in t for tok in ("東北", "西北", "東南", "西南")):
        return "unknown"  # diagonal: the app reads the exact bearing from `direct`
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


def item_tags(item: str) -> list[str]:
    tags: list[str] = []
    for tag, words in TAG_RULES:
        if any(w in item for w in words):
            tags.append(tag)
    return tags


def type_and_tags(source: str, name: str, direction: str, item: str) -> tuple[str, list[str]]:
    if source == "npa_7320":
        kind = "section" if "區間測速" in f"{name} {direction}" else "fixed"
        return kind, ["speed"]
    if source == "npa_13940":
        tags = ["speed"]
        for t in item_tags(item):
            if t not in tags:
                tags.append(t)
        return "fixed", tags
    tags = item_tags(item) or ["speed"]
    kind = "section" if "區間測速" in f"{name} {direction} {item}" else "fixed"
    return kind, tags


def file_updated(path: Path) -> str:
    return datetime.utcfromtimestamp(path.stat().st_mtime).date().isoformat()


def camera_id(source: str, lat: float, lng: float, heading: str, raw_id: str) -> str:
    prefix = ID_PREFIX.get(source, source.replace("_", ""))
    if raw_id:
        return f"{prefix}-{raw_id}"
    return f"{prefix}-{lat:.5f},{lng:.5f},{heading}"


def geo_key(cam: dict) -> tuple:
    return (round(cam["lat"], 4), round(cam["lng"], 4), cam["heading"])


def map_row(row: dict, source: str, updated_at: str) -> dict | None:
    lat = parse_float(cell(row, LAT_KEYS))
    lng = parse_float(cell(row, LNG_KEYS))
    if lat is None or lng is None:
        return None
    if not (TW_LAT[0] <= lat <= TW_LAT[1] and TW_LNG[0] <= lng <= TW_LNG[1]):
        return None
    name = cell(row, NAME_KEYS)
    direction = cell(row, DIR_KEYS)
    heading = map_heading(direction)
    item = cell(row, ITEM_KEYS)
    kind, tags = type_and_tags(source, name, direction, item)
    return {
        "id": camera_id(source, lat, lng, heading, cell(row, ID_KEYS)),
        "source": source,
        "type": kind,
        "lat": round(lat, 6),
        "lng": round(lng, 6),
        "heading": heading,
        "direct": direction,
        "limit_kph": parse_limit(cell(row, LIMIT_KEYS)),
        "name": name,
        "city": cell(row, CITY_KEYS),
        "enforcement_tags": tags,
        "updated_at": updated_at,
        **({"exclude_from_hud": True} if kind == "section" else {}),
    }


def load_overrides() -> list[dict]:
    if not OVERRIDES.exists():
        return []
    data = json.loads(OVERRIDES.read_text(encoding="utf-8"))
    if not isinstance(data, list):
        raise SystemExit("overrides.json must be a list")
    return data


def add_cam(by_id: dict[str, dict], by_geo: dict[tuple, str], cam: dict) -> None:
    cid = cam["id"]
    if cid in by_id:
        return
    geo = geo_key(cam)
    old_id = by_geo.get(geo)
    if old_id:
        by_id.pop(old_id, None)
    by_id[cid] = cam
    by_geo[geo] = cid


def drop_freeway_dupes(by_id: dict[str, dict], radius_m: float = 40.0) -> int:
    """Remove npa_13940 rows that sit on an existing pole from another source."""
    import math

    cell_deg = 0.0005
    grid: dict[tuple[int, int], list[dict]] = {}
    for cam in by_id.values():
        if cam["source"] == "npa_13940":
            continue
        key = (int(cam["lat"] / cell_deg), int(cam["lng"] / cell_deg))
        grid.setdefault(key, []).append(cam)
    drop: list[str] = []
    for cid, cam in by_id.items():
        if cam["source"] != "npa_13940":
            continue
        ky, kx = int(cam["lat"] / cell_deg), int(cam["lng"] / cell_deg)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                for other in grid.get((ky + dy, kx + dx), []):
                    dlat = (other["lat"] - cam["lat"]) * 111000
                    dlng = (other["lng"] - cam["lng"]) * 111000 * math.cos(math.radians(cam["lat"]))
                    if math.hypot(dlat, dlng) <= radius_m:
                        drop.append(cid)
                        break
                else:
                    continue
                break
            else:
                continue
            break
    for cid in drop:
        by_id.pop(cid, None)
    return len(drop)


def main() -> None:
    sources = _parse_sources(SOURCES.read_text(encoding="utf-8"))
    by_id: dict[str, dict] = {}
    by_geo: dict[tuple, str] = {}
    today = date.today().isoformat()

    for src in sources:
        key = src["key"]
        path = RAW / f"{key}.csv"
        if not path.exists():
            print(f"skip {key}: missing {path}")
            continue
        updated = file_updated(path)
        kept = 0
        skipped = 0
        for row in decode_csv(path):
            cam = map_row(row, key, updated)
            if cam is None:
                skipped += 1
                continue
            add_cam(by_id, by_geo, cam)
            kept += 1
        print(f"mapped {key}: {kept} rows ({skipped} skipped)")

    for cam in load_overrides():
        cam = dict(cam)
        cam["source"] = cam.get("source") or "override"
        if "lat" not in cam or "lng" not in cam:
            continue
        cam.setdefault("updated_at", today)
        cam.setdefault("city", "")
        cam.setdefault("enforcement_tags", ["speed"])
        cam.setdefault("heading", "unknown")
        cam.setdefault("type", "fixed")
        cam.setdefault("name", "")
        cam.setdefault("limit_kph", None)
        cam.setdefault("id", camera_id("override", float(cam["lat"]), float(cam["lng"]), cam["heading"], ""))
        add_cam(by_id, by_geo, cam)

    dropped = drop_freeway_dupes(by_id)
    print(f"dropped {dropped} npa_13940 rows that duplicate an existing pole")
    cameras = sorted(by_id.values(), key=lambda c: (c["city"], c["name"], c["id"]))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(cameras, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    cities = sorted({c["city"] for c in cameras if c["city"]})
    print(f"wrote {len(cameras)} cameras, {len(cities)} cities -> {OUT}")


if __name__ == "__main__":
    main()
