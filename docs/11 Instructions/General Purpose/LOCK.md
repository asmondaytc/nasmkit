---
tags: [instruction, group/atomic, prefix]
---
# LOCK

A prefix that makes one read-modify-write instruction on memory **atomic**: no other core can read or write that memory location between the read and the write. It is also a full memory barrier.

**Forms:** `lock` (`F0`) before a lockable instruction with a **memory destination** · **Extension:** base

## Lockable instructions
Only these, and only in the form whose destination is memory:

| Instruction | Atomic operation |
|---|---|
| [[ADD]], [[ADC]], [[SUB]], [[SBB]] | add / subtract |
| [[AND]], [[OR]], [[XOR]] | bitwise update |
| [[INC]], [[DEC]], [[NEG]], [[NOT]] | single-operand update |
| [[BTS]], [[BTR]], [[BTC]] | test-and-set / reset / complement one bit |
| [[XADD]] | fetch-and-add |
| [[XCHG]] | swap (**always** locked with a memory operand, prefix or not) |
| [[CMPXCHG]] | compare-and-swap |
| [[CMPXCHG16B]] (and CMPXCHG8B) | 16-byte (8-byte) compare-and-swap |

Anything else with `lock` (including a lockable instruction with a register destination, `lock add eax, ebx`, or `lock mov`) raises `#UD`: the program gets **`SIGILL`**. NASM warns (`instruction is not lockable`) but still assembles it. Checked on this machine: `lock add eax, ebx` → "Illegal instruction", exit status 132.

## Operation
```text
acquire exclusive ownership of the cache line(s) holding the operand
read, modify, write the operand
all earlier loads and stores are complete before; no later ones start before
```

## Flags
As for the instruction being locked.

## Examples
Two processes increment a counter in shared memory, one million times each. The plain `inc` loses updates; the locked one does not:

```nasm
; counter.asm - two processes increment one shared counter
%include "io.inc"

N equ 1000000

section .text
global _start
_start:
    ; one page of memory shared between parent and child after fork
    sys_mmap 0, 4096, PROT_READ|PROT_WRITE, MAP_SHARED|MAP_ANONYMOUS, -1, 0
    or_die "mmap"
    mov r12, rax                ; r12 -> [plain counter][locked counter]

    sys_fork
    or_die "fork"
    mov r13, rax                ; 0 in the child, child pid in the parent

    mov ecx, N
.loop:
    inc qword [r12]             ; read-modify-write, NOT atomic
    lock inc qword [r12+8]      ; atomic
    dec ecx
    jnz .loop

    test r13, r13
    jnz .parent
    sys_exit 0                  ; child is done

.parent:
    sys_wait 0                  ; wait for the child
    print_lit "without lock: "
    print_udec qword [r12]
    print_lit 10, "with lock:    "
    print_udec qword [r12+8]
    print_nl
    sys_exit 0
```
```text
without lock: 1974133
with lock:    2000000
```
The first number changes from run to run (1934285 on the next run); the second is always 2000000.

## Notes
- **Cost.** A locked instruction costs very roughly 8–25 cycles on current desktop cores even without contention (Agner Fog's instruction tables; it varies by core), and much more when two cores fight over the same cache line. Use them where you need them, not everywhere.
- **Barrier.** On x86 a locked instruction orders all memory accesses around it, like [[MFENCE]]. That is why `lock add qword [rsp], 0` or `xchg` is sometimes used as a cheaper full fence.
- **Split locks.** A locked access that crosses a cache-line boundary (64 bytes) works but is extremely slow and locks the whole bus; recent Linux kernels can warn about it or kill the process (`split_lock_detect`). Align atomic variables to their size.
- Plain aligned loads and stores of up to 8 bytes are already atomic on x86-64 (they cannot tear); `lock` is needed only for read-modify-write.
- Atomicity between **threads** works the same way. The example uses `fork` and a `MAP_SHARED` mapping to show the bare instructions ([[sys_mmap]], [[sys_fork]]); in a threaded program [[thread.inc]] gives you [[atomic_add]] (`lock xadd`) and [[atomic_cas]] (`lock cmpxchg`).

## See also
- [[XADD]], [[CMPXCHG]], [[CMPXCHG16B]], [[XCHG]]
- [[MFENCE]]: memory ordering
- [[PAUSE]]: spin-wait loops (has a spinlock example)
- [[Instruction Performance Basics]]
