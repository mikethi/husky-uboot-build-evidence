#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
REPORTS="$ROOT/reports"

[[ $# -eq 1 ]] || {
    echo "Usage: publish-report.sh /path/to/report.txt"
    exit 2
}

SOURCE="$(realpath "$1")"
[[ -f "$SOURCE" ]] || { echo "Report not found"; exit 1; }
[[ "$SOURCE" == *.txt ]] || { echo "Only .txt reports accepted"; exit 1; }

mkdir -p "$REPORTS"
DEST="$REPORTS/$(basename "$SOURCE")"

if [[ "$SOURCE" != "$DEST" ]]; then
    [[ ! -e "$DEST" ]] || {
        echo "Destination already exists: $DEST"
        exit 1
    }
    cp -- "$SOURCE" "$DEST"
fi

# Fail closed on common credential/private-key patterns.
if grep -aEin \
 'gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|authorization:[[:space:]]*bearer|password[[:space:]]*[:=]' \
 "$DEST"; then
    echo "STOP: possible credential detected. Report NOT published."
    exit 1
fi

cd "$ROOT"
git add -- "$DEST"
git -c core.whitespace=-blank-at-eol diff --cached --check
git commit -m "Add diagnostic report: $(basename "$DEST")"
git push origin main

echo "Published: $DEST"
