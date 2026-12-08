#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# ============================================================
# HUSKY U-BOOT BUILD STARTER
#
# READ-ONLY SOURCE POLICY:
# - Existing source trees are never modified.
# - Existing dirty and untracked work is preserved in a snapshot.
# - Build output is written to a new, separate directory.
#
# DEVICE POLICY:
# - No device connection or device commands.
# - No flashing, rebooting, partition writes, or storage changes.
#
# GIT POLICY:
# - No checkout, reset, clean, merge, rebase, stage, commit,
#   push, publish, or upload.
# ============================================================

SRC="$HOME/uboot-husky-validation-20261207T144414Z/u-boot"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
ROOT="$HOME/husky-uboot-build-$STAMP"
SNAP="$ROOT/source"
OUT="$ROOT/output"
LOG="$ROOT/build-$STAMP.txt"
MANIFEST="$ROOT/source-sha256.txt"
CHARTER="$ROOT/PROJECT-CHARTER.md"

mkdir -p "$ROOT"
chmod 700 "$ROOT"
exec > >(tee -a "$LOG") 2>&1

log() { printf '[%s] %s\n' "$(date -u +%FT%TZ)" "$*"; }
die() { log "ERROR: $*"; exit 1; }

log "HUSKY U-BOOT BUILD START"
log "Source: $SRC"
log "Workspace: $ROOT"
log "Log: $LOG"
log "Policy: local-only; no Git mutations; no device access."

[[ -d "$SRC/.git" ]] || die "Expected Git source tree not found: $SRC"
[[ -f "$SRC/Makefile" ]] || die "U-Boot Makefile missing."
[[ -f "$SRC/configs/husky_defconfig" ]] || die "husky_defconfig missing."
[[ -d "$SRC/board/google/husky" ]] || die "Husky board directory missing."
[[ -f "$SRC/include/configs/husky.h" ]] || die "Husky configuration header missing."

command -v git >/dev/null || die "git is required."
command -v make >/dev/null || die "make is required."
command -v tar >/dev/null || die "tar is required."
command -v sha256sum >/dev/null || die "sha256sum is required."
command -v aarch64-linux-gnu-gcc >/dev/null ||
    die "aarch64-linux-gnu-gcc not found; install/check the AArch64 cross-toolchain."

[[ ! -e "$SNAP" && ! -e "$OUT" ]] ||
    die "Snapshot or output directory already exists."

log "===== ORIGINAL SOURCE IDENTITY ====="
git -C "$SRC" rev-parse HEAD
git -C "$SRC" branch --show-current || true
git -C "$SRC" describe --always --dirty || true
git -C "$SRC" remote -v || true

log "===== ORIGINAL SOURCE STATUS (PRESERVE ALL) ====="
git -C "$SRC" status --short --branch

log "===== REQUIRED HUSKY FILES ====="
find "$SRC/board/google/husky" -maxdepth 3 -type f -print | sort
ls -l "$SRC/configs/husky_defconfig" "$SRC/include/configs/husky.h"

log "===== SNAPSHOT SOURCE WITHOUT .GIT ====="
mkdir -p "$SNAP"
tar -C "$SRC" --exclude='./.git' -cf - . | tar -C "$SNAP" -xf -

log "===== VERIFY SNAPSHOT FILES ====="
[[ -f "$SNAP/Makefile" ]] || die "Snapshot Makefile missing."
[[ -f "$SNAP/configs/husky_defconfig" ]] || die "Snapshot defconfig missing."
[[ -d "$SNAP/board/google/husky" ]] || die "Snapshot board directory missing."
[[ -f "$SNAP/include/configs/husky.h" ]] || die "Snapshot config header missing."

(
    cd "$SNAP"
    find . -type f -print0 |
        sort -z |
        xargs -0 -r sha256sum
) > "$MANIFEST"

log "Snapshot file count: $(find "$SNAP" -type f | wc -l)"
log "Snapshot manifest: $MANIFEST"
log "Manifest SHA256: $(sha256sum "$MANIFEST" | awk '{print $1}')"

log "===== WRITE PROJECT CHARTER ====="
cat > "$CHARTER" <<'CHARTER_EOF'
# Husky U-Boot Project Charter

## Target
- Google Pixel 8 Pro (Husky)
- Google Tensor G3 / Zuma / GS301
- UFS host: 0x13200000
- Device compatibility: google,zuma-husky
- Device tree: exynos/google/zuma-husky.dtb

## Project objective
Build a Husky-aware U-Boot environment that can discover and select
supported operating systems and recovery environments without taking
ownership of Android's secure boot or persistent slot management.

## Initial implementation sequence
1. Establish a reproducible ARM64 U-Boot build.
2. Confirm Husky board initialization and device-tree integration.
3. Bring up UFS safely: clocks, reset, VCC, reference clock,
   PHY, sysreg and Zuma CAL integration.
4. Add read-only UFS discovery and partition inspection.
5. Add a boot-target/manifest model.
6. Add Omamobile/Omarchy boot support.
7. Investigate OrangeFox Husky recovery boot support.
8. Add additional Linux, Android guest/virtualization and emulator
   launch options only after the physical boot paths are stable.

## Omamobile source of truth
Use the Omamobile Husky device files as the OS/device contract:
- device/husky/device.conf
- device/husky/UFS-PLAN.md
- device/husky/NOTES.md

Important device contract:
- COMPATIBLE: google,zuma-husky
- DTB: exynos/google/zuma-husky.dtb
- DTBO board ID: 0x40206
- DTBO board revision: 0x10000
- Android 16/17 retail DTBO entry noted as 8
- UFS: 2 lanes, HS-G4
- UFS host: 0x13200000

Omamobile's Linux UFS_RW allowlist is NOT a U-Boot write policy.
U-Boot must remain read-only.

## OrangeFox recovery reference
Use the Husky source:
https://github.com/Trijal08/twrp_device_google_shusky

Treat it as a recovery implementation reference, not proof of
compatibility with every current Android/vendor_boot release.

The reference places recovery resources in vendor_boot and uses
a separately supplied kernel. Inspect the actual image header,
vendor ramdisk table and fragment metadata before implementing
a recovery boot target. Do not assume a standalone recovery.img.

Do not wholesale import or execute vendorsetup.sh.
Do not automatically invoke recovery wipe, format, reflash,
slot-switching or custom installer functionality.

## UFS and storage safety
- No writes to userdata, metadata, RPMB, devinfo, GPT, misc,
  boot-LU attributes, slot metadata or fuses.
- Do not change bBootLunEn.
- Do not alter ABL retry counters or Android active-slot state.
- Do not enable UFS RPMB support for this boot manager.
- Do not expose generic SCSI write, erase, UNMAP or block-write
  functionality through the OS-selection interface.
- Controller initialization register writes are distinct from
  filesystem, partition, SCSI and RPMB data writes.
- Treat all discovered storage as read-only.

## Android and recovery boundaries
- Preserve the existing Android AVB/ABL secure boot chain.
- Do not replace Trusty, Titan, GSA or firmware responsibilities.
- Recovery userspace handles Android data decryption.
- U-Boot does not bypass FBE or manufacture encryption keys.
- Never assume an arbitrary Android image can run on physical
  Husky hardware or be automatically emulated with exact hardware.

## Build and repository safety
- Local-only development.
- No staging, commits, pushes, uploads or publication.
- Never overwrite or discard existing dirty/untracked work.
- Use isolated build output directories.
- Keep timestamped logs and SHA256 manifests.
- No phone access, flashing or rebooting during this build stage.

## Evidence classification
Every hardware or firmware conclusion must be marked:
- CONFIRMED
- SUPPORTED
- HYPOTHESIS
- NOT ESTABLISHED

Do not turn an untested UFS hibern8 or system-suspend path into
a claimed working feature. Husky G3 U5/U6 remain untested in the
referenced Omamobile UFS plan.
CHARTER_EOF

log "Charter: $CHARTER"
sha256sum "$CHARTER"

log "===== TOOLCHAIN ====="
aarch64-linux-gnu-gcc --version | head -n 1
make --version | head -n 1

log "===== CONFIGURE HUSKY DEFCONFIG ====="
mkdir -p "$OUT"
make -C "$SNAP" \
    O="$OUT" \
    ARCH=arm \
    CROSS_COMPILE=aarch64-linux-gnu- \
    husky_defconfig

[[ -f "$OUT/.config" ]] || die "Configuration did not produce .config."
cp "$OUT/.config" "$ROOT/husky.config"
sha256sum "$ROOT/husky.config"

log "===== BUILD U-BOOT ====="
JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
(( JOBS > 8 )) && JOBS=8
(( JOBS < 1 )) && JOBS=1

log "Build parallelism: $JOBS"
make -C "$SNAP" \
    O="$OUT" \
    ARCH=arm \
    CROSS_COMPILE=aarch64-linux-gnu- \
    -j"$JOBS"

log "===== BUILD OUTPUT INVENTORY ====="
find "$OUT" -maxdepth 3 -type f \
    \( -name 'u-boot*' -o -name '*.dtb' -o -name '*.map' \) \
    -printf '%p %s bytes\n' | sort || true

log "===== BUILD ARTIFACT HASHES ====="
find "$OUT" -maxdepth 3 -type f \
    \( -name 'u-boot' -o -name 'u-boot.bin' -o -name 'u-boot.dtb' \
       -o -name 'u-boot-nodtb.bin' -o -name 'u-boot.map' \) \
    -print0 | sort -z | xargs -0 -r sha256sum

log "===== VERIFY ORIGINAL SOURCE STATUS UNCHANGED ====="
git -C "$SRC" status --short --branch

log "===== BUILD SUMMARY ====="
log "Workspace: $ROOT"
log "Source snapshot: $SNAP"
log "Build output: $OUT"
log "Project charter: $CHARTER"
log "Source manifest: $MANIFEST"
log "Execution log: $LOG"
log "BUILD COMPLETED"
