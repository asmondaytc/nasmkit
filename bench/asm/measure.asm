; measure.asm - start a program and report what the kernel counted for it
;
;   measure STATS OUT PROGRAM [ARGS...]
;
; Runs PROGRAM with stdin from /dev/null and stdout into the file OUT, waits
; for it with wait4, and writes one line into the file STATS:
;   wall_ns user_us sys_us maxrss_kib minor_faults context_switches exit
; Written in assembly so that the measured program starts from a tiny
; process: Linux counts a child's peak memory from the process it started
; from, so a big launcher (Python) would show up in every result.
%include "fmt.inc"
%include "args.inc"
%include "spawn.inc"
%include "time.inc"
%include "file.inc"

section .bss
ru:     resb 144                        ; struct rusage
status: resq 1
line:   resb 256

section .text
global _start
_start:
    args_init
    .if qword [nk_argc] < 4
        fail "usage: measure STATS OUT PROGRAM [ARGS...]"
    .endif
    sys_open "/dev/null", O_RDONLY, 0
    mov r12, rax
    arg 2
    sys_open rax, O_WRONLY | O_CREAT | O_TRUNC, 0644o
    or_die "measure: OUT"
    mov r13, rax
    mov rbx, [nk_argv]
    add rbx, 3 * 8                      ; argv of the program (NULL-terminated)
    time_mono
    mov r14, rax
    spawn_io rbx, r12, r13
    .if rax < 0
        die "measure: cannot start the program"
    .endif
    mov r15, rax
    .repeat
        sys_wait4 r15, status, 0, ru
    .until rax != -EINTR
    time_mono
    sub rax, r14
    mov r14, rax                        ; wall time in ns
    ; exit status: 0..255, or 128 + signal
    mov eax, dword [status]             ; (the status is a 4-byte int)
    mov ecx, eax
    and ecx, 0x7f
    .if rcx == 0
        shr eax, 8
        and eax, 0xff
    .else
        lea eax, [rcx + 128]
    .endif
    mov r15, rax
    ; times in microseconds
    mov rax, [ru]
    imul rax, rax, 1000000
    add rax, [ru + 8]
    mov rbx, rax
    mov rax, [ru + 16]
    imul rax, rax, 1000000
    add rax, [ru + 24]
    mov r12, rax
    mov rax, [ru + 128]
    add rax, [ru + 136]
    sprint line, 256, "%d %d %d %d %d %d %d\n", r14, rbx, r12, qword [ru + 32], qword [ru + 64], rax, r15
    mov rbx, rax
    arg 1
    write_file rax, line, rbx
    or_die "measure: STATS"
    sys_exit 0
