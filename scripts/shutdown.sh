#!/bin/bash
# shutdown.sh — Gracefully save and stop the Project Zomboid server.
#
# Saves the world via RCON, waits for the save to finish, then asks the server
# to quit. Falls back to SIGTERM if RCON is unavailable or fails.
set -euo pipefail

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [shutdown] $*"; }

RCON_PORT="${RCON_PORT:-27015}"
RCON_PASSWORD="${RCON_PASSWORD:-}"
PID_FILE="/data/.pz_server.pid"

rcon() {
    python3 /app/scripts/rcon.py --host 127.0.0.1 \
        --port "${RCON_PORT}" --password "${RCON_PASSWORD}" "$@"
}

fallback_sigterm() {
    if [ -f "${PID_FILE}" ]; then
        log "Sending SIGTERM to PZ server (PID $(cat "${PID_FILE}"))..."
        kill -TERM "$(cat "${PID_FILE}")" 2>/dev/null || true
    else
        log "WARNING: PID file not found — cannot signal server"
    fi
}

if [ -n "${RCON_PASSWORD}" ]; then
    if rcon save; then
        log "World saved — waiting 10s before quit..."
        sleep 10
        log "Sending RCON quit..."
        if rcon quit; then
            exit 0
        fi
        log "WARNING: RCON quit failed — falling back to SIGTERM"
    else
        log "WARNING: RCON save failed — falling back to SIGTERM"
    fi
else
    log "RCON_PASSWORD not set — falling back to SIGTERM"
fi

fallback_sigterm
