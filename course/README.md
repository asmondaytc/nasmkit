# nasmkit course: programs

Every example and exercise solution of the course in `docs/12 Course/` is a
file here, one folder per lesson (`01-first-program/`, ...).

For `NAME.asm`, optional files next to it:

- `NAME.expected`  the exact output it must print (`make test` compares)
- `NAME.stdin`     input fed to it
- `NAME.args`      command-line arguments, one line

A program without `.expected` (windows, interactive ones) only has to build.
Build and run one by hand: `nkbuild course/03-arithmetic/ex_arith.asm && ./course/03-arithmetic/build/ex_arith`.
