#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PYTHON_BIN="$ROOT_DIR/.venv/bin/python"
WRAPPER="$ROOT_DIR/tw_gtasks_sync_wrapper.py"

if [[ -f "$ROOT_DIR/.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT_DIR/.env"
fi

if [[ ! -x "$PYTHON_BIN" ]]; then
  echo "Missing virtualenv at $ROOT_DIR/.venv"
  echo "Run: $ROOT_DIR/scripts/bootstrap.sh"
  exit 1
fi

if [[ "${1:-}" == "--help" ]]; then
  exec "$PYTHON_BIN" "$WRAPPER" --help
fi

if [[ "${1:-}" == "--raw" ]]; then
  shift
  exec "$PYTHON_BIN" "$WRAPPER" "$@"
fi

GTASKS_LIST="${GTASKS_LIST:-My Tasks}"
RESOLUTION_STRATEGY="${RESOLUTION_STRATEGY:-MostRecentRS}"
SYNC_MODE="${SYNC_MODE:-all}"       # all | days
SYNC_DAYS="${SYNC_DAYS:-7}"
OAUTH_PORT="${OAUTH_PORT:-}"
GOOGLE_SECRET="${GOOGLE_SECRET:-}"

args=(-l "$GTASKS_LIST" -r "$RESOLUTION_STRATEGY")

if [[ "$SYNC_MODE" == "days" ]]; then
  args+=(--days "$SYNC_DAYS")
else
  args+=(--all)
fi

if [[ -n "$OAUTH_PORT" ]]; then
  args+=(--oauth-port "$OAUTH_PORT")
fi

if [[ -n "$GOOGLE_SECRET" ]]; then
  args+=(--google-secret "$GOOGLE_SECRET")
fi

exec "$PYTHON_BIN" "$WRAPPER" "${args[@]}"
