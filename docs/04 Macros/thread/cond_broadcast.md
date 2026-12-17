---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# cond_broadcast

Wake **every** thread that sleeps in [[cond_wait]] on the condition `C`. Use it for a change that concerns all of them: the work is finished, the gate is open, the program is stopping.

## Syntax
```nasm
cond_broadcast C
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `C` | address of the condition (a dword) | label, register, `qword [mem]` holding the address |

## Result
- Every thread waiting on `C` wakes up; each then takes the mutex in turn and checks the state. If none waits, nothing happens.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A start gate: four threads wait until the main thread opens it. One broadcast lets them all through. With [[cond_signal]] instead, one thread would start and the other three would sleep for ever.

```nasm
; cond_broadcast.asm - four threads wait at a gate; one broadcast lets all go
%include "fmt.inc"
%include "thread.inc"
%include "time.inc"

section .bss
handles: resq 4
go:      resq 1                         ; 0 = gate closed, 1 = open
started: resq 1                         ; threads past the gate
mtx:     resd 1                         ; protects go
opened:  resd 1                         ; condition: the gate was opened

section .text
global _start

proc runner, arg
    mutex_lock mtx
    .while qword [go] == 0              ; closed: wait for it to open
        cond_wait opened, mtx
    .endw
    mutex_unlock mtx
    atomic_inc started
endproc

_start:
    xor ebx, ebx
    .while rbx < 4
        thread_start runner, 0
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    sleep_ms 50                         ; they all reach the gate and wait
    print "before the gate opens: %d started\n", qword [started]
    mutex_lock mtx
    mov qword [go], 1
    mutex_unlock mtx
    cond_broadcast opened               ; wake every waiting thread
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    print "after one cond_broadcast: %d started\n", qword [started]
    sys_exit 0
```
```text
before the gate opens: 0 started
after one cond_broadcast: 4 started
```

## Notes
- **Set the state under the mutex, then broadcast**, as with [[cond_signal]]. A thread that reaches the gate after it opened sees `go` = 1 in its loop and does not wait at all.
- **All wake, one at a time gets the mutex.** Each woken thread locks the mutex again inside [[cond_wait]], so they go through one by one; keep what they do under the lock short.
- **Waking too many is safe, waking too few is not.** Every waiter re-checks the state in its loop and goes back to sleep if the change was not for it, so a broadcast where a signal would do only costs time. When in doubt, broadcast.
- The work queue uses a broadcast at the end: when the last item is done, [[queue_done]] wakes every thread that waits in [[queue_pop]], so they all see "finished".

## Under the hood
```nasm
    ; rdi = C
    call nk_cond_broadcast              ; lib/queue.asm
```
[[nk_cond_broadcast]] is [[nk_cond_signal]] with a different count: `lock inc` on the sequence number, then `futex(C, FUTEX_WAKE_PRIVATE, INT_MAX)`, which wakes every thread sleeping on that address.

## See also
- [[cond_wait]], [[cond_signal]]
- [[thread.inc]]
