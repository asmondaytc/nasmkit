# nasmkit - build the runtime library and the examples
#   make            library + all examples
#   make lib        build/libnasmkit.a only
#   make run-NAME   build and run examples/NAME.asm
#   make clean

NASM      ?= nasm
NASMFLAGS := -f elf64 -g -F dwarf -I include/

LIB       := build/libnasmkit.a
LIBSRC    := $(wildcard lib/*.asm)
LIBOBJ    := $(patsubst lib/%.asm,build/lib/%.o,$(LIBSRC))
INCLUDES  := $(wildcard include/*.inc)
EXAMPLES  := $(wildcard examples/*.asm)
EXBINS    := $(patsubst examples/%.asm,examples/build/%,$(EXAMPLES))

.PHONY: all lib examples clean
all: lib examples
lib: $(LIB)
examples: $(EXBINS)

# each object depends on exactly the files it %includes (nasm -MD)
build/lib/%.o: lib/%.asm
	@mkdir -p $(dir $@)
	$(NASM) $(NASMFLAGS) -MD $(@:.o=.d) -MT $@ -o $@ $<

-include $(LIBOBJ:.o=.d)

$(LIB): $(LIBOBJ)
	ar rcs $@ $^

examples/build/%: examples/%.asm $(INCLUDES) $(LIB)
	@tools/nkbuild --force $<

run-%: examples/build/%
	./$<

clean:
	rm -rf build examples/build tests/build

.PHONY: test
test:
	@tests/run.sh
