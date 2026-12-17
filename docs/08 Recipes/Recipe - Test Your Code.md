---
tags: [recipe, layer/test]
---
# Recipe - Test Your Code

Write the program, write a test file next to it, run `nk test`. When a test fails you see the line, the check and both values; when you change the code later, the tests tell you at once what you broke. The macros are in [[test.inc]].

## 1. The program

A procedure worth testing (counting words has edge cases: blanks at the ends, runs of blanks, tabs):

```nasm
; wordcount.asm - count the words of the text given as arguments
%include "fmt.inc"
%include "args.inc"

section .text
global _start

; count_words(text) -> rax = the number of words (runs of non-blanks)
proc count_words, text
    uses rbx
    mov rbx, [text]
    xor eax, eax                        ; words
    xor ecx, ecx                        ; 1 while inside a word
    .while byte [rbx] != 0
        .if byte [rbx] == ' ' || byte [rbx] == 9 || byte [rbx] == 10
            xor ecx, ecx
        .elseif rcx == 0
            inc rax
            mov ecx, 1
        .endif
        inc rbx
    .endw
endproc

_start:
    args_init
    arg 1
    .if rax == 0
        fail "usage: wordcount TEXT"
    .endif
    invoke count_words, rax
    print "%d words\n", rax
    sys_exit 0
```

## 2. The tests

`wordcount_test.asm`, in the same folder: include [[test.inc]] first, then the program, then the tests. The program's `_start` is moved out of the way, so the tests can call `count_words` directly.

```nasm
; wordcount_test.asm - tests for count_words in wordcount.asm
%include "test.inc"
%include "wordcount.asm"

testcase "an empty text has no words"
    invoke count_words, ""
    expect_eq rax, 0
endtest

testcase "words separated by one space"
    invoke count_words, "one two three"
    expect_eq rax, 3
endtest

testcase "blanks at the ends and runs of blanks"
    invoke count_words, `  one   two\t\tthree \n`
    expect_eq rax, 3
endtest
```

## 3. Run them

```text
$ nk test
== wordcount_test.asm
  PASS  an empty text has no words
  PASS  words separated by one space
  PASS  blanks at the ends and runs of blanks
3 tests: 3 passed, 0 failed
```

Without arguments `nk test` runs every `*_test.asm` in the folder (or the project's `tests/`); `nk test wordcount.asm` runs only `wordcount_test.asm`; `nk test -- blank` only the tests whose name contains "blank".

## 4. A test that catches a mistake

Suppose a later change forgets tabs (`.if byte [rbx] == ' ' || byte [rbx] == 10`). The third test notices:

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

`left` is what the code gave (`rax`), `right` what the test expected. `nk test` exits with status 1, so `make test` or a script stops there.

## 5. In a project
Put test files in `tests/` (`tests/parser_test.asm`), include the headers of the code they test (`%include "parser.inc"`), and run `nk test` (or `make test`) anywhere in the project: each test file is built with all the project's sources except the one with the entry point (`_start` or `main`). `nk new project DIR` starts you with one.

## In the editor
In Lite XL, F6 runs the tests of the file or project and marks every failed check at its line with both values; Shift+F6 runs only the test at the caret ([[Lite XL - Tests and Output]]). [[Lesson 15 - The Everyday Loop]] of the course goes through the whole cycle: a procedure, its tests, nklint, the debugger.

## Tips
- **Test the procedures, not `_start`.** Keep the work in procedures with arguments and results (a [[proc]] each); `_start` only reads the arguments and prints. That is good structure anyway, and it makes everything testable.
- **One behaviour per test,** with a name that says it: the FAIL line then tells you what broke without reading code.
- **Checks keep every register,** so put them right after each step: `expect_eq rax, 3` and go on using `rax`.
- **Programs with `main`** (the C library) are tested the same way ([[test.inc]]).
- **Crashes and endless loops** fail only their test; the crash report shows the line. To step through a test in [[nkgdb]]: `NK_TEST_NOFORK=1 nkgdb build/wordcount_test -b wordcount.asm:12`.
- **Files and other side effects:** each test runs in its own process, but files it writes stay. Use a name with the process id, or clean up at the end of the test.

## See also
- [[test.inc]], [[testcase]], [[expect_eq]], [[expect_str]], [[nk]]
- [[Recipe - Structured Programs with proc]]
- [[Lite XL - Tests and Output]], [[Lesson 15 - The Everyday Loop]]
