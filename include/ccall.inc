; =============================================================================
;  ccall.inc - calling C library functions from NASM                (nasmkit)
; =============================================================================
;
;  ccall FUNC [, arg1 ... arg6]
;
;    Calls a C function using the System V AMD64 ABI:
;      * arguments go to rdi, rsi, rdx, rcx, r8, r9 (any register / immediate /
;        label / sized memory operand may be used, in any combination)
;      * the stack is aligned to 16 bytes for the call, whatever its state
;      * al = 0 (no vector registers used), so variadic functions such as
;        printf / printw / g_snprintf are safe
;    Result in rax (eax for int). The C callee may clobber rax, rcx, rdx,
;    rsi, rdi, r8-r11; it preserves rbx, rbp, r12-r15.
;
;    Limits: at most 6 integer/pointer arguments; no float arguments (load
;    xmm0.. yourself and use ccall_raw). Do not pass rsp-relative operands.
;
;  Programs that use C libraries must define "main" (not _start) and are linked
;  by gcc; nkbuild does that automatically when it sees "global main".
;
;  Callbacks you hand to C (GTK signal handlers, qsort comparators...) are
;  ordinary functions: they must preserve rbx, rbp, r12-r15, and can use
;  ccall freely because it aligns the stack itself.
; =============================================================================

%ifndef NASMKIT_CCALL_INC
%define NASMKIT_CCALL_INC

%include "syscalls.inc"

%define TRUE  1
%define FALSE 0
%define NULL  0

%macro ccall 1-7.nolist
  %if %0 > 1
    __nk_load_c %{2:-1}
  %endif
  ccall_raw %1
%endmacro

; ccall_raw FUNC  - just align the stack and call; arguments already loaded
%macro ccall_raw 1.nolist
  push rbx
  mov rbx, rsp
  and rsp, -16
  xor eax, eax
  call %1
  mov rsp, rbx
  pop rbx
%endmacro

; cfunc NAME / cret - prologue/epilogue for callbacks and main.
;   Saves rbx, r12-r15 (free for you to use inside) and sets up rbp.
%macro cfunc 1.nolist
  %1:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
%endmacro
%macro cret 0.nolist
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret
%endmacro

%endif ; NASMKIT_CCALL_INC
