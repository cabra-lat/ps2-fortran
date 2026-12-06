# Build/run the ps2blas integration test on PS2 (PCSX2 or hardware).
PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
EE_BIN := $(PS2DEV)/ee/bin
TARGET := mips64r5900el-ps2-elf
CC     := $(EE_BIN)/$(TARGET)-gcc
FC     := $(EE_BIN)/$(TARGET)-gfortran
SIZE   := $(EE_BIN)/$(TARGET)-size
AR     := $(EE_BIN)/$(TARGET)-ar

REPO   := $(abspath ../..)
SO     := $(REPO)/gcc-plugin/ps2_vu_omp/ps2_vu_omp.so
VULIB  := $(REPO)/libvuomp/build

CFLAGS := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
          -Wall -Wextra -fopenmp-simd -fplugin=$(SO) \
          -I$(REPO)/libvuomp/include -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include

FFLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
          -fopenmp-simd -fplugin=$(SO)

LDFLAGS := -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(PS2SDK)/ee/lib -L$(VULIB) -lvuomp \
           -Wl,--start-group -lkernel -lc -lcglue -ldebug -Wl,--end-group

OUT := blas_test.elf
FSRCS := $(wildcard ../src/*.f) $(wildcard ../src/*.f90)
FOBJS := $(addprefix build/,$(addsuffix .o,$(basename $(notdir $(FSRCS)))))

all: $(OUT)

build:
	mkdir -p build

build/%.o: ../src/%.f | build
	$(FC) $(FFLAGS) -c $< -o $@

build/%.o: ../src/%.f90 | build
	$(FC) $(FFLAGS) -c $< -o $@

test_blas.o: test_blas.c $(SO)
	$(CC) $(CFLAGS) -c $< -o $@

$(OUT): test_blas.o $(FOBJS)
	$(CC) $(CFLAGS) $^ $(LDFLAGS) -o $@
	$(SIZE) $@

run: $(OUT)
	$(REPO)/scripts/pcsx2-run.sh $(OUT)

hw: $(OUT)
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 120 -e "__PS2_DONE__ 0" execee host:$(OUT)

clean:
	rm -rf build *.o $(OUT) *.tga *.png *.mod

.PHONY: all run hw clean
