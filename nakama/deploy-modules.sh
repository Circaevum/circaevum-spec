#!/usr/bin/env bash
# Deploy Circaevum Nakama Lua modules to the production droplet.
#
# Usage (from CIR repo root):
#   ./yang/spec/nakama/deploy-modules.sh
#   ./yang/spec/nakama/deploy-modules.sh --check
#
# Env overrides:
#   DROPLET_SSH=root@142.93.251.136
#   REMOTE_MODULES_DIR=/root/modules
#   COMPOSE_FILE=/root/docker-compose-postgres.yml

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
MODULES_SRC="$ROOT/yang/spec/nakama/modules"
DROPLET_SSH="${DROPLET_SSH:-root@142.93.251.136}"
REMOTE_MODULES_DIR="${REMOTE_MODULES_DIR:-/root/modules}"
COMPOSE_FILE="${COMPOSE_FILE:-/root/docker-compose-postgres.yml}"

MODULES=(
  calendars.lua
  garmin_ingest.lua
  google_calendar_ingest.lua
  integration_ingest.lua
)

log() { printf '[nakama-deploy] %s\n' "$*"; }

if [[ "${1:-}" == "--check" ]]; then
  log "Remote module list on $DROPLET_SSH:"
  ssh "$DROPLET_SSH" "ls -la $REMOTE_MODULES_DIR/*.lua 2>/dev/null || true"
  log "Registered RPCs (from recent nakama logs):"
  ssh "$DROPLET_SSH" "docker-compose -f $COMPOSE_FILE logs --tail 80 nakama 2>/dev/null | grep -E 'Found runtime modules|Registered Lua runtime RPC' || true"
  exit 0
fi

log "Backing up remote modules…"
ssh "$DROPLET_SSH" "mkdir -p $REMOTE_MODULES_DIR && ts=\$(date +%Y%m%d-%H%M%S); for f in $REMOTE_MODULES_DIR/*.lua; do [ -f \"\$f\" ] && cp \"\$f\" \"\${f}.bak.\$ts\"; done"

log "Uploading modules from $MODULES_SRC …"
for f in "${MODULES[@]}"; do
  src="$MODULES_SRC/$f"
  if [[ ! -f "$src" ]]; then
    log "SKIP missing $f"
    continue
  fi
  scp "$src" "$DROPLET_SSH:$REMOTE_MODULES_DIR/$f"
  log "  → $f"
done

log "Recreating Nakama container…"
ssh "$DROPLET_SSH" "cd /root && docker-compose -f docker-compose-postgres.yml up -d --force-recreate nakama"

log "Waiting for Nakama…"
sleep 4

log "Startup modules + RPCs:"
ssh "$DROPLET_SSH" "docker-compose -f $COMPOSE_FILE logs --tail 40 nakama 2>/dev/null | grep -E 'Found runtime modules|Registered Lua runtime RPC function invocation.*(garmin_ingest|google_calendar_ingest|integration_ingest)' || true"

log "Done. Run smoke test:"
log "  NAKAMA_HOST=142.93.251.136 NAKAMA_HTTP_KEY=... ./yang/spec/nakama/smoke-integration-ingest.sh"
