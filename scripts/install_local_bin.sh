#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN_DIR="${HOME}/bin"
TARGET="${BIN_DIR}/tw_gtasks_sync_portable"

mkdir -p "$BIN_DIR"
ln -sf "$ROOT_DIR/scripts/sync_tasks.sh" "$TARGET"

echo "Installed launcher: $TARGET"
