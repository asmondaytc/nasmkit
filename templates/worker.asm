; {{NAME}}.asm - work spread over all CPU cores with parallel_for (no libc)
;   {{NAME}} [N]     count the primes below N (default 10,000,000)

%include "thread.inc"
%include "fmt.inc"
%include "args.inc"
%include "time.inc"
%include "debug.inc"

%define CHUNK 100000                    ; numbers per piece of work

section .bss
limit:  resq 1                          ; count the primes below this
primes: resq 1                          ; the total, added with atomic_add

section .text
global _start

; is_prime(n) -> rax = 1 if n is prime (trial division, odd divisors)
proc is_prime, n
    mov rcx, [n]
    .if rcx < 2
        return 0
    .endif
    .if rcx < 4
        return 1
    .endif
    test rcx, 1
    .if zero
        return 0
    .endif
    mov r8d, 3
    .while 1
        mov rax, r8
        imul rax, r8
        .break rax > rcx                ; r8 * r8 > n: no divisor found
        mov rax, rcx
        xor edx, edx
        div r8
        .if rdx == 0
            return 0
        .endif
        add r8, 2
    .endw
    return 1
endproc

; piece(i, ctx) - one piece of the work: the numbers i*CHUNK .. +CHUNK.
; Runs on several threads at once: it only writes the shared total, with
; one atomic_add per piece.
proc piece, i, ctx
    uses rbx, r12, r13
    imul rbx, [i], CHUNK                ; first number
    lea r12, [rbx + CHUNK]              ; one past the last
    .if r12 > qword [limit]
        mov r12, [limit]
    .endif
    xor r13d, r13d                      ; primes in this piece
    .while rbx < r12
        invoke is_prime, rbx
        add r13, rax
        inc rbx
    .endw
    atomic_add primes, r13
endproc

_start:
    args_init
    crash_report
    mov qword [limit], 10000000
    arg 1
    .if rax != 0
        parse_udec rax
        mov [limit], rax
    .endif
    time_mono
    mov r14, rax                        ; start time (ns)
    ; pieces = ceil(limit / CHUNK)
    mov rax, [limit]
    add rax, CHUNK - 1
    xor edx, edx
    mov ecx, CHUNK
    div rcx
    parallel_for rax, piece, 0          ; all CPUs; rax = threads used
    mov r12, rax
    time_mono
    sub rax, r14
    xor edx, edx
    mov ecx, 1000000
    div rcx                             ; ms
    print "%d primes below %d, %d threads, %d ms\n", qword [primes], qword [limit], r12, rax
    quit 0
