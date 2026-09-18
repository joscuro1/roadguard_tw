#!/usr/bin/env python3
"""Download official camera CSVs into tools/ingest/raw/."""

from __future__ import annotations

import json
import re
import ssl
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
INGEST = Path(__file__).resolve().parent
RAW = INGEST / "raw"
SOURCES = INGEST / "sources.yml"
API = "https://data.gov.tw/api/v2/rest/dataset/{id}"
UA = "RoadGuardTW-ingest/1.0 (+https://github.com/joscuro1/roadguard_tw)"
CTX = ssl.create_default_context()


def _http_get(url: str) -> bytes:
    req = urllib.request.Request(
        url,
        headers={"User-Agent": UA, "Accept": "*/*"},
    )
    with urllib.request.urlopen(req, context=CTX, timeout=60) as resp:
        return resp.read()


def _parse_sources(text: str) -> list[dict]:
    sources: list[dict] = []
    cur: dict | None = None
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].rstrip()
        if not line.strip():
            continue
        if line.startswith("sources:"):
            continue
        m = re.match(r"^\s+-\s+key:\s+(\S+)\s*$", line)
        if m:
            cur = {"key": m.group(1)}
            sources.append(cur)
            continue
        m = re.match(r"^\s+([A-Za-z0-9_]+):\s+(.+?)\s*$", line)
        if m and cur is not None:
            val = m.group(2).strip().strip("'\"")
            if re.fullmatch(r"\d+", val):
                cur[m.group(1)] = int(val)
            else:
                cur[m.group(1)] = val
    return sources


def _csv_url(dataset_id: int) -> str:
    payload = json.loads(_http_get(API.format(id=dataset_id)).decode("utf-8"))
    dist = payload.get("result", {}).get("distribution") or []
    for item in dist:
        url = (item.get("resourceDownloadUrl") or "").strip()
        fmt = (item.get("resourceFormat") or "").upper()
        if url and ("CSV" in fmt or url.lower().endswith(".csv") or "download" in url):
            return url
    raise RuntimeError(f"no CSV download URL for dataset {dataset_id}")


def main() -> None:
    RAW.mkdir(parents=True, exist_ok=True)
    sources = _parse_sources(SOURCES.read_text(encoding="utf-8"))
    if not sources:
        raise SystemExit("sources.yml is empty")
    for src in sources:
        url = _csv_url(int(src["dataset_id"]))
        dest = RAW / f"{src['key']}.csv"
        dest.write_bytes(_http_get(url))
        print(f"fetched {src['key']} <- {url} ({dest.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
