PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
TARGET := mips64r5900el-ps2-elf
SIZE   := $(PS2DEV)/ee/bin/$(TARGET)-size

OUT_ELF := vu_omp_demo.elf
SRCS    := $(wildcard src/*.f90) $(wildcard app/*.f90) $(wildcard ../../ps2sdk-fortran/src/*.f90) $(wildcard ../../ps2sdk-fortran/src/*.c)
FPM_ENV := PS2_FPM_HOSTFS=1 PS2_FPM_HYBRID_IEEE=1 PS2_FPM_DLFCN_STUB=1

all: $(OUT_ELF)

$(OUT_ELF): Makefile fpm.toml $(SRCS) ../../scripts/fpm-ps2.sh ../../scripts/ps2-vu-omp.py ../../scripts/vu1-asm.py
	$(FPM_ENV) ../../scripts/fpm-ps2.sh build --profile release
	@BUILT_BIN="$$(ls -1t $$(find build -maxdepth 4 -type f -path '*/app/*' -name 'vu_omp_demo' -executable 2>/dev/null) 2>/dev/null | head -n 1)"; \
	test -n "$$BUILT_BIN" && cp "$$BUILT_BIN" $(OUT_ELF) && echo "Copied latest ELF: $$BUILT_BIN"
	@echo "=== ELF Section Sizes ($(OUT_ELF)) ==="
	@$(SIZE) $(OUT_ELF)

host-test:
	@mkdir -p build/host
	gfortran -O2 -Wall -Wextra -J build/host -I build/host -c src/vu_omp_scene.f90 -o build/host_vu_omp_scene.o
	gfortran -O2 -Wall -Wextra -I build/host test/test_host_cpu.f90 build/host_vu_omp_scene.o -o build/test_host_cpu
	./build/test_host_cpu

inspect:
	python3 ../../scripts/ps2-vu-omp.py --inspect src/vu_omp_scene.f90

pcsx2: $(OUT_ELF)
	../../scripts/pcsx2-run.sh $(OUT_ELF)
	@if [ -f vu_omp_demo.tga ]; then ffmpeg -y -i vu_omp_demo.tga vu_omp_demo.png >/dev/null 2>&1 && echo "Saved vu_omp_demo.png"; fi

clean:
	rm -rf $(OUT_ELF) build *.tga *.png

.PHONY: all host-test inspect pcsx2 clean
