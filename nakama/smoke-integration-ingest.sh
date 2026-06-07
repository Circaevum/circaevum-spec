#!/usr/bin/env bash
# Smoke-test integration_ingest RPC (server http_key required).
#
#   export NAKAMA_HOST=142.93.251.136
#   export NAKAMA_HTTP_KEY=your_http_key
#   export INTEGRATION_INGEST_SECRET=optional_if_set_on_server
#   ./yang/spec/nakama/smoke-integration-ingest.sh

set -euo pipefail

HOST="${NAKAMA_HOST:-142.93.251.136}"
PORT="${NAKAMA_PORT:-7350}"
HTTP_KEY="${NAKAMA_HTTP_KEY:-defaulthttpkey}"
SECRET="${INTEGRATION_INGEST_SECRET:-}"
FAKE_USER="${NAKAMA_TEST_USER_ID:-00000000-0000-0000-0000-000000000001}"

URL="http://${HOST}:${PORT}/v2/rpc/integration_ingest?http_key=${HTTP_KEY}&unwrap=true"

BODY=$(cat <<EOF
{
  "secret": "${SECRET}",
  "integrationId": "google_calendar",
  "nakamaUserId": "${FAKE_USER}",
  "collection": "events",
  "key": "smoke-test-$(date +%s)",
  "value": {
    "id": "smoke-test",
    "summary": "integration_ingest smoke test",
    "circaevumSource": "google"
  }
}
EOF
)

echo "POST $URL"
RESP=$(curl -sS -w "\nHTTP_CODE:%{http_code}" -X POST "$URL" \
  -H "Content-Type: application/json" \
  -d "$BODY")
CODE=$(echo "$RESP" | tail -1 | sed 's/HTTP_CODE://')
BODY_OUT=$(echo "$RESP" | sed '$d')
echo "HTTP $CODE"
echo "$BODY_OUT"

if echo "$BODY_OUT" | grep -q '"error".*RPC function not found'; then
  echo "FAIL: integration_ingest not registered"
  exit 1
fi

if echo "$BODY_OUT" | grep -q '"ok":true'; then
  echo "OK: integration_ingest responded"
  exit 0
fi

echo "NOTE: non-ok body may be expected (bad secret, fake user, etc.) if RPC exists"
if echo "$BODY_OUT" | grep -q '"error"'; then
  echo "RPC reachable; check secret / payload"
  exit 0
fi

exit 1
