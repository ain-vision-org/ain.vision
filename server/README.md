# AIN FastAPI server

Deployed to Render Free using the repository-root `Dockerfile`. No GPU, database or paid AI API is required for OCR.

## Endpoints
- `GET /health`: service health/version
- `GET /v1/capabilities`: supported and unavailable capabilities
- `POST /v1/ocr`: Arabic/English OCR using open-source Tesseract.

### OCR request
Send a JPEG/PNG/WebP image as a **raw request body** (maximum 2 MiB). Set `Content-Type: image/jpeg` (or corresponding image type) and `X-AIN-Consent: yes` **only after** the user explicitly authorizes sending the photo online.

```bash
curl -X POST https://ain-vision.onrender.com/v1/ocr \
  -H "X-AIN-Consent: yes" \
  -H "Content-Type: image/jpeg" \
  --data-binary @example.jpg
```

Response: `{"text":"...","language":"ara+eng"}`. Blank text means OCR could not detect readable text. This is literal OCR transcription, not verified medicine information or dosage advice, navigation guidance, or scene understanding.

The service uses a basic in-memory request throttle and one concurrent OCR process. Rate limits are best-effort and local to the process. The OCR subprocess times out after eight seconds. It receives image bytes on standard input and returns text on standard output. Render records request metadata. The Flutter camera screen sends one frame when the user requests a reading and has enabled sharing.

## Development
```bash
cd server
pip install -r requirements-dev.txt
pytest
uvicorn main:app --reload
```

Arabic and English OCR require system packages `tesseract-ocr`, `tesseract-ocr-ara` and `tesseract-ocr-eng`; both Dockerfiles install them. Without the OCR engine the endpoint reports 503.

The server provides no speech or assistant endpoints. The Flutter application handles supported commands and uses the device's speech services.
