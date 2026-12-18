# Phil Carpenter — Solutions Labs

Hands-on labs in **SQL, Python, JavaScript and API integration**, with a focus on **debugging and troubleshooting**. They're built around the kind of martech integration work I've designed as a Solutions Architect: email and messaging platforms, e-commerce webhooks, server-side conversion APIs and observability.

> **Status:** 12-week programme re-started November 2026. The [roadmap](docs/ROADMAP.md) shows which labs are scaffolded, in progress or done. Every bug I diagnose goes in the [debugging log](DEBUGGING_LOG.md).

## What's here

| Folder | Skill | What it shows |
| --- | --- | --- |
| [`sql/`](sql/) | SQL Server (T-SQL) | Email-service-provider (ESP) data model, analytics queries, window functions, query tuning, broken-query drills |
| [`python/`](python/) | Python | Resilient API client (auth, pagination, retries), ETL into SQL Server with pytest, FastAPI metrics service, a mock ESP API with fault injection |
| [`javascript/`](javascript/) | JavaScript / Node.js | Browser dashboard (async/fetch), Express webhook receiver with HMAC verification and idempotency, Meta Pixel + Conversions API deduplication demo |
| [`api/`](api/) | API testing | Postman collection with tests, run by Newman in GitHub Actions |
| [`observability/`](observability/) | Monitoring | Custom metrics, events and monitors through the Datadog API; Slack alert routing |
| [`capstone/`](capstone/) | End to end | "Campaign signal pipeline": webhook → Node → Python → SQL → API → Meta CAPI → Datadog |

## Architecture (capstone)

```mermaid
flowchart LR
    A[Shop / test webhook] -->|HMAC signed| B[Node webhook receiver]
    M[Mock ESP API<br/>fault injection] -->|paginated REST| C[Python ETL]
    B --> C
    C -->|MERGE upsert| D[(SQL Server<br/>EspLab)]
    D --> E[FastAPI metrics service]
    E --> F[Browser dashboard]
    C -->|server-side events| G[Meta Conversions API]
    C -->|metrics + events| H[Datadog]
    H -->|monitor alert| I[Slack]
```

## Quick start

Prerequisites: Docker, Python 3.11+, Node 20+, Postman or Newman.

```bash
git clone https://github.com/<your-username>/phil-solutions-labs.git
cd phil-solutions-labs
cp .env.example .env              # then fill in values

# 1. SQL Server in Docker
docker compose up -d sqlserver
./sql/run.sh                      # creates EspLab and seeds about 30k sends + 10k events

# 2. Python
cd python && python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
pytest                            # unit tests, no database needed
uvicorn esp_lab.mock_esp:app --port 8001     # mock ESP API
python -m esp_lab.etl                         # pull from the mock API, load SQL
uvicorn esp_lab.service:app --port 8000      # metrics API → http://localhost:8000/docs

# 3. JavaScript
cd ../javascript/webhook-receiver && npm install && npm test && npm start
```

Each folder's README has the details and the debugging drills for that lab.

## How I approach troubleshooting

Every entry in the [debugging log](DEBUGGING_LOG.md) follows the same five steps:

1. **Symptom**: what was observed
2. **Hypotheses**: likely causes, ranked
3. **Isolation**: how I narrowed it down (logs, breakpoints, minimal repro, Postman, query plans)
4. **Root cause and fix**
5. **Prevention**: the test, validation or alert added so it can't happen again

## Contact

Phil Carpenter: [philcarpenter.co.uk](https://www.philcarpenter.co.uk) · Milton Keynes, UK
