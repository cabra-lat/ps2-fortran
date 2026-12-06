PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
TARGET := mips64r5900el-ps2-elf
SIZE   := $(PS2DEV)/ee/bin/$(TARGET)-size

OUT_ELF := vu1_demo.elf
UCODE_F90 := src/vu1_lit3d_ucode.f90
SRCS    := $(UCODE_F90) $(wildcard app/*.f90) $(wildcard ../../ps2sdk-fortran/src/*.f90) $(wildcard ../../ps2sdk-fortran/src/*.c)
FPM_ENV := PS2_FPM_HOSTFS=1 PS2_FPM_HYBRID_IEEE=1 PS2_FPM_DLFCN_STUB=1

all: $(OUT_ELF)

$(UCODE_F90): src/vu1_lit3d.vsm ../../scripts/vu1-asm.py
	python3 ../../scripts/vu1-asm.py $< --check-hazards --fortran $@ --module vu1_lit3d_mod --symbol vu1_lit3d

$(OUT_ELF): Makefile fpm.toml $(SRCS) ../../scripts/fpm-ps2.sh
	$(FPM_ENV) ../../scripts/fpm-ps2.sh build --profile release
	@BUILT_BIN="$$(ls -1t $$(find build -maxdepth 4 -type f -path '*/app/*' -name 'vu1_demo' -executable 2>/dev/null) 2>/dev/null | head -n 1)"; \
	test -n "$$BUILT_BIN" && cp "$$BUILT_BIN" $(OUT_ELF) && echo "Copied latest ELF: $$BUILT_BIN"
	@echo "=== ELF Section Sizes ($(OUT_ELF)) ==="
	@$(SIZE) $(OUT_ELF)

pcsx2: $(OUT_ELF)
	../../scripts/pcsx2-run.sh $(OUT_ELF)

clean:
	rm -rf $(OUT_ELF) build *.tga *.png

.PHONY: all pcsx2 clean
