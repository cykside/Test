#!/bin/bash
# Build the surya (POCO X3 NFC, sdmmagpie) kernel and package it for the device.
#
# Same procedure as build-violet.sh: gki_defconfig + arch/arm64/configs/vendor/
# surya.config with clang 17 (AOSP clang-r487747c) and LLVM=1, Image.gz + the
# surya DTB/overlay. On top of that it packs what the phone needs to boot the
# result:
#
#   dist/Image.gz-dtb   Image.gz with the DTB appended (header v2 boot image,
#                       BOARD_INCLUDE_DTB_IN_BOOTIMG)
#   dist/dtbo.img       our overlay as a dtbo image (BOARD_KERNEL_SEPARATED_DTBO)
#   dist/*.zip          AnyKernel3 zip with both; flashes over any ROM's boot
#                       image, keeps its ramdisk
#
# Usage: ./build-surya.sh [--no-zip]
#   --no-zip  only build, do not package.
#
# Environment:
#   CLANG     directory with bin/clang (default: ../toolchain/clang-r487747c)
#   JOBS      make -j (default: nproc)
#   OUT       output directory (default: ../out-surya, outside the tree)
set -euo pipefail

SRC=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-$SRC/../out-surya}
CLANG=${CLANG:-$SRC/../toolchain/clang-r487747c}
JOBS=${JOBS:-$(nproc)}
ZIP=1
for arg in "$@"; do
  case $arg in
    --no-zip) ZIP=0 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

[ -x "$CLANG/bin/clang" ] || { echo "clang not found: $CLANG/bin/clang (set CLANG=...)" >&2; exit 1; }
export PATH="$CLANG/bin:$PATH"
export KBUILD_BUILD_HOST=${KBUILD_BUILD_HOST:-localhost}
# AOSP's prebuilt bison runs a hard-coded /usr/bin/m4; when there is none use
# the m4 from PATH
if [ ! -x /usr/bin/m4 ] && command -v m4 >/dev/null 2>&1; then export M4=$(command -v m4); fi

M="make -C $SRC O=$OUT ARCH=arm64 LLVM=1 LLVM_IAS=1"
CFG=$SRC/arch/arm64/configs
# The per-dtb goals go through the dts Makefile's "vendor" subdir entry, so
# the qcom Makefile applies (DTC_NO_SYMBOLS, the dtbo-check merged DTB).
DTBDIR=arch/arm64/boot/dts/vendor/qcom
DTB=vendor/qcom/surya-sdmmagpie.dtb
DTBO=vendor/qcom/surya-sdmmagpie-overlay.dtbo
# the DTB with the overlay applied, build-time check that the two still fit
DTBCHECK=vendor/qcom/surya-sdmmagpie-dtbo-check.dtb

echo "==> clang: $($CLANG/bin/clang --version | head -1)"
echo "==> out:   $OUT"
mkdir -p "$OUT"

echo "==> config: gki_defconfig + vendor/surya.config"
$M gki_defconfig
$M olddefconfig                       # resolved GKI config, for the module check
cp "$OUT/.config" "$OUT/.config.gki"
$SRC/scripts/kconfig/merge_config.sh -m -O "$OUT" "$OUT/.config" \
  "$CFG/vendor/surya.config" >/dev/null
$M olddefconfig

# "make kernelrelease" just echoes include/config/kernel.release, which a
# fresh output directory still carries from gki_defconfig (LOCALVERSION
# "-4k"); regenerate it first so the name has the merged CONFIG_LOCALVERSION.
KVER=$($M -s include/config/kernel.release >/dev/null && cat "$OUT/include/config/kernel.release")
echo "==> kernel release: $KVER"
for c in KASAN UBSAN WERROR DEBUG_INFO_NONE RUST SCHED_WALT; do
  printf '==> %-20s %s\n' "CONFIG_$c:" "$(grep -E "^CONFIG_$c=" "$OUT/.config" || echo n)"
done
# Nothing here builds or packages modules, so an =m symbol is simply absent
# from the kernel. List the ones the fragment (or the defaults it pulls in)
# adds on top of the GKI config; the ones GKI itself has are expected.
MODS=$(comm -13 <(grep -E '^CONFIG_[A-Z0-9_]+=m$' "$OUT/.config.gki" | sort) \
               <(grep -E '^CONFIG_[A-Z0-9_]+=m$' "$OUT/.config" | sort) || true)
if [ -n "$MODS" ]; then
  echo "!! modules added by surya.config (not packaged, build them in instead):"
  echo "$MODS" | sed 's/^/     /'
fi

echo "==> build (-j$JOBS)"
$M -j"$JOBS" Image.gz "$DTB" "$DTBO" "$DTBCHECK"

[ "$ZIP" = 1 ] || { echo "==> done (no packaging)"; exit 0; }

DIST=$OUT/dist
rm -rf "$DIST"
mkdir -p "$DIST"
# The kernel as the boot image carries it: Image.gz + DTB appended.
cat "$OUT/arch/arm64/boot/Image.gz" "$OUT/$DTBDIR/surya-sdmmagpie.dtb" > "$DIST/Image.gz-dtb"
# Our overlay as a dtbo image for the dtbo partition.
python3 "$SRC/packaging/mkdtboimg.py" create "$DIST/dtbo.img" \
  "$OUT/$DTBDIR/surya-sdmmagpie-overlay.dtbo"
cp "$OUT/.config" "$DIST/surya.config"

# AnyKernel3 zip, staged outside the tree: AK3 itself, the kernel and the dtbo
# image in the zip root (AK3 flashes whatever "Image.gz-dtb" / "dtbo" it finds
# there), and the kernel.string updated to this build.
AK=$OUT/anykernel
rm -rf "$AK"
cp -a "$SRC/AnyKernel3" "$AK"
rm -rf "$AK/.git" "$AK/.gitignore" "$AK"/Image* "$AK/dtbo"
cp "$DIST/Image.gz-dtb" "$AK/"
cp "$DIST/dtbo.img" "$AK/dtbo"
sed -i "s|^kernel.string=.*|kernel.string=Surya ${KVER} (clang 17) by cykside|" "$AK/anykernel.sh"

NAME=surya-${KVER}-AnyKernel3.zip
python3 - "$AK" "$DIST/$NAME" <<'EOF'
import os, sys, zipfile
root, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for dp, dn, fn in os.walk(root):
        dn.sort()
        for f in sorted(fn):
            p = os.path.join(dp, f)
            zi = zipfile.ZipInfo.from_file(p, os.path.relpath(p, root))
            with open(p, 'rb') as fh:
                z.writestr(zi, fh.read(), compresslevel=9)
print("wrote", out)
EOF

echo "==> artifacts:"
ls -l "$DIST" | sed 's/^/     /'
echo "==> install: copy the zip to the phone and flash it from TWRP, or"
echo "    'adb push $NAME /sdcard/' then recovery -> Install. It replaces the"
echo "    kernel in the current boot image and flashes dtbo.img to the dtbo"
echo "    partition; the ROM's ramdisk and cmdline are kept."
