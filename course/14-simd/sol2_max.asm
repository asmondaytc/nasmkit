; sol2_max.asm - lesson 14, exercise 2: the largest int32 in an array
; SSE2 has no "max of dwords" instruction: compare (pcmpgtd) and select
; with and/andn/or. SSE4.1 added pmaxsd; it is used when cpu_has says so.
%include "simd.inc"
%include "fmt.inc"

section .data
numbers: dd -40, 17, -3, 99, 0, 250, -7, 31, 249, -1000, 12, 5, 77, 8, 250
         dd -2147483648, 64, 180, 3, 9, -17, 1, 2, 3, 4, 5, 6, 7, 8, 1500, 600
         dd 33, -12, 0, 1499, 42, 7
COUNT    equ ($ - numbers) / 4          ; 37: not a multiple of 4

section .text
global _start

; max_sse2(rdi = array, rsi = count >= 4) -> rax = the largest (sign-extended)
max_sse2:
    movdqu xmm0, [rdi]                  ; the first 4 are the best so far
    mov ecx, 4
.vector:
    lea rax, [rcx + 4]
    cmp rax, rsi
    ja .horizontal
    movdqu xmm1, [rdi + rcx*4]
    call .max                           ; xmm0 = max(xmm0, xmm1) per lane
    add rcx, 4
    jmp .vector
.horizontal:                            ; the largest of the 4 lanes
    pshufd xmm1, xmm0, 0x4E
    call .max
    pshufd xmm1, xmm0, 0xB1
    call .max
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    cmp eax, [rdi + rcx*4]
    jge .keep
    mov eax, [rdi + rcx*4]
.keep:
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret
; xmm0 = max(xmm0, xmm1) for each signed dword, with SSE2 only
.max:
    movdqa xmm2, xmm1
    pcmpgtd xmm2, xmm0                  ; -1 where the new value is greater
    pand xmm1, xmm2                     ; new values where greater
    pandn xmm2, xmm0                    ; old values elsewhere (~mask & old)
    por xmm2, xmm1
    movdqa xmm0, xmm2
    ret

; max_sse41: the same with pmaxsd (SSE4.1)
max_sse41:
    movdqu xmm0, [rdi]
    mov ecx, 4
.vector:
    lea rax, [rcx + 4]
    cmp rax, rsi
    ja .horizontal
    movdqu xmm1, [rdi + rcx*4]
    pmaxsd xmm0, xmm1
    add rcx, 4
    jmp .vector
.horizontal:
    pshufd xmm1, xmm0, 0x4E
    pmaxsd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1
    pmaxsd xmm0, xmm1
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    cmp eax, [rdi + rcx*4]
    jge .keep
    mov eax, [rdi + rcx*4]
.keep:
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret

_start:
    lea rdi, [numbers]
    mov esi, COUNT
    call max_sse2
    mov rbx, rax
    print "SSE2:      largest is %d\n", rbx

    cpu_has CPU_SSE41
    .if rax == 1
        lea rdi, [numbers]
        mov esi, COUNT
        call max_sse41
    .else
        mov rax, rbx                    ; nothing to compare on this CPU
    .endif
    .if rax == rbx
        print "pmaxsd agrees (or SSE4.1 is missing)\n"
    .endif

    mov eax, [numbers]                  ; a plain loop
    mov ecx, 1
.plain:
    cmp eax, [numbers + rcx*4]
    jge .no
    mov eax, [numbers + rcx*4]
.no:
    inc ecx
    cmp ecx, COUNT
    jb .plain
    movsxd rax, eax
    print "plain loop: largest is %d\n", rax
    sys_exit 0
