EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
CC        := $(EE_PREFIX)gcc
SIZE      := $(EE_PREFIX)size

PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
TARGET := mips64r5900el-ps2-elf

HOSTFS_DIR ?= $(PS2DEV)/ee/$(TARGET)/lib/hostfs

FCFLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wall
CFLAGS  := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wall \
           -I$(PS2DEV)/ee/$(TARGET)/include -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include

LDFLAGS := -B$(PS2SDK)/ee/startup/ -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(HOSTFS_DIR) -L$(PS2SDK)/ee/lib -L$(PS2DEV)/ee/$(TARGET)/lib -ldebug -lmc -lpad

OUT := screen_memcard.elf

all: $(OUT)

hal_mc_scr.o: hal_mc_scr.c
	$(CC) $(CFLAGS) -c $< -o $@

main.o: main.f90
	$(FC) $(FCFLAGS) -c $< -o $@

$(OUT): main.o hal_mc_scr.o
	$(FC) $(FCFLAGS) $^ $(LDFLAGS) -o $@
	$(SIZE) $@

run: $(OUT)
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -e "__PS2_DONE__ 0" execee host:$(OUT)

clean:
	rm -f *.o $(OUT)

.PHONY: all run clean
