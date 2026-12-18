"""Week 11: send ETL run metrics and an event to Datadog.

Reads python/etl_run.json (written by the ETL) and posts:
  - gauges to /api/v2/series   (esp_lab.etl.extracted / valid / quarantined / loaded / duration_s)
  - an event to /api/v1/events (success or warning)

DRY_RUN=true (default) prints the payloads without calling Datadog.

Usage:  python observability/send_metrics.py [path/to/etl_run.json]
"""
from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

import httpx

DD_SITE = os.environ.get("DD_SITE", "datadoghq.eu")
DD_API_KEY = os.environ.get("DD_API_KEY", "")
DRY_RUN = os.environ.get("DRY_RUN", "true").lower() == "true" or not DD_API_KEY
TAGS = ["env:lab", "service:esp-etl", "team:solutions"]
GAUGE = 3  # Datadog v2 metric type


def build_series(summary: dict, now: int) -> dict:
    series = []
    for key in ("extracted", "valid", "quarantined", "loaded", "duration_s"):
        series.append(
            {
                "metric": f"esp_lab.etl.{key}",
                "type": GAUGE,
                # Timestamps must be in seconds and recent (Datadog rejects points
                # more than ~1 hour old for some intakes): a classic drill.
                "points": [{"timestamp": now, "value": float(summary.get(key, 0))}],
                "tags": TAGS,
            }
        )
    return {"series": series}


def build_event(summary: dict) -> dict:
    bad = summary.get("quarantined", 0)
    return {
        "title": "ESP ETL run completed" if bad == 0 else f"ESP ETL run: {bad} rows quarantined",
        "text": f"%%% \n```json\n{json.dumps(summary, indent=2)}\n```\n %%%",
        "alert_type": "success" if bad == 0 else "warning",
        "tags": TAGS,
        "source_type_name": "custom",
    }


def post(path: str, payload: dict) -> None:
    url = f"https://api.{DD_SITE}{path}"
    if DRY_RUN:
        print(f"[dry run] POST {url}\n{json.dumps(payload, indent=2)}\n")
        return
    r = httpx.post(url, json=payload, headers={"DD-API-KEY": DD_API_KEY}, timeout=10)
    if r.status_code >= 300:
        # 403 = wrong key or wrong DD_SITE (EU key against US1 site is common)
        # 400 = malformed payload (check types and timestamps)
        print(f"Datadog error {r.status_code} on {path}: {r.text}", file=sys.stderr)
        r.raise_for_status()
    print(f"ok {r.status_code} {path}")


def main() -> None:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else "python/etl_run.json")
    summary = json.loads(path.read_text())
    post("/api/v2/series", build_series(summary, int(time.time())))
    post("/api/v1/events", build_event(summary))


if __name__ == "__main__":
    main()
