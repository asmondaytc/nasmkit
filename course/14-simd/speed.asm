; speed.asm - lesson 14: how much faster is it? Count one byte value in a
; 64 KiB buffer with a plain loop, with SSE2 and (if the CPU has it) AVX2.
; Each is timed with time_mono, best of 7 runs of 50 passes.
; The output is a yes/no, so it is the same on every machine;
; run it as  ./build/speed -v  to see the times as well.
%include "simd.inc"
%include "time.inc"
%include "args.inc"
%include "fmt.inc"

SIZE   equ 65536                        ; a multiple of 32, fits in the L2 cache
PASSES equ 50
RUNS   equ 7

section .bss
alignb 32
buf:     resb SIZE
verbose: resq 1
best:    resq 3                         ; best time of plain, SSE2, AVX2
counts:  resq 3

section .text
global _start

; Each routine: rdi = buffer, rsi = size (a multiple of 32), dl = the byte;
; rax = how many bytes equal dl.

count_plain:                            ; no branch per byte: sete + add
    xor eax, eax
    xor ecx, ecx
.loop:
    xor r8d, r8d
    cmp [rdi + rcx], dl
    sete r8b                            ; 1 if equal
    add rax, r8
    inc rcx
    cmp rcx, rsi
    jb .loop
    ret

; SSE2: pcmpeqb gives 0xFF = -1 for a match, so psubb adds 1 to a byte
; counter per lane. A byte counter overflows after 255 steps, so every 255
; steps psadbw adds the 16 counters into two qwords and they start again.
count_sse2:
    movzx edx, dl
    imul edx, edx, 0x01010101
    movd xmm1, edx
    pshufd xmm1, xmm1, 0                ; the byte in all 16 lanes
    pxor xmm2, xmm2                     ; zero, for psadbw
    pxor xmm3, xmm3                     ; total: two qword sums
    xor ecx, ecx
.block:                                 ; up to 255 * 16 bytes
    pxor xmm4, xmm4                     ; 16 byte counters
    mov r8d, 255
.step:
    cmp rcx, rsi
    jae .flush
    movdqa xmm0, [rdi + rcx]            ; buf is 32-aligned, so aligned loads
    pcmpeqb xmm0, xmm1                  ; -1 where equal
    psubb xmm4, xmm0                    ; counter - (-1) = counter + 1
    add rcx, 16
    dec r8d
    jnz .step
.flush:
    psadbw xmm4, xmm2                   ; sum of |counter - 0| per 8 bytes
    paddq xmm3, xmm4
    cmp rcx, rsi
    jb .block
    pshufd xmm0, xmm3, 0x4E             ; add the two qwords
    paddq xmm0, xmm3
    movq rax, xmm0
    ret

; AVX2: the same with 32 lanes
count_avx2:
    movd xmm1, edx
    vpbroadcastb ymm1, xmm1
    vpxor xmm2, xmm2, xmm2
    vpxor xmm3, xmm3, xmm3
    xor ecx, ecx
.block:
    vpxor xmm4, xmm4, xmm4
    mov r8d, 255
.step:
    cmp rcx, rsi
    jae .flush
    vpcmpeqb ymm0, ymm1, [rdi + rcx]
    vpsubb ymm4, ymm4, ymm0
    add rcx, 32
    dec r8d
    jnz .step
.flush:
    vpsadbw ymm4, ymm4, ymm2            ; four qword sums
    vpaddq ymm3, ymm3, ymm4
    cmp rcx, rsi
    jb .block
    vextracti128 xmm0, ymm3, 1
    vpaddq xmm0, xmm0, xmm3
    vzeroupper
    pshufd xmm1, xmm0, 0x4E
    paddq xmm0, xmm1
    movq rax, xmm0
    ret

; time ROUTINE, SLOT - best of RUNS runs into best[SLOT], count into counts[SLOT]
%macro time 2
    mov rax, 0x7FFFFFFFFFFFFFFF          ; the largest signed number
    mov [best + %2*8], rax
    mov r12d, RUNS
%%run:
    time_mono
    mov r13, rax                        ; start
    mov r14d, PASSES
%%pass:
    lea rdi, [buf]
    mov esi, SIZE
    mov dl, 'e'
    call %1
    mov [counts + %2*8], rax
    dec r14d
    jnz %%pass
    time_mono
    sub rax, r13
    .if rax < qword [best + %2*8]
        mov [best + %2*8], rax
    .endif
    dec r12d
    jnz %%run
%endmacro

_start:
    args_init
    arg 1
    .if rax != 0
        mov qword [verbose], 1          ; any argument: show the times
    .endif
    ; fill with text-like bytes: letters from a simple random sequence
    mov eax, 12345
    xor ecx, ecx
.fill:
    imul eax, eax, 1103515245
    add eax, 12345
    mov edx, eax
    shr edx, 16
    and edx, 15
    add edx, 'a'                        ; 'a' .. 'p'
    mov [buf + rcx], dl
    inc ecx
    cmp ecx, SIZE
    jb .fill

    time count_plain, 0
    time count_sse2, 1
    mov rax, [counts + 8]
    mov [counts + 16], rax              ; if no AVX2, pretend it agreed
    cpu_has CPU_AVX2
    mov r15, rax
    .if r15 == 1
        time count_avx2, 2
    .endif

    mov rbx, [counts]
    .if rbx == qword [counts + 8] && rbx == qword [counts + 16]
        print "all versions count %d\n", rbx
    .else
        print "the versions disagree!\n"
    .endif
    ; plain time >= 3 * SSE2 time ?
    mov rax, [best + 8]
    imul rax, rax, 3
    .if rax <= qword [best]
        print "SSE2 at least 3 times faster than the plain loop: yes\n"
    .else
        print "SSE2 at least 3 times faster than the plain loop: no\n"
    .endif

    .if qword [verbose] == 1
        print "\ntimes for %d passes over %d bytes, best of %d runs:\n", PASSES, SIZE, RUNS
        mov rbx, [best]
        call show_time
        print "  plain loop %6d us\n", rax
        mov rbx, [best + 8]
        call show_time
        print "  SSE2       %6d us  (%d.%d times faster)\n", rax, rcx, rdx
        .if r15 == 1
            mov rbx, [best + 16]
            call show_time
            print "  AVX2       %6d us  (%d.%d times faster)\n", rax, rcx, rdx
        .endif
    .endif
    sys_exit 0

; show_time: rbx = nanoseconds -> rax = microseconds, rcx.rdx = best[0] / rbx
; (one decimal)
show_time:
    mov rax, [best]
    imul rax, rax, 10
    xor edx, edx
    div rbx                             ; ratio * 10
    xor edx, edx
    mov ecx, 10
    div rcx
    mov rcx, rax                        ; whole part
    push rdx                            ; tenths
    mov rax, rbx
    xor edx, edx
    mov r8d, 1000
    div r8                              ; ns -> us
    pop rdx
    ret
