---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# atomic_add

Add a number to a qword in memory in one step that no other thread can interrupt: `rax` = the value before the addition.

## Syntax
```nasm
atomic_add ADDR, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | address of the qword (8-byte aligned) | label, register, `qword [mem]` holding the address |
| `N` | what to add (negative to subtract) | immediate, register, `qword [mem]` |

## Result
- `[ADDR]` = `[ADDR]` + `N`, as one indivisible step.
- `rax` = the value **before** the addition. So `rax` .. `rax + N - 1` is a range nobody else got: a way to hand out numbers or reserve space.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Four threads put their results into one shared array. Each reserves room with `atomic_add` on the "used" count, then fills its piece, which no other thread can have been given:

```nasm
; atomic_add.asm - threads reserve room in one shared array, then fill it
%include "fmt.inc"
%include "thread.inc"

section .bss
out:     resq 100                       ; the shared array
used:    resq 1                         ; items handed out so far
handles: resq 4
count:   resq 5                         ; count[v]: items holding v

section .text
global _start

; writer(k): reserve (k+1)*10 items, one by one or in pieces, fill with k+1
proc writer, k
    uses rbx, r12, r13
    mov r12, [k]
    inc r12                             ; the value to write: 1 .. 4
    imul r13, r12, 10                   ; how many items
    .while r13 > 0
        mov rbx, 3                      ; 3 items at a time (fewer at the end)
        .if rbx > r13
            mov rbx, r13
        .endif
        atomic_add used, rbx            ; rax = where our piece starts
        lea rcx, [rax + rbx]
        .while rax < rcx                ; nobody else writes there
            mov [out + rax*8], r12
            inc rax
        .endw
        sub r13, rbx
    .endw
endproc

_start:
    xor ebx, ebx
    .while rbx < 4
        thread_start writer, rbx
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 100
        mov rax, [out + rbx*8]          ; 0 would be a gap
        inc qword [count + rax*8]
        inc rbx
    .endw
    print "used %d; gaps %d; 1s %d, 2s %d, 3s %d, 4s %d\n", qword [used], qword [count], qword [count + 8], qword [count + 16], qword [count + 24], qword [count + 32]
    sys_exit 0
```
```text
used 100; gaps 0; 1s 10, 2s 20, 3s 30, 4s 40
```
Where each thread's items landed varies from run to run, but no item is written twice or left out. For adding up results, see the example in [[parallel_for]]: one `atomic_add` of a partial sum per piece of work.

## Notes
- **Why not `add [x], rax`?** A plain `add` to memory reads, adds and writes: two threads can both read the old value, and one addition is lost (see the counter in [[mutex_lock]]). `atomic_add` cannot lose one.
- **The qword must be 8-byte aligned** (`resq` in `.bss`, `alignb 8`, or a block from [[mem_alloc]]). A locked instruction on a value that crosses a cache line still works but is very slow, as it locks the whole memory bus.
- **Use it sparingly in hot loops.** It is about 2 ns when one thread does it; when several threads add to the same qword they pass its cache line around and each one costs 10–20 times that. Sum in a register and add once per piece of work.
- For a dword or byte counter, or `and`/`or` on flags, write the instruction yourself: `lock add dword [x], 1`, `lock or byte [flags], 4`, `lock xadd [x], eax`. See [[LOCK]].
- To read the value, a plain `mov rax, [ADDR]` is enough: an aligned qword is read in one piece on x86-64.

## Under the hood
```nasm
    ; rdi = ADDR, rsi = N
    mov rax, rsi
    lock xadd [rdi], rax                ; [rdi] += rax, rax = the old [rdi]
```
See [[XADD]] and [[LOCK]].

## See also
- [[atomic_inc]], [[atomic_cas]], [[atomic_store]], [[parallel_for]]
- [[thread.inc#Memory order on x86-64]]
