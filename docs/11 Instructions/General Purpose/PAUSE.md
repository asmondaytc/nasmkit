---
tags: [instruction, group/atomic]
---
# PAUSE

A hint for spin-wait loops: "this is a busy-wait". It delays the next instruction briefly, saves power, lets the sibling hyperthread run, and avoids a costly memory-order pipeline flush when the awaited value finally changes.

**Forms:** `pause` (`F3 90`) · **Extension:** SSE2 (decodes as `rep nop` on older CPUs, so it is safe everywhere)

## Operation
```text
delay for an implementation-specific time; no architectural effect
```

## Flags
Not affected.

## Examples
A spinlock shared by two processes, protecting an ordinary (non-atomic) increment:

```nasm
; spin.asm - a spinlock shared by two processes
%include "io.inc"

N equ 1000000

section .text
global _start
_start:
    ; shared page: [r12] = lock (0 free, 1 taken), [r12+8] = counter
    sys_mmap 0, 4096, PROT_READ|PROT_WRITE, MAP_SHARED|MAP_ANONYMOUS, -1, 0
    or_die "mmap"
    mov r12, rax
    sys_fork
    or_die "fork"
    mov r13, rax                ; 0 in the child

    mov ebx, N
.again:
    ; --- acquire
.try:
    mov eax, 1
    xchg eax, [r12]             ; atomic swap (xchg with memory is always locked)
    test eax, eax
    jz  .locked                 ; it was 0: we own the lock now
.spin:
    pause                       ; be polite to the other hyperthread
    cmp dword [r12], 0          ; read-only wait until it looks free
    jne .spin
    jmp .try
.locked:
    ; --- critical section: an ordinary, non-atomic increment
    inc qword [r12+8]
    ; --- release: a plain store is enough on x86
    mov dword [r12], 0
    dec ebx
    jnz .again

    test r13, r13
    jnz .parent
    sys_exit 0
.parent:
    sys_wait 0
    print_lit "counter: "
    print_udec qword [r12+8]
    print_nl
    sys_exit 0
```
```text
counter: 2000000
```

The inner `.spin` loop only *reads* the lock ("test and test-and-set"): reading keeps the cache line shared, while hammering it with `xchg` would bounce it between cores.

## Notes
- **How long?** It varies a lot. Intel raised the `pause` latency from about 10 cycles to about 140 cycles with Skylake (Intel optimisation manual); AMD Zen cores are in the tens of cycles. Do not use `pause` to time anything; for real waiting use [[sys_nanosleep]] or a futex.
- A pure spinlock in user space burns a whole core while it waits, and if the lock holder is descheduled, the waiter spins for a whole time slice. Production locks spin briefly or not at all and then sleep in the kernel (futex); nasmkit's [[mutex_lock]] tries once with `lock cmpxchg` and otherwise sleeps in `futex`. The example is for learning.
- `pause` is a NOP architecturally; a program is correct without it, only slower and hotter.

## See also
- [[LOCK]], [[XCHG]], [[CMPXCHG]]
- [[MFENCE]]: the memory-ordering rules that make a plain-store release correct
- [[NOP]]
