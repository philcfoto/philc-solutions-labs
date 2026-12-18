# Capstone: Campaign signal pipeline (week 12)

**Business problem:** a retailer loses conversion signal to ad blockers and browser privacy changes, and can't trust its email revenue numbers. The pipeline captures every order server-side, reconciles it with ESP engagement data, sends accurate conversions to Meta, and alerts when data quality drops.

```mermaid
sequenceDiagram
    participant Shop as Shop (webhook)
    participant Node as Node receiver
    participant ESP as Mock ESP API
    participant ETL as Python ETL
    participant SQL as SQL Server
    participant API as FastAPI service
    participant Meta as Meta CAPI
    participant DD as Datadog / Slack

    Shop->>Node: order.updated (HMAC signed)
    Node-->>Shop: 202 Accepted
    ETL->>ESP: GET /v1/events (paginated, retries)
    ETL->>SQL: MERGE api_events (idempotent)
    Node->>SQL: upsert order (latest wins)
    API->>SQL: campaign metrics queries
    ETL->>Meta: Purchase event (event_id, hashed email)
    ETL->>DD: metrics + event
    DD-->>DD: monitor evaluates
    DD->>Slack: alert if quarantine > threshold
```

## Design decisions to talk through

| Decision | Why | Trade-off |
| --- | --- | --- |
| Acknowledge webhooks with 202, then process | Providers time out quickly and retry | Need idempotency and a durable queue in production |
| `MERGE` on an external id | Reruns and retries never duplicate data | Slower than a bulk insert at very high volume |
| Quarantine with reasons, not silent drops | Every row is accounted for, so mismatches are traceable | Someone has to review the quarantine |
| Server-side CAPI alongside Pixel | Recovers lost signal; `event_id` deduplication | Must hash PII and respect consent |
| Monitors as code | Repeatable and reviewable | Needs an application key with management scope |

## Status

- [ ] Wire the Node receiver to write orders into SQL Server
- [ ] Send CAPI events from the ETL for new paid orders
- [ ] Docker Compose for the whole stack
- [ ] Record three 5-minute troubleshooting walkthroughs
- [ ] Publish a case study on philcarpenter.co.uk
