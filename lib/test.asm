; =============================================================================
;  lib/test.asm - the test runner and the checks behind test.inc   (nasmkit)
; =============================================================================
;  nk_test_main         entered from test.inc's _start (after args_init and
;                       crash_report): runs every test (or those whose name
;                       contains one of the arguments), each in its own child
;                       process (NK_TEST_NOFORK=1: in this process, for a
;                       debugger), prints PASS/FAIL lines and a summary,
;                       exits 0 if all passed, else 1
;  nk_test_check(a, b, op, line, text, file)     one expect_*; on failure
;                       counts it and prints the file, line, the check as
;                       written and both values
;  nk_test_check_mem(a, b, n, line, text, file)  expect_mem
;  The tests are 4-qword records (function, name, file, line) in section
;  nk_tests; the linker marks its ends with __start_nk_tests/__stop_nk_tests.
;  System V ABI; the check routines also keep the xmm registers.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

extern nk_vfprint, nk_argc, nk_argv, nk_strlen, nk_str_find, nk_str_cmp, nk_getenv
extern __start_nk_tests, __stop_nk_tests

%define SYS_fork_   57
%define SYS_wait4_  61
%define SYS_alarm_  37

; the operations (test.inc uses the same numbers)
%define T_EQ     0
%define T_NE     1
%define T_LT     2
%define T_LE     3
%define T_GT     4
%define T_GE     5
%define T_TRUE   6
%define T_FALSE  7
%define T_STR    8
%define T_ULT    9
%define T_ULE    10

section .bss
global nk_test_failures, nk_test_flush
nk_test_failures: resq 1                ; failed checks in the running test
nk_test_flush:    resq 1                ; fflush, in a C-library program
color:            resq 1                ; 1: stdout is a terminal

section .rodata
f_fail:     db "%s:%d: failed: %s", 10, 0
f_values:   db "    left:  %d (0x%x)", 10, "    right: %d (0x%x)", 10, 0
f_value:    db "    value: %d (0x%x)", 10, 0
f_strs:     db `    left:  "%s"\n    right: "%s"\n`, 0
f_mem:      db "    first difference at byte %d: left 0x%02x, right 0x%02x", 10, 0
f_pass:     db "  %sPASS%s  %s", 10, 0
f_failt:    db "  %sFAIL%s  %s%s", 10, 0
f_sum:      db "%d tests: %d passed, %d failed", 10, 0
f_sum1:     db "%d test: %d passed, %d failed", 10, 0
f_none:     db "no tests to run", 10, 0
s_green:    db 27, "[32m", 0
s_red:      db 27, "[1;31m", 0
s_off:      db 27, "[0m", 0
s_empty:    db 0
s_null:     db "(null pointer)", 0
s_timeout:  db " (timed out: it ran longer than NK_TEST_TIMEOUT seconds, default 10)", 0
s_crash:    db " (crashed: see the report above)", 0
s_nofork:   db "NK_TEST_NOFORK", 0
s_timeenv:  db "NK_TEST_TIMEOUT", 0

section .text
global nk_test_main, nk_test_check, nk_test_check_mem

; print(fmt, args...) with up to 6 values from a small array on the stack
; (a helper: rdi = fmt, rsi = array, rdx = count)
say:
    push rbp
    mov rbp, rsp
    and rsp, -16
    mov rcx, rdx
    mov rdx, rsi
    mov rsi, rdi
    mov edi, 1
    call nk_vfprint
    mov rsp, rbp
    pop rbp
    ret

; ---- the checks -------------------------------------------------------------
nk_test_check:
    ; does it hold?
    cmp edx, T_STR
    je .str
    cmp edx, T_EQ
    je .eq
    cmp edx, T_NE
    je .ne
    cmp edx, T_LT
    je .lt
    cmp edx, T_LE
    je .le
    cmp edx, T_GT
    je .gt
    cmp edx, T_GE
    je .ge
    cmp edx, T_ULT
    je .ult
    cmp edx, T_ULE
    je .ule
    cmp edx, T_TRUE
    je .true
    test rdi, rdi                       ; T_FALSE
    jz .ok
    jmp fail_value
.true:
    test rdi, rdi
    jnz .ok
    jmp fail_value
.eq: cmp rdi, rsi
    je .ok
    jmp fail_values
.ne: cmp rdi, rsi
    jne .ok
    jmp fail_values
.lt: cmp rdi, rsi
    jl .ok
    jmp fail_values
.le: cmp rdi, rsi
    jle .ok
    jmp fail_values
.gt: cmp rdi, rsi
    jg .ok
    jmp fail_values
.ge: cmp rdi, rsi
    jge .ok
    jmp fail_values
.ult: cmp rdi, rsi
    jb .ok
    jmp fail_values
.ule: cmp rdi, rsi
    jbe .ok
    jmp fail_values
.str:
    test rdi, rdi
    jz fail_strs
    test rsi, rsi
    jz fail_strs
    push rdi
    push rsi
    push rcx
    push r8
    push r9
    sub rsp, 8
    call nk_str_cmp
    add rsp, 8
    pop r9
    pop r8
    pop rcx
    pop rsi
    pop rdi
    test eax, eax
    jnz fail_strs
.ok:
    ret

; the common start of a failure report: count it, save the vector
; registers, print "FILE:LINE: failed: TEXT". In: rdi a, rsi b, rcx line,
; r8 text, r9 file. Out (for the caller): rbx = a, r12 = b, a frame with
; the xmm state at [rbp - 512 ...]; leave with fail_end.
%macro FAIL_START 0
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 512 + 64
    and rsp, -64
    fxsave [rsp]
    mov rbx, rdi
    mov r12, rsi
    inc qword [nk_test_failures]
    sub rsp, 32
    mov [rsp], r9
    mov [rsp + 8], rcx
    mov [rsp + 16], r8
    lea rdi, [f_fail]
    mov rsi, rsp
    mov edx, 3
    call say
    add rsp, 32
%endmacro

fail_end:
    fxrstor [rsp]
    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
    ret

fail_values:
    FAIL_START
    sub rsp, 32
    mov [rsp], rbx
    mov [rsp + 8], rbx
    mov [rsp + 16], r12
    mov [rsp + 24], r12
    lea rdi, [f_values]
    mov rsi, rsp
    mov edx, 4
    call say
    add rsp, 32
    jmp fail_end

fail_value:
    FAIL_START
    sub rsp, 16
    mov [rsp], rbx
    mov [rsp + 8], rbx
    lea rdi, [f_value]
    mov rsi, rsp
    mov edx, 2
    call say
    add rsp, 16
    jmp fail_end

fail_strs:
    FAIL_START
    sub rsp, 16
    lea rax, [s_null]
    test rbx, rbx
    cmovz rbx, rax
    test r12, r12
    cmovz r12, rax
    mov [rsp], rbx
    mov [rsp + 8], r12
    lea rdi, [f_strs]
    mov rsi, rsp
    mov edx, 2
    call say
    add rsp, 16
    jmp fail_end

; nk_test_check_mem(a, b, n, line, text, file)
nk_test_check_mem:
    xor eax, eax
.cmp:
    cmp rax, rdx
    jae .ok
    movzx r10d, byte [rdi + rax]
    cmp r10b, [rsi + rax]
    jne .differ
    inc rax
    jmp .cmp
.ok:
    ret
.differ:
    push rax                            ; the offset
    push rax
    FAIL_START
    mov rax, [rbp + 8]                  ; (pushed before the frame)
    sub rsp, 32
    mov [rsp], rax
    movzx ecx, byte [rbx + rax]
    mov [rsp + 8], rcx
    movzx ecx, byte [r12 + rax]
    mov [rsp + 16], rcx
    lea rdi, [f_mem]
    mov rsi, rsp
    mov edx, 3
    call say
    add rsp, 32
    fxrstor [rsp]
    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
    add rsp, 16
    ret

; flush_c() - fflush(NULL) when the program uses the C library, so what a
; test printed with printf comes out before its PASS/FAIL line
flush_c:
    mov rax, [nk_test_flush]
    test rax, rax
    jz .none
    push rbp
    mov rbp, rsp
    and rsp, -16
    xor edi, edi
    call rax
    mov rsp, rbp
    pop rbp
.none:
    ret

; ---- the runner -----------------------------------------------------------------
; wanted(name) -> ZF clear (jnz) if the test is to run: no arguments, or
; its name contains one of them
wanted:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov rax, [nk_argc]
    cmp rax, 2
    jb .yes
    mov ebx, 1
.next:
    cmp rbx, [nk_argc]
    jae .no
    mov rax, [nk_argv]
    mov rsi, [rax + rbx*8]
    mov rdi, r12
    call nk_str_find
    test rax, rax
    jnz .yes
    inc rbx
    jmp .next
.yes:
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    test eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; run_one(fn) -> rax = 0 passed, 1 failed, 2 timed out, 3 crashed
run_one:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    lea rdi, [s_nofork]
    call nk_getenv
    test rax, rax
    jz .fork
    cmp byte [rax], 0
    je .fork
    cmp byte [rax], '0'
    je .fork
    mov qword [nk_test_failures], 0     ; in this process
    call rbx
    call flush_c
    xor eax, eax
    cmp qword [nk_test_failures], 0
    setne al
    jmp .ret
.fork:
    mov eax, SYS_fork_
    syscall
    test rax, rax
    jnz .parent
    ; the child: a time limit, the test, then exit 0 / 1
    lea rdi, [s_timeenv]
    call nk_getenv
    mov edi, 10
    test rax, rax
    jz .alarm
    mov r12, rax
    xor edi, edi
.digit:
    movzx ecx, byte [r12]
    sub ecx, '0'
    cmp ecx, 9
    ja .alarm
    imul edi, edi, 10
    add edi, ecx
    inc r12
    jmp .digit
.alarm:
    mov eax, SYS_alarm_
    syscall
    mov qword [nk_test_failures], 0
    call rbx
    call flush_c                        ; printf's buffer, if there is one
    xor edi, edi
    cmp qword [nk_test_failures], 0
    setne dil
    mov eax, SYS_exit_group
    syscall
.parent:
    js .crashed                         ; fork failed: count as crashed
    mov r12, rax
    sub rsp, 16
.wait:
    mov rdi, r12
    mov rsi, rsp
    xor edx, edx
    xor r10d, r10d
    mov eax, SYS_wait4_
    syscall
    cmp rax, -EINTR
    je .wait
    mov ecx, [rsp]
    add rsp, 16
    mov eax, ecx
    and eax, 0x7f
    jz .exited
    cmp eax, 14                         ; SIGALRM: the time limit
    je .timeout
.crashed:
    mov eax, 3
    jmp .ret
.timeout:
    mov eax, 2
    jmp .ret
.exited:
    shr ecx, 8
    and ecx, 0xff
    xor eax, eax
    test ecx, ecx
    setnz al
.ret:
    pop r13
    pop r12
    pop rbx
    ret

nk_test_main:
    and rsp, -16
    ; colors when stdout is a terminal
    sub rsp, 64
    mov edi, 1
    mov esi, 0x5401                     ; TCGETS
    mov rdx, rsp
    mov eax, SYS_ioctl
    syscall
    add rsp, 64
    test rax, rax
    jnz .nocolor
    mov qword [color], 1
.nocolor:
    lea rbx, [__start_nk_tests]         ; rbx = the record
    xor r12d, r12d                      ; run
    xor r13d, r13d                      ; failed
.loop:
    lea rax, [__stop_nk_tests]
    cmp rbx, rax
    jae .done
    mov rdi, [rbx + 8]
    call wanted
    jz .next
    inc r12
    mov rdi, [rbx]
    call run_one
    mov r14, rax
    sub rsp, 32
    mov rax, [rbx + 8]
    mov [rsp + 16], rax
    lea rax, [s_empty]
    mov [rsp], rax
    mov [rsp + 8], rax
    cmp qword [color], 0
    je .plain
    lea rax, [s_green]
    test r14, r14
    jz .c1
    lea rax, [s_red]
.c1:
    mov [rsp], rax
    lea rax, [s_off]
    mov [rsp + 8], rax
.plain:
    test r14, r14
    jnz .failed
    lea rdi, [f_pass]
    mov rsi, rsp
    mov edx, 3
    call say
    add rsp, 32
    jmp .next
.failed:
    inc r13
    lea rax, [s_empty]
    cmp r14, 2
    jne .nt
    lea rax, [s_timeout]
.nt:
    cmp r14, 3
    jne .nc
    lea rax, [s_crash]
.nc:
    mov [rsp + 24], rax
    lea rdi, [f_failt]
    mov rsi, rsp
    mov edx, 4
    call say
    add rsp, 32
.next:
    add rbx, 32
    jmp .loop
.done:
    test r12, r12
    jnz .summary
    lea rdi, [f_none]
    xor esi, esi
    xor edx, edx
    call say
    mov edi, 1
    jmp .exit
.summary:
    sub rsp, 32
    mov [rsp], r12
    mov rax, r12
    sub rax, r13
    mov [rsp + 8], rax
    mov [rsp + 16], r13
    lea rdi, [f_sum]
    lea rax, [f_sum1]
    cmp r12, 1
    cmove rdi, rax
    mov rsi, rsp
    mov edx, 3
    call say
    add rsp, 32
    xor edi, edi
    test r13, r13
    setnz dil
.exit:
    mov eax, SYS_exit_group
    syscall
