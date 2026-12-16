; =============================================================================
;  lib/thread.asm - threads without libc                            (nasmkit)
; =============================================================================
;  void *nk_thread_start(func, arg, stack_size) -> a handle, or -errno
;      runs func(arg) (C ABI) in a new thread; stack_size 0 = 1 MiB
;  long  nk_thread_join(handle)  waits for it; rax = what func returned;
;                                frees its stack
;  long  nk_thread_id()          the calling thread's id (gettid)
;  long  nk_cpu_count()          CPUs this process may run on
;  long  nk_parallel_for(n, func, ctx, threads)
;      calls func(i, ctx) for every i in 0 .. n-1, spread over `threads`
;      threads (0 = one per CPU; this thread works too); returns when all
;      are done; rax = the number of threads used
;
;  A thread is one mmap: a guard page, a 64 KiB signal stack (so
;  crash_report can still report a stack overflow in the thread), a second
;  guard page right below the stack (running off the stack faults at once),
;  the stack, and the handle (an NkThread) at the top. clone() with CLONE_VM ... CLONE_THREAD shares everything;
;  CLONE_CHILD_CLEARTID makes the kernel clear the thread id and wake a
;  futex when the thread ends, which is what thread_join waits on.
;  The threads run nasmkit code: there is no libc thread setup (no TLS), so a
;  thread must not call C library functions.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

%define SYS_clone           56
%define SYS_futex           202
%define SYS_gettid          186
%define SYS_sched_getaffinity 204
%define SYS_sigaltstack     131
%define FUTEX_WAIT          0
%define CLONE_FLAGS         0x100 | 0x200 | 0x400 | 0x800 | 0x10000 | 0x40000 | 0x100000 | 0x200000
                            ; VM FS FILES SIGHAND THREAD SYSVSEM PARENT_SETTID CHILD_CLEARTID
%define DEFAULT_STACK       (1 << 20)
%define ALTSTACK            65536
%define MAX_PF_THREADS      64

struc NkThread
    .func:   resq 1
    .arg:    resq 1
    .result: resq 1
    .base:   resq 1                     ; the mapping
    .len:    resq 1
    .tid:    resd 1                     ; set by the kernel; cleared at the end
    .pad:    resd 1
endstruc

section .text
global nk_thread_start, nk_thread_join, nk_thread_id, nk_cpu_count, nk_parallel_for
extern nk_threads_active

nk_thread_start:
    push rbx
    push r12
    push r13
    mov r12, rdi                        ; func
    mov r13, rsi                        ; arg
    ; the size: stack + signal stack + guard page, whole pages
    test rdx, rdx
    jnz .sized
    mov edx, DEFAULT_STACK
.sized:
    add rdx, ALTSTACK + 2 * 4096 + 4095
    and rdx, -4096
    mov rbx, rdx                        ; length
    xor edi, edi
    mov rsi, rbx
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS | 0x20000    ; MAP_STACK
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    test rax, rax
    js .out
    mov r8, rax                         ; base
    ; the guard pages: below the signal stack, and below the stack
    push r8
    mov rdi, r8
    mov esi, 4096
    xor edx, edx                        ; PROT_NONE
    mov eax, SYS_mprotect
    syscall
    mov r8, [rsp]
    lea rdi, [r8 + 4096 + ALTSTACK]
    mov esi, 4096
    xor edx, edx
    mov eax, SYS_mprotect
    syscall
    pop r8
    ; the handle at the top (16-aligned); the stack starts right below it
    lea rax, [r8 + rbx - NkThread_size]
    and rax, -16
    mov [rax + NkThread.func], r12
    mov [rax + NkThread.arg], r13
    mov qword [rax + NkThread.result], 0
    mov [rax + NkThread.base], r8
    mov [rax + NkThread.len], rbx
    mov dword [rax + NkThread.tid], 0
    mov r12, rax                        ; the handle
    mov byte [nk_threads_active], 1     ; from now on the heap locks itself
    mov edi, CLONE_FLAGS
    mov rsi, r12                        ; the child's stack: below the handle
    lea rdx, [r12 + NkThread.tid]       ; parent_tid
    lea r10, [r12 + NkThread.tid]       ; child_tid: cleared at the end
    xor r8d, r8d                        ; tls
    mov eax, SYS_clone
    syscall
    test rax, rax
    jz .child
    js .failed
    mov rax, r12
.out:
    pop r13
    pop r12
    pop rbx
    ret
.failed:
    push rax
    mov rdi, [r12 + NkThread.base]
    mov rsi, [r12 + NkThread.len]
    mov eax, SYS_munmap
    syscall
    pop rax
    jmp .out
.child:
    ; the new thread: rsp = the handle; nothing above it is ours
    mov rbx, rsp
    ; its own signal stack, right above the guard page
    sub rsp, 32
    mov rax, [rbx + NkThread.base]
    add rax, 4096
    mov [rsp], rax                      ; stack_t.ss_sp
    mov dword [rsp + 8], 0              ; ss_flags
    mov qword [rsp + 16], ALTSTACK      ; ss_size
    mov rdi, rsp
    xor esi, esi
    mov eax, SYS_sigaltstack
    syscall
    and rsp, -16
    sub rsp, 16
    mov [rsp], rbx                      ; the handle, kept on the stack: the
                                        ; function may (wrongly) change rbx
    xor ebp, ebp                        ; the end of the rbp chain (crash reports)
    mov rdi, [rbx + NkThread.arg]
    call [rbx + NkThread.func]
    mov rbx, [rsp]
    mov [rbx + NkThread.result], rax
    xor edi, edi
    mov eax, SYS_exit                   ; this thread only (not exit_group)
    syscall

nk_thread_join:
    push rbx
    mov rbx, rdi
.wait:
    mov edx, [rbx + NkThread.tid]
    test edx, edx
    jz .ended
    lea rdi, [rbx + NkThread.tid]
    mov esi, FUTEX_WAIT                 ; sleeps while the id is still there
    xor r10d, r10d
    mov eax, SYS_futex
    syscall
    jmp .wait
.ended:
    mov rax, [rbx + NkThread.result]
    push rax
    mov rdi, [rbx + NkThread.base]
    mov rsi, [rbx + NkThread.len]
    mov eax, SYS_munmap
    syscall
    pop rax
    pop rbx
    ret

nk_thread_id:
    mov eax, SYS_gettid
    syscall
    ret

nk_cpu_count:
    sub rsp, 136                        ; a 1024-CPU mask
    xor edi, edi
    mov esi, 128
    mov rdx, rsp
    mov eax, SYS_sched_getaffinity
    syscall
    test rax, rax
    jle .one
    mov rcx, rax                        ; bytes written
    xor edx, edx
    xor eax, eax
.count:
    movzx r8d, byte [rsp + rdx]
    popcnt r8d, r8d
    add rax, r8
    inc rdx
    cmp rdx, rcx
    jb .count
    add rsp, 136
    ret
.one:
    mov eax, 1
    add rsp, 136
    ret

; ---- parallel_for -------------------------------------------------------------------
; the shared work: the next index, n, func, ctx (on the caller's stack)
%define PF_NEXT  0
%define PF_N     8
%define PF_FUNC  16
%define PF_CTX   24

; pf_work(shared) - take indexes until none is left
pf_work:
    push rbx
    push r12
    sub rsp, 8                          ; aligned for the calls
    mov rbx, rdi
.next:
    mov r12d, 1
    lock xadd [rbx + PF_NEXT], r12      ; r12 = this one
    cmp r12, [rbx + PF_N]
    jae .done
    mov rdi, r12
    mov rsi, [rbx + PF_CTX]
    call [rbx + PF_FUNC]
    jmp .next
.done:
    xor eax, eax
    add rsp, 8
    pop r12
    pop rbx
    ret

nk_parallel_for:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 32 + MAX_PF_THREADS * 8
    and rsp, -16
    mov qword [rsp + PF_NEXT], 0
    mov [rsp + PF_N], rdi
    mov [rsp + PF_FUNC], rsi
    mov [rsp + PF_CTX], rdx
    mov r12, rcx                        ; threads wanted
    test r12, r12
    jg .wanted
    call nk_cpu_count
    mov r12, rax
.wanted:
    cmp r12, [rsp + PF_N]
    jbe .not_more
    mov r12, [rsp + PF_N]               ; no more threads than items
.not_more:
    cmp r12, MAX_PF_THREADS
    jbe .capped
    mov r12, MAX_PF_THREADS
.capped:
    ; start the helpers (r13 = started); this thread is one of them too
    xor r13d, r13d
    lea r14, [rsp + 32]                 ; their handles
.start:
    lea rax, [r13 + 1]
    cmp rax, r12
    jae .work
    lea rdi, [pf_work]
    mov rsi, rsp
    xor edx, edx
    call nk_thread_start
    test rax, rax
    js .work                            ; fewer threads: the rest still gets done
    mov [r14 + r13*8], rax
    inc r13
    jmp .start
.work:
    mov rdi, rsp
    call pf_work
    xor ebx, ebx
.join:
    cmp rbx, r13
    jae .done
    mov rdi, [r14 + rbx*8]
    call nk_thread_join
    inc rbx
    jmp .join
.done:
    lea rax, [r13 + 1]
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
