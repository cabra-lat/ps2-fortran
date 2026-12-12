EE_PREFIX ?= mips64r5900el-ps2-elf-
FC        := $(EE_PREFIX)gfortran
SIZE      := $(EE_PREFIX)size

PS2DEV ?= $(abspath ../../.ps2dev)
PS2SDK ?= $(PS2DEV)/ps2sdk
TARGET := mips64r5900el-ps2-elf
PS2SDK_FORT_DIR ?= $(PS2DEV)/ee/$(TARGET)/lib/ps2sdk-fortran

FCFLAGS := -O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wall \
           -I$(PS2SDK_FORT_DIR)/finclude

LDFLAGS := -B$(PS2SDK)/ee/startup/ -T$(PS2SDK)/ee/startup/linkfile -Wl,--gc-sections \
           -L$(PS2SDK)/ee/lib -L$(PS2SDK_FORT_DIR) \
           -lps2sdk-fortran -Wl,--start-group -ldebug -ldraw -lgraph -lpacket -ldma -lpad -lmc -lpatches -lmath3d -lps2ip -lnetman -Wl,--end-group

OUT := pure_fortran_ps2.elf

all: $(OUT)

main.o: app/main.f90
	$(FC) $(FCFLAGS) -c $< -o $@

$(OUT): main.o
	$(FC) $(FCFLAGS) $^ $(LDFLAGS) -o $@
	$(SIZE) $@

run: $(OUT)
	$(PS2DEV)/bin/ps2client -h $${PS2_IP:-192.168.2.2} -t 20 -e "__PS2_DONE__ 0" execee host:$(OUT)

clean:
	rm -rf *.o $(OUT) build

.PHONY: all run clean
