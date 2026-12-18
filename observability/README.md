# Observability lab (week 11)

This rebuilds a pattern I used at RapidSpike: an application sends its own health metrics to Datadog, monitors are created as code, and alerts are routed to Slack.

| Script | API | Purpose |
| --- | --- | --- |
| `send_metrics.py` | `POST /api/v2/series`, `POST /api/v1/events` | ETL counts as gauges; run summary as an event |
| `create_monitor.py` | `POST /api/v1/monitor` | Metric alert on quarantined rows, with warning/critical thresholds and no-data handling |
| `slack_alert.py` | Slack incoming webhook | Block Kit summary of each run |

All three default to **dry run** and print the payload they would send. Set `DRY_RUN=false` and keys in `.env` to send for real (a Datadog free trial is enough).

```bash
cd python && python -m esp_lab.etl --dry-run && cd ..
python observability/send_metrics.py
python observability/create_monitor.py
python observability/slack_alert.py
```

## Debugging drills

| Symptom | Things to check |
| --- | --- |
| `403 Forbidden` | Wrong key type (API vs application key), or an EU key sent to the US site (`DD_SITE`) |
| `202` but no data in Metrics Explorer | Timestamp in milliseconds instead of seconds, or too old; metric name typo |
| Monitor stuck on "No data" | Tag scope in the query doesn't match the tags sent |
| Monitor never alerts | Threshold direction, evaluation window, or aggregation (`avg` vs `max`) |
| Slack returns `invalid_payload` | Block Kit JSON shape; test it in Slack's Block Kit Builder |
