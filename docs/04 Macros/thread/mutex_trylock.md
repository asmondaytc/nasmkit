---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# mutex_trylock

Take a lock only if it is free right now: `rax` = 1 if the calling thread now holds it, 0 if another thread does. It never waits.

## Syntax
```nasm
mutex_trylock M
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of the mutex (a dword, 0 = free) | label, register, `qword [mem]` holding the address |

## Result
- `rax` = 1: the lock was free and is now held by this thread; release it with [[mutex_unlock]].
- `rax` = 0: someone else holds it; nothing changed.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; mutex_trylock.asm - take a lock only if it is free, otherwise do something else
%include "fmt.inc"
%include "thread.inc"

section .bss
mtx: resd 1

section .text
global _start

; try(arg): 1 if this thread got the lock (and gave it back), 0 if it was busy
proc try, arg
    mutex_trylock mtx
    .if rax == 1
        ; ... the work that needs the lock ...
        mutex_unlock mtx
        return 1
    .endif
    return 0                            ; busy: do not wait, come back later
endproc

_start:
    mutex_lock mtx                      ; main holds the lock
    thread_start try, 0
    thread_join rax
    print "while main holds it: got it = %d\n", rax
    mutex_unlock mtx
    thread_start try, 0
    thread_join rax
    print "after main let go:   got it = %d\n", rax
    sys_exit 0
```
```text
while main holds it: got it = 0
after main let go:   got it = 1
```

## Notes
- **For work that may be skipped or done later:** a thread that would only update a progress display, or flush a buffer that another thread is already flushing, tries the lock and goes on with something else if it is busy.
- **Do not spin on it** (`.repeat` / `mutex_trylock` / `.until rax == 1`): that burns a CPU while it waits. [[mutex_lock]] sleeps instead.
- A thread that already holds `M` gets 0 (it is held), not 1: the mutex is not recursive.
- Always check `rax`: unlocking a mutex you did not get releases someone else's lock.

## Under the hood
```nasm
    ; rdi = M
    call nk_mutex_trylock               ; lib/mutex.asm
```
[[nk_mutex_trylock]] is one `lock cmpxchg` of 0 → 1 and `sete`: no system call either way.

## See also
- [[mutex_lock]], [[mutex_unlock]], [[atomic_cas]]
- [[thread.inc]]
