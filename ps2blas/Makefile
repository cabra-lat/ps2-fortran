# Cross-build/install the single-precision BLAS for the PS2 EE toolchain,
# vectorized by the compiler's -mvu0 VU0 backend.
EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
AR        := $(EE_PREFIX)ar
RANLIB    := $(EE_PREFIX)ranlib

PS2DEV ?= $(abspath ../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
PREFIX ?= $(PS2DEV)/ee/mips64r5900el-ps2-elf

BUILD_DIR := build-ee-vu0
FFLAGS := -O3 -mfix-r5900 -mvu0 -funroll-loops -ffast-math \
          -ffunction-sections -fdata-sections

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
