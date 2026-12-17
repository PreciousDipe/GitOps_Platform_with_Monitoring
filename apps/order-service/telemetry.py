import json
import logging
import os
import sys
import time
from datetime import datetime, timezone

from fastapi import FastAPI, Request, Response
from opentelemetry import trace
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

SERVICE = os.getenv("OTEL_SERVICE_NAME", "unknown")
SKIP = {"/health", "/metrics"}

REQUESTS = Counter("http_requests", "HTTP requests handled", ["method", "route", "code"])
DURATION = Histogram(
    "http_request_duration_seconds",
    "HTTP request duration in seconds",
    ["method", "route", "code"],
    buckets=[0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
)


class JsonFormatter(logging.Formatter):
    def format(self, record):
        ctx = trace.get_current_span().get_span_context()
        entry = {
            "time": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname.lower(),
            "service": SERVICE,
            "msg": record.getMessage(),
            "trace_id": format(ctx.trace_id, "032x") if ctx.is_valid else None,
            "span_id": format(ctx.span_id, "016x") if ctx.is_valid else None,
            **getattr(record, "fields", {}),
        }
        if record.exc_info:
            entry["error"] = self.formatException(record.exc_info)
        return json.dumps(entry, separators=(",", ":"))


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
log = logging.getLogger(SERVICE)
log.addHandler(handler)
log.setLevel(os.getenv("LOG_LEVEL", "info").upper())
log.propagate = False


def instrument(app: FastAPI):
    @app.get("/metrics", include_in_schema=False)
    def metrics():
        return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)

    @app.middleware("http")
    async def observe(request: Request, call_next):
        if request.url.path in SKIP:
            return await call_next(request)
        start = time.perf_counter()
        status = 500
        try:
            response = await call_next(request)
            status = response.status_code
            return response
        finally:
            seconds = time.perf_counter() - start
            route = request.scope.get("route")
            labels = {"method": request.method, "route": route.path if route else "other", "code": str(status)}
            REQUESTS.labels(**labels).inc()
            DURATION.labels(**labels).observe(seconds)
            log.log(
                logging.ERROR if status >= 500 else logging.INFO,
                "request",
                extra={"fields": {"method": request.method, "route": labels["route"],
                                  "status": status, "duration_ms": round(seconds * 1000)}},
            )
