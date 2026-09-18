#!/usr/bin/env python3
"""Download official camera CSVs into tools/ingest/raw/."""

from __future__ import annotations

import csv
import io
import json
import re
import ssl
import zipfile
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import quote, urlsplit, urlunsplit

INGEST = Path(__file__).resolve().parent
ROOT = INGEST.parents[1]
RAW = INGEST / "raw"
SOURCES = INGEST / "sources.yml"
API = "https://data.gov.tw/api/v2/rest/dataset/{id}"
UA = "Mozilla/5.0 (compatible; RoadGuardTW-ingest/1.0; +https://github.com/joscuro1/roadguard_tw)"
CTX = ssl.create_default_context()


def _quote_url(url: str) -> str:
    parts = urlsplit(url)
    return urlunsplit(
        (parts.scheme, parts.netloc, quote(parts.path, safe="/-_.~"), parts.query, parts.fragment)
    )


def _http_get(url: str) -> bytes:
    req = urllib.request.Request(
        _quote_url(url),
        headers={
            "User-Agent": UA,
            "Accept": "*/*",
            "Referer": "https://data.gov.tw/",
            "Accept-Language": "zh-TW,zh;q=0.9,en;q=0.8",
        },
    )
    with urllib.request.urlopen(req, context=CTX, timeout=90) as resp:
        return resp.read()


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


def _csv_url(dataset_id: int) -> str:
    payload = json.loads(_http_get(API.format(id=dataset_id)).decode("utf-8"))
    dist = payload.get("result", {}).get("distribution") or []
    for item in dist:
        url = (item.get("resourceDownloadUrl") or "").strip()
        fmt = (item.get("resourceFormat") or "").upper()
        low = url.lower()
        if url and (fmt in {"CSV", "ZIP"} or low.endswith((".csv", ".zip")) or "download" in low):
            return url
    raise RuntimeError(f"no CSV/ZIP download URL for dataset {dataset_id}")


def _as_csv_bytes(raw: bytes) -> bytes:
    if raw[:2] == b"PK":
        with zipfile.ZipFile(io.BytesIO(raw)) as zf:
            names = [n for n in zf.namelist() if n.lower().endswith(".csv") and not n.startswith("__")]
            if not names:
                names = [n for n in zf.namelist() if not n.endswith("/")]
            if not names:
                raise RuntimeError("zip has no files")
            return zf.read(names[0])
    return raw


def _heading_label(deg) -> str:
    if deg is None:
        return ""
    try:
        d = float(deg) % 360
    except (TypeError, ValueError):
        return ""
    if 45 <= d < 135:
        return "東"
    if 135 <= d < 225:
        return "南"
    if 225 <= d < 315:
        return "西"
    return "北"


def _fallback_13940(dest: Path) -> bool:
    """Official 13940 zip is on TGOS; some networks 403 it. Reuse a prior official dump if present."""
    candidates = [
        ROOT / "assets" / "data" / "cameras.json",
        ROOT / "flutter" / "roadguard_tw" / "assets" / "data" / "cameras.json",
        ROOT / "public" / "data" / "cameras.json",
    ]
    snapshot = next((p for p in candidates if p.exists()), None)
    if snapshot is None:
        return False
    data = json.loads(snapshot.read_text(encoding="utf-8"))
    cams = data.get("cameras", data if isinstance(data, list) else [])
    rows = [c for c in cams if isinstance(c, dict) and c.get("source") in {"freeway_13940", "npa_13940"}]
    if not rows:
        return False
    buf = io.StringIO()
    w = csv.DictWriter(
        buf,
        fieldnames=["設備編號", "型式", "縣市", "行政區", "設置區域描述", "設置地點", "取締項目", "座標緯度", "座標經度", "拍攝方向", "速限", "管轄單位", "備註"],
    )
    w.writeheader()
    for i, cam in enumerate(rows, 1):
        w.writerow(
            {
                "設備編號": cam.get("id") or str(i),
                "型式": "固定式",
                "縣市": cam.get("city") or "",
                "行政區": "",
                "設置區域描述": "",
                "設置地點": cam.get("road") or cam.get("name") or "",
                "取締項目": "超速",
                "座標緯度": cam.get("lat"),
                "座標經度": cam.get("lng"),
                "拍攝方向": "雙向" if cam.get("bidir") else _heading_label(cam.get("heading")),
                "速限": cam.get("limit_kph") or "",
                "管轄單位": "",
                "備註": "",
            }
        )
    dest.write_text(buf.getvalue(), encoding="utf-8")
    print(f"fetched npa_13940 <- fallback {snapshot} ({len(rows)} rows)")
    return True


def main() -> None:
    RAW.mkdir(parents=True, exist_ok=True)
    sources = _parse_sources(SOURCES.read_text(encoding="utf-8"))
    if not sources:
        raise SystemExit("sources.yml is empty")
    for src in sources:
        dest = RAW / f"{src['key']}.csv"
        try:
            url = _csv_url(int(src["dataset_id"]))
            dest.write_bytes(_as_csv_bytes(_http_get(url)))
            print(f"fetched {src['key']} <- {url} ({dest.stat().st_size} bytes)")
        except (urllib.error.HTTPError, urllib.error.URLError, RuntimeError) as exc:
            if src["key"] == "npa_13940" and _fallback_13940(dest):
                print(f"warn: live 13940 download failed ({exc})")
                continue
            raise SystemExit(f"fetch {src['key']} failed: {exc}") from exc


if __name__ == "__main__":
    main()
