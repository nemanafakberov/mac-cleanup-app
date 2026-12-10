#!/usr/bin/env bash
# Builds MacCleanup.app (see build-app.sh) and installs it into /Applications.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT_DIR/scripts/build-app.sh"

echo "→ Updating /Applications/MacCleanup.app…"
pkill -x MacCleanup 2>/dev/null || true
sleep 0.3
rm -rf /Applications/MacCleanup.app
ditto "$ROOT_DIR/dist/app.noindex/MacCleanup.app" /Applications/MacCleanup.app

echo "✓ Done! Launching MacCleanup…"
open /Applications/MacCleanup.app
