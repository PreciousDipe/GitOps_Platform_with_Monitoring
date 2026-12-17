require 'sinatra'
require 'json'
require 'securerandom'
require 'time'
require 'opentelemetry/sdk'
require 'opentelemetry/exporter/otlp'
require 'opentelemetry/instrumentation/sinatra'
require 'prometheus/client'
require 'prometheus/middleware/exporter'

OpenTelemetry::SDK.configure do |c|
  c.use 'OpenTelemetry::Instrumentation::Rack', { untraced_endpoints: ['/health', '/metrics'] }
  c.use 'OpenTelemetry::Instrumentation::Sinatra'
end

SERVICE = ENV.fetch('OTEL_SERVICE_NAME', 'payment-service')
SKIP = ['/health', '/metrics'].freeze
$stdout.sync = true

registry = Prometheus::Client.registry
REQUESTS = registry.counter(:http_requests_total, docstring: 'HTTP requests handled',
                                                  labels: %i[method route code])
DURATION = registry.histogram(:http_request_duration_seconds, docstring: 'HTTP request duration in seconds',
                                                              labels: %i[method route code],
                                                              buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5])

use Prometheus::Middleware::Exporter

set :bind, '0.0.0.0'
set :host_authorization, { permitted_hosts: [] }
set :port, ENV.fetch('PORT', 8085)
set :logging, false

def log(level, msg, fields = {})
  ctx = OpenTelemetry::Trace.current_span.context
  puts JSON.generate({
    time: Time.now.utc.iso8601(3),
    level: level,
    service: SERVICE,
    msg: msg,
    trace_id: ctx.valid? ? ctx.hex_trace_id : nil,
    span_id: ctx.valid? ? ctx.hex_span_id : nil
  }.merge(fields))
end

before do
  @started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

after do
  next if SKIP.include?(request.path_info)

  seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started
  route = env['sinatra.route']&.split(' ', 2)&.last || 'other'
  labels = { method: request.request_method, route: route, code: response.status.to_s }
  REQUESTS.increment(labels: labels)
  DURATION.observe(seconds, labels: labels)
  log(response.status >= 500 ? 'error' : 'info', 'request',
      method: request.request_method, route: route, status: response.status, duration_ms: (seconds * 1000).round)
end

get '/health' do
  json_response(status: 'ok', service: 'payment-service')
end

post '/charge' do
  payload = JSON.parse(request.body.read) rescue {}
  amount = payload['amountCents'].to_i
  halt 400, json_response(error: 'amountCents required') if amount <= 0

  # simulate processing latency and occasional declines (nice for traces)
  sleep(rand(0.02..0.15))
  if rand < 0.05
    halt 402, json_response(status: 'declined', reason: 'card_declined')
  end

  json_response(
    status: 'approved',
    transactionId: "TXN-#{SecureRandom.hex(6).upcase}",
    amountCents: amount,
    currency: payload.fetch('currency', 'USD')
  )
end

def json_response(hash)
  content_type :json
  hash.to_json
end
