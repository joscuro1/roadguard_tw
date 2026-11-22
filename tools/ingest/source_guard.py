#!/usr/bin/env python3
"""Refuse a 7320 download that is an older snapshot, and never write cameras.json.

sha256 is taken over the data rows only: CR stripped, header lines dropped, rows sorted.
Exit 0 when the file is the latest snapshot or a new file.
Exit 3 when it matches an older snapshot that is not the latest.
A rollback writes tools/ingest/reports/source_rollback.json and does not touch cameras.json.
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HASHES = ROOT / "dl" / "snapshots" / "7320_hashes.json"
REPORT = Path(__file__).resolve().parent / "reports" / "source_rollback.json"
NOTE = "來源回滾，未套用"


def canonical_rows(path: Path) -> list[str]:
    text = path.read_bytes().replace(b"\r\n", b"\n").replace(b"\r", b"\n").decode("utf-8-sig")
    rows: list[str] = []
    for line in text.split("\n"):
        if not line.strip():
            continue
        if line.startswith("CityName,") or line.startswith("設置縣市,"):
            continue
        rows.append(line)
    rows.sort()
    return rows


def file_sha256(path: Path) -> tuple[str, int]:
    rows = canonical_rows(path)
    digest = hashlib.sha256("\n".join(rows).encode("utf-8")).hexdigest()
    return digest, len(rows)


def load_hashes() -> dict:
    return json.loads(HASHES.read_text(encoding="utf-8"))


def judge(path: Path) -> dict:
    digest, rows = file_sha256(path)
    store = load_hashes()
    latest = store["latest"]["sha256"]
    older = [item for item in store["snapshots"] if item["sha256"] != latest]
    matched = next((item for item in store["snapshots"] if item["sha256"] == digest), None)
    if digest == latest:
        status = "current"
        applied = True
    elif any(item["sha256"] == digest for item in older):
        status = "source_rollback"
        applied = False
    else:
        status = "new"
        applied = True
    return {
        "change_type": status if status != "source_rollback" else "source_rollback",
        "status": status,
        "applied": applied,
        "sha256": digest,
        "rows": rows,
        "matched_snapshot_date": matched["date"] if matched else "",
        "latest_date": store["latest"]["date"],
        "note": NOTE if not applied else "",
        "file": str(path),
    }


def record_new(path: Path, day: str) -> None:
    digest, rows = file_sha256(path)
    store = load_hashes()
    if any(item["sha256"] == digest for item in store["snapshots"]):
        return
    store["snapshots"].append(
        {"date": day, "sha256": digest, "rows": rows, "file": str(path.relative_to(ROOT)) if path.is_relative_to(ROOT) else path.name}
    )
    store["latest"] = store["snapshots"][-1]
    HASHES.write_text(json.dumps(store, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("usage: source_guard.py <csv> [--record YYYY-MM-DD]", file=sys.stderr)
        return 2
    path = Path(argv[1])
    if "--record" in argv:
        record_new(path, argv[argv.index("--record") + 1])
        print(f"recorded {path}")
        return 0
    result = judge(path)
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    if not result["applied"]:
        REPORT.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(result["note"])
        print(f"{result['sha256']} matches {result['matched_snapshot_date']}, not {result['latest_date']}")
        return 3
    if REPORT.exists() and result["status"] == "current":
        pass
    print(f"{result['status']} {result['sha256'][:12]} rows={result['rows']} snapshot={result['matched_snapshot_date'] or 'unseen'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
