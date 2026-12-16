---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_brk

Move the "program break", the end of the heap area that follows the program's data. Moving it up gives you more memory right after the old end.

**Syscall:** number 12 (`SYS_brk`) · `man 2 brk` · kernel: `unsigned long brk(unsigned long addr);` (differs from C's `int brk(void *)`)

## Syntax
```nasm
sys_brk ADDR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | the new end of the heap, or 0 to only ask for the current end | register, immediate 0, `qword [mem]` |

## Result
- **`rax` = the program break after the call. It is never `-errno`.**
- Success: `rax` = `ADDR`.
- Failure: `rax` = the old break, unchanged. Compare `rax` with what you asked for to tell them apart.
- `sys_brk 0` always returns the current break.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
Grow the heap by 64 KiB and use the new memory:

```nasm
%include "io.inc"

%define GROW 65536

section .text
global _start
_start:
    sys_brk 0                   ; query: returns the current break
    mov r12, rax                ; r12 = start of our new memory
    lea rbx, [rax + GROW]
    sys_brk rbx                 ; ask for 64 KiB more
    cmp rax, rbx                ; success only if the new break == request
    jne .failed

    mov rdi, r12                ; use the memory: fill it with 'x'
    mov ecx, GROW
    mov al, 'x'
    rep stosb

    print_lit "heap grew by "
    mov rax, rbx
    sub rax, r12
    print_udec rax
    print_lit " bytes", 10
    sys_exit 0
.failed:
    fail "brk: out of memory"
```
```text
heap grew by 65536 bytes
```

## Notes
- **Do not test the result with [[jerr]] or [[or_die]].** The raw syscall returns an address on failure too. The C library's `brk()` returns 0 or -1, but that is a wrapper. Compare against the requested address, as the example does.
- **Query first.** The start of the heap is randomised, so call `sys_brk 0` and add to that.
- The new memory is zeroed. Shrinking the break (a lower `ADDR`) gives memory back.
- **Do not mix with libc's `malloc`** in programs that link libc (`global main`): malloc moves the break itself.
- Prefer [[alloc_pages]] / [[sys_mmap]] for new code: separate mappings can be freed individually and do not depend on a single contiguous heap.

## Under the hood
```nasm
    ; sys_brk rbx  expands to:
    sys SYS_brk, rbx
```

## See also
- [[alloc_pages]], [[sys_mmap]]: the usual alternative
- [[Recipe - Allocate Memory]]
- [[Error Handling]]: why this call is the exception
