# Netlib LAPACK subset for the PS2 EE toolchain (see README.md).
EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
AR        := $(EE_PREFIX)ar
RANLIB    := $(EE_PREFIX)ranlib
PS2DEV    ?= $(abspath ../.ps2dev)
PREFIX    ?= $(PS2DEV)/ee/mips64r5900el-ps2-elf

FFLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections

BUILD := build
LIB   := $(BUILD)/liblapack-ps2.a
SRCS  := $(wildcard src/*.f) $(wildcard src/*.f90)
OBJS  := $(addprefix $(BUILD)/,$(addsuffix .o,$(basename $(notdir $(SRCS)))))

all: $(LIB)

$(BUILD):
	mkdir -p $@

$(BUILD)/%.o: src/%.f | $(BUILD)
	$(FC) $(FFLAGS) -c $< -o $@

$(BUILD)/%.o: src/%.f90 | $(BUILD)
	$(FC) $(FFLAGS) -c $< -o $@

$(LIB): $(OBJS)
	$(AR) rcs $@ $^
	$(RANLIB) $@

install: all
	install -d $(PREFIX)/lib
	install -m 644 $(LIB) $(PREFIX)/lib/

clean:
	rm -rf $(BUILD)
