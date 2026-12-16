; =============================================================================
;  lib/args.asm - command-line arguments and environment for args.inc (nasmkit)
; =============================================================================
;  void  nk_args_init_start(long *sp)    sp = rsp as it was at _start
;  void  nk_args_init_main(argc, argv, envp)   from main's rdi, rsi, rdx
;  char *nk_arg(long i)                  argv[i], or 0 if i >= argc (or < 0)
;  char *nk_getenv(const char *name)     value of NAME=value, or 0
;  globals: nk_argc (qword), nk_argv, nk_envp (pointers)
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

section .bss
global nk_argc, nk_argv, nk_envp
nk_argc: resq 1
nk_argv: resq 1
nk_envp: resq 1

section .text
global nk_args_init_start, nk_args_init_main, nk_arg, nk_getenv

; at _start: [sp] = argc, sp+8 = argv[0..argc-1], 0, then envp[...], 0
nk_args_init_start:
    mov rax, [rdi]
    mov [nk_argc], rax
    lea rdx, [rdi + 8]
    mov [nk_argv], rdx
    lea rdx, [rdx + rax*8 + 8]          ; skip argv and its NULL
    mov [nk_envp], rdx
    ret

nk_args_init_main:
    movsxd rdi, edi                     ; int argc
    mov [nk_argc], rdi
    mov [nk_argv], rsi
    mov [nk_envp], rdx
    ret

nk_arg:
    cmp rdi, [nk_argc]
    jae .none                           ; unsigned: negative i is out of range
    mov rax, [nk_argv]
    mov rax, [rax + rdi*8]
    ret
.none:
    xor eax, eax
    ret

nk_getenv:
    mov r8, [nk_envp]
    test r8, r8
    jz .none
.entry:
    mov rsi, [r8]                       ; "NAME=value"
    test rsi, rsi
    jz .none
    mov rcx, rdi                        ; name being looked for
.cmp:
    mov al, [rcx]
    test al, al
    jz .name_end
    cmp al, [rsi]
    jne .next
    inc rcx
    inc rsi
    jmp .cmp
.name_end:
    cmp byte [rsi], '='
    jne .next
    lea rax, [rsi + 1]
    ret
.next:
    add r8, 8
    jmp .entry
.none:
    xor eax, eax
    ret
