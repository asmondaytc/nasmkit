; =============================================================================
;  thread.inc - threads, locks and atomic operations, no libc      (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a (lib/thread.asm, lib/mutex.asm). Works in _start
;  programs and in main (libc) programs. The threads it starts run nasmkit
;  code and system calls only: no C library calls inside them (there is no
;  libc thread setup: no thread-local storage, no errno of their own); the
;  main thread of a main program calls C as usual, also while they run.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
;
;  Threads
;    thread_start FUNC, ARG [, STACK]   start FUNC(ARG) (C ABI: a proc works)
;                         in a new thread; rax = its handle, or -errno.
;                         STACK = stack size in bytes (default 1 MiB)
;    thread_join H        wait for it to end; rax = what FUNC returned;
;                         its stack is freed
;    thread_id            rax = the calling thread's id
;    cpu_count            rax = how many CPUs this process may use
;    parallel_for N, FUNC, CTX [, THREADS]
;                         FUNC(i, CTX) for every i in 0 .. N-1, spread over
;                         THREADS threads (0 or left out: one per CPU); this
;                         thread works too; returns when all are done;
;                         rax = threads used
;  Locks (a mutex is a dword set to 0: "mtx: dd 0" or resd 1)
;    mutex_lock M         wait until M is free and take it
;    mutex_trylock M      rax = 1 if taken, 0 if someone else has it
;    mutex_unlock M
;  Conditions (a dword set to 0), used together with a mutex
;    cond_wait C, M       M must be locked: unlock it, sleep until C is
;                         signalled, lock M again. Can wake without a
;                         signal: wait in a loop that checks the state
;    cond_signal C        wake one thread waiting on C
;    cond_broadcast C     wake all of them
;  Work queue (NkQueue_size bytes, e.g. "q: resb NkQueue_size")
;    queue_init Q         empty and open
;    queue_push Q, ITEM   add a nonzero qword (often a pointer) at the end;
;                         rax = 0, or -ENOMEM
;    queue_pop Q          rax = the oldest item; waits while the queue is
;                         empty but work is still going on; rax = 0 when
;                         the queue is closed and every item is done
;    queue_done Q         a popped item is fully handled. Items pushed
;                         while handling one (a folder's subfolders) keep
;                         the queue going, so work can feed itself
;    queue_close Q        no more items from outside (once)
;    queue_free Q         give its memory back (when no thread uses it)
;    Typical use: push the first items, queue_close, then each worker
;    loops "queue_pop; jz finished; work; queue_done".
;  Atomic operations on a qword in memory (ADDR: a label or register)
;    atomic_add ADDR, N   [ADDR] += N; rax = the value before
;    atomic_inc ADDR      [ADDR] += 1; rax = the value before
;    atomic_cas ADDR, OLD, NEW   if [ADDR] == OLD then [ADDR] = NEW;
;                         rax = 1 if it did, 0 if not; rdx = what was there
;    atomic_store ADDR, N [ADDR] = N, seen by every thread before what follows
;    (a plain mov reads an aligned qword atomically on x86-64)
;
;  The library and threads: the heap (mem_alloc ...), vec_sort, print and
;  the other formatting macros are safe to use from several threads. Not
;  shared safely: one Vec or Map used by two threads at once (lock it), and
;  random.inc's generator (one sequence for the program: use it from one
;  thread, or give each thread its own seed and lock it).
; =============================================================================

%ifndef NASMKIT_THREAD_INC
%define NASMKIT_THREAD_INC

%include "syscalls.inc"
%include "io.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_thread_start, nk_thread_join, nk_thread_id, nk_cpu_count
extern nk_parallel_for, nk_mutex_lock, nk_mutex_trylock, nk_mutex_unlock
extern nk_cond_wait, nk_cond_signal, nk_cond_broadcast
extern nk_queue_init, nk_queue_push, nk_queue_pop, nk_queue_done
extern nk_queue_close, nk_queue_free
%endif

struc NkQueue
  .lock:    resd 1      ; first: the queue's address is its mutex
  .cond:    resd 1
  .waiters: resd 1      ; threads sleeping in queue_pop
  .pad:     resd 1
  .buf:     resq 1      ; ring of cap qwords (cap a power of 2)
  .cap:     resq 1
  .head:    resq 1
  .count:   resq 1
  .pending: resq 1      ; items not done yet, + 1 until queue_close
endstruc

%macro thread_start 2-3.nolist 0
  __nk_load_c %1, %2, %3
  call nk_thread_start
%endmacro
%macro thread_join 1.nolist
  __nk_load_c %1
  call nk_thread_join
%endmacro
%macro thread_id 0.nolist
  call nk_thread_id
%endmacro
%macro cpu_count 0.nolist
  call nk_cpu_count
%endmacro
%macro parallel_for 3-4.nolist 0
  __nk_load_c %1, %2, %3, %4
  call nk_parallel_for
%endmacro

%macro mutex_lock 1.nolist
  __nk_load_c %1
  call nk_mutex_lock
%endmacro
%macro mutex_trylock 1.nolist
  __nk_load_c %1
  call nk_mutex_trylock
%endmacro
%macro mutex_unlock 1.nolist
  __nk_load_c %1
  call nk_mutex_unlock
%endmacro

%macro cond_wait 2.nolist
  __nk_load_c %1, %2
  call nk_cond_wait
%endmacro
%macro cond_signal 1.nolist
  __nk_load_c %1
  call nk_cond_signal
%endmacro
%macro cond_broadcast 1.nolist
  __nk_load_c %1
  call nk_cond_broadcast
%endmacro

%macro queue_init 1.nolist
  __nk_load_c %1
  call nk_queue_init
%endmacro
%macro queue_push 2.nolist
  __nk_load_c %1, %2
  call nk_queue_push
%endmacro
%macro queue_pop 1.nolist
  __nk_load_c %1
  call nk_queue_pop
  test rax, rax
%endmacro
%macro queue_done 1.nolist
  __nk_load_c %1
  call nk_queue_done
%endmacro
%macro queue_close 1.nolist
  __nk_load_c %1
  call nk_queue_close
%endmacro
%macro queue_free 1.nolist
  __nk_load_c %1
  call nk_queue_free
%endmacro

%macro atomic_add 2.nolist
  __nk_load_c %1, %2
  mov rax, rsi
  lock xadd [rdi], rax
%endmacro
%macro atomic_inc 1.nolist
  atomic_add %1, 1
%endmacro
%macro atomic_cas 3.nolist
  __nk_load_c %1, %2, %3                  ; rdi = addr, rsi = old, rdx = new
  mov rax, rsi
  lock cmpxchg [rdi], rdx
  mov rdx, rax                            ; what was there
  sete al
  movzx eax, al
%endmacro
%macro atomic_store 2.nolist
  __nk_load_c %1, %2
  xchg [rdi], rsi                         ; xchg with memory is a full barrier
%endmacro

%endif ; NASMKIT_THREAD_INC
