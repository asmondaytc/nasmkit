; crash.asm - crashes for the nk-why tests (tests/checks/nkgdb.sh).
; The number of command-line arguments picks the crash:
;   0 null pointer   1 freed big block   2 past the end of a big block
;   3 read-only data 4 division by zero  5 stack overflow
;   6 pointer read from a freed small block
;   7 text used as a pointer  8 misaligned movaps  9 ret to a bad address
%include "io.inc"
%include "heap.inc"
%include "proc.inc"

section .rodata
msg: db "constant", 0

section .text
global _start

proc find_item
    mov rax, [rbx + 8]                  ; rbx = 0: null pointer
    return
endproc

proc recurse
    sub rsp, 4096
    call recurse
    return
endproc

_start:
    mov r15, [rsp]                      ; argc - 1 = the case
    dec r15
    cmp r15, 1
    je .bigfreed
    cmp r15, 2
    je .pastend
    cmp r15, 3
    je .rodata
    cmp r15, 4
    je .div
    cmp r15, 5
    je .stack
    cmp r15, 6
    je .uaf
    cmp r15, 7
    je .text
    cmp r15, 8
    je .sse
    cmp r15, 9
    je .ret
    xor ebx, ebx
    call find_item
    sys_exit 0
.bigfreed:
    mem_alloc 10000
    mov rbx, rax
    mem_free rbx
    mov qword [rbx], 1                  ; use after free
    sys_exit 0
.pastend:
    mem_alloc 5000                      ; capacity 8176
    mov rbx, rax
    mov rcx, 1030
    mov rax, [rbx + rcx*8]              ; offset 8240: past the end
    sys_exit 0
.rodata:
    lea rdi, [msg]
    mov byte [rdi], 'C'
    sys_exit 0
.div:
    mov eax, 10
    xor edx, edx
    xor ecx, ecx
    div rcx
    sys_exit 0
.stack:
    call recurse
    sys_exit 0
.uaf:
    mem_alloc 16
    mov rbx, rax
    mem_alloc 16
    mov [rbx], rax                      ; a node pointing to another
    mem_free rbx
    mov rax, [rbx]                      ; the link, read after the free: 0xDD...
    mov rax, [rax]
    sys_exit 0
.text:
    mov rax, 0x6f6c6c6568               ; "hello" as a number, shifted:
    shl rax, 20                         ; not a possible address
    mov rcx, [rax]
    sys_exit 0
.sse:
    and rsp, -16
    sub rsp, 8
    movaps [rsp], xmm0                  ; rsp is not a multiple of 16
    sys_exit 0
.ret:
    push 1234                           ; an unbalanced push:
    ret                                 ; ret jumps to 1234
