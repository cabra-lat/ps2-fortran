PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
TARGET := mips64r5900el-ps2-elf
SIZE   := $(PS2DEV)/ee/bin/$(TARGET)-size
PS2CLIENT := $(PS2DEV)/bin/ps2client
PS2_IP ?= 192.168.2.2

OUT_ELF  := sdf_ps2.elf
SRCS     := $(wildcard src/*.f90) $(wildcard src/*.c) $(wildcard app/*.f90) $(wildcard ../../ps2sdk-fortran/src/*.f90) $(wildcard ../../ps2sdk-fortran/src/*.c) $(wildcard ../../../sdf-fortran/src/*.f90) $(wildcard ../../../sdf-fortran/src/*.c) $(wildcard ../../../sdf-fortran/include/*.h)
FPM_ENV  := PS2_FPM_HOSTFS=1 PS2_FPM_HYBRID_IEEE=1 PS2_FPM_DLFCN_STUB=1

all: $(OUT_ELF)

$(OUT_ELF): Makefile fpm.toml $(SRCS) ../../scripts/fpm-ps2.sh
	$(FPM_ENV) ../../scripts/fpm-ps2.sh build --profile release
	@BUILT_BIN="$$(ls -1t $$(find build -maxdepth 4 -type f -path '*/app/*' -name 'sdf_ps2' -executable 2>/dev/null) 2>/dev/null | head -n 1)"; \
	test -n "$$BUILT_BIN" && cp "$$BUILT_BIN" $(OUT_ELF) && echo "Copied latest ELF: $$BUILT_BIN"
	@echo "=== ELF Section Sizes ==="
	@$(SIZE) $(OUT_ELF)

run: $(OUT_ELF)
	mkdir -p captures
	rm -f captures/seq_*.tga
	cd captures && $(PS2CLIENT) -h $(PS2_IP) -t 30 resetcheck
	cd captures && $(PS2CLIENT) -h $(PS2_IP) -t 180 -e "__PS2_DONE__ 0" execee "host:../$(OUT_ELF)" bench

filmstrip: run
	ffmpeg -y -loglevel error -i captures/seq_%02d.tga -vf "format=rgb24,tile=10x6:padding=2:color=0x0a1020" captures/filmstrip_60.png
	@echo "Saved captures/filmstrip_60.png"

play: $(OUT_ELF)
	mkdir -p captures
	cd captures && $(PS2CLIENT) -h $(PS2_IP) -t 30 resetcheck
	cd captures && $(PS2CLIENT) -h $(PS2_IP) -t 20 -e "SDF_PS2 PLAY:" execee "host:../$(OUT_ELF)"

remote: $(OUT_ELF)
	mkdir -p captures
	python3 ../../scripts/ps2-remote.py --serve $(OUT_ELF) --cwd captures --ps2-ip $(PS2_IP)

clean:
	rm -rf $(OUT_ELF) sdf_ps2_play.elf build *.tga captures/*.tga captures/*.png

.PHONY: all run filmstrip play remote clean
