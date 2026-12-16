; =============================================================================
;  lib/debug.asm - register dump and assertion failure for debug.inc (nasmkit)
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

extern nk_vfprint

section .rodata
dump_fmt:
    db "--- registers at %s:%d ---\n"
    db "rax %016x  rbx %016x  rcx %016x  rdx %016x\n"
    db "rsi %016x  rdi %016x  rbp %016x  rsp %016x\n"
    db " r8 %016x   r9 %016x  r10 %016x  r11 %016x\n"
    db "r12 %016x  r13 %016x  r14 %016x  r15 %016x\n"
    db "flags %04x  [%s]\n", 0
flag_letters: db "C.P.A.ZSTIDO"         ; bits 0..11 (. = reserved)
assert_fmt: db "%s:%d: assertion failed: %s\n", 0

section .bss

section .text
global nk_dump_regs, nk_assert_fail

; -----------------------------------------------------------------------------
; nk_dump_regs - called by the dump_regs macro with this stack layout
;   (from rsp upwards at the call): return address, then the saved values
;   pushed by the macro:  flags, r15, r14, ..., rax   and before them the
;   file string pointer and line number.
; Prints to stderr; changes no register (the macro restores them).
; -----------------------------------------------------------------------------
; macro pushes, in order: file, line, rax, rbx, rcx, rdx, rsi, rdi, rbp,
; rsp(original), r8..r15, flags  -> at entry [rsp+8] = flags
%define D_FLAGS  8
%define D_R15   16
%define D_R14   24
%define D_R13   32
%define D_R12   40
%define D_R11   48
%define D_R10   56
%define D_R9    64
%define D_R8    72
%define D_RSP   80
%define D_RBP   88
%define D_RDI   96
%define D_RSI  104
%define D_RDX  112
%define D_RCX  120
%define D_RBX  128
%define D_RAX  136
%define D_LINE 144
%define D_FILE 152
nk_dump_regs:
    mov r11, rsp                        ; base for the saved values
    sub rsp, 32                         ; the flag letters (on the stack:
                                        ; threads may dump at the same time)
    ; flags as letters: set flags show their letter, clear ones show '-'
    mov rax, [r11 + D_FLAGS]
    lea rsi, [flag_letters]
    lea rdi, [r11 - 32]
    xor ecx, ecx
.flag:
    mov dl, [rsi + rcx]
    cmp dl, '.'
    je .next_flag
    bt rax, rcx
    jc .set
    mov dl, '-'
.set:
    mov [rdi], dl
    inc rdi
.next_flag:
    inc ecx
    cmp ecx, 12
    jb .flag
    mov byte [rdi], 0
    ; build the argument array for nk_vfprint (21 values) on the stack
    sub rsp, 21 * 8
    mov rax, [r11 + D_FILE]
    mov [rsp + 0], rax
    mov rax, [r11 + D_LINE]
    mov [rsp + 8], rax
%macro put 2                            ; slot, saved-offset
    mov rax, [r11 + %2]
    mov [rsp + %1 * 8], rax
%endmacro
    put 2, D_RAX
    put 3, D_RBX
    put 4, D_RCX
    put 5, D_RDX
    put 6, D_RSI
    put 7, D_RDI
    put 8, D_RBP
    put 9, D_RSP
    put 10, D_R8
    put 11, D_R9
    put 12, D_R10
    put 13, D_R11
    put 14, D_R12
    put 15, D_R13
    put 16, D_R14
    put 17, D_R15
    mov rax, [r11 + D_FLAGS]
    and eax, 0xFFF
    mov [rsp + 18 * 8], rax
    lea rax, [r11 - 32]
    mov [rsp + 19 * 8], rax
    mov edi, STDERR
    lea rsi, [dump_fmt]
    mov rdx, rsp
    mov ecx, 20
    call nk_vfprint
    add rsp, 21 * 8 + 32
    ret

; -----------------------------------------------------------------------------
; nk_assert_fail(file, line, text) - print and stop with SIGABRT
; -----------------------------------------------------------------------------
nk_assert_fail:
    push rdx
    push rsi
    push rdi
    mov edi, STDERR
    lea rsi, [assert_fmt]
    mov rdx, rsp
    mov ecx, 3
    call nk_vfprint
    add rsp, 24
    mov eax, SYS_getpid
    syscall
    mov rdi, rax
    mov esi, 6                          ; SIGABRT
    mov eax, SYS_kill
    syscall
    mov edi, 134
    mov eax, SYS_exit_group
    syscall
