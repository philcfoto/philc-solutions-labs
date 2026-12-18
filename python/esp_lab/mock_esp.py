"""A mock ESP (email service provider) API with fault injection.

Behaves like a cut-down Klaviyo / Dotdigital events API so the client
and ETL have something realistic to talk to, offline and for free.

Fault injection (environment variables, 0.0 - 1.0):
    CHAOS_429_RATE      share of requests answered 429 Too Many Requests
    CHAOS_500_RATE      share answered 500
    CHAOS_BAD_ROW_RATE  share of records returned malformed
    CHAOS_LATENCY_MS    added delay per request

Run:  uvicorn esp_lab.mock_esp:app --port 8001
Docs: http://localhost:8001/docs
"""
from __future__ import annotations

import asyncio
import base64
import random
from datetime import datetime, timedelta, timezone

from fastapi import Depends, FastAPI, Header, HTTPException, Query, Request
from fastapi.responses import JSONResponse

from .config import env, env_float

app = FastAPI(title="Mock ESP API", version="1.0")

EVENT_TYPES = ["open", "open", "open", "click", "bounce", "unsubscribe"]
TOTAL_EVENTS = 1000


def _generate_events(n: int = TOTAL_EVENTS, seed: int = 42) -> list[dict]:
    rng = random.Random(seed)
    start = datetime(2026, 12, 1, tzinfo=timezone.utc)
    return [
        {
            "id": f"evt_{i:06d}",
            "campaign_id": f"cmp_{rng.randint(1, 20):03d}",
            "email": f"user{rng.randint(1, 5000)}@example.com",
            "type": rng.choice(EVENT_TYPES),
            "timestamp": (start + timedelta(minutes=i * 7)).isoformat(),
        }
        for i in range(n)
    ]


EVENTS = _generate_events()


def _corrupt(record: dict, rng: random.Random) -> dict:
    """Return a realistically broken record (the kind seen in real integrations)."""
    bad = dict(record)
    choice = rng.choice(["missing_email", "bad_timestamp", "unknown_type", "null_id"])
    if choice == "missing_email":
        bad.pop("email")
    elif choice == "bad_timestamp":
        bad["timestamp"] = "18/12/2026 09:00"          # not ISO 8601
    elif choice == "unknown_type":
        bad["type"] = "OPENED"                          # wrong enum / casing
    else:
        bad["id"] = None
    return bad


def require_token(authorization: str | None = Header(default=None)) -> None:
    expected = env("ESP_API_TOKEN", "lab-token-123")
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token")
    if authorization.removeprefix("Bearer ") != expected:
        raise HTTPException(status_code=401, detail="Invalid token")


@app.middleware("http")
async def chaos(request: Request, call_next):
    if request.url.path.startswith("/v1/"):
        latency = env_float("CHAOS_LATENCY_MS")
        if latency:
            await asyncio.sleep(latency / 1000)
        roll = random.random()
        if roll < env_float("CHAOS_429_RATE"):
            return JSONResponse({"detail": "Too many requests"}, status_code=429, headers={"Retry-After": "1"})
        if roll < env_float("CHAOS_429_RATE") + env_float("CHAOS_500_RATE"):
            return JSONResponse({"detail": "Internal server error"}, status_code=500)
    return await call_next(request)


@app.get("/health")
def health():
    return {"status": "ok"}


def _encode_cursor(offset: int) -> str:
    return base64.urlsafe_b64encode(str(offset).encode()).decode()


def _decode_cursor(cursor: str) -> int:
    try:
        return int(base64.urlsafe_b64decode(cursor.encode()).decode())
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid cursor")


@app.get("/v1/events", dependencies=[Depends(require_token)])
def list_events(
    limit: int = Query(100, ge=1, le=500),
    cursor: str | None = None,
    type: str | None = None,
):
    offset = _decode_cursor(cursor) if cursor else 0
    rows = [e for e in EVENTS if type is None or e["type"] == type]
    page = rows[offset : offset + limit]

    rng = random.Random(offset)
    bad_rate = env_float("CHAOS_BAD_ROW_RATE")
    page = [_corrupt(r, rng) if rng.random() < bad_rate else r for r in page]

    next_offset = offset + limit
    return {
        "data": page,
        "next_cursor": _encode_cursor(next_offset) if next_offset < len(rows) else None,
        "total": len(rows),
    }


@app.get("/v1/campaigns/{campaign_id}", dependencies=[Depends(require_token)])
def get_campaign(campaign_id: str):
    if not any(e["campaign_id"] == campaign_id for e in EVENTS):
        raise HTTPException(status_code=404, detail=f"Campaign {campaign_id} not found")
    return {"id": campaign_id, "name": f"Campaign {campaign_id[-3:]}", "channel": "email"}
