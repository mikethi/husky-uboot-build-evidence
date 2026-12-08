#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

ROOT="$HOME/husky-uboot-build-20261208T160633Z"
SRC="$ROOT/source"
PROJECT="$HOME/pmos-husky-local/pmos-husky"
LOG="$ROOT/next-fix-inspection-$(date -u +%Y%m%dT%H%M%SZ).txt"

if [[ ! -d "$SRC/arch/arm" || ! -f "$SRC/arch/arm/lib/crt0_64.S" ]]; then
    echo "ERROR: expected U-Boot snapshot not found: $SRC" >&2
    exit 1
fi

exec > >(tee "$LOG") 2>&1

section() { printf '\n===== %s =====\n' "$1"; }

search() {
    local pattern="$1"
    shift
    for path in "$@"; do
        [[ -e "$path" ]] || continue
        grep -RInE \
            --exclude-dir=.git \
            --exclude='*.o' \
            --exclude='*.a' \
            --exclude='*.so' \
            "$pattern" "$path" 2>/dev/null || true
    done
}

echo "READ ONLY — NO SOURCE EDITS, BUILDS, DEVICE ACCESS OR GIT MUTATIONS"
echo "UTC: $(date -u +%FT%TZ)"
echo "U-Boot snapshot: $SRC"
echo "Project source: $PROJECT"

section "1. ALL DEFINITIONS AND USES OF INITIAL STACK SYMBOLS"
search 'SYS_INIT_SP_ADDR|CFG_SYS_INIT_RAM_ADDR|CFG_SYS_INIT_RAM_SIZE|CFG_SYS_INIT_SP_OFFSET|CONFIG_SYS_INIT_SP|CONFIG_INIT_SP_RELATIVE|HAVE_INIT_STACK' \
    "$SRC/arch/arm" "$SRC/include" "$SRC/configs" "$SRC/board/google/husky"

section "2. ARM64 STARTUP AND STACK CONFIGURATION CONTEXT"
sed -n '1,180p' "$SRC/arch/arm/lib/crt0_64.S"
grep -RInE 'SYS_INIT_SP_ADDR|CFG_SYS_INIT_RAM|CONFIG_SYS_INIT_SP' \
    "$SRC/arch/arm/include" "$SRC/arch/arm/Kconfig" "$SRC/arch/arm/Makefile" \
    "$SRC/include" 2>/dev/null || true

section "3. HUSKY DRAM MAP AND SECURE CARVE-OUT EVIDENCE"
search 'HUSKY_DRAM|SECURE_DRAM|0x88800000|0x92800000|0x80000000|memory@80000000|reg = <.*80000000' \
    "$PROJECT" "$HOME/pmos_build_ws" "$HOME/omamobile" \
    "$HOME/derekross/omamobile" 2>/dev/null | head -n 500

section "4. HUSKY DEVICE TREE MEMORY NODES"
find "$PROJECT" "$HOME/omamobile/device/husky" \
    -type f \( -name '*.dts' -o -name '*.dtsi' -o -name '*.cfg' -o -name '*.md' \) \
    -print 2>/dev/null |
while IFS= read -r file; do
    if grep -qEi 'memory@|device_type.*memory|dram|secure.*dram|reserved-memory' "$file"; then
        echo "--- $file"
        grep -nEi -C 3 'memory@|device_type.*memory|dram|secure.*dram|reserved-memory' "$file" |
            head -n 180
    fi
done

section "5. REQUIRED HUSKY C FUNCTION DECLARATIONS"
search 'dram_init[[:space:]]*\\(|dram_init_banksize[[:space:]]*\\(|ft_board_setup[[:space:]]*\\(|fdt_fixup_memory_banks|DECLARE_GLOBAL_DATA_PTR|ARRAY_SIZE' \
    "$SRC/include" "$SRC/arch/arm/include" "$SRC/board" \
    "$SRC/lib" "$SRC/drivers"

section "6. AVAILABLE HEADER DECLARATIONS"
for h in \
    "$SRC/include/init.h" \
    "$SRC/include/fdt_support.h" \
    "$SRC/include/asm-generic/global_data.h" \
    "$SRC/arch/arm/include/asm/global_data.h" \
    "$SRC/include/linux/kernel.h" \
    "$SRC/include/linux/types.h"; do
    [[ -f "$h" ]] || continue
    echo "--- $h"
    grep -nE 'dram_init|dram_init_banksize|ft_board_setup|fdt_fixup_memory_banks|DECLARE_GLOBAL_DATA_PTR|ARRAY_SIZE|struct bd_info|typedef.*u64' "$h" |
        head -n 100 || true
done

section "7. BOARD CONFIG AND DEFCONFIG CURRENT CONTENT"
for f in \
    "$SRC/include/configs/husky.h" \
    "$SRC/configs/husky_defconfig" \
    "$SRC/board/google/husky/husky.c" \
    "$SRC/board/google/husky/Kconfig" \
    "$SRC/board/google/husky/Makefile"; do
    [[ -f "$f" ]] || continue
    echo "--- $f"
    nl -ba "$f" | head -n 180
done

section "8. SNAPSHOT AND ORIGINAL SOURCE IDENTITIES"
git -C "$SRC" rev-parse HEAD 2>/dev/null || true
git -C "$SRC" status --short 2>/dev/null || true
git -C "$PROJECT" rev-parse HEAD 2>/dev/null || true
git -C "$PROJECT" status --short 2>/dev/null || true

section "9. OUTPUT LOG"
echo "$LOG"
sha256sum "$LOG"
echo "===== END ====="
