# SPDX-License-Identifier: GPL-3.0-only
#
# NES emulator benchmark: FCEUmm's emulation core, fetched by
# tools/fetch_fceumm.sh, driven by main.cpp in place of FCEUmm's libretro
# driver, with a cartridge image built in; on the AE350 it shows the game on
# HDMI.
#
#   make ROM=<file.nes>         AE350 program, build/firmware/apps/nes_bench/
#   make ROM=<file.nes> host    the same program for this PC, in host/ there
#   make PLAY=1                 the playable program, build/firmware/apps/nes_play/
#   make PLAY=1 DIAG=1          it with HDMI diagnostics, build/firmware/apps/nes_diag/
#
# FRAMES=<n> and INPUT="<script>" replace the defaults in main.cpp, and
# PALETTE=<n> the palette it starts with, an index into the names
# tools/gen_fceumm_palettes.py lists (0, FCEUmm's own, by default); the
# PLAY=1 build takes the palette from the host instead. STATE=<n> saves a
# state before frame n, loads it when the run ends and plays the frames
# after it again, failing unless their checksums are the run's own.
# PLAY=1 builds the playable version instead (AE350 only), with the Wii
# Classic Controllers as players 1 and 2 and the sound on the I2S2; it has
# no cartridge built in and takes one over the UART when it starts.
# MCACHE=<mask> sets those mcache_ctl bits for the run (AE350 only), and
# OPT=<flags> replaces -O2 (rt.mk); give such builds their own BUILD=<dir>.
# The programs contain the core and are GPL-2.0 (third_party/fceumm/Copying);
# with the cartridge image built in they are for local use only.

APP     := nes_bench
ifeq ($(PLAY),1)
# The boot ROM's receiver, unchanged, takes the cartridge, and cart_zip.c
# unpacks one sent as a .zip.
SOURCES := main.cpp ../../boot/load.c cart_zip.c
CPPFLAGS += -I../../boot
else
SOURCES := main.cpp rom.S
endif

FCEU_DIR := $(abspath ../../../third_party/fceumm)
ifeq ($(wildcard $(FCEU_DIR)/Makefile.common),)
$(error FCEUmm not found in $(FCEU_DIR): run tools/fetch_fceumm.sh)
endif
# Upstream's unix build (Makefile.libretro) without the NTSC filter and
# HD texture packs, and without its libretro driver, whose place main.cpp
# takes: the core's 8-bit picture is shown as it is, with no conversion.
CORE_DIR    := $(FCEU_DIR)/src
HAVE_NTSC   := 0
HAVE_HDPACK := 0
include $(FCEU_DIR)/Makefile.common

LIB_SOURCES  := $(filter-out $(CORE_DIR)/drivers/libretro/libretro.c \
                             $(CORE_DIR)/drivers/libretro/libretro_dipswitch.c,$(SOURCES_C))
# fceu_settings.c reaches into the core's FSettings, so it is built with the
# core's own flags.
LIB_SOURCES  += $(abspath fceu_settings.c)
ifeq ($(PLAY),1)
# libretro-common's raw DEFLATE decoder, MIT, for cart_zip.c; upstream builds
# it only with the HD texture packs, which are left out.
LIB_SOURCES  += $(CORE_DIR)/drivers/libretro/libretro-common/encodings/encoding_deflate.c
CPPFLAGS     += -I$(CORE_DIR)/drivers/libretro/libretro-common/include
endif
LIB_CPPFLAGS := $(COREDEFINES) -DNDEBUG $(INCFLAGS)

ifeq ($(PLAY),1)
ifeq ($(DIAG),1)
BUILD ?= $(abspath ../../../build/firmware/apps/nes_diag)
else
BUILD ?= $(abspath ../../../build/firmware/apps/nes_play)
endif
endif
# A save state's header names the core it came from: the first 32 bits of the
# FCEUmm commit tools/fetch_fceumm.sh pins, and a checksum of the patch series.
FCEUMM_COMMIT8 := $(shell sed -n 's/^commit=\(........\).*/\1/p' ../../../tools/fetch_fceumm.sh)
PATCH_SUM := $(shell cat ../../../patches/fceumm/*.patch | cksum | cut -d' ' -f1)
APP_DEFS := $(if $(filter 1,$(PLAY)),-DNES_PLAY) \
            $(if $(filter 1,$(DIAG)),-DNES_DIAG) \
            $(if $(FRAMES),-DNES_FRAMES=$(FRAMES)) \
            $(if $(INPUT),-DNES_INPUT='"$(INPUT)"') \
            $(if $(MCACHE),-DNES_MCACHE=$(MCACHE)) \
            $(if $(PALETTE),-DNES_PALETTE=$(PALETTE)) \
            $(if $(STATE),-DNES_STATE=$(STATE)) \
            -DNES_FCEUMM_COMMIT=0x$(FCEUMM_COMMIT8)u -DNES_PATCH_SUM=$(PATCH_SUM)u
CPPFLAGS += $(APP_DEFS)

include ../../rt/rt.mk

# The preset palettes, taken from FCEUmm's libretro driver, which is not
# built: generated beside the program, since they are the core's, not ours.
PALETTES := $(BUILD)/fceumm_palettes.h
CPPFLAGS += -I$(BUILD)
$(PALETTES): $(CORE_DIR)/drivers/libretro/libretro.c $(ROOT)/tools/gen_fceumm_palettes.py
	@mkdir -p $(dir $@)
	python3 -I $(ROOT)/tools/gen_fceumm_palettes.py $< -o $@
$(call objects,main.cpp): $(PALETTES)

ifeq ($(PLAY),1)
# The font of the notices over the game, the desk layer's.
NOTICE_FONT := $(BUILD)/notice_font.h
$(NOTICE_FONT): $(ROOT)/fpga/ae350_soc/desk_font.hex $(ROOT)/tools/gen_notice_font.py
	@mkdir -p $(dir $@)
	python3 -I $(ROOT)/tools/gen_notice_font.py $< -o $@
$(call objects,main.cpp): $(NOTICE_FONT)
endif

# FRAMES, INPUT, PALETTE and the rest are defines, so a change to them alone
# would leave main.cpp's object stale: the options are kept in a file that is
# rewritten only when they change, and both builds of main.cpp depend on it.
DEFS_STAMP := $(BUILD)/app_defs
ifneq ($(file <$(DEFS_STAMP)),$(APP_DEFS))
$(shell mkdir -p $(BUILD))
$(file >$(DEFS_STAMP),$(APP_DEFS))
endif
$(call objects,main.cpp): $(DEFS_STAMP)

ifneq ($(PLAY),1)
ASFLAGS += -DNES_ROM_FILE='"$(BUILD)/rom.nes"'
$(call objects,rom.S): $(BUILD)/rom.nes
endif

# Copied so that the image path may hold spaces, and only when it changes.
$(BUILD)/rom.nes: FORCE
	@test -n "$(ROM)" || { echo "set ROM=<file.nes>" >&2; exit 1; }
	@mkdir -p $(dir $@)
	@cmp -s "$(ROM)" $@ || cp "$(ROM)" $@

# The PC build: the same sources with the host compiler.
HOST     := $(BUILD)/host
HOST_CC  ?= gcc
HOST_CXX ?= g++
host_object = $(patsubst $(ROOT)/%,$(HOST)/obj/%.o,$(abspath $(1)))
HOST_LIB_OBJECTS := $(foreach s,$(LIB_SOURCES),$(call host_object,$(s)))
HOST_APP_OBJECTS := $(foreach s,$(SOURCES),$(call host_object,$(s)))

host: $(HOST)/$(APP)

$(HOST)/$(APP): $(HOST_APP_OBJECTS) $(HOST_LIB_OBJECTS)
	$(HOST_CXX) -o $@ $^

define host_compile
$(call host_object,$(1)): $(1) $(MAKEFILE_LIST)
	@mkdir -p $$(dir $$@)
	$(2) -c -o $$@ $(1)
endef
$(foreach s,$(filter %.c,$(LIB_SOURCES)),$(eval $(call host_compile,$(s),$$(HOST_CC) -MMD -MP $$(LIB_CPPFLAGS) -O2 $$(LIB_CFLAGS))))
$(eval $(call host_compile,main.cpp,$$(HOST_CXX) -MMD -MP $$(CPPFLAGS) -O2 -std=gnu++20 -Wall -Wextra -Werror))
$(eval $(call host_compile,rom.S,$$(HOST_CC) $$(APP_DEFS) -DNES_ROM_FILE='"$$(BUILD)/rom.nes"'))
$(call host_object,rom.S): $(BUILD)/rom.nes
$(call host_object,main.cpp): $(PALETTES) $(DEFS_STAMP)

-include $(HOST_LIB_OBJECTS:.o=.d) $(HOST_APP_OBJECTS:.o=.d)

.PHONY: host FORCE
