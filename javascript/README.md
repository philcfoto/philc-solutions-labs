# JavaScript lab (weeks 7–9)

| Folder | Week | What it does |
| --- | --- | --- |
| `dashboard/` | 7 | Browser dashboard: `async/await`, `fetch` with timeout and `res.ok` checks, event delegation, safe HTML escaping |
| `webhook-receiver/` | 8 | Express receiver: HMAC-SHA256 over the raw body, constant-time comparison, replay window, idempotency, out-of-order protection; `node:test` suite |
| `tracking-demo/` | 9 | Data layer + Meta Pixel + server-side Conversions API sharing one `event_id` for deduplication; hashed email; `DRY_RUN` mode |

## Run

```bash
# Week 7: needs the Python metrics service on :8000
cd dashboard && npx serve -l 5173 .

# Week 8
cd webhook-receiver && npm install && npm test && npm start
npm run send                      # valid event
npm run send -- --duplicate       # idempotency
npm run send -- --bad-signature   # expect 401
npm run send -- --out-of-order    # older update must not win

# Week 9
cd tracking-demo && npm install && npm start      # http://localhost:4000
```

## Debugging drills

| Week | Drill | How to trigger it |
| --- | --- | --- |
| 7 | CORS block | Serve the dashboard on port 5500 instead of 5173. Read the console, then fix it **server-side** via `CORS_ORIGINS` |
| 7 | Unhandled promise / swallowed error | Remove the `try/catch` in `init()` and stop the API, then trace it with DevTools → Sources → "Pause on exceptions" |
| 7 | 404 looks like success | Remove the `res.ok` check and request a campaign id that doesn't exist |
| 8 | Signature always fails | Swap `express.raw` for `express.json()` and re-stringify the body. Why do the bytes differ? |
| 8 | Duplicates processed | Comment out the `seenEventIds` check and run `--duplicate` |
| 9 | Purchases double-counted | Tick "use different event_ids" and compare in Meta Events Manager → Test Events |
