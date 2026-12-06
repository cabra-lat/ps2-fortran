EE_PREFIX ?= mips64r5900el-ps2-elf-
CC      := $(EE_PREFIX)gcc
AS      := $(EE_PREFIX)gcc
AR      := $(EE_PREFIX)ar
RANLIB  := $(EE_PREFIX)ranlib

PS2DEV  ?= $(abspath ../.ps2dev)
PS2SDK  ?= $(PS2DEV)/ps2sdk
PREFIX  ?= $(PS2DEV)/ee/mips64r5900el-ps2-elf

PS2_MATH_USE_COP2 ?= 1

BASE_CFLAGS := -D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
               -Wall -Wextra -Werror \
               -Iinclude -I$(PS2SDK)/ee/include -I$(PS2SDK)/common/include

BASE_ASFLAGS := -D_EE -G0 -O2 -mfix-r5900 -Wa,-mfix-r5900 -c

GLUE_SRCS := src/ps2_arena_default.c src/ps2_sbrk.c src/ps2_output.c \
             src/ps2_time.c src/ps2_stubs.c

MATH_CSRCS := src/ps2_math.c src/ps2_array_ops.c
MATH_ASRCS := src/ps2_math_cop2.S

BUILD_DIR := build

GLUE_OBJS        := $(patsubst src/%.c,$(BUILD_DIR)/default/%.o,$(GLUE_SRCS))
GLUE_NOHEAP_OBJS := $(patsubst src/%.c,$(BUILD_DIR)/noheap/%.o,$(GLUE_SRCS))
GLUE_HOSTFS_OBJS := $(patsubst src/%.c,$(BUILD_DIR)/hostfs/%.o,$(GLUE_SRCS))

MATH_COP2_OBJS   := $(patsubst src/%.c,$(BUILD_DIR)/math_cop2/%.o,$(MATH_CSRCS)) \
                    $(patsubst src/%.S,$(BUILD_DIR)/math_cop2/%.o,$(MATH_ASRCS))
MATH_SCALAR_OBJS := $(patsubst src/%.c,$(BUILD_DIR)/math_scalar/%.o,$(MATH_CSRCS))

LIBS := $(BUILD_DIR)/libgfortran-ps2.a \
        $(BUILD_DIR)/libgfortran-ps2-noheap.a \
        $(BUILD_DIR)/libgfortran-ps2-hostfs.a \
        $(BUILD_DIR)/libps2math.a \
        $(BUILD_DIR)/libps2math-scalar.a \
        $(BUILD_DIR)/libdl_stub.a

all: $(LIBS)

$(BUILD_DIR)/default/%.o: src/%.c include/ps2_fortran.h
	@mkdir -p $(@D)
	$(CC) $(BASE_CFLAGS) -c $< -o $@

$(BUILD_DIR)/noheap/%.o: src/%.c include/ps2_fortran.h
	@mkdir -p $(@D)
	$(CC) $(BASE_CFLAGS) -DPS2_FORTRAN_NO_HEAP=1 -c $< -o $@

$(BUILD_DIR)/hostfs/%.o: src/%.c include/ps2_fortran.h
	@mkdir -p $(@D)
	$(CC) $(BASE_CFLAGS) -DPS2_FORTRAN_ENABLE_HOSTFS=1 -c $< -o $@

$(BUILD_DIR)/math_cop2/%.o: src/%.c include/ps2_math.h
	@mkdir -p $(@D)
	$(CC) $(BASE_CFLAGS) -DPS2_MATH_USE_COP2=1 -c $< -o $@

$(BUILD_DIR)/math_cop2/%.o: src/%.S
	@mkdir -p $(@D)
	$(AS) $(BASE_ASFLAGS) $< -o $@

$(BUILD_DIR)/math_scalar/%.o: src/%.c include/ps2_math.h
	@mkdir -p $(@D)
	$(CC) $(BASE_CFLAGS) -c $< -o $@

$(BUILD_DIR)/libgfortran-ps2.a: $(GLUE_OBJS)
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

$(BUILD_DIR)/libgfortran-ps2-noheap.a: $(GLUE_NOHEAP_OBJS)
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

$(BUILD_DIR)/libgfortran-ps2-hostfs.a: $(GLUE_HOSTFS_OBJS)
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

ifeq ($(PS2_MATH_USE_COP2),1)
$(BUILD_DIR)/libps2math.a: $(MATH_COP2_OBJS)
else
$(BUILD_DIR)/libps2math.a: $(MATH_SCALAR_OBJS)
endif
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

$(BUILD_DIR)/libps2math-scalar.a: $(MATH_SCALAR_OBJS)
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

$(BUILD_DIR)/dlfcn_stub/ps2_dlfcn_stub.o: src/ps2_dlfcn_stub.c include/dlfcn-stub/dlfcn.h
	@mkdir -p $(@D)
	$(CC) $(BASE_CFLAGS) -c $< -o $@

$(BUILD_DIR)/libdl_stub.a: $(BUILD_DIR)/dlfcn_stub/ps2_dlfcn_stub.o
	rm -f $@
	$(AR) rc $@ $^
	$(RANLIB) $@

install: all
	install -d $(PREFIX)/lib $(PREFIX)/include $(PREFIX)/lib/dlfcn-stub/include
	install -m 644 include/ps2_fortran.h include/ps2_math.h $(PREFIX)/include/
	install -m 644 include/dlfcn-stub/dlfcn.h $(PREFIX)/lib/dlfcn-stub/include/dlfcn.h
	install -m 644 $(BUILD_DIR)/libdl_stub.a $(PREFIX)/lib/dlfcn-stub/libdl.a
	install -m 644 $(BUILD_DIR)/libgfortran-ps2.a \
	               $(BUILD_DIR)/libgfortran-ps2-noheap.a \
	               $(BUILD_DIR)/libgfortran-ps2-hostfs.a \
	               $(BUILD_DIR)/libps2math.a \
	               $(BUILD_DIR)/libps2math-scalar.a \
	               $(PREFIX)/lib/

clean:
	rm -rf $(BUILD_DIR)

.PHONY: all install clean
