EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
CC        := $(EE_PREFIX)gcc
AR        := $(EE_PREFIX)ar
RANLIB    := $(EE_PREFIX)ranlib

PS2DEV ?= $(abspath ../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
PREFIX ?= $(PS2DEV)/ee/mips64r5900el-ps2-elf

COMMON_FLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wall -Wextra -Werror
CFLAGS       := -D_EE -G0 $(COMMON_FLAGS) -I$(PREFIX)/include -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include
FCFLAGS      := $(COMMON_FLAGS) -Jbuild/mods -Ibuild/mods

CSRCS := src/ps2sdk_vu_c.c \
         src/ps2sdk_debug_c.c \
         src/ps2sdk_pad_c.c \
         src/ps2sdk_mc_c.c \
         src/ps2sdk_gs_c.c \
         src/ps2sdk_remote_c.c

LEAF_FSRCS := src/ps2sdk_c_abi.f90 \
              src/ps2sdk_runtime.f90 \
              src/ps2sdk_math.f90 \
              src/ps2sdk_kernel.f90 \
              src/ps2sdk_remote.f90 \
              src/ps2sdk_debug.f90 \
              src/ps2sdk_gs.f90 \
              src/ps2sdk_gs_dma.f90 \
              src/ps2sdk_hud.f90 \
              src/ps2sdk_vu.f90 \
              src/ps2sdk_pad.f90 \
              src/ps2sdk_mc.f90 \
              src/ps2sdk_audio_cd.f90 \
              src/ps2sdk_vu1_ucode.f90 \
              src/ps2sdk_vu1_ucode_add.f90 \
              src/ps2sdk_vu1_ucode_dot.f90 \
              src/ps2sdk_vu1_ucode_mul.f90 \
              src/ps2sdk_vu1_ucode_scale.f90 \
              src/ps2sdk_vu1_kernels.f90

COBJS      := $(patsubst src/%.c,build/obj/%.o,$(CSRCS))
LEAF_FOBJS := $(patsubst src/%.f90,build/obj/%.o,$(LEAF_FSRCS))
UMB_OBJ    := build/obj/ps2sdk.o
LIB        := build/libps2sdk-fortran.a

all: $(LIB)

build/obj/%.o: src/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) -c $< -o $@

build/obj/%.o: src/%.f90
	@mkdir -p $(@D) build/mods
	$(FC) $(FCFLAGS) -c $< -o $@

$(filter-out build/obj/ps2sdk_runtime.o build/obj/ps2sdk_c_abi.o,$(LEAF_FOBJS)): build/obj/ps2sdk_runtime.o build/obj/ps2sdk_c_abi.o
build/obj/ps2sdk_pad.o: build/obj/ps2sdk_remote.o
build/obj/ps2sdk_debug.o: build/obj/ps2sdk_kernel.o
build/obj/ps2sdk_gs.o: build/obj/ps2sdk_debug.o build/obj/ps2sdk_kernel.o
build/obj/ps2sdk_gs_dma.o: build/obj/ps2sdk_gs.o build/obj/ps2sdk_kernel.o
build/obj/ps2sdk_vu.o: build/obj/ps2sdk_gs.o build/obj/ps2sdk_kernel.o
build/obj/ps2sdk_vu1_kernels.o: build/obj/ps2sdk_vu.o build/obj/ps2sdk_gs.o build/obj/ps2sdk_vu1_ucode.o build/obj/ps2sdk_vu1_ucode_add.o build/obj/ps2sdk_vu1_ucode_dot.o build/obj/ps2sdk_vu1_ucode_mul.o build/obj/ps2sdk_vu1_ucode_scale.o

$(UMB_OBJ): src/ps2sdk.f90 $(LEAF_FOBJS)
	@mkdir -p $(@D) build/mods
	$(FC) $(FCFLAGS) -c $< -o $@

$(LIB): $(COBJS) $(LEAF_FOBJS) $(UMB_OBJ)
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

install: all
	install -d $(PREFIX)/lib/ps2sdk-fortran $(PREFIX)/lib/ps2sdk-fortran/finclude
	install -m 644 $(LIB) $(PREFIX)/lib/ps2sdk-fortran/libps2sdk-fortran.a
	install -m 644 build/mods/*.mod $(PREFIX)/lib/ps2sdk-fortran/finclude/

clean:
	rm -rf build

.PHONY: all install clean
