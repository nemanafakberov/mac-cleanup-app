#!/usr/bin/env bash
# Собирает MacCleanup.app (см. build-app.sh) и ставит его в /Applications.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT_DIR/scripts/build-app.sh"

echo "→ Обновление /Applications/MacCleanup.app…"
pkill -x MacCleanup 2>/dev/null || true
sleep 0.3
rm -rf /Applications/MacCleanup.app
ditto "$ROOT_DIR/dist/MacCleanup.app" /Applications/MacCleanup.app

echo "✓ Готово! Запускаю MacCleanup…"
open /Applications/MacCleanup.app
