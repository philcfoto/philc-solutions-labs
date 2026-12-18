"""Week 4: a resilient REST API client.

Features worth talking through in an interview:
- bearer-token auth read from the environment (never hard-coded)
- timeouts on every request
- retries with exponential backoff + jitter for 429 and 5xx only,
  honouring the Retry-After header
- no retries for other 4xx: they are the caller's bug and will not fix themselves
- cursor pagination as a generator
- structured logs with the request id, so failures can be traced
"""
from __future__ import annotations

import logging
import random
import time
import uuid
from collections.abc import Iterator
from typing import Any

import httpx

log = logging.getLogger(__name__)

RETRYABLE_STATUS = {429, 500, 502, 503, 504}


class ApiError(Exception):
    """Raised for any non-successful response after retries are exhausted."""

    def __init__(self, status: int | None, message: str, request_id: str, body: str = ""):
        super().__init__(f"[{status}] {message} (request_id={request_id})")
        self.status = status
        self.request_id = request_id
        self.body = body


class ApiClient:
    def __init__(
        self,
        base_url: str,
        token: str,
        *,
        timeout: float = 10.0,
        max_retries: int = 4,
        backoff_base: float = 0.5,
        transport: httpx.BaseTransport | None = None,
        sleep=time.sleep,
    ):
        self.max_retries = max_retries
        self.backoff_base = backoff_base
        self._sleep = sleep  # injectable so tests don't actually wait
        self._client = httpx.Client(
            base_url=base_url.rstrip("/"),
            headers={"Authorization": f"Bearer {token}", "Accept": "application/json"},
            timeout=timeout,
            transport=transport,
        )

    def close(self) -> None:
        self._client.close()

    def __enter__(self) -> "ApiClient":
        return self

    def __exit__(self, *exc) -> None:
        self.close()

    # ------------------------------------------------------------------
    def _backoff(self, attempt: int, retry_after: str | None) -> float:
        if retry_after:
            try:
                return float(retry_after)
            except ValueError:
                pass
        return self.backoff_base * (2**attempt) + random.uniform(0, self.backoff_base)

    def request(self, method: str, path: str, **kwargs: Any) -> Any:
        request_id = str(uuid.uuid4())
        headers = {"X-Request-Id": request_id, **kwargs.pop("headers", {})}

        for attempt in range(self.max_retries + 1):
            start = time.perf_counter()
            try:
                resp = self._client.request(method, path, headers=headers, **kwargs)
            except httpx.TimeoutException as exc:
                log.warning("timeout method=%s path=%s attempt=%d request_id=%s", method, path, attempt, request_id)
                if attempt == self.max_retries:
                    raise ApiError(None, f"timeout after {attempt + 1} attempts", request_id) from exc
                self._sleep(self._backoff(attempt, None))
                continue
            except httpx.TransportError as exc:
                # DNS failure, connection refused, TLS error: usually config, not transient
                raise ApiError(None, f"transport error: {exc}", request_id) from exc

            elapsed_ms = (time.perf_counter() - start) * 1000
            log.info(
                "method=%s path=%s status=%d ms=%.0f attempt=%d request_id=%s",
                method, path, resp.status_code, elapsed_ms, attempt, request_id,
            )

            if resp.is_success:
                return resp.json() if resp.content else None

            if resp.status_code in RETRYABLE_STATUS and attempt < self.max_retries:
                wait = self._backoff(attempt, resp.headers.get("Retry-After"))
                log.warning("retrying status=%d in %.2fs request_id=%s", resp.status_code, wait, request_id)
                self._sleep(wait)
                continue

            raise ApiError(resp.status_code, _describe(resp.status_code), request_id, resp.text[:500])

        raise ApiError(None, "retries exhausted", request_id)  # pragma: no cover

    def get(self, path: str, **kwargs: Any) -> Any:
        return self.request("GET", path, **kwargs)

    def paginate(self, path: str, params: dict | None = None, page_size: int = 100) -> Iterator[dict]:
        """Yield every record across all pages using cursor pagination.

        Expects responses shaped like {"data": [...], "next_cursor": "abc" | null}.
        """
        params = dict(params or {}, limit=page_size)
        page = 0
        while True:
            body = self.get(path, params=params)
            page += 1
            records = body.get("data", [])
            log.debug("page=%d records=%d", page, len(records))
            yield from records
            cursor = body.get("next_cursor")
            if not cursor:
                break
            params["cursor"] = cursor


def _describe(status: int) -> str:
    return {
        400: "bad request: check the payload and parameters",
        401: "unauthorised: token missing, wrong or expired",
        403: "forbidden: token is valid but lacks permission/scope",
        404: "not found: wrong path, id or API version",
        409: "conflict: duplicate or out-of-date resource",
        422: "validation failed: payload shape or types are wrong",
        429: "rate limited: retries exhausted",
    }.get(status, "server error" if status >= 500 else "request failed")
