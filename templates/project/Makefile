# {{NAME}}: make builds with nkbuild (which tracks every dependency itself)
NKBUILD ?= nkbuild

.PHONY: all run clean
all:
	@$(NKBUILD) .
run: all
	./build/{{NAME}}
clean:
	rm -rf build
