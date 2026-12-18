from fastapi.testclient import TestClient

from esp_lab.mock_esp import TOTAL_EVENTS, app

client = TestClient(app)
AUTH = {"Authorization": "Bearer lab-token-123"}


def test_requires_token():
    assert client.get("/v1/events").status_code == 401
    assert client.get("/v1/events", headers={"Authorization": "Bearer wrong"}).status_code == 401


def test_pagination_returns_all_events_once():
    seen, cursor = [], None
    while True:
        params = {"limit": 250, **({"cursor": cursor} if cursor else {})}
        body = client.get("/v1/events", headers=AUTH, params=params).json()
        seen += [e["id"] for e in body["data"]]
        cursor = body["next_cursor"]
        if not cursor:
            break
    assert len(seen) == TOTAL_EVENTS == len(set(seen))


def test_unknown_campaign_is_404():
    assert client.get("/v1/campaigns/cmp_999", headers=AUTH).status_code == 404


def test_bad_cursor_is_400():
    assert client.get("/v1/events", headers=AUTH, params={"cursor": "!!"}).status_code == 400
