; thread_test.asm - thread.inc; the argument picks the test:
;   basic   start/join with results, atomic and mutex counters, cas, trylock
;   many    300 threads (in batches of 30), every result back
;   heap    8 threads doing random alloc/realloc/free with filled, checked blocks
;   sort    8 threads sorting their own vectors at the same time (vec_sort)
;   pfor    parallel_for: every index exactly once (n = 0, 1, 7, 100000;
;           more threads than items; 1 thread)
;   print   8 threads printing 2000 lines each (no line may be mixed)
;   overflow  a stack overflow in a thread (crash_report must report it)
;   crash   a null pointer in a thread
;   abi     callee-saved registers kept by the thread calls
;   queue   one producer, 6 waiting consumers, 300000 items through a queue
;   feed    items that push new items (a binary tree of 200000 numbers),
;           8 threads, until the queue says all work is done
%include "fmt.inc"
%include "thread.inc"
%include "heap.inc"
%include "vec.inc"
%include "random.inc"
%include "args.inc"
%include "debug.inc"
%include "time.inc"

section .bss
counter:  resq 1
locked_n: resq 1
cas_n:    resq 1
mtx:      resd 1
handles:  resq 300
hits:     resb 100000
errors:   resq 1
wq:       resb NkQueue_size
qsum:     resq 1
qcount:   resq 1
section .text
global _start

; consumer: take items until the queue is finished
proc consumer, arg
    .loop:
    queue_pop wq
    jz .end
    atomic_add qsum, rax
    atomic_inc qcount
    queue_done wq
    jmp .loop
    .end:
    xor eax, eax
endproc

; feeder: item n brings 2n and 2n+1 (up to 200000)
proc feeder, idx, ctx
    uses rbx
    .loop:
    queue_pop wq
    jz .end
    mov rbx, rax
    atomic_add qsum, rbx
    atomic_inc qcount
    lea rax, [rbx*2]
    .if rax <= 200000
        queue_push wq, rax
        lea rax, [rbx*2 + 1]
        .if rax <= 200000
            queue_push wq, rax
        .endif
    .endif
    queue_done wq
    jmp .loop
    .end:
endproc

proc work, arg
    uses rbx
    xor ebx, ebx
    .while rbx < 100000
        atomic_inc counter
        mutex_lock mtx
        inc qword [locked_n]
        mutex_unlock mtx
        ; an increment by compare-and-swap, retried until it wins
        .repeat
            mov rcx, [cas_n]
            lea rdx, [rcx + 1]
            atomic_cas cas_n, rcx, rdx
        .until rax == 1
        inc rbx
    .endw
    mov rax, [arg]
    imul rax, rax, 10
endproc

proc echo, arg
    mov rax, [arg]
endproc

; heap_worker(seed): 40000 random operations on 64 slots of its own
proc heap_worker, seed
    uses rbx, r12, r13, r14, r15
    local slots:512, sizes:512, rng
    mov rax, [seed]
    mov [rng], rax
    lea rdi, [slots]
    xor eax, eax
    mov ecx, 64
    rep stosq
    xor r15d, r15d
    .while r15 < 40000
        ; xorshift64: our own generator (random.inc is one per program)
        mov rax, [rng]
        mov rcx, rax
        shl rcx, 13
        xor rax, rcx
        mov rcx, rax
        shr rcx, 7
        xor rax, rcx
        mov rcx, rax
        shl rcx, 17
        xor rax, rcx
        mov [rng], rax
        mov rbx, rax
        and rbx, 63                     ; slot
        shr rax, 8
        mov r12, rax
        and r12, 4095                   ; size 0..4095
        or r12, 1
        mov r13, [slots + rbx*8]
        .if r13 == 0
            mem_alloc r12
            .if rax == 0
                atomic_inc errors
                .continue
            .endif
            mov [slots + rbx*8], rax
            mov [sizes + rbx*8], r12
            mem_set rax, rbx, r12       ; filled with the slot number
        .else
            ; check the fill, then free or resize
            mov r14, [sizes + rbx*8]
            xor ecx, ecx
            .while rcx < r14
                .if byte [r13 + rcx] != bl
                    atomic_inc errors
                    .break
                .endif
                inc rcx
            .endw
            .if r12 u< 2048
                mem_free r13
                mov qword [slots + rbx*8], 0
            .else
                mem_realloc r13, r12
                mov [slots + rbx*8], rax
                mov [sizes + rbx*8], r12
                mem_set rax, rbx, r12
            .endif
        .endif
        inc r15
    .endw
    xor ebx, ebx
    .while rbx < 64
        .if qword [slots + rbx*8] != 0
            mem_free qword [slots + rbx*8]
        .endif
        inc rbx
    .endw
endproc

proc by_value, a, b
    mov rax, [a]
    mov rcx, [b]
    mov rax, [rax]
    mov rcx, [rcx]
    .if rax < rcx
        return -1
    .elseif rax > rcx
        return 1
    .endif
    return 0
endproc

; sort_worker(seed): sort 20000 numbers, check the order
proc sort_worker, seed
    uses rbx, r12
    local v:32, rng
    mov rax, [seed]
    mov [rng], rax
    lea rbx, [v]
    vec_init rbx, 8
    xor r12d, r12d
    .while r12 < 20000
        mov rax, [rng]
        mov rcx, 6364136223846793005
        imul rax, rcx
        mov rcx, 1442695040888963407
        add rax, rcx
        mov [rng], rax
        shr rax, 20
        lea rbx, [v]
        vec_push rbx, rax
        inc r12
    .endw
    lea rbx, [v]
    vec_sort rbx, by_value
    mov r12, 1
    .while r12 < 20000
        lea rbx, [v]
        vec_at rbx, r12
        mov rcx, [rax - 8]
        .if rcx > qword [rax]
            atomic_inc errors
            .break
        .endif
        inc r12
    .endw
    lea rbx, [v]
    vec_free rbx
endproc

proc mark, i, ctx
    mov rax, [i]
    lock inc byte [hits + rax]
endproc

proc printer, arg
    uses rbx
    xor ebx, ebx
    .while rbx < 2000
        print "line from thread %d number %d of the test, padded to be longer: ............\n", qword [arg], rbx
        inc rbx
    .endw
endproc

proc deep, n
    local pad:4096
    mov qword [pad], 1
    mov rax, [n]
    inc rax
    invoke deep, rax                    ; never ends: the guard page stops it
endproc

proc nullread, arg
    mov rax, [arg]
    mov rax, [rax]                      ; arg = 0: a null pointer
endproc

; pfor_case(n, threads) - every index of n exactly once?
proc pfor_case, n, nthreads
    uses rbx
    mem_set hits, 0, 100000
    parallel_for qword [n], mark, 0, qword [nthreads]
    mov rbx, rax
    xor ecx, ecx
    xor edx, edx
    .while rcx < qword [n]
        .if byte [hits + rcx] != 1
            inc rdx
        .endif
        inc rcx
    .endw
    print "pfor n %d threads asked %d: %d wrong\n", qword [n], qword [nthreads], rdx
endproc

_start:
    args_init
    crash_report
    arg 1
    mov r15, rax
    str_eq r15, "queue"
    .if rax != 0
        queue_init wq
        xor ebx, ebx
        .while rbx < 6
            thread_start consumer, 0
            mov [handles + rbx*8], rax
            inc rbx
        .endw
        mov ebx, 1
        .while rbx <= 300000
            queue_push wq, rbx
            test rbx, 0x7ff             ; a pause every 2048 items: the
            .if zero                    ; consumers empty the queue and wait
                sleep_ms 2
            .endif
            inc rbx
        .endw
        queue_close wq
        xor ebx, ebx
        .while rbx < 6
            thread_join qword [handles + rbx*8]
            inc rbx
        .endw
        queue_pop wq                    ; finished: 0 at once
        print "queue: %d items, sum %d, then %d\n", qword [qcount], qword [qsum], rax
        queue_free wq
        quit 0
    .endif
    str_eq r15, "feed"
    .if rax != 0
        queue_init wq
        queue_push wq, 1
        queue_close wq
        parallel_for 8, feeder, 0, 8
        print "feed: %d threads, %d items, sum %d\n", rax, qword [qcount], qword [qsum]
        queue_free wq
        quit 0
    .endif
    str_eq r15, "basic"
    .if rax != 0
        xor ebx, ebx
        .while rbx < 8
            thread_start work, rbx
            mov [handles + rbx*8], rax
            inc rbx
        .endw
        xor ebx, ebx
        xor r12d, r12d
        .while rbx < 8
            thread_join qword [handles + rbx*8]
            add r12, rax
            inc rbx
        .endw
        print "results %d, atomic %d, mutex %d, cas %d\n", r12, qword [counter], qword [locked_n], qword [cas_n]
        mutex_trylock mtx
        mov rbx, rax
        mutex_trylock mtx
        print "trylock free %d, then taken %d\n", rbx, rax
        mutex_unlock mtx
        sys_exit 0
    .endif
    str_eq r15, "many"
    .if rax != 0
        xor r12d, r12d                  ; sum of results
        xor r13d, r13d                  ; batch start
        .while r13 < 300
            xor ebx, ebx
            .while rbx < 30
                lea rax, [r13 + rbx]
                thread_start echo, rax, 65536
                .if rax < 0
                    print "thread_start failed %d\n", rax
                    sys_exit 1
                .endif
                mov [handles + rbx*8], rax
                inc rbx
            .endw
            xor ebx, ebx
            .while rbx < 30
                thread_join qword [handles + rbx*8]
                add r12, rax
                inc rbx
            .endw
            add r13, 30
        .endw
        print "300 threads, results sum %d\n", r12
        sys_exit 0
    .endif
    str_eq r15, "heap"
    .if rax != 0
        xor ebx, ebx
        .while rbx < 8
            imul rax, rbx, 7919
            add rax, 17
            thread_start heap_worker, rax
            mov [handles + rbx*8], rax
            inc rbx
        .endw
        xor ebx, ebx
        .while rbx < 8
            thread_join qword [handles + rbx*8]
            inc rbx
        .endw
        print "heap: 8 threads x 40000 operations, %d errors\n", qword [errors]
        sys_exit 0
    .endif
    str_eq r15, "sort"
    .if rax != 0
        xor ebx, ebx
        .while rbx < 8
            lea rax, [rbx + 1]
            thread_start sort_worker, rax
            mov [handles + rbx*8], rax
            inc rbx
        .endw
        xor ebx, ebx
        .while rbx < 8
            thread_join qword [handles + rbx*8]
            inc rbx
        .endw
        print "sort: 8 threads x 20000 numbers, %d errors\n", qword [errors]
        sys_exit 0
    .endif
    str_eq r15, "pfor"
    .if rax != 0
        invoke pfor_case, 0, 0
        invoke pfor_case, 1, 0
        invoke pfor_case, 7, 0
        invoke pfor_case, 7, 50
        invoke pfor_case, 100000, 0
        invoke pfor_case, 100000, 1
        invoke pfor_case, 100000, 3
        sys_exit 0
    .endif
    str_eq r15, "print"
    .if rax != 0
        xor ebx, ebx
        .while rbx < 8
            thread_start printer, rbx
            mov [handles + rbx*8], rax
            inc rbx
        .endw
        xor ebx, ebx
        .while rbx < 8
            thread_join qword [handles + rbx*8]
            inc rbx
        .endw
        sys_exit 0
    .endif
    str_eq r15, "overflow"
    .if rax != 0
        thread_start deep, 0
        thread_join rax
        sys_exit 0
    .endif
    str_eq r15, "crash"
    .if rax != 0
        thread_start nullread, 0
        thread_join rax
        sys_exit 0
    .endif
    ; abi: callee-saved registers survive the calls
    mov rbx, 0x1111
    mov rbp, 0x2222
    mov r12, 0x3333
    mov r13, 0x4444
    mov r14, 0x5555
    mov r15, 0x6666
    thread_start echo, 5
    thread_join rax
    parallel_for 1000, mark, 0
    cpu_count
    thread_id
    mutex_lock mtx
    mutex_unlock mtx
    mov rax, 0x1111 ^ 0x2222 ^ 0x3333 ^ 0x4444 ^ 0x5555 ^ 0x6666
    xor rax, rbx
    xor rax, rbp
    xor rax, r12
    xor rax, r13
    xor rax, r14
    xor rax, r15
    .if rax == 0
        print "abi: callee-saved registers kept\n"
    .else
        print "abi: REGISTERS CHANGED\n"
    .endif
    sys_exit 0
