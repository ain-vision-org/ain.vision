"""سيرفر عين (T04): /health بس. الشغل الحقيقي في T16."""

from fastapi import FastAPI

from config import load_settings

VERSION = "0.1.0"

# بيتقري وقت التشغيل عشان لو ملف الإعدادات فيه غلط السيرفر مايقومش.
settings = load_settings()

app = FastAPI(title="Ain server", version=VERSION, docs_url=None, redoc_url=None, openapi_url=None)


@app.get("/health")
def health() -> dict:
    return {"status": "ok", "version": VERSION}
