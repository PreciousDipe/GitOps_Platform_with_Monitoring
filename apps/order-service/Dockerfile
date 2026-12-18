FROM python:3.13.18-slim AS deps
RUN python -m venv /venv
WORKDIR /build
COPY requirements.txt .
RUN /venv/bin/pip install --no-cache-dir -r requirements.txt

FROM python:3.13.18-slim
ENV PATH=/venv/bin:$PATH \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    OTEL_PYTHON_EXCLUDED_URLS=health,metrics
COPY --from=deps /venv /venv
WORKDIR /app
COPY main.py telemetry.py ./
USER 10001:10001
EXPOSE 8084
CMD ["opentelemetry-instrument", "uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8084", "--no-access-log"]
