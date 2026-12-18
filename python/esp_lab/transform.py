"""Week 5: pure transformation and validation logic (no I/O, so it is easy to test)."""
from __future__ import annotations

import pandas as pd

VALID_TYPES = {"open", "click", "bounce", "unsubscribe"}
REQUIRED = ["id", "campaign_id", "email", "type", "timestamp"]


def transform_events(records: list[dict]) -> tuple[pd.DataFrame, pd.DataFrame]:
    """Split raw API records into (valid, quarantined) DataFrames.

    Quarantined rows keep a `reason` column so every dropped row is explained.
    That is what makes a row-count mismatch traceable later.
    """
    if not records:
        empty = pd.DataFrame(columns=["external_id", "campaign_external_id", "contact_email", "event_type", "occurred_at"])
        return empty, pd.DataFrame(columns=[*REQUIRED, "reason"])

    df = pd.DataFrame(records)
    for col in REQUIRED:
        if col not in df.columns:
            df[col] = None

    reasons = pd.Series("", index=df.index)

    missing = df[REQUIRED].isna().any(axis=1)
    reasons[missing] = "missing required field"

    df["type_clean"] = df["type"].astype("string").str.strip().str.lower()
    bad_type = ~df["type_clean"].isin(VALID_TYPES) & (reasons == "")
    reasons[bad_type] = "unknown event type"

    df["ts"] = pd.to_datetime(df["timestamp"], format="ISO8601", errors="coerce", utc=True)
    bad_ts = df["ts"].isna() & (reasons == "")
    reasons[bad_ts] = "unparseable timestamp"

    dupes = df["id"].duplicated(keep="first") & (reasons == "")
    reasons[dupes] = "duplicate id in batch"

    is_bad = reasons != ""
    quarantined = df.loc[is_bad, REQUIRED].assign(reason=reasons[is_bad])

    good = df.loc[~is_bad]
    valid = pd.DataFrame(
        {
            "external_id": good["id"].astype(str),
            "campaign_external_id": good["campaign_id"].astype(str),
            "contact_email": good["email"].astype(str).str.strip().str.lower(),
            "event_type": good["type_clean"].astype(str),
            # SQL Server DATETIME2 has no time zone: store UTC, naive
            "occurred_at": good["ts"].dt.tz_convert("UTC").dt.tz_localize(None),
        }
    ).reset_index(drop=True)

    return valid, quarantined.reset_index(drop=True)
