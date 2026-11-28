#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/env.sh"

if [[ ! -f "$MIAOU_ROOT/server/.env" ]]; then
  cp "$MIAOU_ROOT/server/.env.example" "$MIAOU_ROOT/server/.env"
  printf 'Created server/.env. Add your DeepSeek API key, then run this script again.\n'
  exit 1
fi

pnpm --dir "$MIAOU_ROOT/server" dev &
SERVER_PID=$!

for _ in {1..40}; do
  if curl --silent --fail "http://127.0.0.1:8787/health" >/dev/null; then
    break
  fi
  sleep 0.5
done

if ! curl --silent --fail "http://127.0.0.1:8787/health" >/dev/null; then
  printf 'Backend did not become healthy on port 8787. Check server/.env and the process output above.\n' >&2
  kill "$SERVER_PID" 2>/dev/null || true
  exit 1
fi

# Development runs the bare executable: it has no bundled service, so it talks
# to the dev server above at 127.0.0.1:8787.
swift build --package-path "$MIAOU_ROOT/apps/macos"
"$MIAOU_ROOT/apps/macos/.build/debug/MiaoU" &
APP_PID=$!

cleanup() {
  kill "$APP_PID" "$SERVER_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

printf 'MiaoU is running against the dev server. Press Ctrl+C here to stop both.\n'
wait "$SERVER_PID"
