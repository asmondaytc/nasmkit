; =============================================================================
;  lib/mutex.asm - a futex mutex, and the "threads exist" flag      (nasmkit)
; =============================================================================
;  void nk_mutex_lock(int *m)      m: a dword, 0 = unlocked
;  long nk_mutex_trylock(int *m)   rax = 1 if it got the lock, else 0
;  void nk_mutex_unlock(int *m)
;  The state is 0 (unlocked), 1 (locked) or 2 (locked, someone may wait):
;  locking an unlocked mutex is one atomic instruction, and the kernel is
;  only asked to sleep or wake when threads actually compete (Ulrich
;  Drepper, "Futexes Are Tricky", mutex 2). Not recursive.
;  nk_threads_active: set by the first thread_start; the heap locks itself
;  only from then on, so single-threaded programs pay nothing.
;  These keep every register but rax, rcx, rdx, rsi, rdi, r8-r11.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

%define SYS_futex           202
%define FUTEX_WAIT_PRIVATE  128
%define FUTEX_WAKE_PRIVATE  129

section .bss
global nk_threads_active
nk_threads_active: resb 1

section .text
global nk_mutex_lock, nk_mutex_trylock, nk_mutex_unlock

nk_mutex_lock:
    xor eax, eax
    mov ecx, 1
    lock cmpxchg [rdi], ecx             ; 0 -> 1: got it, nobody waits
    jz .done
.contended:
    cmp eax, 2
    je .wait
.mark:
    mov eax, 2                          ; say "someone may wait", take it if free
    xchg [rdi], eax
    test eax, eax
    jz .done
.wait:
    push rdi
    mov esi, FUTEX_WAIT_PRIVATE         ; sleep while it is still 2
    mov edx, 2
    xor r10d, r10d
    mov eax, SYS_futex
    syscall
    pop rdi
    jmp .mark
.done:
    ret

nk_mutex_trylock:
    xor eax, eax
    mov ecx, 1
    lock cmpxchg [rdi], ecx
    sete al
    movzx eax, al
    ret

nk_mutex_unlock:
    mov eax, 0
    xchg [rdi], eax
    cmp eax, 1
    je .done                            ; nobody was waiting
    mov esi, FUTEX_WAKE_PRIVATE         ; wake one waiter
    mov edx, 1
    mov eax, SYS_futex
    syscall
.done:
    ret
