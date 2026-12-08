#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
REPORTS="$ROOT/reports"

[[ $# -ge 1 ]] || {
    echo "Usage: run-and-publish.sh /path/to/script [arguments...]"
    exit 2
}

TARGET="$(realpath "$1")"
shift
[[ -f "$TARGET" ]] || {
    echo "ERROR: script not found: $TARGET"
    exit 1
}

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
NAME="$(basename "$TARGET" | sed 's/[^A-Za-z0-9_.-]/_/g')"
mkdir -p "$REPORTS"
LOG="$REPORTS/${NAME%.sh}-${STAMP}.txt"

echo "=================================================="
echo "HUSKY DIAGNOSTIC RUNNER"
echo "=================================================="
echo "ACTION: Script: $TARGET"
echo "ACTION: Live output and report: $LOG"
echo "ACTION: Starting execution"
echo "--------------------------------------------------"

set +e
bash "$TARGET" "$@" 2>&1 | tee "$LOG"
RC=${PIPESTATUS[0]}
set -e

printf '\nSCRIPT_EXIT_CODE=%s\n' "$RC" | tee -a "$LOG"

echo "--------------------------------------------------"
echo "ACTION: Publish captured report"
"$ROOT/scripts/publish-report.sh" "$LOG"

echo "ACTION: Report published"
echo "REPORT: $LOG"
echo "SCRIPT_EXIT_CODE=$RC"
echo "=================================================="

exit "$RC"
