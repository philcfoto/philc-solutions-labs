"""Week 11: create a Datadog monitor through the API (monitors as code).

Alerts when the ETL quarantines too many rows. Requires DD_API_KEY *and*
DD_APP_KEY (the application key is needed for management APIs; using only the
API key returns 403, a common gotcha). DRY_RUN=true prints the payload.
"""
from __future__ import annotations

import json
import os
import sys

import httpx

DD_SITE = os.environ.get("DD_SITE", "datadoghq.eu")
DD_API_KEY = os.environ.get("DD_API_KEY", "")
DD_APP_KEY = os.environ.get("DD_APP_KEY", "")
DRY_RUN = os.environ.get("DRY_RUN", "true").lower() == "true" or not (DD_API_KEY and DD_APP_KEY)

monitor = {
    "name": "[ESP Lab] ETL quarantined rows high",
    "type": "metric alert",
    # The tag scope must match the tags sent by send_metrics.py exactly,
    # or the monitor sits at "No data" forever (week 11 drill).
    "query": "max(last_1h):max:esp_lab.etl.quarantined{env:lab,service:esp-etl} > 50",
    "message": (
        "{{#is_alert}}ETL quarantined {{value}} rows in the last hour. "
        "Check the quarantine CSV and the mock API chaos settings.{{/is_alert}}\n"
        "{{#is_recovery}}Quarantine back to normal.{{/is_recovery}}\n"
        "@slack-esp-lab-alerts"
    ),
    "tags": ["env:lab", "service:esp-etl"],
    "options": {
        "thresholds": {"critical": 50, "warning": 20},
        "notify_no_data": True,
        "no_data_timeframe": 180,
        "renotify_interval": 60,
    },
}

if DRY_RUN:
    print(f"[dry run] POST https://api.{DD_SITE}/api/v1/monitor\n{json.dumps(monitor, indent=2)}")
    sys.exit(0)

r = httpx.post(
    f"https://api.{DD_SITE}/api/v1/monitor",
    json=monitor,
    headers={"DD-API-KEY": DD_API_KEY, "DD-APPLICATION-KEY": DD_APP_KEY},
    timeout=10,
)
print(r.status_code, r.text)
r.raise_for_status()
