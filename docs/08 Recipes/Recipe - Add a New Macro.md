---
tags: [recipe, meta]
---
# Recipe - Add a New Macro

**Goal:** extend nasmkit itself: add a macro for a system call it does not cover yet, or a macro backed by a new routine in `libnasmkit.a`, document it, and keep the tests green.

Two worked examples, both built and tested in a copy of the repository:
- `sys_getppid`: a syscall macro (parent process ID);
- `streq A, B`: a new layer `str.inc` with a library routine `nk_streq` that compares two C strings.

For macros that only one program needs, skip all this: put them in a `.inc` file next to your program. `nkbuild` passes the program's own directory to NASM as an include path, so `%include "mymacros.inc"` finds it.

## Part 1: a syscall macro

### 1. Find the number and prototype
The x86-64 syscall numbers are in `/usr/include/x86_64-linux-gnu/asm/unistd_64.h`; the arguments are in `man 2 getppid`. `getppid` is number 110 and takes no arguments.

### 2. Add the number
In `include/syscalls.inc`, in the `numbers` block, keeping the list in numeric order:

```nasm
%define SYS_getppid        110
```

### 3. Add the macro
In the matching group of `syscalls.inc` (here `process`):

```nasm
%macro sys_getppid 0.nolist
  sys SYS_getppid                             ; rax = parent's pid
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

Routines that do more than one syscall belong in `libnasmkit.a`, behind a thin macro.

### 1. The include file: `include/str.inc`

```nasm
; =============================================================================
;  str.inc - string comparison                                      (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a. Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
;
;    streq A, B      rax = 1 if the NUL-terminated strings are equal, else 0
; =============================================================================

%ifndef NASMKIT_STR_INC
%define NASMKIT_STR_INC

%include "syscalls.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_streq
%endif

%macro streq 2.nolist
  __nk_load_c %1, %2
  call nk_streq
%endmacro

%endif ; NASMKIT_STR_INC
```

- The `%ifndef NASMKIT_STR_INC` guard makes double inclusion harmless.
- `%include "syscalls.inc"` gives the macro access to `__nk_load_c`, the internal helper that loads up to six arguments into the C argument registers `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` through the stack.
- **The extern guard:** a program needs `extern nk_streq`, but the library file that *defines* `nk_streq` also includes this file (to share constants and structures), and NASM rejects a symbol that is declared `extern` and then defined and made `global` in the same file (without the guard: `error: label 'nk_streq' inconsistently redefined`). The library sets `NASMKIT_BUILDING_LIB` before including; [[file.inc]] uses the same pattern.
- The header comment documents every macro: name, arguments, result, clobbered registers.

### 2. The routine: `lib/str.asm`

```nasm
; =============================================================================
;  lib/str.asm - runtime for str.inc                                (nasmkit)
; =============================================================================
;  System V ABI: args rdi, rsi; result rax; rbx, rbp, r12-r15 preserved.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "str.inc"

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
$ make lib && ar t build/libnasmkit.a
file.o
io.o
str.o
term.o
```

`nkbuild` always links the library; the linker pulls in only the object files a program uses.

### 3. Try it

<!-- doccheck: skip uses the macros this recipe adds -->
```nasm
; streq_demo.asm - try the new macros
%include "io.inc"
%include "str.inc"

section .text
global _start
_start:
    sys_getppid
    print_lit "parent pid: "
    print_udec rax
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
```
```text
$ tools/nkbuild t/streq_demo.asm
$ t/build/streq_demo swordfish
parent pid: 12
match
$ t/build/streq_demo sword; echo "exit=$?"
parent pid: 12
no match
exit=1
```

(The parent pid is whatever process started the program.)

## Part 3: document and test

### 1. `tools/doccheck` notices the new macros
```text
$ tools/doccheck
doccheck: macro 'streq' (str.inc) has no note in docs/04 Macros/
doccheck: macro 'sys_getppid' (syscalls.inc) has no note in docs/04 Macros/
```
Every `%macro` in `include/*.inc` whose name does not start with `__` must have a note. Internal helpers get the `__nk_` prefix so they are exempt.

### 2. Write the notes
One note per macro, named exactly like the macro, in `docs/04 Macros/<layer>/`: `docs/04 Macros/syscalls/sys_getppid.md` and a new folder `docs/04 Macros/str/` for `streq.md`. Follow the template in [[Writing the Docs]]; `tools/doccheck` requires the sections `## Syntax`, `## Example` and `## See also`. Model syscall note: [[sys_write]]. A new include file also gets a layer note in `docs/03 Layers/` (`str.inc.md`), an entry in the [[Macro Index]], and the routine goes into [[libnasmkit Routines]] (including its `aliases:` list).

### 3. Add a test
Add a test program to `tests/` (a `*_test.asm` with a `.expected` output file) and a check in `tests/run.sh`; [[Running the Tests]] explains the layout.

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
