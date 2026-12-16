# nasmkit - build the runtime library and the examples
#   make            library + all examples
#   make lib        build/libnasmkit.a only
#   make run-NAME   build and run examples/NAME.asm
#   make clean
#   make install [PREFIX=~/.local]   the kit -> PREFIX/share/nasmkit,
#                                    nkbuild/nknew -> PREFIX/bin
#   make uninstall [PREFIX=...]
#   make install-editor              link the Lite XL plugin into your config
#   make dist                        nasmkit-VERSION.tar.gz of this checkout

NASM      ?= nasm
NASMFLAGS := -f elf64 -g -F dwarf -w+error=number-overflow -I include/

LIB       := build/libnasmkit.a
LIBSRC    := $(wildcard lib/*.asm)
LIBOBJ    := $(patsubst lib/%.asm,build/lib/%.o,$(LIBSRC))
INCLUDES  := $(wildcard include/*.inc)
EXAMPLES  := $(wildcard examples/*.asm)
EXBINS    := $(patsubst examples/%.asm,examples/build/%,$(EXAMPLES))

.PHONY: audit all lib examples clean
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

# slower checks: random-input fuzzing against Python models, and building
# every complete program shown in the docs
audit: all
	@tests/audit/run.sh

# ---- installing ---------------------------------------------------------------
PREFIX  ?= $(HOME)/.local
KITDIR   = $(PREFIX)/share/nasmkit
BINDIR   = $(PREFIX)/bin
VERSION := $(shell cat VERSION)

.PHONY: install uninstall install-editor dist
install: lib
	rm -rf "$(KITDIR)"
	mkdir -p "$(KITDIR)/build" "$(BINDIR)"
	cp -r include templates tools docs editor course VERSION README.md "$(KITDIR)/"
	rm -rf "$(KITDIR)/docs/.obsidian/workspace"* "$(KITDIR)/course/"*/build
	cp $(LIB) "$(KITDIR)/build/"
	ln -sf "$(KITDIR)/tools/nkbuild" "$(BINDIR)/nkbuild"
	ln -sf "$(KITDIR)/tools/nknew" "$(BINDIR)/nknew"
	ln -sf "$(KITDIR)/tools/nkaddr" "$(BINDIR)/nkaddr"
	@echo "installed nasmkit $(VERSION) in $(KITDIR)"
	@echo "commands: $(BINDIR)/nkbuild, $(BINDIR)/nknew, $(BINDIR)/nkaddr  (is $(BINDIR) on your PATH?)"

uninstall:
	rm -rf "$(KITDIR)"
	rm -f "$(BINDIR)/nkbuild" "$(BINDIR)/nknew" "$(BINDIR)/nkaddr"
	@echo "removed nasmkit from $(PREFIX)"

LITEXL_PLUGINS ?= $(HOME)/.config/lite-xl/plugins
# the kit the editor links to: this checkout, or EDITOR_KIT=$(KITDIR) for
# the installed copy (then the checkout can be deleted)
EDITOR_KIT ?= $(CURDIR)
install-editor:
	mkdir -p "$(LITEXL_PLUGINS)"
	ln -sf "$(EDITOR_KIT)/editor/lite-xl/nasmkit.lua" "$(LITEXL_PLUGINS)/nasmkit.lua"
	mkdir -p "$(LITEXL_PLUGINS)/../colors"
	ln -sf "$(EDITOR_KIT)/editor/lite-xl/colors/energy-green.lua" "$(LITEXL_PLUGINS)/../colors/energy-green.lua"
	@echo "Lite XL plugin linked into $(LITEXL_PLUGINS), theme into $(LITEXL_PLUGINS)/../colors (from $(EDITOR_KIT))"

dist:
	@if git rev-parse --git-dir >/dev/null 2>&1; then \
	  git archive --format=tar.gz --prefix=nasmkit-$(VERSION)/ -o nasmkit-$(VERSION).tar.gz HEAD; \
	else \
	  tmp=$$(mktemp); \
	  tar -czf "$$tmp" --exclude=build --exclude='nasmkit-*.tar.gz' \
	      --transform 's,^\.,nasmkit-$(VERSION),' . && mv "$$tmp" nasmkit-$(VERSION).tar.gz; \
	fi
	@echo "wrote nasmkit-$(VERSION).tar.gz"
