; =============================================================================
;  test.inc - unit tests for your own code                          (nasmkit)
; =============================================================================
;  A test file is a program: include test.inc, then the code to test, then
;  the tests. Build and run it with  nk test  (or nkbuild + run).
;
;      %include "test.inc"
;      %include "calc.asm"          ; a one-file program: its _start is
;                                   ; renamed, so the tests' runner starts
;      testcase "adds two numbers"
;          invoke add2, 2, 3
;          expect_eq rax, 5
;      endtest
;
;  testcase "NAME" ... endtest   one test: a proc (local, uses, .if ...
;                            work); `return` ends it early
;  Checks (a failed check prints FILE:LINE, the check as written and the
;  values, and the test goes on; the test fails if any check failed). They
;  keep EVERY register, the flags and the xmm registers:
;    expect_eq A, B      A == B (64-bit)      expect_ne A, B   A != B
;    expect_lt A, B      A < B  (signed)      expect_le A, B   A <= B
;    expect_gt A, B      A > B  (signed)      expect_ge A, B   A >= B
;    expect_ult A, B     A < B  (unsigned)    expect_ule A, B  A <= B
;    expect_true A       A != 0               expect_false A   A == 0
;    expect_str A, B     NUL-terminated strings equal (A, B: addresses or
;                        "literals")
;    expect_mem A, B, N  N bytes at A and B equal
;  The runner (the program's _start): every test runs in its own child
;  process, so a crash or an endless loop fails that test only (a crash
;  report shows the line; after NK_TEST_TIMEOUT seconds, default 10, the
;  test is stopped). Output: "PASS name" / "FAIL name" and a summary; exit
;  status 0 if all passed, else 1. Arguments: run only the tests whose
;  name contains one of them. NK_TEST_NOFORK=1 runs them in one process
;  (for nkgdb: a breakpoint in a test then works).
;  NK_TEST is defined (%ifdef NK_TEST) in a test build.
; =============================================================================

%ifndef NASMKIT_TEST_INC
%define NASMKIT_TEST_INC

%include "fmt.inc"
%include "proc.inc"
%include "args.inc"
%include "debug.inc"

%define NK_TEST 1

%ifndef NASMKIT_BUILDING_LIB
extern nk_test_main, nk_test_check, nk_test_check_mem, nk_test_failures, nk_test_flush
%endif

; the runner is this program's entry point: _start for a program without
; the C library (it is weak: with the C library, the C library's _start
; wins and calls main, the other way in)
extern fflush:weak                ; only there with the C library
section .text
global _start:weak
global main
_start:
    args_init
    jmp ..@nk_test_go
main:
    args_init_main
    mov rax, fflush               ; 0 without the C library
    mov [nk_test_flush], rax      ; the runner calls fflush(NULL) before a
..@nk_test_go:                    ; test's process ends (printf output)
    crash_report
    jmp nk_test_main
; a program included after this keeps its own entry point out of the way
%define _start nk_program_start
%define main nk_program_main

%assign __nk_test_n 0

%macro testcase 1.nolist
  %assign __nk_test_n __nk_test_n + 1
  [section nk_tests progbits alloc noexec nowrite align=8]
    dq ..@nk_test_%[__nk_test_n], %%name, %%file, __?LINE?__
  [section .rodata]
  %%name: db %1, 0
  %%file: db __?FILE?__, 0
  __?SECT?__
  proc ..@nk_test_%[__nk_test_n]
%endmacro

%macro endtest 0.nolist
  endproc
%endmacro

; __nk_expect OP, "text", A [, B [, N]] - save everything, check, restore
%macro __nk_expect 3-5.nolist
  pushfq
  push rax
  push rcx
  push rdx
  push rsi
  push rdi
  push r8
  push r9
  push r10
  push r11
  %if %0 == 5
    __nk_load_c %3, %4, %5
  %elif %0 == 4
    __nk_load_c %3, %4
  %else
    __nk_load_c %3
  %endif
  [section .rodata]
  %%text: db %2, 0
  %%file: db __?FILE?__, 0
  __?SECT?__
  %if %0 == 5
    mov ecx, __?LINE?__
    lea r8, [rel %%text]
    lea r9, [rel %%file]
    call nk_test_check_mem
  %else
    mov edx, %1
    mov ecx, __?LINE?__
    lea r8, [rel %%text]
    lea r9, [rel %%file]
    call nk_test_check
  %endif
  pop r11
  pop r10
  pop r9
  pop r8
  pop rdi
  pop rsi
  pop rdx
  pop rcx
  pop rax
  popfq
%endmacro

; each check: the text as written, for the failure message
%macro expect_eq 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_eq ", %%a, ", ", %%b
  __nk_expect 0, %%t, %1, %2
%endmacro
%macro expect_ne 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_ne ", %%a, ", ", %%b
  __nk_expect 1, %%t, %1, %2
%endmacro
%macro expect_lt 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_lt ", %%a, ", ", %%b
  __nk_expect 2, %%t, %1, %2
%endmacro
%macro expect_le 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_le ", %%a, ", ", %%b
  __nk_expect 3, %%t, %1, %2
%endmacro
%macro expect_gt 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_gt ", %%a, ", ", %%b
  __nk_expect 4, %%t, %1, %2
%endmacro
%macro expect_ge 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_ge ", %%a, ", ", %%b
  __nk_expect 5, %%t, %1, %2
%endmacro
%macro expect_ult 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_ult ", %%a, ", ", %%b
  __nk_expect 9, %%t, %1, %2
%endmacro
%macro expect_ule 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_ule ", %%a, ", ", %%b
  __nk_expect 10, %%t, %1, %2
%endmacro
%macro expect_true 1.nolist
  %defstr %%a %1
  %strcat %%t "expect_true ", %%a
  __nk_expect 6, %%t, %1
%endmacro
%macro expect_false 1.nolist
  %defstr %%a %1
  %strcat %%t "expect_false ", %%a
  __nk_expect 7, %%t, %1
%endmacro
%macro expect_str 2.nolist
  %defstr %%a %1
  %defstr %%b %2
  %strcat %%t "expect_str ", %%a, ", ", %%b
  __nk_expect 8, %%t, %1, %2
%endmacro
%macro expect_mem 3.nolist
  %defstr %%a %1
  %defstr %%b %2
  %defstr %%n %3
  %strcat %%t "expect_mem ", %%a, ", ", %%b, ", ", %%n
  __nk_expect 0, %%t, %1, %2, %3
%endmacro

%endif ; NASMKIT_TEST_INC
