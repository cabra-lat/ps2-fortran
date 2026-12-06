# Benchmark VU0 kernels vs scalar EE loops on PS2 (PCSX2 or hardware).
PS2DEV ?= $(abspath ../../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
EE_BIN := $(PS2DEV)/ee/bin
TARGET := mips64r5900el-ps2-elf
CC     := $(EE_BIN)/$(TARGET)-gcc
SIZE   := $(EE_BIN)/$(TARGET)-size

REPO   := $(abspath ../../..)
SO     := $(REPO)/gcc-plugin/ps2_vu_omp/ps2_vu_omp.so
VULIB  := $(REPO)/libvuomp/build
COP2   := $(REPO)/libgfortran-ps2/build/math_cop2/ps2_math_cop2.o

CFLAGS := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
          -Wall -Wextra -fopenmp-simd -fplugin=$(SO) \
          -I$(REPO)/libvuomp/include -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include

LDFLAGS := -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(PS2SDK)/ee/lib -L$(VULIB) -lvuomp \
           -Wl,--start-group -lkernel -lc -lcglue -ldebug -Wl,--end-group

OUT := bench.elf

all: $(OUT)

bench.o: bench.c $(SO)
	$(CC) $(CFLAGS) -c $< -o $@

$(OUT): bench.o $(COP2)
	$(CC) $(CFLAGS) bench.o $(COP2) $(LDFLAGS) -o $@
	$(SIZE) $@

run: $(OUT)
	$(REPO)/scripts/pcsx2-run.sh $(OUT)

hw: $(OUT)
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 120 -e "__PS2_DONE__ 0" execee host:$(OUT)

clean:
	rm -f *.o $(OUT) *.tga *.png

.PHONY: all run hw clean
