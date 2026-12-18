# API testing lab (week 10)

A Postman collection covering the mock ESP API, the webhook receiver and the metrics service. It runs locally in Postman or Newman, and in GitHub Actions on every push (see `.github/workflows/ci.yml`).

## What the tests check

- Status codes for both happy paths and failures (401, 404)
- Response time budgets
- Response shape (required keys) and business rules (click rate ≤ open rate)
- Cursor pagination: page 2 doesn't repeat page 1
- HMAC signing in a pre-request script (CryptoJS), plus idempotency and bad-signature cases

## Run

```bash
npm install -g newman
newman run api/postman/esp-lab.postman_collection.json \
  -e api/postman/local.postman_environment.json \
  --folder "Mock ESP" --folder "Webhook receiver"
```

Add `--folder "Metrics service (needs SQL Server)"` when the database is running.

## Debugging drill: passes locally, fails in CI

Things to try one at a time, then diagnose from the Actions log alone:

1. Hard-code `http://localhost:8001` in a request instead of `{{espBaseUrl}}`, then change the CI port.
2. Remove the `sleep`/health-wait step in the workflow so tests start before the servers are up.
3. Add an assertion that depends on the local time zone.
