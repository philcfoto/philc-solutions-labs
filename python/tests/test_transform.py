from esp_lab.transform import transform_events

GOOD = {"id": "e1", "campaign_id": "c1", "email": " User@Example.com ", "type": "OPEN ", "timestamp": "2026-12-01T09:00:00+00:00"}


def test_valid_row_is_normalised():
    valid, bad = transform_events([GOOD])
    assert len(valid) == 1 and len(bad) == 0
    row = valid.iloc[0]
    assert row.contact_email == "user@example.com"
    assert row.event_type == "open"
    assert str(row.occurred_at) == "2026-12-01 09:00:00"


def test_every_row_is_accounted_for():
    records = [
        GOOD,
        {**GOOD, "id": "e2", "email": None},
        {**GOOD, "id": "e3", "type": "delivered"},
        {**GOOD, "id": "e4", "timestamp": "18/12/2026 09:00"},
        {**GOOD},  # duplicate id e1
    ]
    valid, bad = transform_events(records)
    assert len(valid) + len(bad) == len(records)
    assert set(bad["reason"]) == {
        "missing required field",
        "unknown event type",
        "unparseable timestamp",
        "duplicate id in batch",
    }


def test_missing_column_entirely():
    rec = {k: v for k, v in GOOD.items() if k != "email"}
    valid, bad = transform_events([rec])
    assert len(valid) == 0 and bad.iloc[0].reason == "missing required field"


def test_empty_input():
    valid, bad = transform_events([])
    assert valid.empty and bad.empty
