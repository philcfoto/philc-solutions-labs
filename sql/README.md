# SQL lab (weeks 1–3)

SQL Server 2022 in Docker, on a data model that mirrors email service providers (Adobe Campaign, Acoustic, Dotdigital, Klaviyo).

## Data model

```mermaid
erDiagram
    providers ||--o{ contacts : has
    providers ||--o{ lists : has
    lists ||--o{ list_members : contains
    contacts ||--o{ list_members : joins
    lists ||--o{ campaigns : targets
    campaigns ||--o{ sends : produces
    contacts ||--o{ sends : receives
    sends ||--o{ events : generates
    contacts ||--o{ orders : places
    campaigns |o--o{ orders : "last-click attribution"
```

## Run

```bash
docker compose up -d sqlserver
./sql/run.sh                          # 00 create, 01 schema, 02 seed
./sql/run.sh 03_core_queries.sql      # or open the file in VS Code (mssql extension)
```

Connection for VS Code / Azure Data Studio: server `localhost,1433`, user `sa`, password from `.env`, tick **Trust server certificate**.

## Files

| File | Week | Contents |
| --- | --- | --- |
| `01_schema.sql` | 1 | Tables, keys, check constraints |
| `02_seed.sql` | 1 | Synthetic data using a tally CTE and `NEWID()` |
| `03_core_queries.sql` | 1 | 15 queries: open/click rates, CTOR, bounces, revenue per send |
| `04_analytics.sql` | 2 | Running totals, `ROW_NUMBER`, `LAG`, cohorts, RFM, last-touch attribution, reconciliation drill |
| `05_performance.sql` | 3 | Non-sargable vs sargable, indexes, DMVs, stored procedure with `TRY...CATCH` |
| `drills/broken_queries.sql` | 1 | Six queries that return the wrong answer |

## Results log

Record before/after numbers from week 3 here.

| Query | Before (logical reads / CPU ms) | After | Change made |
| --- | --- | --- | --- |
| STEP 1 → STEP 2 | | | |
