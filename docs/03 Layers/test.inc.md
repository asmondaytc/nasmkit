---
tags: [layer]
---
# test.inc

Unit tests for your own programs: name a test, run some code, check the results. Every check that fails prints its line and both values; every test runs in its own process, so a crash or an endless loop fails that one test and the rest still run. [[nk]] `test` builds and runs them.

```nasm
%include "test.inc"
%include "calc.asm"                 ; the program to test (its _start is moved aside)

testcase "adds two numbers"
    invoke add2, 2, 3
    expect_eq rax, 5
endtest
```

## When to use it
Whenever a procedure is worth getting right: parsers, calculations, anything with edge cases. A test file is a small program, so it is built and run like any other ([[Building with nkbuild|nkbuild]] + run, or `nk test`), and it runs in milliseconds. See [[Recipe - Test Your Code]] for the whole workflow.

## What it includes
[[fmt.inc]], [[proc.inc]], [[args.inc]], [[debug.inc]] (and through them [[io.inc]], [[str.inc]]).

## Macros
| Macro | Checks / does |
|---|---|
| [[testcase]] `"NAME"` ... [[endtest]] | one test: a procedure the runner calls |
| [[expect_eq]] `A, B` / [[expect_ne]] | `A == B` / `A != B` |
| [[expect_lt]] / [[expect_le]] / [[expect_gt]] / [[expect_ge]] `A, B` | signed `<`, `<=`, `>`, `>=` |
| [[expect_ult]] / [[expect_ule]] `A, B` | unsigned `<`, `<=` |
| [[expect_true]] `A` / [[expect_false]] `A` | `A != 0` / `A == 0` |
| [[expect_str]] `A, B` | NUL-terminated strings equal |
| [[expect_mem]] `A, B, N` | `N` bytes equal |

Every check keeps **all** registers, the flags and the `xmm` registers, whether it passes or fails, so checks can go anywhere between the steps of the code under test. A failed check does not stop the test: the next lines still run (and can show more), and the test is reported as failed at its end.

## The program being tested
`test.inc` makes the test file's entry point the test runner, then renames `_start` and `main` (`%define _start nk_program_start`), so a one-file program can simply be included after it: its procedures and data become available to the tests, its own `_start` is never called. `NK_TEST` is defined in a test build, for the rare code that must know (`%ifdef NK_TEST`).

In a project (an `nkproject` folder), test files go in `tests/NAME_test.asm`; `nk test` (or `make test`) builds each of them together with all the project's sources except the one that has the entry point (`_start` or `main`), so tests call the project's procedures through its headers as `src/main.asm` does. A new project from `nk new project` comes with `tests/greet_test.asm`. Programs that use the C library (`global main`) are tested the same way: the runner is also a `main` (its `_start` is weak, so the C library's own `_start` wins and calls it), nkbuild sees the `global main` in the included program and links with gcc, and before each test's process ends the runner calls `fflush(NULL)`, so what a test printed with `printf` comes out before its PASS line, also into a pipe. The program's `main` is renamed `nk_program_main` like `_start`.

## Running tests
The runner calls the tests in the order they are written. Each one runs in a child process (`fork`):
- **a crash** (the [[crash_report]] shows the line) fails that test only: `FAIL  name (crashed: see the report above)`;
- **an endless loop** is stopped after `NK_TEST_TIMEOUT` seconds (default 10): `FAIL  name (timed out ...)`;
- memory or globals a test changes do not leak into the next test.

At the end: `N tests: P passed, F failed`, exit status 0 if all passed, 1 if not. Arguments select tests: only those whose name contains one of them run (`nk test -- parse` or `./build/calc_test parse`). `NK_TEST_NOFORK=1` runs everything in one process, which is what you want under [[nkgdb]] (a breakpoint in a test is then hit).

```text
$ nk test
== wordcount_test.asm
  PASS  an empty text has no words
  PASS  words separated by one space
/home/you/asm/wordcount_test.asm:17: failed: expect_eq rax, 3
    left:  2 (0x2)
    right: 3 (0x3)
  FAIL  blanks at the ends and runs of blanks
3 tests: 2 passed, 1 failed
```

## Notes
- [[nklint]] knows that the checks change nothing, so it does not warn about registers read after them.

## See also
- [[Recipe - Test Your Code]], [[nk]], [[debug.inc]] ([[assert]] for checks inside the program itself)
