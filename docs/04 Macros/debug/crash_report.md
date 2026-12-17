---
tags: [macro, layer/debug]
layer: "[[debug.inc]]"
---
# crash_report

Install crash reports: from now on, if the program crashes, it prints the signal, the source file and line where it happened with the text of that line, the chain of procs that called it, and the registers, and then ends exactly as it would have without the report.

## Syntax
```nasm
crash_report
```

## Parameters
None.

## Result
Nothing visible until a crash, and no useful value in any register. It installs a handler for **SIGSEGV** (invalid memory access), **SIGBUS** (bad memory access), **SIGFPE** (division by zero, quotient too big), **SIGILL** (illegal instruction) and **SIGABRT** ([[assert]], a double [[mem_free]], …).

## The report
On one of those signals, stderr gets:

```text

*** crash: SIGNAL (what it means) [at address ADDRESS]
  at FILE:LINE in FUNCTION
      LINE | the source line itself
  called from FILE:LINE in FUNCTION
  ...
registers:
  rax …  rbx …  rcx …  rdx …
  ...
  rip …  flags …
```

Then the program is ended by the same signal, with the default action: the exit status is the usual one (139 for SIGSEGV, 136 for SIGFPE, 134 for SIGABRT) and a core dump is written if your system is set up for them.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r10, r11 (it makes two system calls: `sigaltstack` and `rt_sigaction`)
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; crash.asm - crash_report: a bad pointer three procs deep
%include "debug.inc"

section .text
global _start

proc find_item, list
    mov rbx, [list]
    mov rax, [rbx]              ; crashes when list is 0
endproc

proc lookup, key
    uses rbx
    invoke find_item, 0
endproc

proc run
    invoke lookup, 7
endproc

_start:
    crash_report                ; first thing: crashes now print a report
    invoke run
    sys_exit 0
```
```text

*** crash: SIGSEGV (invalid memory access) at address 0x0
  at crash.asm:9 in find_item
      9 |     mov rax, [rbx]              ; crashes when list is 0
  called from crash.asm:14 in lookup
  called from crash.asm:18 in run
  called from crash.asm:23 in _start
registers:
  rax 0000000000000000  rbx 0000000000000000  rcx 00000000004010d9  rdx 0000000000000000
  rsi 0000000000405000  rdi 0000000000000000  rbp 00007ffccc3dd820  rsp 00007ffccc3dd810
   r8 0000000000000000   r9 0000000000000000  r10 0000000000000008  r11 0000000000000246
  r12 0000000000000000  r13 0000000000000000  r14 0000000000000000  r15 0000000000000000
  rip 0000000000401010  flags 10202
$ echo $?
139
```

Without `crash_report` the same program prints only:

```text
Segmentation fault
```

### Endless recursion

The handler runs on its own stack, so a stack overflow is reported too, and repeated frames are collapsed:

```nasm
; deep.asm - endless recursion: the stack overflows
%include "debug.inc"

section .text
global _start

proc forever, n
    mov rax, [n]
    inc rax
    invoke forever, rax         ; no way out
endproc

_start:
    crash_report
    invoke forever, 0
    sys_exit 0
```
```text

*** crash: SIGSEGV (invalid memory access) at address 0x7ffe1cd7dff8
  at deep.asm:10 in forever
      10 |     invoke forever, rax         ; no way out
  called from deep.asm:10 in forever
  ... the same call 14 more time(s)
  ... (more callers not shown)
```

(Registers omitted here.) The fault address just below a page boundary near the top of the address space is the tell-tale sign of a stack overflow. At most 16 frames are collected.

### A failed assert

```nasm
; abort.asm - a failed assert, with crash_report
%include "debug.inc"

section .text
global _start

proc check_count, n
    mov rbx, [n]
    assert rbx <= 10, "count too large"
endproc

_start:
    crash_report
    invoke check_count, 12
    sys_exit 0
```
```text
/home/you/asm/abort.asm:9: assertion failed: count too large

*** crash: SIGABRT (the program stopped itself: assert, double free, ...)
  at debug.asm:136 in nk_assert_fail
  called from abort.asm:9 in check_count
  called from abort.asm:14 in _start
```

## How it works
- **Its own stack.** `sigaltstack` gives the handler a 64 KiB stack of its own (`SA_ONSTACK`), so it still runs when the program's stack is exhausted.
- **The callers** are found by following the `rbp` frame chain: every [[proc]] and [[cfunc]] starts with `push rbp / mov rbp, rsp`, so `[rbp + 8]` is the return address into the caller and `[rbp]` the caller's `rbp`. The walk stops at `rbp = 0` (as `_start` and libc's start code leave it), at a misaligned value or one outside the 8 MiB above the crash's `rsp`, or after 16 frames. Each return address is looked up one byte earlier, inside the `call` instruction, so the line shown is the line of the call.
- **SIGABRT** comes from a library routine without a frame of its own (the assert and heap checks). For it the handler also takes the return address at `[rsp]`, if it lies between the linker's `__executable_start` and `etext`, i.e. in the program's code. That is how `check_count` appears above.
- **File, line and function** come from the DWARF debug information that [[Building with nkbuild|nkbuild]] always adds. The handler resolves the program's real path with `readlink("/proc/self/exe")` (in the child, `/proc/self` would be addr2line itself), then runs `/usr/bin/addr2line -f -e PATH ADDRESS...` with `fork` and `execve` and reads its output through a pipe. The source line is read from the file with `open`, `fstat` and `mmap`.
- **Function names** are the nearest symbol before the address. nkbuild removes NASM's internal labels (`..@123.next0`, made by `.if` and other macros) from the program with `objcopy` after linking, so the name is the proc's.
- **A full-screen program** gets its terminal back first: if [[term_raw]] set `nk_exit_hook`, the handler calls it (raw mode off, colours reset, cursor shown, main screen) before printing.
- **Ending.** The handler is installed with `SA_RESETHAND | SA_NODEFER`, so after the report the signal's action is back to the default; the handler sends the same signal to itself with `kill(getpid(), sig)` and the program ends as it would have.

## Notes
- Call it **once, early**: the first line of `_start` after [[args_init]], or the first line of `main` after [[args_init_main]]. The `structured`, `cli`, `server`, `worker` and `project` templates and the applications (all but `ff` and `httpd`) already do.
- **Code without an `rbp` frame** is skipped in the list of callers: a hand-written function that does not `push rbp / mov rbp, rsp` does not appear, and neither does the call site inside the proc that called it. A crash in a library routine called from a proc therefore shows the routine and the proc's caller, but not the line inside the proc. Example, a double [[mem_free]] called from `release`:
  ```text
  nasmkit: mem_free/mem_realloc: block already freed (double free): 0x7f6f4d7cf010

  *** crash: SIGABRT (the program stopped itself: assert, double free, ...)
    at heap.asm:494 in report
    called from heap.asm:646 in m_free
    called from twice.asm:17 in _start
  ```
  The call `mem_free qword [block]` in `release` is not listed, `_start`'s call of `release` is.
- Functions are named after their enclosing label: [[Building with nkbuild|nkbuild]] removes NASM's internal `..@` labels and all `.local` labels from the linked program (the line information stays), so a crash at `.loop` inside `scan` is reported `in scan`. Use `file:line` (not a local label) to set gdb breakpoints.
- **addr2line** (binutils) must be installed; without it, or if the program has no debug information, the report lists bare addresses (`at 0x401010`, `called from 0x401032`). nkbuild always assembles with `-g -F dwarf`.
- In a program that uses the C library, output still in C's `printf` buffer is **not** printed when the program crashes into a pipe or a file (a terminal gets each line at once). The handler cannot flush libc's buffers safely.
- Signals the program handles itself, or that nasmkit installed elsewhere (SIGINT etc. from [[term_raw]]), are not affected. Running under gdb, gdb stops at the signal first; `continue` then shows the report.
- Not reported: `SIGKILL`, exit through [[fail]]/[[die]] (those print their own message and exit normally), and infinite loops.

## Under the hood
```nasm
    call nk_crash_report_install      ; lib/crash.asm
```

## See also
- [[dump_regs]], [[assert]]
- [[Debugging with edb and gdb]]: crash reports first, gdb for the rest
- [[Troubleshooting#Reading a crash report]]
- [[Error Handling]]
