# Build/run the ps2_vu_omp plugin integration test on PS2 (PCSX2 or hardware).
PS2DEV ?= $(abspath ../../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
EE_BIN := $(PS2DEV)/ee/bin
TARGET := mips64r5900el-ps2-elf
CC     := $(EE_BIN)/$(TARGET)-gcc
SIZE   := $(EE_BIN)/$(TARGET)-size

REPO   := $(abspath ../../..)
SO     := $(REPO)/gcc-plugin/ps2_vu_omp/ps2_vu_omp.so
VULIB  := $(REPO)/libvuomp/build

CFLAGS := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
          -Wall -Wextra -fopenmp-simd -fplugin=$(SO) \
          -I$(REPO)/libvuomp/include -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include

LDFLAGS := -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(PS2SDK)/ee/lib -L$(VULIB) -lvuomp \
           -Wl,--start-group -lkernel -lc -lcglue -ldebug -Wl,--end-group

OUT := vuomp_test.elf

all: $(OUT)

main.o: main.c $(SO)
	$(CC) $(CFLAGS) -c $< -o $@

$(OUT): main.o
	$(CC) $(CFLAGS) $^ $(LDFLAGS) -o $@
	$(SIZE) $@

run: $(OUT)
	$(REPO)/scripts/pcsx2-run.sh $(OUT)

clean:
	rm -f *.o $(OUT) *.tga *.png

.PHONY: all run clean
