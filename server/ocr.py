"""Arabic/English OCR using local open-source Tesseract (no cloud API)."""

from __future__ import annotations

from io import BytesIO

import pytesseract
from PIL import Image, ImageOps, UnidentifiedImageError

MAX_IMAGE_PIXELS = 8_000_000
MAX_TEXT_CHARS = 4000


class InvalidImage(ValueError):
    pass


class OcrUnavailable(RuntimeError):
    pass


def read_text(data: bytes) -> str:
    """Process one image entirely in memory; never persist input or output."""
    Image.MAX_IMAGE_PIXELS = MAX_IMAGE_PIXELS
    try:
        with Image.open(BytesIO(data)) as source:
            if source.format not in ("JPEG", "PNG", "WEBP"):
                raise InvalidImage("unsupported_image")
            if source.width * source.height > MAX_IMAGE_PIXELS:
                raise InvalidImage("image_too_large")
            image = ImageOps.exif_transpose(source).convert("RGB")
            image.thumbnail((1800, 1800))
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as exc:
        raise InvalidImage("invalid_image") from exc

    try:
        return pytesseract.image_to_string(
            image, lang="ara+eng", config="--psm 6", timeout=8
        ).strip()[:MAX_TEXT_CHARS]
    except (RuntimeError, pytesseract.TesseractError, pytesseract.TesseractNotFoundError) as exc:
        raise OcrUnavailable("ocr_unavailable") from exc
