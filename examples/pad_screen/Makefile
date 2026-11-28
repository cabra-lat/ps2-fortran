EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
CC        := $(EE_PREFIX)gcc
SIZE      := $(EE_PREFIX)size

PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
TARGET := mips64r5900el-ps2-elf

FCFLAGS := -O2 -cpp -mfix-r5900 -ffunction-sections -fdata-sections -Wall $(EXTRA_FCFLAGS)
CFLAGS  := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wall \
           -I$(PS2DEV)/ee/$(TARGET)/include -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include

LDFLAGS := -B$(PS2SDK)/ee/startup/ -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(PS2SDK)/ee/lib -L$(PS2DEV)/ee/$(TARGET)/lib -ldebug -lmc -lpad -lps2math

OUT := pad_screen.elf

all: $(OUT)

hal_pad_scr.o: hal_pad_scr.c
	$(CC) $(CFLAGS) -c $< -o $@

main.o: main.f90
	$(FC) $(FCFLAGS) -c $< -o $@

$(OUT): main.o hal_pad_scr.o
	$(FC) $(FCFLAGS) $^ $(LDFLAGS) -o $@
	$(SIZE) $@

run: $(OUT)
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} execee host:$(OUT)

autocheck: main.f90 hal_pad_scr.c
	$(FC) $(FCFLAGS) -DAUTO_EXIT_FRAMES=30 -c main.f90 -o main.o
	$(CC) $(CFLAGS) -c hal_pad_scr.c -o hal_pad_scr.o
	$(FC) $(FCFLAGS) -DAUTO_EXIT_FRAMES=30 main.o hal_pad_scr.o $(LDFLAGS) -o pad_screen_autocheck.elf
	$(SIZE) pad_screen_autocheck.elf

clean:
	rm -f *.o $(OUT) pad_screen_autocheck.elf

.PHONY: all run autocheck clean
