; =============================================================================
;  lib/crash.asm - crash reports with source lines for debug.inc     (nasmkit)
; =============================================================================
;  nk_crash_report_install() - from now on, SIGSEGV, SIGBUS, SIGFPE, SIGILL
;  and SIGABRT print a report to stderr:
;
;     *** crash: SIGSEGV (invalid memory access) at address 0x0
;       at main.asm:42 in find_item
;           42 |     mov rax, [rbx]
;       called from main.asm:80 in run
;     registers: ...
;
;  then the signal is delivered again with its default action (the program
;  ends exactly as it would have: same exit status, core dump if enabled).
;  File and line come from the DWARF debug info that nkbuild always adds,
;  looked up with addr2line (binutils). The callers are found by following
;  the rbp frame chain that proc / cfunc build. The handler runs on its own
;  stack, so stack overflows are reported too. If term_raw was active, the
;  terminal is restored first (nk_exit_hook).
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

%define SYS_rt_sigaction 13
%define SYS_sigaltstack  131
%define SA_SIGINFO       0x00000004
%define SA_ONSTACK       0x08000000
%define SA_RESTORER      0x04000000
%define SA_NODEFER       0x40000000
%define SA_RESETHAND     0x80000000
%define SIGILL   4
%define SIGABRT  6
%define SIGBUS   7
%define SIGFPE   8
%define SIGSEGV 11
%define ALTSTACK_SIZE   65536
%define MAX_FRAMES      16

; ucontext_t (x86-64): uc_mcontext.gregs[] starts at byte 40
%define UC_GREGS 40
%define REG_R8   0
%define REG_R9   1
%define REG_R10  2
%define REG_R11  3
%define REG_R12  4
%define REG_R13  5
%define REG_R14  6
%define REG_R15  7
%define REG_RDI  8
%define REG_RSI  9
%define REG_RBP 10
%define REG_RBX 11
%define REG_RDX 12
%define REG_RAX 13
%define REG_RCX 14
%define REG_RSP 15
%define REG_RIP 16
%define REG_EFL 17
%define SI_ADDR 16                      ; siginfo_t: fault address

extern nk_vfprint, nk_vsprint, nk_exit_hook
extern __executable_start, etext        ; from the linker: the code's range

section .data
crash_action:
    dq crash_handler
    dq SA_SIGINFO | SA_ONSTACK | SA_RESTORER | SA_RESETHAND | SA_NODEFER
    dq crash_restorer
    dq 0
signals: db SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGABRT, 0
a2l_path: db "/usr/bin/addr2line", 0
a2l_f:    db "-f", 0
a2l_e:    db "-e", 0
a2l_exe:  db "/proc/self/exe", 0

section .rodata
n_segv: db "SIGSEGV (invalid memory access)", 0
n_bus:  db "SIGBUS (bad memory access: misaligned or beyond a mapped file)", 0
n_fpe:  db "SIGFPE (arithmetic error: division by zero or quotient too big)", 0
n_ill:  db "SIGILL (illegal instruction)", 0
n_abrt: db "SIGABRT (the program stopped itself: assert, double free, ...)", 0
n_sig:  db "a signal", 0
f_head:     db 10, "*** crash: %s", 0
f_addr:     db " at address %p", 0
f_nl:       db 10, 0
f_at:       db "  at %S", 0
f_from:     db "  called from %S", 0
f_in:       db " in %S", 10, 0
f_raw:      db "  at %p", 10, 0
f_rawfrom:  db "  called from %p", 10, 0
f_src:      db "      %d | %S", 10, 0
f_regs:
    db "registers:", 10
    db "  rax %016x  rbx %016x  rcx %016x  rdx %016x", 10
    db "  rsi %016x  rdi %016x  rbp %016x  rsp %016x", 10
    db "   r8 %016x   r9 %016x  r10 %016x  r11 %016x", 10
    db "  r12 %016x  r13 %016x  r14 %016x  r15 %016x", 10
    db "  rip %016x  flags %04x", 10, 0
f_hex:      db "%p", 0
f_repeat:   db "  ... the same call %d more time(s)", 10, 0
f_more:     db "  ... (more callers not shown)", 10, 0

section .bss
alignb 16
altstack:   resb ALTSTACK_SIZE
frames:     resq MAX_FRAMES             ; code addresses: crash site, callers
nframes:    resq 1
hexbuf:     resb 24 * MAX_FRAMES
a2l_argv:   resq 5 + MAX_FRAMES + 1
a2l_out:    resb 16384
a2l_len:    resq 1
pipefd:     resd 2
argbuf:     resq 24
exe_path:   resb 4096

section .text
global nk_crash_report_install

crash_restorer:
    mov eax, 15                         ; rt_sigreturn (never reached)
    syscall

nk_crash_report_install:
    push rbx
    sub rsp, 32                         ; stack_t { sp, flags, size }
    lea rax, [altstack]
    mov [rsp], rax
    mov qword [rsp + 8], 0
    mov qword [rsp + 16], ALTSTACK_SIZE
    mov rdi, rsp
    xor esi, esi
    mov eax, SYS_sigaltstack
    syscall
    lea rbx, [signals]
.next:
    movzx edi, byte [rbx]
    test edi, edi
    jz .done
    lea rsi, [crash_action]
    xor edx, edx
    mov r10d, 8
    mov eax, SYS_rt_sigaction
    syscall
    inc rbx
    jmp .next
.done:
    add rsp, 32
    pop rbx
    ret

; eprintf(fmt, nargs, args...) helper: rdi = fmt, rsi = args array, rdx = n
eprintf:
    mov rcx, rdx
    mov rdx, rsi
    mov rsi, rdi
    mov edi, STDERR
    jmp nk_vfprint

; -----------------------------------------------------------------------------
; crash_handler(sig, siginfo*, ucontext*)
; -----------------------------------------------------------------------------
crash_handler:
    mov r12d, edi                       ; signal
    mov r13, rsi                        ; siginfo
    mov r14, rdx                        ; ucontext
    and rsp, -16

    ; a full-screen program: give the user their terminal back first
    mov rax, [nk_exit_hook]
    test rax, rax
    jz .heading
    call rax
.heading:
    ; "*** crash: NAME [at address X]"
    lea rax, [n_sig]
    lea rcx, [n_segv]
    cmp r12d, SIGSEGV
    cmove rax, rcx
    lea rcx, [n_bus]
    cmp r12d, SIGBUS
    cmove rax, rcx
    lea rcx, [n_fpe]
    cmp r12d, SIGFPE
    cmove rax, rcx
    lea rcx, [n_ill]
    cmp r12d, SIGILL
    cmove rax, rcx
    lea rcx, [n_abrt]
    cmp r12d, SIGABRT
    cmove rax, rcx
    mov [argbuf], rax
    lea rdi, [f_head]
    lea rsi, [argbuf]
    mov edx, 1
    call eprintf
    cmp r12d, SIGSEGV
    je .addr
    cmp r12d, SIGBUS
    jne .nl
.addr:
    mov rax, [r13 + SI_ADDR]
    mov [argbuf], rax
    lea rdi, [f_addr]
    lea rsi, [argbuf]
    mov edx, 1
    call eprintf
.nl:
    lea rdi, [f_nl]
    lea rsi, [argbuf]
    xor edx, edx
    call eprintf

    ; ---- collect code addresses: the crash site, then the rbp chain
    mov rax, [r14 + UC_GREGS + REG_RIP*8]
    mov [frames], rax
    mov qword [nframes], 1
    mov rbx, [r14 + UC_GREGS + REG_RBP*8]
    mov r15, [r14 + UC_GREGS + REG_RSP*8]   ; frames must lie above this
    ; SIGABRT comes from a library routine without a frame (assert, heap
    ; checks): its return address is at [rsp]; use it if it points into code
    cmp r12d, SIGABRT
    jne .walk
    mov rax, [r15]
    lea rcx, [__executable_start]
    cmp rax, rcx
    jb .walk
    lea rcx, [etext]
    cmp rax, rcx
    jae .walk
    dec rax
    mov [frames + 8], rax
    mov qword [nframes], 2
.walk:
    cmp qword [nframes], MAX_FRAMES
    jae .walked
    test rbx, 7
    jnz .walked
    cmp rbx, r15
    jb .walked                          ; not on the stack above the crash
    lea rax, [r15 + 8 * 1024 * 1024]
    cmp rbx, rax
    ja .walked
    ; rbp may hold any value (a program can use it as a general register):
    ; read the frame only if its 16 bytes are mapped
    mov rdi, rbx
    call is_mapped
    jnz .walked
    lea rdi, [rbx + 15]
    call is_mapped
    jnz .walked
    mov rax, [rbx + 8]                  ; return address
    test rax, rax
    jz .walked
    dec rax                             ; inside the call instruction
    mov rcx, [nframes]
    mov [frames + rcx*8], rax
    inc qword [nframes]
    mov r15, rbx
    mov rbx, [rbx]                      ; caller's rbp
    jmp .walk
.walked:
    call run_addr2line                  ; fills a2l_out, or a2l_len = 0
    call print_frames

    ; ---- registers
    lea rdi, [argbuf]
%macro reg 2                            ; slot, REG_*
    mov rax, [r14 + UC_GREGS + %2*8]
    mov [argbuf + %1*8], rax
%endmacro
    reg 0, REG_RAX
    reg 1, REG_RBX
    reg 2, REG_RCX
    reg 3, REG_RDX
    reg 4, REG_RSI
    reg 5, REG_RDI
    reg 6, REG_RBP
    reg 7, REG_RSP
    reg 8, REG_R8
    reg 9, REG_R9
    reg 10, REG_R10
    reg 11, REG_R11
    reg 12, REG_R12
    reg 13, REG_R13
    reg 14, REG_R14
    reg 15, REG_R15
    reg 16, REG_RIP
    reg 17, REG_EFL
    lea rdi, [f_regs]
    lea rsi, [argbuf]
    mov edx, 18
    call eprintf

    ; ---- end the program with the same signal (handler is reset now)
    mov eax, SYS_getpid
    syscall
    mov rdi, rax
    mov esi, r12d
    mov eax, SYS_kill
    syscall
    lea edi, [r12 + 128]                ; (only if the signal is ignored)
    mov eax, SYS_exit_group
    syscall

; -----------------------------------------------------------------------------
; run_addr2line: addr2line -f -e /proc/self/exe ADDR... -> a2l_out
; -----------------------------------------------------------------------------
; is_mapped(rdi = address) -> ZF set if the page holding it is mapped
; (mincore fails with ENOMEM for an unmapped page); clobbers rax rcx rdx rsi rdi r11
is_mapped:
    and rdi, -4096
    mov esi, 1
    sub rsp, 8
    mov rdx, rsp
    mov eax, 27                         ; mincore
    syscall
    add rsp, 8
    test rax, rax
    ret

run_addr2line:
    mov qword [a2l_len], 0
    ; argv
    lea rax, [a2l_path]
    mov [a2l_argv], rax
    lea rax, [a2l_f]
    mov [a2l_argv + 8], rax
    lea rax, [a2l_e]
    mov [a2l_argv + 16], rax
    ; this program's own path: "/proc/self/exe" would mean addr2line itself
    ; once the child has exec'd, so resolve it here, in the crashed process
    lea rdi, [a2l_exe]
    lea rsi, [exe_path]
    mov edx, 4095
    mov eax, 89                         ; SYS_readlink
    syscall
    test rax, rax
    jle .fail
    mov byte [exe_path + rax], 0
    lea rax, [exe_path]
    mov [a2l_argv + 24], rax
    xor ebx, ebx
.hex:
    cmp rbx, [nframes]
    jae .argv_done
    imul rdi, rbx, 24
    lea rdi, [hexbuf + rdi]
    push rdi
    mov esi, 24
    lea rdx, [f_hex]
    lea rcx, [frames + rbx*8]
    mov r8d, 1
    call nk_vsprint
    pop rdi
    mov [a2l_argv + 32 + rbx*8], rdi
    inc rbx
    jmp .hex
.argv_done:
    mov qword [a2l_argv + 32 + rbx*8], 0
    ; pipe, fork
    lea rdi, [pipefd]
    mov eax, SYS_pipe
    syscall
    test rax, rax
    jnz .fail
    mov eax, SYS_fork
    syscall
    test rax, rax
    js .fail
    jnz .parent
    ; child: stdout -> pipe, stderr -> nothing useful (keep), exec
    mov edi, [pipefd]
    mov eax, SYS_close
    syscall
    mov edi, [pipefd + 4]
    mov esi, STDOUT
    mov eax, SYS_dup2
    syscall
    lea rdi, [a2l_path]
    lea rsi, [a2l_argv]
    xor edx, edx                        ; empty environment
    mov eax, SYS_execve
    syscall
    mov edi, 127                        ; addr2line not installed
    mov eax, SYS_exit_group
    syscall
.parent:
    mov rbx, rax                        ; child pid
    mov edi, [pipefd + 4]
    mov eax, SYS_close
    syscall
.read:
    mov edi, [pipefd]
    lea rsi, [a2l_out]
    add rsi, [a2l_len]
    mov edx, 16383
    sub rdx, [a2l_len]
    jle .eof
    xor eax, eax                        ; SYS_read
    syscall
    test rax, rax
    jle .eof
    add [a2l_len], rax
    jmp .read
.eof:
    mov rax, [a2l_len]
    mov byte [a2l_out + rax], 0
    mov edi, [pipefd]
    mov eax, SYS_close
    syscall
    sub rsp, 16
    mov rdi, rbx
    mov rsi, rsp
    xor edx, edx
    xor r10d, r10d
    mov eax, SYS_wait4
    syscall
    mov eax, [rsp]
    add rsp, 16
    test eax, 0xFF7F                    ; exited normally with status 0?
    jz .ret
.fail:
    mov qword [a2l_len], 0
.ret:
    ret

; next_line_in(rsi) -> rsi = line start, rdx = length, rsi advanced in rcx
;   (rcx = pointer after the newline); rdx = -1 at the end
take_line:
    mov rcx, rsi
.scan:
    mov al, [rcx]
    test al, al
    jz .end
    cmp al, 10
    je .nl
    inc rcx
    jmp .scan
.nl:
    mov rdx, rcx
    sub rdx, rsi
    inc rcx
    ret
.end:
    mov rdx, rcx
    sub rdx, rsi
    test rdx, rdx
    jnz .ret
    mov rdx, -1
.ret:
    ret

; -----------------------------------------------------------------------------
; print_frames: one entry per address. With addr2line output (two lines per
; address: "function" and "file:line") print file:line, function and, for
; the crash site, the source line itself; otherwise the bare addresses.
; -----------------------------------------------------------------------------
print_frames:
    push rbx
    push rbp
    xor ebx, ebx                        ; frame number
    lea rbp, [a2l_out]                  ; cursor in the addr2line output
.frame:
    cmp rbx, [nframes]
    jae .done
    ; the same address as the frame before (recursion): count, don't repeat
    test rbx, rbx
    jz .new
    mov rax, [frames + rbx*8]
    cmp rax, [frames + rbx*8 - 8]
    jne .new
    xor ecx, ecx
.same:
    inc rcx
    inc rbx
    cmp rbx, [nframes]
    jae .repeated
    mov rax, [frames + rbx*8]
    cmp rax, [frames + rbx*8 - 8]
    je .same
.repeated:
    mov [argbuf], rcx
    push rcx
    lea rdi, [f_repeat]
    lea rsi, [argbuf]
    mov edx, 1
    call eprintf
    pop rcx
    ; skip their two addr2line lines each
.skip_out:
    mov rsi, rbp
    push rcx
    call take_line
    mov rsi, rcx
    call take_line
    mov rbp, rcx
    pop rcx
    dec rcx
    jnz .skip_out
    jmp .frame
.new:
    cmp qword [a2l_len], 0
    je .raw
    mov rsi, rbp
    call take_line                      ; function
    cmp rdx, -1
    je .raw
    mov [argbuf + 16], rsi              ; (saved for " in %S")
    mov [argbuf + 24], rdx
    mov rsi, rcx
    call take_line                      ; file:line
    cmp rdx, -1
    je .raw
    mov rbp, rcx
    ; short file name: after the last '/'
    lea r8, [rsi + rdx]
    mov r9, r8
.base:
    cmp r9, rsi
    je .based
    cmp byte [r9 - 1], '/'
    je .based
    dec r9
    jmp .base
.based:
    mov [argbuf], r9
    mov rax, r8
    sub rax, r9
    mov [argbuf + 8], rax
    ; skip frames addr2line knows nothing about ("??:0" / "??:?")
    cmp byte [r9], '?'
    je .next
    push rsi                            ; full "file:line" for the source line
    push rdx
    lea rdi, [f_at]
    test rbx, rbx
    jz .at
    lea rdi, [f_from]
.at:
    lea rsi, [argbuf]
    mov edx, 2
    call eprintf
    mov rax, [argbuf + 16]
    mov [argbuf], rax
    mov rax, [argbuf + 24]
    mov [argbuf + 8], rax
    lea rdi, [f_in]
    lea rsi, [argbuf]
    mov edx, 2
    call eprintf
    pop rdx
    pop rsi
    test rbx, rbx
    jnz .next
    call print_source_line              ; for the crash site only
    jmp .next
.raw:
    mov rax, [frames + rbx*8]
    mov [argbuf], rax
    lea rdi, [f_raw]
    test rbx, rbx
    jz .r
    lea rdi, [f_rawfrom]
.r:
    lea rsi, [argbuf]
    mov edx, 1
    call eprintf
.next:
    inc rbx
    jmp .frame
.done:
    cmp qword [nframes], MAX_FRAMES
    jb .all
    lea rdi, [f_more]
    lea rsi, [argbuf]
    xor edx, edx
    call eprintf
.all:
    pop rbp
    pop rbx
    ret

; print_source_line(rsi = "path:line", rdx = its length): read the file and
; print that line ("      42 |     mov rax, [rbx]")
print_source_line:
    push rbx
    push r12
    push r13
    sub rsp, 4096 + 160
    ; split at the last ':'
    lea rcx, [rsi + rdx]
.colon:
    cmp rcx, rsi
    je .out
    dec rcx
    cmp byte [rcx], ':'
    jne .colon
    mov r8, rcx
    sub r8, rsi                         ; path length
    cmp r8, 4095
    ja .out
    ; copy the path NUL-terminated
    xor eax, eax
.cp:
    cmp rax, r8
    jae .cpd
    mov r9b, [rsi + rax]
    mov [rsp + rax], r9b
    inc rax
    jmp .cp
.cpd:
    mov byte [rsp + rax], 0
    ; line number
    xor r12d, r12d
    lea rcx, [rcx + 1]
.num:
    movzx eax, byte [rcx]
    sub eax, '0'
    cmp eax, 9
    ja .numd
    imul r12, r12, 10
    add r12, rax
    inc rcx
    jmp .num
.numd:
    test r12, r12
    jz .out
    ; open + fstat + mmap
    mov rdi, rsp
    xor esi, esi                        ; O_RDONLY
    mov eax, SYS_open
    syscall
    test rax, rax
    js .out
    mov rbx, rax
    lea rsi, [rsp + 4096 - 0]           ; (stat buffer after the path)
    sub rsp, 160
    mov rdi, rbx
    mov rsi, rsp
    mov eax, SYS_fstat
    syscall
    mov r13, [rsp + 48]                 ; st_size
    add rsp, 160
    test rax, rax
    jnz .close
    test r13, r13
    jz .close
    xor edi, edi
    mov rsi, r13
    mov edx, PROT_READ
    mov r10d, MAP_PRIVATE
    mov r8, rbx
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    test rax, rax
    js .close
    ; find line r12
    mov rsi, rax
    lea r9, [rax + r13]                 ; end
    mov rcx, 1
.line:
    cmp rcx, r12
    je .found
.skip:
    cmp rsi, r9
    jae .unmap
    inc rsi
    cmp byte [rsi - 1], 10
    jne .skip
    inc rcx
    jmp .line
.found:
    mov rdx, rsi
.eol:
    cmp rdx, r9
    jae .eold
    cmp byte [rdx], 10
    je .eold
    inc rdx
    jmp .eol
.eold:
    sub rdx, rsi
    mov [argbuf], r12
    mov [argbuf + 8], rsi
    mov [argbuf + 16], rdx
    push rax
    lea rdi, [f_src]
    lea rsi, [argbuf]
    mov edx, 3
    call eprintf
    pop rax
.unmap:
    mov rdi, rax
    mov rsi, r13
    mov eax, SYS_munmap
    syscall
.close:
    mov rdi, rbx
    mov eax, SYS_close
    syscall
.out:
    add rsp, 4096 + 160
    pop r13
    pop r12
    pop rbx
    ret
