---
tags: [recipe, meta]
---
# Recipe - Add a New Macro

**Goal:** extend nasmkit itself: add a macro for a system call it does not cover yet, or a macro backed by a new routine in `libnasmkit.a`, document it, and keep the tests green.

Two worked examples, both built and tested in a copy of the repository:
- `sys_uname`: a syscall macro (kernel name, release and machine);
- `streq A, B`: a new layer `mystr.inc` with a library routine `nk_streq` that compares two C strings.

For macros that only one program needs, skip all this: put them in a `.inc` file next to your program. `nkbuild` passes the program's own directory to NASM as an include path, so `%include "mymacros.inc"` finds it.

## Part 1: a syscall macro

### 1. Find the number and prototype
The x86-64 syscall numbers are in `/usr/include/x86_64-linux-gnu/asm/unistd_64.h`; the arguments are in `man 2 uname`. `uname` is number 63 and takes one argument, a pointer to a `struct utsname` that the kernel fills in:

```sh
$ grep -w __NR_uname /usr/include/x86_64-linux-gnu/asm/unistd_64.h
#define __NR_uname 63
```

The structure is six NUL-terminated strings of 65 bytes each (`sysname`, `nodename`, `release`, `version`, `machine`, `domainname`; see `/usr/include/linux/utsname.h`), 390 bytes in all.

### 2. Add the number
In `include/syscalls.inc`, in the `numbers` block, keeping the list in numeric order:

```nasm
%define SYS_uname           63
```

### 3. Add the macro
In the matching group of `syscalls.inc` (here `process`, next to [[sys_getpid]]):

```nasm
%macro sys_uname 1.nolist
  sys SYS_uname, %1                           ; struct utsname* (6 x 65 bytes)
%endmacro
```

The rules every syscall macro follows:
- **Name:** `sys_` + the man-page name.
- **Arguments:** the C prototype's order, so the man page is the documentation. The number after the name is the argument count; use a range with defaults for optional ones, as in `%macro sys_open 2-3.nolist 0`.
- **`.nolist`:** always. It makes the debugger show the calling line for the whole expansion ([[Debug Info and .nolist Macros]]), and `nasm -l` listings stay short.
- **Body:** one line, through the generic [[sys]] macro, which loads arguments through the stack into `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` ([[How Macro Arguments Are Passed]]).
- A comment with the argument names.

New constants for the syscall's flags go in the `constants` block, named exactly as in the C headers.

## Part 2: a library routine and a new layer

Routines that do more than one syscall belong in `libnasmkit.a`, behind a thin macro. The example is a small string layer, `mystr.inc` (nasmkit's real [[str.inc]] is the full version of the same idea, with [[str_eq]]).

### 1. The include file: `include/mystr.inc`

```nasm
; =============================================================================
;  mystr.inc - string comparison                                    (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a. Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
;
;    streq A, B      rax = 1 if the NUL-terminated strings are equal, else 0
; =============================================================================

%ifndef NASMKIT_MYSTR_INC
%define NASMKIT_MYSTR_INC

%include "syscalls.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_streq
%endif

%macro streq 2.nolist
  __nk_load_c %1, %2
  call nk_streq
%endmacro

%endif ; NASMKIT_MYSTR_INC
```

- The `%ifndef NASMKIT_MYSTR_INC` guard makes double inclusion harmless.
- `%include "syscalls.inc"` gives the macro access to `__nk_load_c`, the internal helper that loads up to six arguments into the C argument registers `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` through the stack.
- **The extern guard:** a program needs `extern nk_streq`, but the library file that *defines* `nk_streq` also includes this file (to share constants and structures), and NASM rejects a symbol that is declared `extern` and then defined and made `global` in the same file (without the guard: `error: label 'nk_streq' inconsistently redefined`). The library sets `NASMKIT_BUILDING_LIB` before including; [[file.inc]] uses the same pattern.
- The header comment documents every macro: name, arguments, result, clobbered registers.

### 2. The routine: `lib/mystr.asm`

```nasm
; =============================================================================
;  lib/mystr.asm - runtime for mystr.inc                            (nasmkit)
; =============================================================================
;  System V ABI: args rdi, rsi; result rax; rbx, rbp, r12-r15 preserved.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "mystr.inc"

section .text
global nk_streq

; -----------------------------------------------------------------------------
; nk_streq(a, b) -> rax = 1 if equal, 0 if not
; -----------------------------------------------------------------------------
nk_streq:
    xor eax, eax
.next:
    mov cl, [rdi]
    cmp cl, [rsi]
    jne .done                   ; differ: rax = 0
    inc rdi
    inc rsi
    test cl, cl
    jnz .next
    inc eax                     ; both ended together: equal
.done:
    ret
```

Conventions for library routines ([[libnasmkit Routines]]):
- Name `nk_` + the macro name, declared `global`.
- System V ABI: arguments in `rdi`, `rsi`, `rdx`, ...; result in `rax` (and `rdx` for a second one); preserve `rbx`, `rbp`, `r12`-`r15`; anything else may be clobbered.
- Only system calls, no libc, so the routine works in `_start` and `main` programs alike.
- Do not rely on the stack being 16-byte aligned (macro callers do not align it).

The `Makefile` assembles every `lib/*.asm` into `build/libnasmkit.a`, so the new file needs no build changes:

```text
$ make lib && ar t build/libnasmkit.a | tr '\n' ' '
args.o buf.o crash.o curses.o debug.o dir.o file.o fmt.o fmtbuf.o fmtsize.o font5x7.o game.o hash.o heap.o ini.o io.o map.o memfind.o mutex.o mystr.o net.o opts.o pwalk.o queue.o random.o regex.o simd.o sort.o spawn.o str.o term.o test.o thread.o time.o utf8.o vec.o
```

`nkbuild` always links the library; the linker pulls in only the object files a program uses.

### 3. Try it

<!-- doccheck: skip uses the macros this recipe adds -->
```nasm
; streq_demo.asm - try the new macros
%include "io.inc"
%include "mystr.inc"

section .text
global _start
_start:
    sys_uname uts
    or_die "uname"
    print_lit "running on "
    print_cstr uts + 2*65               ; release, offset 130
    print_lit " "
    print_cstr uts + 4*65               ; machine, offset 260
    print_nl

    mov rbx, [rsp + 16]                 ; argv[1] (or 0)
    test rbx, rbx
    jz .usage
    streq rbx, password
    test rax, rax
    jz .wrong
    print_lit "match", 10
    sys_exit 0
.wrong:
    print_lit "no match", 10
    sys_exit 1
.usage:
    fail "usage: streq_demo WORD"

section .rodata
password: db "swordfish", 0

section .bss
uts: resb 6*65                          ; struct utsname: six 65-byte strings
```
```text
$ tools/nkbuild t/streq_demo.asm
$ t/build/streq_demo swordfish
running on 7.3.6+deb14-amd64 x86_64
match
$ t/build/streq_demo sword; echo "exit=$?"
running on 7.3.6+deb14-amd64 x86_64
no match
exit=1
```

(The first line shows the running kernel's release and machine, so it differs between systems.)

## Part 3: document and test

### 1. `tools/doccheck` notices the new macros
```text
$ tools/doccheck
doccheck: macro 'streq' (mystr.inc) has no note in docs/04 Macros/
doccheck: macro 'sys_uname' (syscalls.inc) has no note in docs/04 Macros/
```
Every `%macro` in `include/*.inc` whose name does not start with `__` must have a note. Internal helpers get the `__nk_` prefix so they are exempt.

### 2. Write the notes
One note per macro, named exactly like the macro, in `docs/04 Macros/<layer>/`: `docs/04 Macros/syscalls/sys_uname.md` and a new folder `docs/04 Macros/mystr/` for `streq.md`. Follow the template in [[Writing the Docs]]; `tools/doccheck` requires the sections `## Syntax`, `## Example` and `## See also`. Model syscall note: [[sys_write]]. A new include file also gets a layer note in `docs/03 Layers/` (`mystr.inc.md`), and the routine goes into [[libnasmkit Routines]] (including its `aliases:` list). The [[Macro Index]] is generated from the notes: run `tools/docindex` after adding them (`tools/doccheck` reports an index that is out of date).

### 3. Add a test
Add a test program to `tests/` (for example a `*_test.asm` whose output is compared with a `.expected` file, or tests written with [[test.inc]]) and a new file `tests/checks/NAME.sh` that runs it: `tests/run.sh` sources every file in `tests/checks/` and gives it the helpers `check`, `ok`, `bad` and `skp` (see `tests/checks/README.md`). [[Running the Tests]] explains the layout. For the routine's own logic, [[Recipe - Test Your Code]] shows `testcase` ... `endtest`.

### 4. Run everything
```sh
make test          # builds everything, runs every check, ends with tools/doccheck
tools/doccheck -v  # the documentation check on its own, with a summary line
```

## See also
- [[Writing the Docs]]
- [[Linux System Calls]], [[Syscall Numbers]]
- [[How Macro Arguments Are Passed]]
- [[libnasmkit Routines]]
- [[Running the Tests]]
