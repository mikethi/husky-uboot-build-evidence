#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

REPO="$HOME/husky-uboot-build-evidence"
EXPECTED="https://github.com/mikethi/husky-uboot-build-evidence.git"

fail() { echo "ERROR: $*" >&2; exit 1; }

[[ $# -eq 1 ]] || fail "Usage: $0 /absolute/path/to/report.txt"
INPUT="$(realpath "$1")"
[[ -f "$INPUT" && -s "$INPUT" ]] || fail "Report missing or empty"
[[ "$INPUT" != "$REPO/"* ]] || fail "Input report must be outside evidence repo"
[[ -d "$REPO/.git" ]] || fail "Evidence repository missing"
[[ "$(git -C "$REPO" remote get-url origin)" == "$EXPECTED" ]] ||
  fail "Unexpected origin"
[[ "$(git -C "$REPO" branch --show-current)" == "main" ]] ||
  fail "Expected main branch"
git -C "$REPO" diff --cached --quiet ||
  fail "Staging area is not clean"

UTC="$(date -u +%Y%m%dT%H%M%SZ)"
NAME="$(basename "$INPUT")"
[[ "$NAME" =~ ^[A-Za-z0-9._-]+\.txt$ ]] || fail "Report filename must be a simple .txt filename"
REL="reports/$NAME"
DEST="$REPO/$REL"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

[[ ! -e "$DEST" ]] || fail "Destination already exists: $REL"

python3 - "$INPUT" "$TMP" <<'PY'
import pathlib, sys
src, dst = map(pathlib.Path, sys.argv[1:])
lines = [line.rstrip() for line in src.read_text(errors="replace").splitlines()]
out, blanks = [], 0
for line in lines:
    if not line:
        blanks += 1
        if blanks > 1:
            continue
    else:
        blanks = 0
    out.append(line)
dst.write_text("\n".join(out).rstrip() + "\n")
PY

echo "===== SENSITIVE MARKER SCAN ====="
if grep -Ein -- \
 '-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|tw_crypto_[A-Za-z0-9]+' \
 "$TMP"; then
  fail "Sensitive marker detected; nothing published"
else
  rc=$?
  [[ "$rc" -eq 1 ]] || fail "Sensitive-marker scan failed with grep status $rc"
fi
echo "SENSITIVE_MARKER_SCAN=PASS"

git -C "$REPO" fetch origin main
LOCAL="$(git -C "$REPO" rev-parse HEAD)"
REMOTE="$(git -C "$REPO" rev-parse origin/main)"
[[ "$LOCAL" == "$REMOTE" ]] || fail "Local main differs from origin/main"

mkdir -p "$REPO/reports"
install -m 600 "$TMP" "$DEST"
git -C "$REPO" add -- "$REL"

STAGED="$(git -C "$REPO" diff --cached --name-only)"
[[ "$STAGED" == "$REL" ]] || fail "Staged paths are not exactly the report"
git -C "$REPO" diff --cached --check
git -C "$REPO" commit -m "Add report $NAME"
git -C "$REPO" push origin main
git -C "$REPO" fetch origin main

LOCAL_AFTER="$(git -C "$REPO" rev-parse HEAD)"
REMOTE_AFTER="$(git -C "$REPO" rev-parse origin/main)"
[[ "$LOCAL_AFTER" == "$REMOTE_AFTER" ]] || fail "Remote verification mismatch"

echo "PUBLICATION=VERIFIED"
echo "COMMIT=$LOCAL_AFTER"
echo "REPORT=$REL"
sha256sum "$DEST"
echo "URL=https://github.com/mikethi/husky-uboot-build-evidence/blob/main/$REL"
