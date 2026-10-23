import importlib
import re

from fastapi.testclient import TestClient

import main


def test_health_ok():
    response = TestClient(main.app).get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok", "version": main.VERSION}


def test_health_has_no_secrets_or_model_names():
    body = TestClient(main.app).get("/health").text
    assert "gemini" not in body.lower()
    assert not re.search(r"AIza[0-9A-Za-z_\-]{35}", body)


def test_starts_without_api_key(monkeypatch):
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)
    reloaded = importlib.reload(main)
    assert TestClient(reloaded.app).get("/health").status_code == 200


def test_api_docs_are_off():
    client = TestClient(main.app)
    for path in ("/docs", "/redoc", "/openapi.json"):
        assert client.get(path).status_code == 404
