#!/usr/bin/env bash
# Zero-mock verification tests for fail-closed dr-pitr-drill.sh.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "=== 1. Bash syntax check ==="
bash -n "$SCRIPT_DIR/dr-pitr-drill.sh"

echo "=== 2. Reject invalid DR target ==="
if bash "$SCRIPT_DIR/dr-pitr-drill.sh" invalid-target "$TMP_DIR/out1" >/dev/null 2>&1; then
    echo "FAIL: dr-pitr-drill.sh accepted invalid target" >&2
    exit 1
fi

echo "=== 3. Fail closed when target container does not exist (no fake PASS report) ==="
if PAY_DB_CONTAINER="oenexa-nonexistent-dr-check" bash "$SCRIPT_DIR/dr-pitr-drill.sh" pay "$TMP_DIR/out2" >/dev/null 2>&1; then
    echo "FAIL: dr-pitr-drill.sh succeeded when container was absent!" >&2
    exit 1
fi
if [ -f "$TMP_DIR/out2/dr-drill-report.json" ]; then
    echo "FAIL: dr-pitr-drill.sh wrote a report despite failing closed!" >&2
    exit 1
fi

echo "ALL fail-closed DR drill tests PASSED."
