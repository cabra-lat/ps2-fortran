# BLAS benchmark: same sources built with (bench_vu) and without (bench_scalar) the plugin.
PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
EE_BIN := $(PS2DEV)/ee/bin
TARGET := mips64r5900el-ps2-elf
CC     := $(EE_BIN)/$(TARGET)-gcc
FC     := $(EE_BIN)/$(TARGET)-gfortran

REPO   := $(abspath ../..)
SO     := $(REPO)/gcc-plugin/ps2_vu_omp/ps2_vu_omp.so
VULIB  := $(REPO)/libvuomp/build
COP2   := $(REPO)/libgfortran-ps2/build/math_cop2/ps2_math_cop2.o

CFLAGS := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
          -Wall -Wextra -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include
FFLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections
FFLAGS_VU := $(FFLAGS) -fopenmp-simd -fplugin=$(SO)

LDFLAGS := -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(PS2SDK)/ee/lib -L$(VULIB) -lvuomp \
           -Wl,--start-group -lkernel -lc -lcglue -ldebug -Wl,--end-group

NAMES := extra xerbla lsame sgemv sger sgemm
VU_OBJS := $(addprefix build_vu/,$(addsuffix .o,$(NAMES)))
SC_OBJS := $(addprefix build_scalar/,$(addsuffix .o,$(NAMES)))
BE_OBJS := $(addprefix build_be/,$(addsuffix .o,$(NAMES)))

all: bench_vu.elf bench_scalar.elf bench_be.elf

build_vu build_scalar build_be:
	mkdir -p $@

build_vu/%.o: ../src/%.f | build_vu
	$(FC) $(FFLAGS_VU) -c $< -o $@

build_vu/%.o: ../src/%.f90 | build_vu
	$(FC) $(FFLAGS_VU) -c $< -o $@

build_scalar/%.o: ../src/%.f | build_scalar
	$(FC) $(FFLAGS) -c $< -o $@

build_scalar/%.o: ../src/%.f90 | build_scalar
	$(FC) $(FFLAGS) -c $< -o $@

# Same sources through the -mvu0 backend (no plugin).
build_be/%.o: ../src/%.f | build_be
	$(FC) $(FFLAGS) -O3 -mvu0 -funroll-loops -ffast-math -c $< -o $@

build_be/%.o: ../src/%.f90 | build_be
	$(FC) $(FFLAGS) -O3 -mvu0 -funroll-loops -ffast-math -c $< -o $@

bench_blas.o: bench_blas.c
	$(CC) $(CFLAGS) -c $< -o $@

bench_vu.elf: bench_blas.o $(VU_OBJS) $(COP2)
	$(CC) $(CFLAGS) bench_blas.o $(VU_OBJS) $(COP2) $(LDFLAGS) -o $@

bench_scalar.elf: bench_blas.o $(SC_OBJS)
	$(CC) $(CFLAGS) bench_blas.o $(SC_OBJS) $(LDFLAGS) -o $@

bench_be.elf: bench_blas.o $(BE_OBJS) $(COP2)
	$(CC) $(CFLAGS) bench_blas.o $(BE_OBJS) $(COP2) $(LDFLAGS) -o $@

hw: all
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 25 resetcheck
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 120 -e "__PS2_DONE__ 0" execee host:bench_scalar.elf
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 25 resetcheck
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 120 -e "__PS2_DONE__ 0" execee host:bench_vu.elf
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 25 resetcheck
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 120 -e "__PS2_DONE__ 0" execee host:bench_be.elf

clean:
	rm -rf build_vu build_scalar build_be *.o *.elf *.mod

.PHONY: all hw clean
