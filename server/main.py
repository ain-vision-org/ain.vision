"""AIN API: health plus opt-in local Arabic/English OCR."""

from __future__ import annotations

import threading
import time
from collections import deque

from fastapi import FastAPI, HTTPException, Request
from starlette.concurrency import run_in_threadpool

from config import load_settings
from ocr import InvalidImage, OcrUnavailable, read_text

VERSION = "0.2.0"
MAX_UPLOAD_BYTES = 2 * 1024 * 1024
_rate_lock = threading.Lock()
_recent_requests: dict[str, deque[float]] = {}
_global_requests: deque[float] = deque()
_ocr_slot = threading.BoundedSemaphore(1)

settings = load_settings()
app = FastAPI(title="Ain server", version=VERSION, docs_url=None, redoc_url=None, openapi_url=None)


@app.get("/health")
def health() -> dict:
    return {"status": "ok", "version": VERSION}


@app.get("/v1/capabilities")
def capabilities() -> dict:
    return {
        "ocr": {"available": True, "languages": ["ar", "en"], "engine": "tesseract"},
        "vision": {"available": False},
        "speech": {"available": False},
        "assistant": {"available": False},
    }


def _check_rate_limit(client_ip: str) -> None:
    """Small in-memory throttle to protect free-tier CPU, not a distributed quota."""
    now = time.monotonic()
    with _rate_lock:
        while _global_requests and _global_requests[0] <= now - 60:
            _global_requests.popleft()
        if len(_global_requests) >= 30:
            raise HTTPException(status_code=429, detail="rate_limited")
        for key, timestamps in list(_recent_requests.items()):
            while timestamps and timestamps[0] <= now - 60:
                timestamps.popleft()
            if not timestamps:
                del _recent_requests[key]
        individual = _recent_requests.setdefault(client_ip, deque())
        if len(individual) >= 6:
            raise HTTPException(status_code=429, detail="rate_limited")
        individual.append(now)
        _global_requests.append(now)


@app.post("/v1/ocr")
async def ocr(request: Request) -> dict:
    """POST a JPEG/PNG/WebP image as raw body; explicit consent header required."""
    if request.headers.get("x-ain-consent") != "yes":
        raise HTTPException(status_code=403, detail="consent_required")
    if request.headers.get("content-type", "").split(";")[0].strip() not in (
        "image/jpeg", "image/png", "image/webp", "application/octet-stream"
    ):
        raise HTTPException(status_code=415, detail="unsupported_media_type")
    if request.headers.get("content-length", "").isdigit() and int(
        request.headers["content-length"]
    ) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail="image_too_large")
    client_ip = request.client.host if request.client else "unknown"
    _check_rate_limit(client_ip)
    payload = bytearray()
    async for chunk in request.stream():
        if len(payload) + len(chunk) > MAX_UPLOAD_BYTES:
            raise HTTPException(status_code=413, detail="image_too_large")
        payload.extend(chunk)
    if not payload:
        raise HTTPException(status_code=400, detail="empty_image")
    if not _ocr_slot.acquire(blocking=False):
        raise HTTPException(status_code=503, detail="ocr_busy")
    try:
        try:
            content = await run_in_threadpool(read_text, bytes(payload))
        except InvalidImage as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from exc
        except OcrUnavailable as exc:
            raise HTTPException(status_code=503, detail=str(exc)) from exc
    finally:
        _ocr_slot.release()
    return {"text": content, "language": "ara+eng"}
