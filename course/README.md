# nasmkit course: programs

Every example and exercise solution of the course in `docs/12 Course/` is a
file here, one folder per lesson (`01-first-program/`, ...).

For `NAME.asm`, optional files next to it:

- `NAME.expected`  the exact output it must print (`make test` compares)
- `NAME.stdin`     input fed to it
- `NAME.args`      command-line arguments, one line
- `NAME.keys` and `NAME.screen`  for a full-screen program (lesson 13): the
  keys sent to it in a tmux terminal and the screen that must result
  (`tests/tmux_screen.sh`)

A program with neither `.expected` nor `.screen` (windows, interactive ones)
only has to build.
Build and run one by hand: `nkbuild course/03-arithmetic/ex_arith.asm && ./course/03-arithmetic/build/ex_arith` (or `nk run course/03-arithmetic/ex_arith.asm`, which does both).

The folders follow the lessons: `01-first-program/` to `15-everyday/`, and
`15-everyday/` for lesson 15 (tests, nklint and the debugger). A test file
`NAME_test.asm` is a program too: its `.expected` is what its test runner
prints (`nk test` adds only a `== NAME_test.asm` line on top).
`15-everyday/first_try.asm` keeps its bugs on purpose (the lesson finds them),
and `first_try_test.asm` has no `.expected`, since its failures name the
file by its full path: `tests/checks/course15.sh` checks both instead.
