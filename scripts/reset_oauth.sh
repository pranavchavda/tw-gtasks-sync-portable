#!/usr/bin/env bash
set -euo pipefail

TOKEN_FILE="${HOME}/.gtasks_credentials.pickle"

if [[ ! -f "$TOKEN_FILE" ]]; then
  echo "No token file found at $TOKEN_FILE"
  exit 0
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_FILE="${TOKEN_FILE}.bak-${STAMP}"
mv "$TOKEN_FILE" "$BACKUP_FILE"
echo "Moved stale token to: $BACKUP_FILE"
