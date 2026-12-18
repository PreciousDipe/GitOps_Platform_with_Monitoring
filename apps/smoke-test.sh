#!/usr/bin/env bash
# Runs against `docker compose up`: checks every service, then places a real order end to end.
set -euo pipefail

GATEWAY=http://localhost:3000
declare -A PORTS=(
  [frontend]=8080 [api-gateway]=3000 [catalog-service]=8081 [inventory-service]=8082
  [cart-service]=8083 [order-service]=8084 [payment-service]=8085 [shipping-service]=8086
)

fail() { echo "FAIL: $*" >&2; exit 1; }

echo "Waiting for every service to answer /health"
for svc in "${!PORTS[@]}"; do
  for _ in $(seq 1 90); do
    curl -fs "http://localhost:${PORTS[$svc]}/health" >/dev/null && break
    sleep 2
  done
  curl -fs "http://localhost:${PORTS[$svc]}/health" >/dev/null || fail "$svc /health"
  echo "ok: $svc /health"
done

echo "Placing an order through the gateway"
products=$(curl -fs "$GATEWAY/api/products")
[ "$(jq length <<<"$products")" -gt 0 ] || fail "catalog returned no products"
curl -fs "http://localhost:8080/api/categories" >/dev/null || fail "frontend proxy to the gateway"

product=$(jq -c '.[2]' <<<"$products")
order=""
for attempt in 1 2 3 4 5; do
  sid="smoke-$attempt-$RANDOM"
  curl -fs -X POST "$GATEWAY/api/cart/$sid/items" -H 'content-type: application/json' \
    -d "$(jq -c '{productId: .id, name: .name, priceCents: .price_cents, quantity: 1}' <<<"$product")" >/dev/null \
    || fail "add to cart"
  response=$(curl -s -w '\n%{http_code}' -X POST "$GATEWAY/api/checkout" -H 'content-type: application/json' \
    -d "{\"sessionId\":\"$sid\",\"customerName\":\"Smoke Test\",\"email\":\"smoke@example.com\",\"address\":\"1 Test Road\"}")
  code=$(tail -n1 <<<"$response")
  if [ "$code" = 201 ]; then order=$(head -n -1 <<<"$response"); break; fi
  echo "checkout attempt $attempt returned $code (payment declines 5% of the time), retrying"
done
[ -n "$order" ] || fail "checkout never succeeded"

order_id=$(jq -r .orderId <<<"$order")
tracking_id=$(jq -r .trackingId <<<"$order")
curl -fs "$GATEWAY/api/orders/$order_id" >/dev/null || fail "get order $order_id"
curl -fs "$GATEWAY/api/tracking/$tracking_id" >/dev/null || fail "track $tracking_id"
echo "ok: order $order_id placed and tracked"

echo "Checking /metrics and trace_id in the logs"
for svc in "${!PORTS[@]}"; do
  curl -fs "http://localhost:${PORTS[$svc]}/metrics" | grep '^http_requests_total' >/dev/null || fail "$svc /metrics has no http_requests_total"
  docker compose logs --no-log-prefix "$svc" | grep '"trace_id":"[0-9a-f]\{32\}"' >/dev/null || fail "$svc logs have no trace_id"
  echo "ok: $svc metrics and trace_id"
done

echo "All checks passed"
