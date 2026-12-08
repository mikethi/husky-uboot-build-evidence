#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

ROOT="$HOME/husky-uboot-build-20261208T160633Z"
LOG="$ROOT/diagnosis-20261208T161618Z.txt"
SRC="$ROOT/source"

echo "===== HUSKY U-BOOT BUILD BLOCKER EVIDENCE ====="
echo "Snapshot: $SRC"
echo "Diagnostic: $LOG"

if [[ ! -d "$SRC" || ! -f "$LOG" ]]; then
    echo "ERROR: expected snapshot or diagnostic log missing"
    exit 1
fi

echo
echo "===== DIAGNOSTIC SECTIONS 1-7 ====="
sed -n '1,557p' "$LOG"

echo
echo "===== HUSKY BOARD SOURCE ====="
nl -ba "$SRC/board/google/husky/husky.c" | sed -n '1,240p'

echo
echo "===== HUSKY CONFIG HEADER ====="
nl -ba "$SRC/include/configs/husky.h" | sed -n '1,180p'

echo
echo "===== HUSKY KCONFIG ====="
nl -ba "$SRC/board/google/husky/Kconfig" | sed -n '1,200p'

echo
echo "===== HUSKY MAKEFILE ====="
nl -ba "$SRC/board/google/husky/Makefile" | sed -n '1,160p'

echo
echo "===== HUSKY DEFCONFIG ====="
nl -ba "$SRC/configs/husky_defconfig" | sed -n '1,220p'

echo
echo "===== CRT0 INIT RAM CONTEXT ====="
nl -ba "$SRC/arch/arm/lib/crt0_64.S" | sed -n '55,105p'

echo
echo "===== AVAILABLE U-BOOT COMMON HEADERS ====="
find "$SRC/include" -maxdepth 2 -type f \
    \( -name 'common.h' -o -name 'init.h' -o -name 'dm.h' \
       -o -name 'asm-generic' \) -print | sort

echo
echo "===== ORIGINAL SOURCE STATUS (READ ONLY) ====="
git -C /home/builder/uboot-husky-validation-20261207T144414Z/u-boot \
    status --short --branch

echo
echo "===== END ====="
