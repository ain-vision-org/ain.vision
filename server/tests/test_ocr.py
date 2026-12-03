from io import BytesIO
import subprocess
from unittest.mock import patch

from fastapi.testclient import TestClient
from PIL import Image
import pytest

from main import app
from ocr import OcrUnavailable, read_text

client = TestClient(app)
ENDPOINT = "/v1/ocr"


def image_data() -> bytes:
    image = Image.new("RGB", (80, 40), "white")
    output = BytesIO()
    image.save(output, "PNG")
    return output.getvalue()


def test_capabilities_have_honest_flags():
    data = client.get("/v1/capabilities").json()
    assert data["ocr"]["available"] is True
    assert data["assistant"]["available"] is False


def test_ocr_requires_consent():
    response = client.post(ENDPOINT, content=image_data(), headers={"content-type": "image/png"})
    assert response.status_code == 403


def test_ocr_refuses_invalid_mime_type():
    response = client.post(ENDPOINT, content=b"hi", headers={
        "x-ain-consent": "yes", "content-type": "text/plain"
    })
    assert response.status_code == 415


def test_ocr_refuses_corrupt_image():
    response = client.post(ENDPOINT, content=b"not image", headers={
        "x-ain-consent": "yes", "content-type": "image/png"
    })
    assert response.status_code == 422


def test_ocr_refuses_large_image():
    response = client.post(ENDPOINT, content=b"x" * (2 * 1024 * 1024 + 1), headers={
        "x-ain-consent": "yes", "content-type": "image/png"
    })
    assert response.status_code == 413


def test_ocr_returns_text_without_persisting():
    with patch("main.read_text", return_value="مرحبا AIN") as parser:
        response = client.post(ENDPOINT, content=image_data(), headers={
            "x-ain-consent": "yes", "content-type": "image/png"
        })
    assert response.status_code == 200
    assert response.json() == {"text": "مرحبا AIN", "language": "ara+eng"}
    parser.assert_called_once()


def test_supported_image_can_be_read_by_ocr():
    result = subprocess.CompletedProcess([], 0, stdout=" عين\n".encode())
    with patch("ocr.subprocess.run", return_value=result) as engine:
        assert read_text(image_data()) == "عين"
    args, kwargs = engine.call_args
    assert args[0] == ["tesseract", "stdin", "stdout", "-l", "ara+eng", "--psm", "6"]
    with Image.open(BytesIO(kwargs["input"])) as processed:
        assert processed.size == (80, 40)
    assert kwargs["stderr"] == subprocess.DEVNULL
    assert kwargs["timeout"] == 8
    assert kwargs["check"] is True


def test_ocr_engine_timeout_is_reported_as_unavailable():
    with patch("ocr.subprocess.run", side_effect=subprocess.TimeoutExpired("tesseract", 8)):
        with pytest.raises(OcrUnavailable, match="ocr_unavailable"):
            read_text(image_data())
