#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:-dist/Notch.app}"
log="$(mktemp)"
pid=""
cleanup() {
  if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; fi
  cat "$log"
  rm -f "$log"
}
trap cleanup EXIT
"$APP/Contents/MacOS/NotchMac" --check-launch >"$log" 2>&1 &
pid=$!
for i in {1..20}; do
  if ! kill -0 "$pid" 2>/dev/null; then break; fi
  sleep 1
done
if kill -0 "$pid" 2>/dev/null; then echo "Timed out before or during main"; exit 1; fi
wait "$pid"
pid=""
grep -q 'launch check passed' "$log"
"$APP/Contents/MacOS/NotchMac" --smoke-test >>"$log" 2>&1 &
pid=$!
for i in {1..30}; do
  if ! kill -0 "$pid" 2>/dev/null; then break; fi
  sleep 1
done
if kill -0 "$pid" 2>/dev/null; then echo "Timed out during GUI startup"; exit 1; fi
wait "$pid"
pid=""
grep -q 'smoke test passed' "$log"
