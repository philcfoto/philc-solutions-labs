"""Week 11: post an ETL summary to Slack via an incoming webhook.

Usage:  SLACK_WEBHOOK_URL=https://hooks.slack.com/services/... python observability/slack_alert.py
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

import httpx

url = os.environ.get("SLACK_WEBHOOK_URL", "")
summary = json.loads(Path(sys.argv[1] if len(sys.argv) > 1 else "python/etl_run.json").read_text())
emoji = ":white_check_mark:" if summary.get("quarantined", 0) == 0 else ":warning:"

message = {
    "text": f"{emoji} ESP ETL run",
    "blocks": [
        {"type": "section", "text": {"type": "mrkdwn", "text": f"{emoji} *ESP ETL run*"}},
        {
            "type": "section",
            "fields": [
                {"type": "mrkdwn", "text": f"*Extracted*\n{summary.get('extracted')}"},
                {"type": "mrkdwn", "text": f"*Loaded*\n{summary.get('loaded')}"},
                {"type": "mrkdwn", "text": f"*Quarantined*\n{summary.get('quarantined')}"},
                {"type": "mrkdwn", "text": f"*Duration*\n{summary.get('duration_s')} s"},
            ],
        },
    ],
}

if not url:
    print("[dry run] no SLACK_WEBHOOK_URL set\n" + json.dumps(message, indent=2))
    sys.exit(0)

r = httpx.post(url, json=message, timeout=10)
print(r.status_code, r.text)  # Slack returns plain "ok", or an error string such as "invalid_payload"
r.raise_for_status()
