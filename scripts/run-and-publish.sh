#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $# -ge 1 ]] || {
    echo "Usage: run-and-publish.sh /path/to/script [arguments...]"
    exit 2
}

TARGET="$(realpath "$1")"
shift
[[ -f "$TARGET" ]] || { echo "Script not found"; exit 1; }

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
NAME="$(basename "$TARGET" | sed 's/[^A-Za-z0-9_.-]/_/g')"
LOG="$ROOT/reports/${NAME%.sh}-${STAMP}.txt"

set +e
bash "$TARGET" "$@" > "$LOG" 2>&1
RC=$?
set -e

printf '\nSCRIPT_EXIT_CODE=%s\n' "$RC" >> "$LOG"

echo "Execution output saved: $LOG"

"$ROOT/scripts/publish-report.sh" "$LOG"

echo "Original script exit code: $RC"
exit "$RC"
