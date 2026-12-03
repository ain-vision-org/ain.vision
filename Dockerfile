# Render deployment entrypoint for the AIN monorepo.
# Render currently builds from the repository root (Docker context: .).
# Keep dependencies and application code in server/ as the source of truth.
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080

WORKDIR /app
COPY server/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY server/main.py server/config.py server/settings.toml ./

RUN useradd --create-home --uid 10001 ain
USER ain

EXPOSE 8080
CMD ["sh", "-c", "exec uvicorn main:app --host 0.0.0.0 --port ${PORT}"]
