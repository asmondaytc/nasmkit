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
;    rsi, rdi, r8-r11; it preserves rbx, rbp, r12-r15. (ccall itself uses
;    no register beyond rax and the argument registers.)
;
;    Limits: at most 6 integer/pointer arguments; for double arguments use
;    ccallf. Do not pass rsp-relative operands.
;
;  ccallf FUNC, {int args}, {double args}
;
;    Like ccall, plus up to 8 double arguments in xmm0..xmm7. Each brace group
;    may be empty: {}. A double argument may be
;      * a literal or %define'd constant WITH a decimal point: 1.0, -0.5, PI
;      * an xmm register: xmm3
;      * a 64-bit memory operand holding a double: qword [rbx + 8]
;    al is set to the number of xmm registers used (variadic-safe).
;    Uses r11 as scratch: do not pass r11 as an argument.
;    Example:  ccallf cairo_arc, {r12}, {xmm0, qword [y], 5.0, 0.0, TWO_PI}
;    A double result comes back in xmm0. Convert an integer register to a
;    double with  cvtsi2sd xmm0, rax ; and back with cvttsd2si rax, xmm0.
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

; ccall_raw FUNC [, N_XMM] - just align the stack and call; arguments are
;   already loaded; al = N_XMM (number of xmm args, default 0)
; The caller's rsp is kept in two stack slots (not in a register), so even a
; callee that breaks the rules and changes rbx cannot wreck the stack:
;   push rsp / push qword [rsp]  -> two copies of the original rsp
;   and rsp, -16                 -> aligned; one copy is now at [rsp + 8]
%macro ccall_raw 1-2.nolist 0
  push rsp
  push qword [rsp]
  and rsp, -16
  %if %2 == 0
    xor eax, eax
  %else
    mov eax, %2
  %endif
  call %1
  mov rsp, [rsp + 8]
%endmacro

; ---- ccallf -------------------------------------------------------------
; push one double argument (see ccallf for the accepted forms)
%macro __nk_push_double 1.nolist
  %assign %%isxmm 0
  %assign %%i 0
  %rep 16
    %ifidni %1, xmm%[%%i]
      %assign %%isxmm 1
    %endif
    %assign %%i %%i + 1
  %endrep
  %if %%isxmm
    sub rsp, 8
    movsd [rsp], %1
  %else
    %ifid %1
      ; must be "qword [...]": a bare label would pass its address
      %defstr %%text %1
      %substr %%first %%text 1,5
      %ifnidni %%first, "qword"
        %strcat %%msg "ccallf: double argument ", %%text, \
            " must be a literal with a decimal point, an xmm register or qword [memory]"
        %error %%msg
      %endif
      push %1                           ; qword [mem]
    %else
      mov r11, __?float64?__(%1)        ; literal / constant
      push r11
    %endif
  %endif
%endmacro

%macro __nk_push_doubles 0-8.nolist
  %assign __nk_ndouble %0
  %rep %0
    __nk_push_double %1
    %rotate 1
  %endrep
%endmacro

; pop N doubles into xmm(N-1) .. xmm0
%macro __nk_pop_doubles 1.nolist
  %assign %%i %1
  %rep %1
    %assign %%i %%i - 1
    movsd xmm%[%%i], [rsp]
    add rsp, 8
  %endrep
%endmacro

%macro ccallf 3.nolist
  __nk_push_doubles %3
  %assign %%n __nk_ndouble
  __nk_load_c %2
  __nk_pop_doubles %%n
  ccall_raw %1, %%n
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
