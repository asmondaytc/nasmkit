; par.asm - run commands in parallel, a few at a time. No libc.
;   par [-j N] [-t SECONDS] [-s] < jobs.txt
;
;   Each line of stdin is one command (blank lines and lines starting with
;   # are skipped). At most N run at once (default: the number of CPUs).
;   A job's output is collected while it runs and printed in one piece when
;   it ends (stdout to stdout, stderr to stderr), so jobs never mix their
;   lines. Failed jobs are reported on stderr; the exit status is 0 if every
;   job succeeded, else 1.
;     -j N        run at most N jobs at once (1-64)
;     -t SECONDS  kill a job (SIGKILL) that runs longer than this
;     -s          run each line with /bin/sh -c (pipes, $VARS, globs);
;                 without it a line is split into words like the shell
;                 does (quotes and backslashes), but nothing else
; Shows: spawn_io, wait_any with a timeout, kill_pid, cmd_split (spawn.inc),
; and memfd_create: a file in memory to hold each job's output.

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "file.inc"
%include "heap.inc"
%include "spawn.inc"
%include "time.inc"

%define SYS_sched_getaffinity 204
%define SYS_memfd_create      319
%define MFD_CLOEXEC             1
%define MAXJOBS                64

struc Job
  .pid:      resq 1             ; 0 = free slot
  .out:      resq 1             ; memfd for its stdout
  .err:      resq 1             ; memfd for its stderr
  .line:     resq 1             ; the command (mem_alloc copy)
  .argv:     resq 1             ; cmd_split block, or 0 with -s
  .deadline: resq 1             ; ms on the monotonic clock, 0 = none
  .killed:   resq 1             ; 1 = we killed it (timeout)
  .shargv:   resq 4             ; "/bin/sh", "-c", line, 0  (with -s)
endstruc

section .bss
jobs:     resb Job_size * MAXJOBS
rd:       resb NkReader_size
cpuset:   resb 128
copybuf:  resb 65536
limit:    resq 1                ; -j
timeout:  resq 1                ; -t, in ms (0 = none)
shell:    resq 1                ; -s
running:  resq 1
failed:   resq 1
total:    resq 1
devnull:  resq 1
eof:      resq 1

section .text
global _start

; now() -> rax = monotonic milliseconds
proc now
    time_mono
    xor edx, edx
    mov ecx, 1000000
    div rcx
endproc

; cpus() -> rax = CPUs this process may run on (at least 1)
proc cpus
    sys SYS_sched_getaffinity, 0, 128, cpuset
    .if rax <= 0
        return 1
    .endif
    xor ecx, ecx                ; bytes filled in by the kernel
    xor edx, edx                ; bits set
    .while rcx u< rax
        movzx r8d, byte [cpuset + rcx]
        popcnt r8d, r8d
        add rdx, r8
        inc rcx
    .endw
    mov rax, rdx
    .if rax == 0
        mov eax, 1
    .endif
endproc

; free_slot() -> rax = a Job with pid 0 (there is one: running < limit)
proc free_slot
    lea rax, [jobs]
    .while qword [rax + Job.pid] != 0
        add rax, Job_size
    .endw
endproc

; start(line, len): copy the command and start it in a free slot
proc start, line, len
    uses rbx, r12
    invoke free_slot
    mov rbx, rax
    mov rax, [len]
    inc rax
    mem_alloc rax
    .if rax == 0
        fail "par: out of memory"
    .endif
    mov [rbx + Job.line], rax
    mov rcx, [len]
    mem_copy rax, qword [line], rcx
    mov rax, [rbx + Job.line]
    add rax, [len]
    mov byte [rax], 0                   ; NUL-terminated copy

    .if qword [shell]
        lea rax, [rbx + Job.shargv]
        mov qword [rax], sh_path
        mov qword [rax + 8], sh_c
        mov rcx, [rbx + Job.line]
        mov [rax + 16], rcx
        mov qword [rax + 24], 0
        mov qword [rbx + Job.argv], 0
        mov r12, rax
    .else
        cmd_split qword [rbx + Job.line]
        .if rax < 0
            invoke report, rbx, rax
            invoke release, rbx
            return
        .endif
        mov [rbx + Job.argv], rax
        mov r12, rax
    .endif

    sys SYS_memfd_create, out_name, MFD_CLOEXEC
    or_die "par: memfd_create"
    mov [rbx + Job.out], rax
    sys SYS_memfd_create, err_name, MFD_CLOEXEC
    or_die "par: memfd_create"
    mov [rbx + Job.err], rax

    ; stdin is /dev/null: the jobs must not eat our list of commands
    spawn_io r12, qword [devnull], qword [rbx + Job.out], qword [rbx + Job.err]
    .if rax < 0
        invoke report, rbx, rax         ; could not start it
        invoke release, rbx
        return
    .endif
    mov [rbx + Job.pid], rax
    mov qword [rbx + Job.killed], 0
    mov qword [rbx + Job.deadline], 0
    .if qword [timeout]
        invoke now
        add rax, [timeout]
        mov [rbx + Job.deadline], rax
    .endif
    inc qword [running]
endproc

; report(job, status): one line on stderr for a job that did not succeed
proc report, job, status
    uses rbx, r12
    mov rbx, [job]
    mov r12, [status]
    inc qword [failed]
    .if qword [rbx + Job.killed]
        eprint "par: [timed out] %s\n", qword [rbx + Job.line]
    .elseif r12 < 0
        eprint_lit "par: [cannot run: "
        mov rax, r12
        eprint_errno
        eprint "] %s\n", qword [rbx + Job.line]
    .elseif r12 >= 128
        sub r12, 128
        eprint "par: [signal %d] %s\n", r12, qword [rbx + Job.line]
    .else
        eprint "par: [exit %d] %s\n", r12, qword [rbx + Job.line]
    .endif
endproc

; dump(memfd, fd): copy the collected output from the start of memfd to fd
proc dump, src, dst
    uses rbx
    sys_lseek qword [src], 0, SEEK_SET
    .while 1
        sys_read qword [src], copybuf, 65536
        .break rax <= 0
        mov rbx, rax
        sys_write qword [dst], copybuf, rbx
    .endw
endproc

; release(job): close and free everything the slot holds
proc release, job
    uses rbx
    mov rbx, [job]
    .if qword [rbx + Job.out]
        sys_close qword [rbx + Job.out]
        sys_close qword [rbx + Job.err]
    .endif
    mem_free qword [rbx + Job.argv]
    mem_free qword [rbx + Job.line]
    mov rdi, rbx
    xor eax, eax
    mov ecx, Job_size
    rep stosb
endproc

; finished(pid, status): a job ended; show its output and forget it
proc finished, pid, status
    uses rbx
    lea rbx, [jobs]
    mov rax, [pid]
    .while qword [rbx + Job.pid] != rax
        add rbx, Job_size
        lea rcx, [jobs + Job_size * MAXJOBS]
        .if rbx u>= rcx
            return                      ; not one of ours
        .endif
    .endw
    invoke dump, qword [rbx + Job.out], STDOUT
    invoke dump, qword [rbx + Job.err], STDERR
    .if qword [status] != 0
        invoke report, rbx, qword [status]
    .endif
    invoke release, rbx
    dec qword [running]
endproc

; next_wait() -> rax = ms until the earliest deadline (0 if passed), or -1
proc next_wait
    uses rbx, r12
    mov r12, -1
    .if qword [timeout] == 0
        return -1
    .endif
    invoke now
    mov rbx, rax
    lea rcx, [jobs]
    lea rdx, [jobs + Job_size * MAXJOBS]
    .while rcx u< rdx
        .if qword [rcx + Job.pid] != 0
            mov rax, [rcx + Job.deadline]
            sub rax, rbx
            .if rax < 0
                xor eax, eax
            .endif
            .if r12 < 0 || rax < r12
                mov r12, rax
            .endif
        .endif
        add rcx, Job_size
    .endw
    mov rax, r12
endproc

; kill_overdue(): SIGKILL every job past its deadline (wait_any reaps them)
proc kill_overdue
    uses rbx, r12
    invoke now
    mov r12, rax
    lea rbx, [jobs]
    .repeat
        .if qword [rbx + Job.pid] != 0 && qword [rbx + Job.killed] == 0
            .if r12 >= qword [rbx + Job.deadline]
                kill_pid qword [rbx + Job.pid], SIGKILL
                mov qword [rbx + Job.killed], 1
            .endif
        .endif
        add rbx, Job_size
        lea rax, [jobs + Job_size * MAXJOBS]
    .until rbx u>= rax
endproc

; wanted(line, len) -> rax = 0 for a blank line or a # comment, else 1
; (read_line's lines are not NUL-terminated: stay within len)
proc wanted, line, len
    mov rsi, [line]
    mov rcx, [len]
    .while rcx != 0
        movzx eax, byte [rsi]
        .if al == '#'
            return 0
        .endif
        .if al != ' ' && al != 9 && al != 13
            return 1
        .endif
        inc rsi
        dec rcx
    .endw
    xor eax, eax
endproc

; options(): -j N, -t SECONDS, -s
proc options
    uses rbx, r12
    mov ebx, 1
    .while 1
        arg rbx
        .break rax == 0
        mov r12, rax
        str_eq r12, "-s"
        .if rax
            mov qword [shell], 1
            inc rbx
            .continue
        .endif
        str_eq r12, "-j"
        .if rax
            inc rbx
            arg rbx
            .if rax == 0
                fail "par: -j needs a number"
            .endif
            parse_udec rax
            .if rax == 0 || rax u> MAXJOBS
                fail "par: -j must be 1 to 64"
            .endif
            mov [limit], rax
            inc rbx
            .continue
        .endif
        str_eq r12, "-t"
        .if rax
            inc rbx
            arg rbx
            .if rax == 0
                fail "par: -t needs a number of seconds"
            .endif
            parse_udec rax
            .if rax == 0
                fail "par: -t must be at least 1"
            .endif
            imul rax, rax, 1000
            mov [timeout], rax
            inc rbx
            .continue
        .endif
        fail "usage: par [-j N] [-t SECONDS] [-s] < commands"
    .endw
endproc

_start:
    args_init
    invoke cpus
    .if rax u> MAXJOBS
        mov eax, MAXJOBS
    .endif
    mov [limit], rax
    invoke options
    sys_open "/dev/null", O_RDONLY | O_CLOEXEC
    or_die "par: /dev/null"
    mov [devnull], rax
    reader_init rd, STDIN

.loop:
    ; fill the free slots
    .while qword [eof] == 0
        mov rax, [running]
        .break rax >= qword [limit]
        read_line rd
        .if rax <= 0
            mov qword [eof], 1
            .break
        .endif
        mov rbx, rax
        mov r12, rdx
        invoke wanted, rbx, r12         ; skip blank lines and comments
        .continue rax == 0
        inc qword [total]
        invoke start, rbx, r12
    .endw
    cmp qword [running], 0
    je .done
    invoke next_wait
    wait_any rax
    .if rax == -ETIMEDOUT
        invoke kill_overdue
    .elseif rax == -ECHILD
        fail "par: lost track of the jobs"
    .else
        invoke finished, rdx, rax
    .endif
    jmp .loop

.done:
    .if qword [failed]
        eprint "par: %d of %d jobs failed\n", qword [failed], qword [total]
        quit 1
    .endif
    quit 0

section .rodata
sh_path:  db "/bin/sh", 0
sh_c:     db "-c", 0
out_name: db "par-out", 0
err_name: db "par-err", 0
