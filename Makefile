# nasmkit - build the runtime library and the examples
#   make            library + all examples
#   make lib        build/libnasmkit.a only
#   make run-NAME   build and run examples/NAME.asm
#   make clean
#   make test                        every check (tests/run.sh); make audit: doc programs
#   make apps                        build the applications in apps/
#   make install [PREFIX=~/.local]   the kit -> PREFIX/share/nasmkit, the tools
#                                    (BIN_TOOLS) and programs (APP_CMDS) -> PREFIX/bin
#   make uninstall [PREFIX=...]
#   make install-editor              link the Lite XL plugin into your config
#   make dist                        nasmkit-VERSION.tar.gz of this checkout
#   make deb                         nasmkit_VERSION-1_amd64.deb (needs dpkg-deb)
#   make bench, make bench-seek      the speed comparisons

NASM      ?= nasm
NASMFLAGS := -f elf64 -g -F dwarf -w+error=number-overflow -I include/ -I lib/

LIB       := build/libnasmkit.a
LIBSRC    := $(wildcard lib/*.asm)
LIBOBJ    := $(patsubst lib/%.asm,build/lib/%.o,$(LIBSRC))
INCLUDES  := $(wildcard include/*.inc)
EXAMPLES  := $(wildcard examples/*.asm)
EXBINS    := $(patsubst examples/%.asm,examples/build/%,$(EXAMPLES))

.PHONY: audit bench bench-seek all lib examples clean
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

# Optional libraries: a program that %includes ncurses.inc, gtk.inc or
# sdl2.inc/game.inc needs that library's development files (pkg-config
# ncursesw, gtk+-3.0, sdl2). Without them it is skipped with a note.
# $(call missing_lib,FILES-OR-DIRS) -> shell code printing the first missing one
missing_lib = for i in $$(grep -rhE --include='*.asm' --include='*.inc' \
	  '^[[:space:]]*%include[[:space:]]+"(ncurses|gtk|sdl2|game)\.inc"' $(1) | sed -E 's/.*"([a-z0-9]+)\.inc".*/\1/' | sort -u); do \
	  case $$i in ncurses) p=ncursesw;; gtk) p=gtk+-3.0;; *) p=sdl2;; esac; \
	  pkg-config --exists $$p || { echo $$p; break; }; done

examples/build/%: examples/%.asm $(INCLUDES) $(LIB)
	@miss=$$($(call missing_lib,$<)); \
	if [ -n "$$miss" ]; then echo "skipping $(<:.asm=): no $$miss"; else tools/nkbuild --force $<; fi

run-%: examples/build/%
	./$<

clean:
	rm -rf build examples/build tests/build

.PHONY: test
test:
	@tests/run.sh

# assembly vs C++ vs Python (about 2 minutes, 2.4 GB of data in /dev/shm):
# results in bench/results/RESULTS.md
bench: all
	python3 bench/run.py

# seek (apps/seek) against GNU grep and ripgrep: bench/results/SEEK.md
bench-seek: all
	python3 bench/seek_bench.py

# only the random-input checks and the docs programs (also part of make test)
audit: all
	@tests/audit/run.sh

# ---- installing ---------------------------------------------------------------
PREFIX  ?= $(HOME)/.local
KITDIR   = $(PREFIX)/share/nasmkit
BINDIR   = $(PREFIX)/bin
VERSION := $(shell cat VERSION)
BIN_TOOLS := nk nkbuild nknew nktest nkaddr nkgdb nklint nkerrors nklist nkfmt # linked into BINDIR / /usr/bin
KIT_FILES := include templates tools docs editor course VERSION README.md LICENSE CHANGELOG.md
# programs from apps/ installed as commands: APP or APP:COMMAND (view is
# installed as nkview: Debian's vim already has a view)
APP_CMDS  := seek ff dupes view:nkview nkdu

.PHONY: apps
apps: lib
	@for a in $(APP_CMDS); do app=apps/$${a%%:*}; miss=$$($(call missing_lib,$$app)); \
	  if [ -n "$$miss" ]; then echo "skipping $$app: no $$miss"; else tools/nkbuild $$app >/dev/null || exit 1; fi; done

.PHONY: install uninstall install-editor dist deb
install: lib apps
	rm -rf "$(KITDIR)"
	mkdir -p "$(KITDIR)/build" "$(BINDIR)"
	cp -r $(KIT_FILES) "$(KITDIR)/"
	rm -rf "$(KITDIR)/docs/.obsidian/workspace"* "$(KITDIR)/course/"*/build
	find "$(KITDIR)" -name __pycache__ -prune -exec rm -rf {} +
	cp $(LIB) "$(KITDIR)/build/"
	for t in $(BIN_TOOLS); do ln -sf "$(KITDIR)/tools/$$t" "$(BINDIR)/$$t"; done
	mkdir -p "$(KITDIR)/bin"
	for a in $(APP_CMDS); do app=$${a%%:*}; cmd=$${a##*:}; [ -f "apps/$$app/build/$$app" ] || continue; \
	  cp "apps/$$app/build/$$app" "$(KITDIR)/bin/$$cmd" && ln -sf "$(KITDIR)/bin/$$cmd" "$(BINDIR)/$$cmd"; done
	@echo "installed nasmkit $(VERSION) in $(KITDIR)"
	@echo "commands in $(BINDIR): $(BIN_TOOLS) and the programs $$(cd "$(KITDIR)/bin" && echo *) (is $(BINDIR) on your PATH?)"

uninstall:
	rm -rf "$(KITDIR)"
	for t in $(BIN_TOOLS); do rm -f "$(BINDIR)/$$t"; done
	for a in $(APP_CMDS); do rm -f "$(BINDIR)/$${a##*:}"; done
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
	  tar -czf "$$tmp" --exclude=build --exclude=.claude --exclude='nasmkit-*.tar.gz' \
	      --transform 's,^\.,nasmkit-$(VERSION),' . && mv "$$tmp" nasmkit-$(VERSION).tar.gz; \
	fi
	@echo "wrote nasmkit-$(VERSION).tar.gz"

# a Debian package: the kit in /usr/share/nasmkit, the tools in /usr/bin
# (install with: sudo apt install ./nasmkit_VERSION-1_amd64.deb)
DEB_ROOT := build/deb/nasmkit
DEB_KIT  := $(DEB_ROOT)/usr/share/nasmkit
deb: lib apps
	rm -rf build/deb
	mkdir -p "$(DEB_KIT)/build" "$(DEB_ROOT)/usr/bin" "$(DEB_ROOT)/DEBIAN" "$(DEB_ROOT)/usr/share/doc/nasmkit"
	cp -r $(KIT_FILES) "$(DEB_KIT)/"
	rm -rf "$(DEB_KIT)/docs/.obsidian/workspace"* "$(DEB_KIT)/course/"*/build
	find "$(DEB_KIT)" -name __pycache__ -prune -exec rm -rf {} +
	cp $(LIB) "$(DEB_KIT)/build/"
	for t in $(BIN_TOOLS); do ln -s "../share/nasmkit/tools/$$t" "$(DEB_ROOT)/usr/bin/$$t"; done
	mkdir -p "$(DEB_KIT)/bin"
	for a in $(APP_CMDS); do app=$${a%%:*}; cmd=$${a##*:}; [ -f "apps/$$app/build/$$app" ] || continue; \
	  cp "apps/$$app/build/$$app" "$(DEB_KIT)/bin/$$cmd" && strip "$(DEB_KIT)/bin/$$cmd" && \
	  ln -s "../share/nasmkit/bin/$$cmd" "$(DEB_ROOT)/usr/bin/$$cmd"; done
	ln -s ../../nasmkit/README.md "$(DEB_ROOT)/usr/share/doc/nasmkit/README.md"
	cp LICENSE "$(DEB_ROOT)/usr/share/doc/nasmkit/copyright"
	chmod -R u=rwX,go=rX "$(DEB_ROOT)"
	sed -e 's/@VERSION@/$(VERSION)/' -e "s/@SIZE@/$$(du -sk "$(DEB_ROOT)/usr" | cut -f1)/" \
	    packaging/control.in > "$(DEB_ROOT)/DEBIAN/control"
	fakeroot dpkg-deb --build --root-owner-group "$(DEB_ROOT)" nasmkit_$(VERSION)-1_amd64.deb

