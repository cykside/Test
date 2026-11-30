# SPDX-License-Identifier: GPL-2.0-only
# Qualcomm builds this out of tree with a per-target
# config header (config/gki_bengaltouchconf.h); mirror that here.
#
# One source set, two buses: the I2C and the SPI halves of nt36xxx.c are
# selected by NVT_NT36XXX_SPI at compile time, so a kernel can only build one
# of them (Kconfig keeps the two options exclusive).
ccflags-y += -DCONFIG_TOUCHSCREEN_NT36XXX_LATE_EN=1

ifdef CONFIG_TOUCHSCREEN_NT36XXX_SPI
# surya: the no-flash NT36672C on qupv3_se0, host download over SPI
ccflags-y += -DNVT_NT36XXX_SPI
nt36xxx-spi-y := nt36xxx.o nt36xxx_fw_update.o nt36xxx_ext_proc.o
obj-$(CONFIG_TOUCHSCREEN_NT36XXX_SPI) += nt36xxx-spi.o
else
nt36xxx-i2c-y := nt36xxx.o nt36xxx_fw_update.o nt36xxx_ext_proc.o nt36xxx_mp_ctrlram.o
obj-$(CONFIG_TOUCHSCREEN_NT36XXX_I2C) += nt36xxx-i2c.o
endif
