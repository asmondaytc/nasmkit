---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# atomic_inc

Add 1 to a qword in memory in one indivisible step: `rax` = the value before. A counter, or a ticket dispenser, that several threads can use at once.

## Syntax
```nasm
atomic_inc ADDR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | address of the qword (8-byte aligned) | label, register, `qword [mem]` holding the address |

## Result
- `[ADDR]` = `[ADDR]` + 1.
- `rax` = the value **before** the increment: every caller gets a different number.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Eight threads take 10000 numbered tickets each. Since every ticket number is given to one thread only, that thread can write `seen[ticket]` without a lock:

```nasm
; atomic_inc.asm - unique ticket numbers for eight threads
%include "fmt.inc"
%include "thread.inc"

%define PER 10000                       ; tickets per thread

section .bss
next:    resq 1                         ; the next ticket number
seen:    resb 8 * PER                   ; seen[t]: how often ticket t was given
handles: resq 8

section .text
global _start

proc take_tickets, arg
    uses rbx
    xor ebx, ebx
    .while rbx < PER
        atomic_inc next                 ; rax = my ticket: nobody else gets it
        inc byte [seen + rax]           ; so no other thread writes this byte
        inc rbx
    .endw
endproc

_start:
    xor ebx, ebx
    .while rbx < 8
        thread_start take_tickets, 0
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 8
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    xor ecx, ecx
    xor edx, edx                        ; tickets not given exactly once
    .while rcx < 8 * PER
        .if byte [seen + rcx] != 1
            inc rdx
        .endif
        inc rcx
    .endw
    print "%d tickets given, %d given twice or never\n", qword [next], rdx
    sys_exit 0
```
```text
80000 tickets given, 0 given twice or never
```

## Notes
- It is [[atomic_add]] with `N` = 1, and has its notes: an aligned qword, a plain `mov` to read it, and a cost that grows when many threads use the same counter at once.
- To count *down*, use `atomic_add ADDR, -1`; `rax` = the value before, so `rax` = 1 means "this was the last one" (for example the last of several workers to finish).
- `inc qword [x]` without `lock` is **not** atomic, although it is one instruction: the CPU still reads, adds and writes, and another core can write in between. In a single thread it is fine.

## Under the hood
```nasm
    ; atomic_inc ADDR expands to atomic_add ADDR, 1:
    mov rax, 1
    lock xadd [rdi], rax
```

## See also
- [[atomic_add]], [[atomic_cas]], [[mutex_lock]]
- [[thread.inc]], [[XADD]]
