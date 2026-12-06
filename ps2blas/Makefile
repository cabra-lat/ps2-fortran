# Cross-build/install the single-precision BLAS for the PS2 EE toolchain.
# The VU0 plugin is used when its .so is present (PLUGIN=... to override).
EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
AR        := $(EE_PREFIX)ar
RANLIB    := $(EE_PREFIX)ranlib

PS2DEV ?= $(abspath ../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
PREFIX ?= $(PS2DEV)/ee/mips64r5900el-ps2-elf
PLUGIN ?= $(abspath ../gcc-plugin/ps2_vu_omp/ps2_vu_omp.so)

BUILD_DIR := build-ee

FFLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections -fopenmp-simd
ifneq ($(wildcard $(PLUGIN)),)
FFLAGS += -fplugin=$(PLUGIN)
endif

SRCS := $(wildcard src/*.f) $(wildcard src/*.f90)
OBJS := $(addprefix $(BUILD_DIR)/,$(addsuffix .o,$(basename $(notdir $(SRCS)))))

LIB := $(BUILD_DIR)/libps2blas.a

all: $(LIB)

$(BUILD_DIR):
	mkdir -p $@

$(BUILD_DIR)/%.o: src/%.f | $(BUILD_DIR)
	$(FC) $(FFLAGS) -c $< -o $@

$(BUILD_DIR)/%.o: src/%.f90 | $(BUILD_DIR)
	$(FC) $(FFLAGS) -c $< -o $@

$(LIB): $(OBJS)
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

install: all
	install -d $(PREFIX)/lib
	install -m 644 $(LIB) $(PREFIX)/lib/

clean:
	rm -rf $(BUILD_DIR)

.PHONY: all install clean
