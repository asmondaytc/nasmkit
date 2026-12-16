---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# atomic_cas

Compare and swap: if the qword at `ADDR` still holds `OLD`, replace it with `NEW`, in one indivisible step. `rax` = 1 if it did, 0 if another value was there; `rdx` = the value that was there. The building block of lock-free code.

## Syntax
```nasm
atomic_cas ADDR, OLD, NEW
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | address of the qword (8-byte aligned) | label, register, `qword [mem]` holding the address |
| `OLD` | the value you expect to be there | immediate, register, `qword [mem]` |
| `NEW` | the value to put there if it is | immediate, register, `qword [mem]` |

## Result
- `rax` = 1: `[ADDR]` was `OLD` and is now `NEW`.
- `rax` = 0: `[ADDR]` was something else and is unchanged.
- `rdx` = the value `[ADDR]` held just before (equal to `OLD` when `rax` = 1). After a failure it is the fresh value to retry with.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
The number below a million with the longest [Collatz](https://en.wikipedia.org/wiki/Collatz_conjecture) chain, found with [[parallel_for]]. Every call that finds a longer chain than the record so far puts its own with `atomic_cas`: read the record, compare, and swap only if nobody changed it in between; if somebody did, look again.

```nasm
; atomic_cas.asm - a lock-free maximum: the longest Collatz chain below a million
%include "fmt.inc"
%include "thread.inc"

%define N 1000000

section .bss
best:  resq 1                           ; steps << 32 | number: the biggest wins
tries: resq 1                           ; compare-and-swaps that lost a race

section .text
global _start

; chain(i, ctx): count the steps from i down to 1, keep the record
proc chain, i, ctx
    uses rbx
    mov rax, [i]
    xor ebx, ebx
    .while rax u> 1
        test al, 1
        .if !zero                       ; odd: 3n + 1
            lea rax, [rax + rax*2 + 1]
        .else
            shr rax, 1
        .endif
        inc rbx
    .endw
    shl rbx, 32
    or rbx, [i]                         ; the candidate
    .while 1
        mov rcx, [best]                 ; what is there now (a plain read is fine)
        .break rbx u<= rcx              ; not a record: nothing to do
        atomic_cas best, rcx, rbx       ; still rcx? then put ours
        .break rax == 1
        atomic_inc tries                ; another thread changed it: look again
    .endw
endproc

_start:
    parallel_for N, chain, 0
    mov rbx, rax
    mov rax, [best]
    mov ecx, eax                        ; the low half: the number
    shr rax, 32                         ; the high half: the steps
    print "%d takes %d steps (%d threads; %d lost races)\n", rcx, rax, rbx, qword [tries]
    sys_exit 0
```
```text
837799 takes 524 steps (12 threads; 0 lost races)
```
The answer is the same every time; the number of lost races (two threads both found a new record at about the same moment, and one had to look again) changes from run to run, usually 0, 1 or 2.

## Notes
- **The retry loop** is the usual pattern: read the current value with a plain `mov`, compute the new one, `atomic_cas`; if it fails, start again from the current value. Unlike a [[mutex_lock]], no thread ever waits for another to finish its work.
- **Pack what belongs together** into one qword, as `steps << 32 | number` above: a CAS changes 8 bytes at once, so the record's length and its number can never be seen half updated. ([[CMPXCHG16B]] does 16 bytes, if you need it: write it yourself.)
- **Do once, whatever the number of threads** (a once flag): the thread that changes the flag from 0 to 1 does the work, the others skip it.
```nasm
    atomic_cas once, 0, 1
    .if rax == 1
        ; only one thread ever gets here
    .endif
```
  (Threads that need the result must still wait for it: with a second flag set with [[atomic_store]] when the work is done, or simply with a [[mutex_lock]] around the whole thing.)
- **The ABA problem:** a CAS only checks the value, not whether it changed and changed back. For counters and records like the one above that does not matter; for lock-free linked lists (a pointer freed and reused) it does. Take a mutex there.
- `rdx` is part of the result: move it to a callee-saved register before the next macro.

## Under the hood
```nasm
    ; rdi = ADDR, rsi = OLD, rdx = NEW
    mov rax, rsi
    lock cmpxchg [rdi], rdx             ; if [rdi] == rax: [rdi] = rdx, ZF = 1
                                        ; else rax = [rdi], ZF = 0
    mov rdx, rax                        ; what was there
    sete al
    movzx eax, al
```
See [[CMPXCHG]] and [[LOCK]].

## See also
- [[atomic_add]], [[atomic_store]], [[mutex_trylock]], [[parallel_for]]
- [[thread.inc#Memory order on x86-64]]
