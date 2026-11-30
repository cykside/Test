### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
# global properties
properties() { '
kernel.string=Surya 6.18 (clang 17) by cykside
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=surya
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties


### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

# boot shell variables
# surya: non-A/B, header v2 boot image, ramdisk and cmdline are the ROM's and
# stay as they are; only the kernel changes.
BLOCK=auto;
IS_SLOT_DEVICE=0;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# boot install
# Image.gz-dtb: the kernel as the stock boot image carries it (Image.gz with the
# DTB appended, BOARD_INCLUDE_DTB_IN_BOOTIMG). AK3 drops the stock kernel_dtb it
# unpacked so the repacked image uses this file as the whole kernel. The dtbo
# file in the zip root is flashed to the dtbo partition by write_boot, so ABL
# stops applying the ROM's 4.14 overlay on top of the new DTB.
dump_boot;
write_boot; # use flash_boot to skip ramdisk repack, e.g. for devices with init_boot ramdisk
## end boot install
