"""Week 5: ETL — mock ESP API -> pandas -> SQL Server (idempotent MERGE).

Run:  python -m esp_lab.etl            (needs the mock API and SQL Server up)
      python -m esp_lab.etl --dry-run  (no database: extract + transform only)

Writes etl_run.json with reconciliation counts, which
observability/send_metrics.py can forward to Datadog.
"""
from __future__ import annotations

import argparse
import json
import logging
import time
from pathlib import Path

from .api_client import ApiClient
from .config import env, setup_logging
from .transform import transform_events

log = logging.getLogger("etl")

MERGE_SQL = """
MERGE dbo.api_events AS target
USING (SELECT ? AS external_id, ? AS campaign_external_id, ? AS contact_email,
              ? AS event_type, ? AS occurred_at) AS src
   ON target.external_id = src.external_id
WHEN MATCHED THEN UPDATE SET
     campaign_external_id = src.campaign_external_id,
     contact_email        = src.contact_email,
     event_type           = src.event_type,
     occurred_at          = src.occurred_at
WHEN NOT MATCHED THEN INSERT (external_id, campaign_external_id, contact_email, event_type, occurred_at)
     VALUES (src.external_id, src.campaign_external_id, src.contact_email, src.event_type, src.occurred_at);
"""


def extract() -> list[dict]:
    with ApiClient(env("ESP_API_BASE_URL", "http://localhost:8001"), env("ESP_API_TOKEN", "lab-token-123")) as client:
        return list(client.paginate("/v1/events", page_size=100))


def load(valid) -> int:
    from .db import connect  # imported here so --dry-run works without pyodbc drivers

    rows = list(valid.itertuples(index=False, name=None))
    if not rows:
        return 0
    with connect() as conn:
        cur = conn.cursor()
        cur.fast_executemany = True
        cur.executemany(MERGE_SQL, rows)
        conn.commit()
    return len(rows)


def run(dry_run: bool = False) -> dict:
    started = time.perf_counter()
    raw = extract()
    valid, quarantined = transform_events(raw)
    loaded = 0 if dry_run else load(valid)

    if len(quarantined):
        out = Path("quarantine")
        out.mkdir(exist_ok=True)
        quarantined.to_csv(out / f"quarantine_{int(time.time())}.csv", index=False)

    summary = {
        "extracted": len(raw),
        "valid": len(valid),
        "quarantined": len(quarantined),
        "loaded": loaded,
        "quarantine_reasons": quarantined["reason"].value_counts().to_dict() if len(quarantined) else {},
        "duration_s": round(time.perf_counter() - started, 2),
        "dry_run": dry_run,
    }
    # Reconciliation: every extracted row must be either valid or quarantined
    if summary["extracted"] != summary["valid"] + summary["quarantined"]:
        log.error("RECONCILIATION FAILED %s", summary)
    log.info("etl summary %s", json.dumps(summary))
    Path("etl_run.json").write_text(json.dumps(summary, indent=2))
    return summary


if __name__ == "__main__":
    setup_logging()
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    run(parser.parse_args().dry_run)
