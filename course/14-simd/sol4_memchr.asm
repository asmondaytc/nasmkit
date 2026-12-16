; sol4_memchr.asm - lesson 14, exercise 4: find a byte in a block of memory
; memchr16(buf, c, n) looks at 16 bytes per step and never reads a byte
; outside buf[0 .. n-1]: the last 1-15 bytes are done one at a time.
; The test puts every block right before a page that may not be read
; (mprotect PROT_NONE): one byte too far and the program crashes.
%include "fmt.inc"

PAGE equ 4096

section .bss
area:   resq 1                          ; two pages; the second is forbidden
checks: resq 1

section .text
global _start

; memchr16(rdi = buf, esi = byte, rdx = n) -> rax = address of the first
; byte equal to c, or 0
memchr16:
    movzx esi, sil
    imul esi, esi, 0x01010101
    movd xmm1, esi
    pshufd xmm1, xmm1, 0                ; c in all 16 lanes
    mov rax, rdi
    lea r8, [rdi + rdx]                 ; end (one past the last byte)
.vector:
    lea rcx, [rax + 16]
    cmp rcx, r8
    ja .tail                            ; fewer than 16 bytes left
    movdqu xmm0, [rax]
    pcmpeqb xmm0, xmm1
    pmovmskb ecx, xmm0
    test ecx, ecx
    jnz .found
    add rax, 16
    jmp .vector
.found:
    bsf ecx, ecx                        ; the first match in these 16
    add rax, rcx
    ret
.tail:
    cmp rax, r8
    jae .none
    cmp [rax], sil                      ; sil = c (low byte of the pattern)
    je .done
    inc rax
    jmp .tail
.none:
    xor eax, eax
.done:
    ret

; memchr_plain: the obvious loop, to check against
memchr_plain:
    mov rax, rdi
    lea r8, [rdi + rdx]
.loop:
    cmp rax, r8
    jae .none
    cmp [rax], sil
    je .done
    inc rax
    jmp .loop
.none:
    xor eax, eax
.done:
    ret

_start:
    sys_mmap 0, 2*PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    mov [area], rax
    lea rdi, [rax + PAGE]
    sys_mprotect rdi, PAGE, PROT_NONE   ; reading here = SIGSEGV
    ; fill the first page with 'a' .. 'z' repeated
    mov rdi, [area]
    xor ecx, ecx
.fill:
    mov eax, ecx
    xor edx, edx
    mov r8d, 26
    div r8d
    add dl, 'a'
    mov [rdi + rcx], dl
    inc ecx
    cmp ecx, PAGE
    jb .fill

    ; every length 0..100, every searched letter, block ending at the page end
    xor r12d, r12d                      ; n
.len:
    mov r13d, 'a' - 1                   ; one letter that never occurs: '`'
.letter:
    mov rbx, [area]
    add rbx, PAGE
    sub rbx, r12                        ; buf = page end - n
    mov rdi, rbx
    mov esi, r13d
    mov rdx, r12
    call memchr16
    mov r14, rax
    mov rdi, rbx
    mov esi, r13d
    mov rdx, r12
    call memchr_plain
    cmp rax, r14
    jne .wrong
    inc qword [checks]
    inc r13d
    cmp r13d, 'z'
    jbe .letter
    inc r12
    cmp r12, 100
    jbe .len
    print "%d searches agree with the plain loop; none read past the end\n", qword [checks]
    sys_exit 0
.wrong:
    print "length %d, letter %c: memchr16 %p, plain %p\n", r12, r13, r14, rax
    sys_exit 1
