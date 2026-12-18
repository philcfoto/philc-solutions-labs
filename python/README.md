# Python lab (weeks 4–6)

| Module | Week | What it does |
| --- | --- | --- |
| `esp_lab/api_client.py` | 4 | REST client: bearer auth, timeouts, retries with backoff on 429/5xx, cursor pagination, request ids in logs |
| `esp_lab/mock_esp.py` | 4 | Mock ESP events API with **fault injection** (429s, 500s, latency, malformed rows) |
| `esp_lab/transform.py` | 5 | Validation and normalisation; every rejected row gets a reason |
| `esp_lab/etl.py` | 5 | Extract → transform → idempotent `MERGE` into SQL Server, with a reconciliation summary |
| `esp_lab/service.py` | 6 | FastAPI metrics service over the EspLab database |
| `tests/` | 4–6 | pytest suite (no database needed) |

## Run

```bash
cd python
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
pytest -v

uvicorn esp_lab.mock_esp:app --port 8001          # terminal 1
python -m esp_lab.etl --dry-run                    # terminal 2: no DB needed
python -m esp_lab.etl                              # loads dbo.api_events
uvicorn esp_lab.service:app --port 8000 --reload   # http://localhost:8000/docs
```

On macOS, pyodbc needs the Microsoft ODBC driver: `brew tap microsoft/mssql-release https://github.com/Microsoft/homebrew-mssql-release && brew install msodbcsql18`.

## Debugging drills

| Week | Drill | How to trigger it |
| --- | --- | --- |
| 4 | Tell 401, 404, 429 and timeout apart from logs alone | Wrong `ESP_API_TOKEN`; request `/v1/campaigns/cmp_999`; `CHAOS_429_RATE=0.5`; `CHAOS_LATENCY_MS=15000` with a 10 s client timeout |
| 4 | Retries hide a real outage | `CHAOS_500_RATE=1.0`: how long until the client gives up, and is that acceptable? |
| 5 | Rows extracted ≠ rows loaded | `CHAOS_BAD_ROW_RATE=0.05`, then explain the gap using `etl_run.json` and the quarantine CSV |
| 5 | Rerun creates duplicates? | Run the ETL twice and prove `MERGE` keeps `dbo.api_events` stable |
| 6 | Find planted bugs with breakpoints | Ask someone to change one line each in `service.py` and `transform.py`, then find them using the VS Code debugger (`.vscode/launch.json`) |
