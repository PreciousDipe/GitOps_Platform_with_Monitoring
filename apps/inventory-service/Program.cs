using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text.Json;
using OpenTelemetry.Trace;
using Prometheus;

var builder = WebApplication.CreateBuilder(args);
builder.Logging.ClearProviders();
builder.Logging.AddJsonConsole();

var service = Environment.GetEnvironmentVariable("OTEL_SERVICE_NAME") ?? "inventory-service";
var skip = new HashSet<string> { "/health", "/metrics" };

builder.Services.AddOpenTelemetry().WithTracing(t => t
    .AddAspNetCoreInstrumentation(o => o.Filter = ctx => !skip.Contains(ctx.Request.Path.Value ?? ""))
    .AddOtlpExporter());

var app = builder.Build();

var requests = Metrics.CreateCounter("http_requests_total", "HTTP requests handled", "method", "route", "code");
var duration = Metrics.CreateHistogram("http_request_duration_seconds", "HTTP request duration in seconds",
    new HistogramConfiguration
    {
        LabelNames = ["method", "route", "code"],
        Buckets = [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5]
    });

app.Use(async (ctx, next) =>
{
    if (skip.Contains(ctx.Request.Path.Value ?? "")) { await next(); return; }
    var start = Stopwatch.GetTimestamp();
    var failed = false;
    try { await next(); }
    catch { failed = true; throw; }
    finally
    {
        var seconds = Stopwatch.GetElapsedTime(start).TotalSeconds;
        var status = failed ? 500 : ctx.Response.StatusCode;
        var route = (ctx.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText ?? "other";
        requests.WithLabels(ctx.Request.Method, route, status.ToString()).Inc();
        duration.WithLabels(ctx.Request.Method, route, status.ToString()).Observe(seconds);
        Console.WriteLine(JsonSerializer.Serialize(new
        {
            time = DateTime.UtcNow.ToString("o"),
            level = status >= 500 ? "error" : "info",
            service,
            msg = "request",
            trace_id = Activity.Current?.TraceId.ToHexString(),
            span_id = Activity.Current?.SpanId.ToHexString(),
            method = ctx.Request.Method,
            route,
            status,
            duration_ms = Math.Round(seconds * 1000)
        }));
    }
});

// seeded stock per product id
var stock = new ConcurrentDictionary<long, int>(new Dictionary<long, int>
{
    [1] = 14, [2] = 6, [3] = 25, [4] = 2, [5] = 5, [6] = 11, [7] = 6, [8] = 2,
    [9] = 4, [10] = 9, [11] = 7, [12] = 30, [13] = 18, [14] = 3, [15] = 40,
    [16] = 22, [17] = 15, [18] = 8
});

app.MapGet("/health", () => Results.Ok(new { status = "ok", service = "inventory-service" }));
app.MapMetrics();

app.MapGet("/stock", () =>
    Results.Ok(stock.Select(kv => new { productId = kv.Key, quantity = kv.Value })));

app.MapGet("/stock/{id:long}", (long id) =>
    stock.TryGetValue(id, out var qty)
        ? Results.Ok(new { productId = id, quantity = qty })
        : Results.NotFound(new { error = "unknown product" }));

app.MapPost("/reserve", (ReserveRequest req) =>
{
    if (!stock.TryGetValue(req.ProductId, out var available))
        return Results.NotFound(new { error = "unknown product" });
    if (available < req.Quantity)
        return Results.Conflict(new { error = "insufficient stock", available });
    stock[req.ProductId] = available - req.Quantity;
    return Results.Ok(new { productId = req.ProductId, reserved = req.Quantity, remaining = stock[req.ProductId] });
});

app.MapPost("/restock", (ReserveRequest req) =>
{
    stock.AddOrUpdate(req.ProductId, req.Quantity, (_, cur) => cur + req.Quantity);
    return Results.Ok(new { productId = req.ProductId, quantity = stock[req.ProductId] });
});

app.Run("http://0.0.0.0:8082");

record ReserveRequest(long ProductId, int Quantity);
