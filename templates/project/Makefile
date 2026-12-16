# {{NAME}}: make builds with nkbuild (which tracks every dependency itself)
NKBUILD ?= nkbuild
NKTEST  ?= nktest

.PHONY: all run test clean
all:
	@$(NKBUILD) .
run: all
	./build/{{NAME}}
test:
	@$(NKTEST) .
clean:
	rm -rf build
