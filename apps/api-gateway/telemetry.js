const client = require('prom-client');
const { trace } = require('@opentelemetry/api');

const SERVICE = process.env.OTEL_SERVICE_NAME || 'unknown';
const SKIP = new Set(['/health', '/metrics']);

client.collectDefaultMetrics();

const requests = new client.Counter({
  name: 'http_requests_total',
  help: 'HTTP requests handled',
  labelNames: ['method', 'route', 'code'],
});

const duration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request duration in seconds',
  labelNames: ['method', 'route', 'code'],
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
});

function log(level, msg, fields = {}, span = trace.getActiveSpan()) {
  const ctx = span?.spanContext();
  process.stdout.write(JSON.stringify({
    time: new Date().toISOString(),
    level,
    service: SERVICE,
    msg,
    trace_id: ctx?.traceId,
    span_id: ctx?.spanId,
    ...fields,
  }) + '\n');
}

function instrument(app) {
  app.get('/metrics', async (req, res) => {
    res.type(client.register.contentType).send(await client.register.metrics());
  });

  app.use((req, res, next) => {
    if (SKIP.has(req.path)) return next();
    const span = trace.getActiveSpan();
    const end = duration.startTimer();
    res.on('finish', () => {
      const route = req.route ? req.baseUrl + req.route.path : req.baseUrl || 'other';
      const labels = { method: req.method, route, code: res.statusCode };
      requests.inc(labels);
      const seconds = end(labels);
      log(res.statusCode >= 500 ? 'error' : 'info', 'request', {
        method: req.method,
        route,
        status: res.statusCode,
        duration_ms: Math.round(seconds * 1000),
      }, span);
    });
    next();
  });
}

module.exports = { log, instrument };
