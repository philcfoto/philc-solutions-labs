import httpx
import pytest

from esp_lab.api_client import ApiClient, ApiError


def make_client(handler, **kwargs):
    return ApiClient(
        "https://api.test", "token", transport=httpx.MockTransport(handler), sleep=lambda s: None, **kwargs
    )


def test_sends_bearer_token_and_request_id():
    seen = {}

    def handler(request):
        seen["auth"] = request.headers["Authorization"]
        seen["rid"] = request.headers.get("X-Request-Id")
        return httpx.Response(200, json={"ok": True})

    assert make_client(handler).get("/ping") == {"ok": True}
    assert seen["auth"] == "Bearer token"
    assert seen["rid"]


def test_retries_429_then_succeeds():
    calls = {"n": 0}

    def handler(request):
        calls["n"] += 1
        if calls["n"] < 3:
            return httpx.Response(429, headers={"Retry-After": "0"})
        return httpx.Response(200, json={"ok": True})

    assert make_client(handler).get("/x") == {"ok": True}
    assert calls["n"] == 3


def test_does_not_retry_401():
    calls = {"n": 0}

    def handler(request):
        calls["n"] += 1
        return httpx.Response(401, json={"detail": "Invalid token"})

    with pytest.raises(ApiError) as exc:
        make_client(handler).get("/x")
    assert exc.value.status == 401
    assert calls["n"] == 1


def test_gives_up_after_max_retries_on_500():
    calls = {"n": 0}

    def handler(request):
        calls["n"] += 1
        return httpx.Response(500)

    with pytest.raises(ApiError) as exc:
        make_client(handler, max_retries=2).get("/x")
    assert exc.value.status == 500
    assert calls["n"] == 3


def test_timeout_raises_api_error():
    def handler(request):
        raise httpx.ReadTimeout("slow", request=request)

    with pytest.raises(ApiError, match="timeout"):
        make_client(handler, max_retries=1).get("/x")


def test_paginate_follows_cursor():
    pages = {
        None: {"data": [{"id": 1}, {"id": 2}], "next_cursor": "c2"},
        "c2": {"data": [{"id": 3}], "next_cursor": None},
    }

    def handler(request):
        return httpx.Response(200, json=pages[request.url.params.get("cursor")])

    ids = [r["id"] for r in make_client(handler).paginate("/v1/events")]
    assert ids == [1, 2, 3]
