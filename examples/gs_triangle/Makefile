EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
CC        := $(EE_PREFIX)gcc
SIZE      := $(EE_PREFIX)size

PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk

FCFLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wall
CFLAGS  := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wall \
           -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include

LDFLAGS := -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(PS2SDK)/ee/lib -ldebug -ldraw -lgraph -ldma -lpacket -lmath3d

TARGET := gs_triangle.elf

all: $(TARGET)

hal_gs.o: hal_gs.c
	$(CC) $(CFLAGS) -c $< -o $@

main.o: main.f90
	$(FC) $(FCFLAGS) -c $< -o $@

$(TARGET): main.o hal_gs.o
	$(FC) $(FCFLAGS) $^ $(LDFLAGS) -o $@
	$(SIZE) $@

run: $(TARGET)
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 15 -e "STOP 0" execee host:$(TARGET)

clean:
	rm -f *.o $(TARGET)

.PHONY: all run clean
