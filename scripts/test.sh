#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/env.sh"

pnpm --dir "$MIAOU_ROOT/server" test
pnpm --dir "$MIAOU_ROOT/server" typecheck
swift test --package-path "$MIAOU_ROOT/apps/macos"
