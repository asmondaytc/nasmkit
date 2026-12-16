; =============================================================================
;  lib/queue.asm - condition variables and a work queue for thread.inc
;                                                                  (nasmkit)
; =============================================================================
;  void nk_cond_wait(int *c, int *m)   m locked by the caller; unlocks it,
;                                      sleeps until a signal, locks it again
;  void nk_cond_signal(int *c)         wake one waiter
;  void nk_cond_broadcast(int *c)      wake all waiters
;  A condition is a dword sequence number: a waiter sleeps only while it
;  is unchanged, so a signal between the unlock and the sleep is not lost.
;  Waking can be spurious: always wait in a loop that checks the state.
;
;  NkQueue: a growing ring of nonzero qwords, safe for many threads, which
;  knows when the work is finished: "pending" counts the items pushed and
;  not yet done, plus one for the producer until queue_close.
;    nk_queue_init(q)          empty, open
;    nk_queue_push(q, item)    rax = 0, or -ENOMEM
;    nk_queue_pop(q)           rax = the oldest item; waits while the queue
;                              is empty and work is still pending; 0 once
;                              it is closed and every item is done
;    nk_queue_done(q)          one popped item is fully handled (pushing
;                              new items before that keeps the queue alive)
;    nk_queue_close(q)         no more items from outside (call once)
;    nk_queue_free(q)          give back its memory (no thread may use it)
;  These keep every register but rax, rcx, rdx, rsi, rdi, r8-r11.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "thread.inc"

extern nk_mem_alloc, nk_mem_free, nk_mutex_lock, nk_mutex_unlock

%define SYS_futex           202
%define FUTEX_WAIT_PRIVATE  128
%define FUTEX_WAKE_PRIVATE  129
%define FIRST_CAP           64

section .text
global nk_cond_wait, nk_cond_signal, nk_cond_broadcast
global nk_queue_init, nk_queue_push, nk_queue_pop, nk_queue_done
global nk_queue_close, nk_queue_free

nk_cond_wait:
    push rbx
    push r12
    push r13
    mov rbx, rdi                        ; c
    mov r12, rsi                        ; m
    mov r13d, [rdi]                     ; the sequence number now
    mov rdi, r12
    call nk_mutex_unlock
    mov rdi, rbx                        ; sleep while it is unchanged
    mov esi, FUTEX_WAIT_PRIVATE
    mov edx, r13d
    xor r10d, r10d
    mov eax, SYS_futex
    syscall
    mov rdi, r12
    call nk_mutex_lock
    pop r13
    pop r12
    pop rbx
    ret

nk_cond_signal:
    mov edx, 1
    jmp cond_wake
nk_cond_broadcast:
    mov edx, 0x7fffffff
cond_wake:
    lock inc dword [rdi]
    mov esi, FUTEX_WAKE_PRIVATE
    mov eax, SYS_futex
    syscall
    ret

; ---- the queue ----------------------------------------------------------------
nk_queue_init:
    xor eax, eax
    mov ecx, NkQueue_size / 8
    rep stosq
    mov qword [rdi - NkQueue_size + NkQueue.pending], 1
    ret

nk_queue_free:
    push rbx
    mov rbx, rdi
    mov rdi, [rdi + NkQueue.buf]
    test rdi, rdi
    jz .none
    call nk_mem_free
.none:
    mov rdi, rbx
    xor eax, eax
    mov ecx, NkQueue_size / 8
    rep stosq
    pop rbx
    ret

nk_queue_push:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    call nk_mutex_lock                  ; rdi = q = &q.lock
    mov rax, [rbx + NkQueue.count]
    cmp rax, [rbx + NkQueue.cap]
    jb .room
    ; full: a ring twice as big, the items in order from its start
    mov rdi, [rbx + NkQueue.cap]
    add rdi, rdi
    jnz .size
    mov edi, FIRST_CAP
.size:
    mov r13, rdi                        ; new capacity
    shl rdi, 3
    call nk_mem_alloc
    test rax, rax
    jz .nomem
    mov rsi, [rbx + NkQueue.buf]
    mov rcx, [rbx + NkQueue.head]
    mov r8, [rbx + NkQueue.cap]
    dec r8                              ; old mask
    xor edx, edx
.copy:
    cmp rdx, [rbx + NkQueue.count]
    jae .copied
    mov r9, rcx
    and r9, r8
    mov r9, [rsi + r9*8]
    mov [rax + rdx*8], r9
    inc rcx
    inc rdx
    jmp .copy
.copied:
    mov [rbx + NkQueue.buf], rax
    mov [rbx + NkQueue.cap], r13
    mov qword [rbx + NkQueue.head], 0
    test rsi, rsi
    jz .room
    mov rdi, rsi
    call nk_mem_free
.room:
    mov rcx, [rbx + NkQueue.head]
    add rcx, [rbx + NkQueue.count]
    mov rdx, [rbx + NkQueue.cap]
    dec rdx
    and rcx, rdx
    mov rax, [rbx + NkQueue.buf]
    mov [rax + rcx*8], r12
    inc qword [rbx + NkQueue.count]
    inc qword [rbx + NkQueue.pending]
    cmp dword [rbx + NkQueue.waiters], 0
    je .unlock
    lea rdi, [rbx + NkQueue.cond]
    call nk_cond_signal
.unlock:
    mov rdi, rbx
    call nk_mutex_unlock
    xor eax, eax
    jmp .ret
.nomem:
    mov rdi, rbx
    call nk_mutex_unlock
    mov rax, -ENOMEM
.ret:
    pop r13
    pop r12
    pop rbx
    ret

nk_queue_pop:
    push rbx
    mov rbx, rdi
    call nk_mutex_lock
.again:
    mov rcx, [rbx + NkQueue.count]
    test rcx, rcx
    jnz .take
    xor eax, eax
    cmp [rbx + NkQueue.pending], rax
    je .out                             ; all done: 0
    inc dword [rbx + NkQueue.waiters]
    lea rdi, [rbx + NkQueue.cond]
    mov rsi, rbx
    call nk_cond_wait
    dec dword [rbx + NkQueue.waiters]
    jmp .again
.take:
    mov rcx, [rbx + NkQueue.head]
    mov rdx, [rbx + NkQueue.buf]
    mov rax, [rdx + rcx*8]
    inc rcx
    mov rdx, [rbx + NkQueue.cap]
    dec rdx
    and rcx, rdx
    mov [rbx + NkQueue.head], rcx
    dec qword [rbx + NkQueue.count]
.out:
    push rax
    mov rdi, rbx
    call nk_mutex_unlock
    pop rax
    pop rbx
    ret

nk_queue_done:
nk_queue_close:
    push rbx
    mov rbx, rdi
    call nk_mutex_lock
    dec qword [rbx + NkQueue.pending]
    jnz .unlock
    cmp dword [rbx + NkQueue.waiters], 0
    je .unlock
    lea rdi, [rbx + NkQueue.cond]       ; finished: wake every waiter
    call nk_cond_broadcast
.unlock:
    mov rdi, rbx
    call nk_mutex_unlock
    pop rbx
    ret
