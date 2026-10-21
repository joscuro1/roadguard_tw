#!/usr/bin/env python3
"""Build road_limits.json from data.gov.tw dataset 105021 (省道速限圖資).

The highway-bureau host blocks some networks. The quality copy on
data.gov.tw is the same dataset (nid 105021), already UTF-8.
A raw BIG5 download is accepted too.
"""

from __future__ import annotations

import csv
import json
import math
import sys
import urllib.request
from collections import defaultdict
from pathlib import Path

DATASET = "105021"
QUALITY_URL = (
    "https://quality.data.gov.tw/dq_download_csv.php"
    "?nid=105021&md5_url=251c63256a09d3d368ce68ead0e68b6d"
)
THB_URL = "https://www.thb.gov.tw/Common/ThbOpenDataService.ashx?SN=488&format=4&rel=156903"

SKIP_FACE = {"0", "1", "35"}
LEAVE_M = 120.0
MIN_KMH = 12.0
PASS_CROSS_M = 40.0
PASS_AHEAD_M = 4.0
PASS_NOW_M = 12.0
PASS_MAX_SEG_M = 160.0
NEIGHBOUR_MIN_M = 20.0


def hav(lat1, lng1, lat2, lng2):
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dl = math.radians(lng2 - lng1)
    a = math.sin(dphi / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * 6371000 * math.asin(min(1.0, math.sqrt(a)))


def bearing(lat1, lng1, lat2, lng2):
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dl = math.radians(lng2 - lng1)
    y = math.sin(dl) * math.cos(p2)
    x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
    return (math.degrees(math.atan2(y, x)) + 360) % 360


def smallest(a, b):
    d = abs(a - b) % 360
    return 360 - d if d > 180 else d


def cone_for(heading):
    for deg in (45.0, 135.0, 225.0, 315.0):
        if smallest(heading, deg) <= 1:
            return 45.0
    return 60.0


def parse_k(raw):
    s = (raw or "").strip().upper().replace("Ｋ", "K").replace("＋", "+")
    if "K" not in s:
        return None
    whole, rest = s.split("K", 1)
    plus = 0.0
    if "+" in rest:
        frag = rest.split("+", 1)[1].strip()
        if frag:
            try:
                plus = float(frag)
            except ValueError:
                plus = 0.0
    try:
        return float(whole) + plus / 1000.0
    except ValueError:
        return None


def parse_date(raw):
    parts = (raw or "").strip().replace("-", "/").split("/")
    if len(parts) != 3:
        return (0, 0, 0)
    try:
        y, m, d = (int(p) for p in parts)
    except ValueError:
        return (0, 0, 0)
    return (y, m, d)


def along_cross(lat, lng, heading, slat, slng):
    dist = hav(lat, lng, slat, slng)
    if dist < 0.5:
        return 0.0, 0.0
    delta = (bearing(lat, lng, slat, slng) - heading + 540) % 360 - 180
    rad = math.radians(delta)
    return dist * math.cos(rad), dist * math.sin(rad)


def dist_point_seg(lat, lng, alat, alng, blat, blng):
    # Local metres, point at the origin.
    cos = math.cos(math.radians(lat))
    ax = (alng - lng) * 111320 * cos
    ay = (alat - lat) * 110540
    bx = (blng - lng) * 111320 * cos
    by = (blat - lat) * 110540
    abx, aby = bx - ax, by - ay
    ab2 = abx * abx + aby * aby
    if ab2 < 1:
        return math.hypot(ax, ay)
    t = max(0.0, min(1.0, -(ax * abx + ay * aby) / ab2))
    return math.hypot(ax + abx * t, ay + aby * t)


def load_csv(path: Path):
    raw = path.read_bytes()
    text = None
    for enc in ("utf-8-sig", "utf-8", "cp950", "big5"):
        try:
            trial = raw.decode(enc)
        except UnicodeDecodeError:
            continue
        if "公路編號" in trial.splitlines()[0]:
            text = trial
            break
    if text is None:
        raise SystemExit("CSV header is not dataset 105021")
    return list(csv.DictReader(text.splitlines()))


def build_signs(rows):
    kept = []
    for i, row in enumerate(rows, start=1):
        face = (row.get("牌面內容") or "").strip()
        if face in SKIP_FACE:
            continue
        try:
            limit = int(float(face))
        except ValueError:
            continue
        if limit <= 0:
            continue
        direction = (row.get("牌面方向") or "").strip()
        if not direction:
            continue
        note = row.get("備註") or ""
        if "匝道" in note or "側車道" in note:
            continue
        try:
            lat = float(row.get("坐標-N-WGS84") or "")
            lng = float(row.get("坐標-E-WGS84") or "")
        except ValueError:
            continue
        if not (-90 <= lat <= 90 and -180 <= lng <= 180):
            continue
        if lat == 0 or lng == 0:
            continue
        k = parse_k(row.get("起點樁號") or "")
        if k is None:
            continue
        kept.append(
            {
                "source_row": i,
                "route": (row.get("公路編號") or "").strip(),
                "k_marker": (row.get("起點樁號") or "").strip(),
                "k": k,
                "lat": lat,
                "lng": lng,
                "limit_kmh": limit,
                "direction_raw": direction,
                "survey_date": (row.get("調查日期") or "").strip(),
                "status": (row.get("現況") or "").strip(),
                "_date": parse_date(row.get("調查日期") or ""),
            }
        )

    # Same rounded point, same direction: newest 調查日期 wins.
    best = {}
    for sign in kept:
        key = (
            sign["route"],
            sign["direction_raw"],
            round(sign["lat"], 5),
            round(sign["lng"], 5),
        )
        prev = best.get(key)
        if prev is None or (sign["_date"], sign["source_row"]) > (prev["_date"], prev["source_row"]):
            best[key] = sign
    signs = list(best.values())

    by_route = defaultdict(list)
    for sign in signs:
        by_route[sign["route"]].append(sign)
    for route, group in by_route.items():
        group.sort(key=lambda s: (s["k"], s["source_row"]))
        for i, sign in enumerate(group):
            heading = _route_bearing(group, i)
            sign["bidir"] = sign["direction_raw"] == "雙向"
            if heading is None:
                sign["heading_deg"] = None
                sign["bidir"] = True
            elif sign["bidir"]:
                sign["heading_deg"] = round(heading, 1)
            elif sign["direction_raw"] == "順向":
                sign["heading_deg"] = round(heading, 1)
            else:
                sign["heading_deg"] = round((heading + 180) % 360, 1)
            sign["id"] = f"{DATASET}-{sign['source_row']}"
            sign["source_dataset"] = DATASET
            del sign["_date"]
    signs.sort(key=lambda s: s["source_row"])
    return signs


def _route_bearing(group, i):
    here = group[i]
    prev = next_ = None
    for j in range(i - 1, -1, -1):
        if hav(here["lat"], here["lng"], group[j]["lat"], group[j]["lng"]) >= NEIGHBOUR_MIN_M:
            prev = group[j]
            break
    for j in range(i + 1, len(group)):
        if hav(here["lat"], here["lng"], group[j]["lat"], group[j]["lng"]) >= NEIGHBOUR_MIN_M:
            next_ = group[j]
            break
    if prev and next_:
        return bearing(prev["lat"], prev["lng"], next_["lat"], next_["lng"])
    if next_:
        return bearing(here["lat"], here["lng"], next_["lat"], next_["lng"])
    if prev:
        return bearing(prev["lat"], prev["lng"], here["lat"], here["lng"])
    return None


class Index:
    def __init__(self, signs):
        self.signs = signs
        self.by_route = defaultdict(list)
        self.grid = defaultdict(list)
        for sign in signs:
            self.by_route[sign["route"]].append(sign)
            self.grid[(int(sign["lat"] * 100), int(sign["lng"] * 100))].append(sign)
        for group in self.by_route.values():
            group.sort(key=lambda s: s["k"])

    def nearby(self, lat, lng):
        cx, cy = int(lat * 100), int(lng * 100)
        out = []
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                out.extend(self.grid.get((cx + dx, cy + dy), ()))
        return out

    def on_route(self, route, lat, lng):
        pts = self.by_route.get(route) or []
        if not pts:
            return 1e12
        if len(pts) == 1:
            return hav(lat, lng, pts[0]["lat"], pts[0]["lng"])
        best = 1e12
        for a, b in zip(pts, pts[1:]):
            if abs(a["lat"] - lat) * 110540 > best + 80 and abs(b["lat"] - lat) * 110540 > best + 80:
                continue
            d = dist_point_seg(lat, lng, a["lat"], a["lng"], b["lat"], b["lng"])
            if d < best:
                best = d
                if best <= LEAVE_M:
                    return best
        return best


def direction_ok(heading, sign):
    if sign["bidir"] or sign["heading_deg"] is None:
        return True
    return smallest(heading, sign["heading_deg"]) <= cone_for(sign["heading_deg"])


def fresh_memory():
    return {
        "limit": None,
        "route": None,
        "sign_id": None,
        "prev": None,
    }


def update(index: Index, mem, lat, lng, heading, speed):
    if mem["route"] is not None and index.on_route(mem["route"], lat, lng) > LEAVE_M:
        mem["limit"] = None
        mem["route"] = None
        mem["sign_id"] = None
    prev = mem["prev"]
    if (
        speed >= MIN_KMH
        and heading is not None
        and prev is not None
        and prev[4] >= MIN_KMH
        and prev[2] is not None
    ):
        seg = hav(prev[0], prev[1], lat, lng)
        if 0 < seg <= PASS_MAX_SEG_M:
            hit = []
            for sign in index.nearby(lat, lng):
                if not direction_ok(heading, sign):
                    continue
                a0, c0 = along_cross(prev[0], prev[1], prev[2], sign["lat"], sign["lng"])
                a1, c1 = along_cross(lat, lng, heading, sign["lat"], sign["lng"])
                if a0 > PASS_AHEAD_M and a1 <= PASS_NOW_M and min(abs(c0), abs(c1)) <= PASS_CROSS_M:
                    hit.append((a1, sign))
            if hit:
                hit.sort(key=lambda item: item[0], reverse=True)
                sign = hit[0][1]
                mem["limit"] = sign["limit_kmh"]
                mem["route"] = sign["route"]
                mem["sign_id"] = sign["id"]
    mem["prev"] = (lat, lng, heading, speed, speed)
    return mem["limit"]


def ride(index: Index, route, k0, k1, speed=50.0, mem=None):
    """Drive along published signs from k0 to k1. One sign outside each end is
    the approach, but the hold is only updated until k1."""
    pts = index.by_route[route]
    mem = mem or fresh_memory()
    forward = k1 >= k0
    lo, hi = (k0, k1) if forward else (k1, k0)
    inside = [i for i, p in enumerate(pts) if lo <= p["k"] <= hi]
    if not inside:
        raise SystemExit(f"no signs on {route} between {lo} and {hi}")
    i0 = max(0, inside[0] - 1)
    i1 = min(len(pts) - 1, inside[-1] + 1)
    chain = pts[i0 : i1 + 1]
    if not forward:
        chain = list(reversed(chain))
    samples = []

    def finished(k):
        return k >= k1 if forward else k <= k1

    def in_window(k):
        return lo <= k <= hi

    for a, b in zip(chain, chain[1:]):
        dist = hav(a["lat"], a["lng"], b["lat"], b["lng"])
        steps = max(1, int(dist / 10))
        head = bearing(a["lat"], a["lng"], b["lat"], b["lng"])
        stop = False
        for s in range(1, steps + 1):
            t = s / steps
            lat = a["lat"] + (b["lat"] - a["lat"]) * t
            lng = a["lng"] + (b["lng"] - a["lng"]) * t
            k = a["k"] + (b["k"] - a["k"]) * t
            update(index, mem, lat, lng, head, speed)
            if in_window(k) or finished(k):
                samples.append((k, mem["limit"], mem["sign_id"]))
            if finished(k):
                stop = True
                break
        if stop:
            break
    return samples, mem


def download(dest: Path):
    req = urllib.request.Request(
        QUALITY_URL,
        headers={"User-Agent": "RoadGuardTW/1.3", "Referer": "https://data.gov.tw/dataset/105021"},
    )
    with urllib.request.urlopen(req, timeout=90) as res:
        data = res.read()
    if not data or data[:1] == b"<":
        raise SystemExit("download was HTML, not the 105021 CSV")
    dest.write_bytes(data)
    print(f"wrote {dest} ({len(data)} bytes)")


def self_check(index: Index):
    def at(samples, k, tol=0.03):
        near = [s for s in samples if abs(s[0] - k) <= tol]
        if not near:
            raise AssertionError(f"no sample near k={k}")
        return near[-1]

    south, south_mem = ride(index, "台1", 69.70, 69.99)
    got = at(south, 69.97)
    assert got[1] == 50, got
    sign = next(s for s in index.signs if s["id"] == got[2])
    assert sign["k_marker"] == "69K+955", (sign["k_marker"], got)
    assert sign["direction_raw"] == "順向"
    assert south_mem["sign_id"] == sign["id"]

    north, mem = ride(index, "台1", 70.55, 70.15)
    assert at(north, 70.25)[1] == 50
    assert mem["limit"] == 50
    north_sign = next(s for s in index.signs if s["id"] == mem["sign_id"])
    assert north_sign["k_marker"] == "70K+338", north_sign["k_marker"]
    assert north_sign["direction_raw"] == "逆向"

    _, blank = ride(index, "台1", 70.20, 69.85)
    assert blank["limit"] is None, blank

    slow, slow_mem = ride(index, "台1", 69.70, 69.99, speed=8)
    assert slow_mem["limit"] is None

    held = fresh_memory()
    held["limit"] = 40
    held["route"] = "台1"
    held["sign_id"] = "held"
    _, still = ride(index, "台1", 70.20, 69.85, mem=held)
    assert still["limit"] == 40 and still["sign_id"] == "held"

    _, left = ride(index, "台1", 69.70, 69.99)
    update(index, left, left["prev"][0], left["prev"][1] + 0.012, 90, 40)
    assert left["limit"] is None

    t3, _ = ride(index, "台3", 82.0, 84.35)
    assert at(t3, 82.6)[1] == 60
    assert at(t3, 84.1)[1] == 60
    t3n, _ = ride(index, "台3", 84.5, 82.25)
    assert at(t3n, 83.5)[1] == 60
    assert at(t3n, 82.4)[1] == 60

    t15, _ = ride(index, "台15", 66.45, 68.6)
    assert at(t15, 67.5)[1] == 60
    assert at(t15, 68.3)[1] == 60
    t15n, _ = ride(index, "台15", 68.2, 66.6)
    assert at(t15n, 66.75)[1] == 60

    print("acceptance ok", "signs", len(index.signs))


def main():
    raw = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/tmp/limits/raw.csv")
    if not raw.exists() or raw.stat().st_size < 1000:
        raw.parent.mkdir(parents=True, exist_ok=True)
        download(raw)
    rows = load_csv(raw)
    signs = build_signs(rows)
    index = Index(signs)
    self_check(index)
    payload = {
        "source_dataset": DATASET,
        "title": "省道速限圖資",
        "credit": "交通部公路局 via data.gov.tw 105021",
        "signs": signs,
    }
    text = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
    for dest in (
        Path("/tmp/rg/app/src/main/assets/road_limits.json"),
        Path("/workspace/flutter/roadguard_tw/app/src/main/assets/road_limits.json"),
        Path("/workspace/public/road_limits.json"),
    ):
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(text, encoding="utf-8")
        print(dest, dest.stat().st_size)
    txt = runtime_text(signs)
    txt_path = Path("/tmp/rg/app/src/main/assets/road_limits.txt")
    txt_path.write_text(txt, encoding="utf-8")
    print(txt_path, txt_path.stat().st_size)


def runtime_text(signs):
    lines = ["#105021"]
    for s in signs:
        heading = "" if s["heading_deg"] is None else f"{s['heading_deg']:.1f}"

        def clean(value):
            return str(value).replace("\t", " ").replace("\n", " ").replace("\r", " ")

        lines.append(
            "\t".join(
                [
                    str(s["source_row"]),
                    clean(s["route"]),
                    clean(s["k_marker"]),
                    f"{s['k']:.3f}",
                    f"{s['lat']:.7f}",
                    f"{s['lng']:.7f}",
                    str(s["limit_kmh"]),
                    clean(s["direction_raw"]),
                    heading,
                    "1" if s["bidir"] else "0",
                    clean(s["survey_date"]),
                    clean(s["status"]),
                ]
            )
        )
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    main()
