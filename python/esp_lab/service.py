"""Week 6: FastAPI metrics service over the EspLab database.

Run:  uvicorn esp_lab.service:app --port 8000 --reload
Docs: http://localhost:8000/docs
"""
from __future__ import annotations

import logging
from datetime import datetime

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

from .config import env, setup_logging

setup_logging()
log = logging.getLogger("service")

app = FastAPI(title="ESP Lab metrics service", version="1.0")

# Week 7 drill: change the dashboard's port and watch the browser block the call.
origins = [o.strip() for o in env("CORS_ORIGINS", "http://localhost:5173").split(",") if o.strip()]
app.add_middleware(CORSMiddleware, allow_origins=origins, allow_methods=["GET"], allow_headers=["*"])


class CampaignSummary(BaseModel):
    campaign_id: int
    name: str
    channel: str
    sent_at: datetime


class CampaignMetrics(BaseModel):
    campaign_id: int
    name: str
    sends: int
    unique_opens: int
    unique_clicks: int
    open_rate_pct: float
    click_rate_pct: float
    net_revenue: float


class TimelineItem(BaseModel):
    occurred_at: datetime
    event_type: str
    campaign: str


def _query(sql: str, *params):
    from .db import connect

    with connect() as conn:
        cur = conn.cursor()
        cur.execute(sql, params)
        cols = [c[0] for c in cur.description]
        return [dict(zip(cols, row)) for row in cur.fetchall()]


@app.get("/health")
def health():
    try:
        _query("SELECT 1 AS ok")
        return {"status": "ok", "database": "up"}
    except Exception as exc:  # report, don't crash: a health check must always answer
        log.error("health check db error: %s", exc)
        return {"status": "degraded", "database": "down", "error": type(exc).__name__}


@app.get("/campaigns", response_model=list[CampaignSummary])
def list_campaigns(limit: int = 50):
    return _query(
        "SELECT TOP (?) campaign_id, name, channel, sent_at FROM dbo.campaigns ORDER BY sent_at DESC",
        limit,
    )


@app.get("/campaigns/{campaign_id}/metrics", response_model=CampaignMetrics)
def campaign_metrics(campaign_id: int):
    rows = _query(
        """
        WITH s AS (
            SELECT s.send_id,
                   MAX(CASE WHEN e.event_type = 'open'  THEN 1 ELSE 0 END) AS opened,
                   MAX(CASE WHEN e.event_type = 'click' THEN 1 ELSE 0 END) AS clicked
            FROM dbo.sends s
            LEFT JOIN dbo.events e ON e.send_id = s.send_id
            WHERE s.campaign_id = ?
            GROUP BY s.send_id
        ), r AS (
            SELECT SUM(CASE WHEN status = 'paid' THEN order_total ELSE -order_total END) AS net_revenue
            FROM dbo.orders WHERE campaign_id = ?
        )
        SELECT c.campaign_id, c.name,
               COUNT(s.send_id)                    AS sends,
               ISNULL(SUM(s.opened), 0)            AS unique_opens,
               ISNULL(SUM(s.clicked), 0)           AS unique_clicks,
               ISNULL(100.0 * SUM(s.opened)  / NULLIF(COUNT(s.send_id), 0), 0) AS open_rate_pct,
               ISNULL(100.0 * SUM(s.clicked) / NULLIF(COUNT(s.send_id), 0), 0) AS click_rate_pct,
               ISNULL((SELECT net_revenue FROM r), 0) AS net_revenue
        FROM dbo.campaigns c
        LEFT JOIN s ON 1 = 1
        WHERE c.campaign_id = ?
        GROUP BY c.campaign_id, c.name
        """,
        campaign_id, campaign_id, campaign_id,
    )
    if not rows:
        raise HTTPException(status_code=404, detail=f"Campaign {campaign_id} not found")
    return rows[0]


@app.get("/contacts/{contact_id}/timeline", response_model=list[TimelineItem])
def contact_timeline(contact_id: int, limit: int = 100):
    rows = _query(
        """
        SELECT TOP (?) e.occurred_at, e.event_type, c.name AS campaign
        FROM dbo.sends s
        JOIN dbo.events e    ON e.send_id = s.send_id
        JOIN dbo.campaigns c ON c.campaign_id = s.campaign_id
        WHERE s.contact_id = ?
        ORDER BY e.occurred_at DESC
        """,
        limit, contact_id,
    )
    if not rows and not _query("SELECT 1 AS x FROM dbo.contacts WHERE contact_id = ?", contact_id):
        raise HTTPException(status_code=404, detail=f"Contact {contact_id} not found")
    return rows
