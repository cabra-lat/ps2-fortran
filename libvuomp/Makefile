EE_PREFIX ?= mips64r5900el-ps2-elf-
CC        := $(EE_PREFIX)gcc
AS        := $(EE_PREFIX)gcc
AR        := $(EE_PREFIX)ar
RANLIB    := $(EE_PREFIX)ranlib

PS2DEV ?= $(abspath ../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
PREFIX ?= $(PS2DEV)/ee/mips64r5900el-ps2-elf

BUILD_DIR := build

BASE_CFLAGS := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
               -Wall -Wextra -Werror \
               -Iinclude -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include
BASE_ASFLAGS := -D_EE -G0 -O2 -mfix-r5900 -Wa,-mfix-r5900 -c

CSRCS := src/vuomp.c src/vuomp_vu1.c
ASRCS := src/vuomp_cop2.S

OBJS := $(patsubst src/%.c,$(BUILD_DIR)/%.o,$(CSRCS)) \
        $(patsubst src/%.S,$(BUILD_DIR)/%.o,$(ASRCS))

LIB := $(BUILD_DIR)/libvuomp.a

all: $(LIB)

$(BUILD_DIR)/%.o: src/%.c include/vuomp.h
	@mkdir -p $(@D)
	$(CC) $(BASE_CFLAGS) -c $< -o $@

$(BUILD_DIR)/%.o: src/%.S
	@mkdir -p $(@D)
	$(AS) $(BASE_ASFLAGS) $< -o $@

$(LIB): $(OBJS)
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

install: all
	install -d $(PREFIX)/lib $(PREFIX)/include
	install -m 644 include/vuomp.h $(PREFIX)/include/
	install -m 644 $(LIB) $(PREFIX)/lib/

clean:
	rm -rf $(BUILD_DIR)

.PHONY: all install clean
