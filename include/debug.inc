; =============================================================================
;  debug.inc - register dump and assertions                         (nasmkit)
; =============================================================================
;    dump_regs            print every general-purpose register and the flags
;                         to stderr, with the source file and line. Changes
;                         NO register and no flag: put it anywhere.
;    crash_report         install crash reports: if the program crashes
;                         (SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGABRT) print
;                         the signal, the source file:line and its text,
;                         the chain of calling procs, and the registers;
;                         then end as the signal would. Use it once, early.
;    assert COND [, "text"]
;                         if COND (same syntax as .if) is false: print
;                         "file:line: assertion failed: text" and stop the
;                         program (SIGABRT). Changes no register when COND
;                         holds, except the flags (it compares).
;
;    dump_regs
;    assert rax u< 100, "index in range"
;    assert qword [count] != 0
; =============================================================================

%ifndef NASMKIT_DEBUG_INC
%define NASMKIT_DEBUG_INC

%include "proc.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_dump_regs, nk_assert_fail, nk_crash_report_install
%endif

; dump_regs pushes the values to print (the file and line first, then every
; register and the flags) and calls nk_dump_regs, which reads them from the
; stack. Everything is popped back afterwards. Note: the pushes write below
; rsp, so do not use it where data is kept below rsp (the red zone).
%macro dump_regs 0.nolist
  [section .rodata]
  %%file: db __?FILE?__, 0
  __SECT__
  push %%file
  push __?LINE?__
  push rax
  push rbx
  push rcx
  push rdx
  push rsi
  push rdi
  push rbp
  lea rax, [rsp + 9 * 8]          ; rsp as it was before dump_regs
  push rax
  push r8
  push r9
  push r10
  push r11
  push r12
  push r13
  push r14
  push r15
  pushfq
  call nk_dump_regs
  popfq
  pop r15
  pop r14
  pop r13
  pop r12
  pop r11
  pop r10
  pop r9
  pop r8
  lea rsp, [rsp + 8]              ; skip the saved rsp (lea: flags kept)
  pop rbp
  pop rdi
  pop rsi
  pop rdx
  pop rcx
  pop rbx
  pop rax
  lea rsp, [rsp + 16]             ; line, file (lea: flags kept)
%endmacro

%macro crash_report 0.nolist
  call nk_crash_report_install
%endmacro

%macro assert 1-2+.nolist
  __nk_cond 1, %%ok, %1
  [section .rodata]
  %%file: db __?FILE?__, 0
  %if %0 > 1
    %%text: db %2, 0
  %else
    %defstr %%c %1                ; no text given: show the condition
    %%text: db %%c, 0
  %endif
  __SECT__
  mov rdi, %%file
  mov esi, __?LINE?__
  mov rdx, %%text
  call nk_assert_fail             ; does not return
%%ok:
%endmacro

%endif ; NASMKIT_DEBUG_INC
