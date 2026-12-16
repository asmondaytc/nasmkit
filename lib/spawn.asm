; =============================================================================
;  lib/spawn.asm - run other programs, for spawn.inc                (nasmkit)
; =============================================================================
;  long nk_spawn_io(argv, in_fd, out_fd, err_fd)   pid or -errno
;  long nk_wait_pid(pid, ms)                 status, rdx = pid; -ETIMEDOUT
;  long nk_wait_any(ms)                      same for any child
;  long nk_kill_pid(pid, sig)                0 or -errno
;  long nk_run(argv)                         status
;  long nk_run_timeout(argv, ms)             status or -ETIMEDOUT (killed)
;  long nk_run_shell(cmd)                    /bin/sh -c cmd
;  long nk_run_cmd(str)                      split like the shell, then run
;  long nk_pipe_run(argv1, argv2)            status of 2, rdx = status of 1
;  long nk_run_capture(argv, buf, size, in, inlen)
;                                            status, rdx = stored, rcx = total
;  long nk_run_capture_alloc(argv, in, inlen)
;                                            status, rdx = block, rcx = length
;  char **nk_cmd_split(str)                  argv block or -errno, rdx = argc
;  void nk_spawn_env(envp)                   environment for later children
;
;  status: 0-255 exit status, 128+N killed by signal N, < 0 -errno.
;  System V ABI, only system calls (works with or without libc).
;
;  How a child is started (the same way as glibc's posix_spawn):
;   1. every signal is blocked in the parent;
;   2. clone(CLONE_VM | CLONE_VFORK): the child runs in OUR memory, on our
;      stack (below rsp), and we sleep until it calls execve or exits. No
;      copy of the address space is made, so it is as fast with a 1 GB heap
;      as with a 1 KB one;
;   3. the child resets every signal handler to the default (a handler of
;      ours must never run in it: it would change our memory), moves the
;      redirected descriptors into place, restores the signal mask, and
;      calls execve on each PATH candidate;
;   4. if no execve succeeds, the child stores -errno in a variable in our
;      stack frame (shared memory: no pipe needed) and exits with 127; we
;      read it when we wake up, reap the child and return the error.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "spawn.inc"

extern nk_envp, nk_read_file, nk_free_file, nk_strlen
extern nk_mem_alloc, nk_mem_realloc, nk_mem_free

%define PATHBUF        4096     ; PATH_MAX: the longest dir/name we try
%define DISCARD        4096     ; read size when output is thrown away

section .bss
user_env:   resq 1              ; set by nk_spawn_env
env_cache:  resq 1              ; built from /proc/self/environ once

section .rodata
align 8
full_mask:  dq -1               ; every signal
empty_env:  dq 0
proc_environ: db "/proc/self/environ", 0
default_path: db "/usr/local/bin:/bin:/usr/bin", 0
sh_path:    db "/bin/sh", 0
sh_c:       db "-c", 0

section .text
global nk_spawn_io, nk_wait_pid, nk_wait_any, nk_kill_pid
global nk_run, nk_run_timeout, nk_run_shell, nk_run_cmd, nk_pipe_run
global nk_run_capture, nk_run_capture_alloc, nk_cmd_split, nk_spawn_env

; -----------------------------------------------------------------------------
; nk_spawn_env(envp) - the environment every later child gets (0 = default)
; -----------------------------------------------------------------------------
nk_spawn_env:
    mov [user_env], rdi
    xor eax, eax
    ret

; -----------------------------------------------------------------------------
; get_envp -> rax: spawn_env's array, else args_init's nk_envp, else an array
; built once from /proc/self/environ (the environment we were started with),
; else an empty one.
; -----------------------------------------------------------------------------
get_envp:
    mov rax, [user_env]
    test rax, rax
    jnz .ret
    mov rax, [nk_envp]
    test rax, rax
    jnz .ret
    mov rax, [env_cache]
    test rax, rax
    jnz .ret
    push rbx
    push r12
    push r13
    lea rdi, [proc_environ]
    call nk_read_file               ; "A=1\0B=2\0" ; rdx = size
    test rax, rax
    js .empty
    mov rbx, rax
    mov r12, rdx
    xor ecx, ecx                    ; entries = number of NULs
    xor edx, edx
.count:
    cmp rdx, r12
    jae .counted
    cmp byte [rbx + rdx], 0
    jne .c1
    inc rcx
.c1:
    inc rdx
    jmp .count
.counted:
    lea rdi, [rcx*8 + 8]
    call nk_mem_alloc
    test rax, rax
    jz .free_file
    mov r13, rax
    mov rdi, rax                    ; next slot
    mov rsi, rbx                    ; start of the current entry
    xor edx, edx
.fill:
    cmp rdx, r12
    jae .filled
    cmp byte [rbx + rdx], 0
    jne .f1
    mov [rdi], rsi
    add rdi, 8
    lea rsi, [rbx + rdx + 1]
.f1:
    inc rdx
    jmp .fill
.filled:
    mov qword [rdi], 0
    mov rax, r13                    ; the text stays mapped for ever
    jmp .keep
.free_file:
    mov rdi, rbx
    call nk_free_file
.empty:
    lea rax, [empty_env]
.keep:
    mov [env_cache], rax
    pop r13
    pop r12
    pop rbx
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_spawn_io(argv, in_fd, out_fd, err_fd) -> rax = pid or -errno
;   fd -1: the child inherits ours. Others become its 0, 1, 2.
; -----------------------------------------------------------------------------
%define S_ERR   rbp - 48            ; -errno from the child (shared memory)
%define S_OLD   rbp - 56            ; our signal mask

nk_spawn_io:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov rbx, rdi                    ; argv
    movsxd r12, esi                 ; fds are ints
    movsxd r13, edx
    movsxd r14, ecx
    mov rax, -EINVAL
    test rbx, rbx
    jz .ret
    cmp qword [rbx], 0
    je .ret
    call get_envp
    mov r15, rax                    ; envp
    mov qword [S_ERR], 0

    mov edi, SIG_SETMASK            ; block everything while we share memory
    lea rsi, [full_mask]
    lea rdx, [S_OLD]
    mov r10d, 8
    mov eax, SYS_rt_sigprocmask
    syscall

    mov edi, CLONE_VM | CLONE_VFORK | SIGCHLD
    xor esi, esi                    ; same stack: we sleep until exec/exit
    xor edx, edx
    xor r10d, r10d
    xor r8d, r8d
    mov eax, SYS_clone
    syscall
    test rax, rax
    jz .child

    mov rbx, rax                    ; pid or -errno
    mov edi, SIG_SETMASK
    lea rsi, [S_OLD]
    xor edx, edx
    mov r10d, 8
    mov eax, SYS_rt_sigprocmask
    syscall
    mov rax, rbx
    test rax, rax
    js .ret
    cmp qword [S_ERR], 0
    je .ret                         ; running the new program
.reap:                              ; it could not: collect the dead child
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    xor r10d, r10d
    mov eax, SYS_wait4
    syscall
    cmp rax, -EINTR
    je .reap
    mov rax, [S_ERR]
.ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ---- the child: our memory, our stack below rsp; must never return -------
; Registers survive syscalls except rax, rcx, r11.
.child:
    sub rsp, 64                     ; [rsp] old action, [rsp+32] SIG_DFL
    xor eax, eax
    mov [rsp + 32], rax
    mov [rsp + 40], rax
    mov [rsp + 48], rax
    mov [rsp + 56], rax
    mov r9d, 1
.sig:                               ; handlers -> default, SIG_IGN stays
    cmp r9d, SIGKILL
    je .sig_next
    cmp r9d, SIGSTOP
    je .sig_next
    mov edi, r9d
    xor esi, esi
    mov rdx, rsp
    mov r10d, 8
    mov eax, SYS_rt_sigaction
    syscall
    test rax, rax
    jnz .sig_next
    cmp qword [rsp], SIG_IGN
    jbe .sig_next
    mov edi, r9d
    lea rsi, [rsp + 32]
    xor edx, edx
    mov r10d, 8
    mov eax, SYS_rt_sigaction
    syscall
.sig_next:
    inc r9d
    cmp r9d, 64
    jbe .sig

    ; descriptors: first lift a source sitting on 0-2 (not its own target)
    ; out of the way, so placing one cannot overwrite another
    mov rdi, r12
    xor esi, esi
    call child_lift
    mov r12, rax
    mov rdi, r13
    mov esi, 1
    call child_lift
    mov r13, rax
    mov rdi, r14
    mov esi, 2
    call child_lift
    mov r14, rax
    mov rdi, r12
    xor esi, esi
    call child_place
    mov rdi, r13
    mov esi, 1
    call child_place
    mov rdi, r14
    mov esi, 2
    call child_place

    mov edi, SIG_SETMASK            ; the mask we had (exec keeps the mask)
    lea rsi, [S_OLD]
    xor edx, edx
    mov r10d, 8
    mov eax, SYS_rt_sigprocmask
    syscall

    mov r12, [rbx]                  ; program name
    mov rsi, r12
.slash:
    mov al, [rsi]
    test al, al
    jz .search
    cmp al, '/'
    je .direct
    inc rsi
    jmp .slash
.direct:
    mov rdi, r12
    call child_exec
    jmp child_fail

.search:                            ; execvp: try each directory of PATH
    mov rax, -ENOENT
    cmp byte [r12], 0
    je child_fail
    mov rdi, r12
    call nk_strlen
    mov r13, rax                    ; name length
    lea r14, [default_path]
    mov rsi, r15
.env:
    mov rdx, [rsi]
    test rdx, rdx
    jz .have_path
    add rsi, 8
    cmp byte [rdx], 'P'
    jne .env
    cmp byte [rdx + 1], 'A'
    jne .env
    cmp byte [rdx + 2], 'T'
    jne .env
    cmp byte [rdx + 3], 'H'
    jne .env
    cmp byte [rdx + 4], '='
    jne .env
    lea r14, [rdx + 5]
.have_path:
    sub rsp, PATHBUF
    xor r8d, r8d                    ; 1 = some candidate gave EACCES
.dir:
    mov rsi, r14
.dir_end:
    mov al, [rsi]
    test al, al
    jz .dir_found
    cmp al, ':'
    je .dir_found
    inc rsi
    jmp .dir_end
.dir_found:
    mov r9, rsi                     ; end of this directory
    mov rcx, rsi
    sub rcx, r14                    ; its length
    lea rax, [rcx + r13 + 2]
    cmp rax, PATHBUF
    ja .next_dir                    ; too long: skip it, like glibc
    mov rdi, rsp
    jrcxz .copy_name                ; empty entry = current directory
    mov rsi, r14
    rep movsb
    mov byte [rdi], '/'
    inc rdi
.copy_name:
    mov rsi, r12
    lea rcx, [r13 + 1]
    rep movsb
    mov rdi, rsp
    call child_exec                 ; returns only on failure
    cmp rax, -EACCES
    jne .not_acces
    mov r8d, 1
    jmp .next_dir
.not_acces:
    cmp rax, -ENOENT
    je .next_dir
    cmp rax, -ENOTDIR
    je .next_dir
    cmp rax, -ESTALE
    je .next_dir
    cmp rax, -ENODEV
    je .next_dir
    cmp rax, -ETIMEDOUT
    jne child_fail                  ; a real error with this candidate
.next_dir:
    cmp byte [r9], 0
    je .not_found
    lea r14, [r9 + 1]
    jmp .dir
.not_found:
    mov rax, -ENOENT
    test r8d, r8d
    jz child_fail
    mov rax, -EACCES
    ; fall through
child_fail:                         ; rax = -errno; rbp = the parent's frame
    mov [S_ERR], rax
    mov edi, 127
    mov eax, SYS_exit_group
    syscall

; child_exec(path in rdi): execve(path, argv=rbx, envp=r15). A file the
; kernel cannot run (ENOEXEC: a script without "#!") is run by /bin/sh,
; like execvp does. Returns -errno.
child_exec:
    mov rsi, rbx
    mov rdx, r15
    mov eax, SYS_execve
    syscall
    cmp rax, -ENOEXEC
    jne .ret
    push rbp
    mov rbp, rsp
    mov r10, rdi                    ; the script
    xor ecx, ecx                    ; argc
.count:
    cmp qword [rbx + rcx*8], 0
    je .counted
    inc rcx
    jmp .count
.counted:
    lea rax, [rcx*8 + 16]           ; "/bin/sh", script, argv[1..], 0
    sub rsp, rax
    and rsp, -16
    lea rax, [sh_path]
    mov [rsp], rax
    mov [rsp + 8], r10
    mov edx, 1
.copy:
    mov rax, [rbx + rdx*8]
    mov [rsp + rdx*8 + 8], rax      ; argv[i] -> slot i+1 (0 copied too)
    test rax, rax
    jz .run_sh
    inc rdx
    jmp .copy
.run_sh:
    lea rdi, [sh_path]
    mov rsi, rsp
    mov rdx, r15
    mov eax, SYS_execve
    syscall
    mov rax, -ENOEXEC               ; report the original problem
    leave
.ret:
    ret

; child_lift(fd, target) -> rax = fd, or a copy at 3+ if fd is 0-2 but not
; target. The copy is close-on-exec; only the dup2 copy reaches the program.
child_lift:
    mov rax, rdi
    test rdi, rdi
    js .ret
    cmp rdi, rsi
    je .ret
    cmp rdi, 3
    jae .ret
    mov esi, F_DUPFD_CLOEXEC
    mov edx, 3
    mov eax, SYS_fcntl
    syscall
    test rax, rax
    js child_fail
.ret:
    ret

; child_place(fd, target): dup2(fd, target); fd -1: nothing; fd == target:
; clear its close-on-exec flag instead (dup2 onto itself would not)
child_place:
    test rdi, rdi
    js .ret
    cmp rdi, rsi
    je .same
    mov eax, SYS_dup2
    syscall
    test rax, rax
    js child_fail
.ret:
    ret
.same:
    mov esi, F_SETFD
    xor edx, edx
    mov eax, SYS_fcntl
    syscall
    test rax, rax
    js child_fail
    ret

; -----------------------------------------------------------------------------
; decode(wstatus in edi) -> rax = exit status, or 128 + signal
; -----------------------------------------------------------------------------
decode:
    mov eax, edi
    and eax, 0x7f
    jz .exited
    add eax, 128
    ret
.exited:
    mov eax, edi
    shr eax, 8
    and eax, 0xff
    ret

; now_ms -> rax = CLOCK_MONOTONIC in milliseconds
now_ms:
    sub rsp, 24
    mov edi, CLOCK_MONOTONIC
    mov rsi, rsp
    mov eax, SYS_clock_gettime
    syscall
    imul rcx, [rsp], 1000
    mov rax, [rsp + 8]
    xor edx, edx
    mov r8d, 1000000
    div r8
    add rax, rcx
    add rsp, 24
    ret

; close_fd(fd in rdi), ignores -1
close_fd:
    test rdi, rdi
    js .ret
    mov eax, SYS_close
    syscall
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_wait_pid(pid, ms) -> rax = status or -errno, rdx = pid
;   ms < 0: wait for ever. Otherwise -ETIMEDOUT after ms milliseconds (the
;   child keeps running). A pid is watched with a pidfd and poll (wakes up
;   at once when it ends); pid -1 (nk_wait_any), or a kernel before 5.3,
;   polls with WNOHANG, sleeping 1, 2, 4 ... 32 ms in between.
; -----------------------------------------------------------------------------
nk_wait_any:
    mov rsi, rdi
    mov rdi, -1
nk_wait_pid:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                     ; [rsp] int status, [rsp+8] pollfd,
    mov rbx, rdi                    ; [rsp+16] timespec
    mov r12, rsi
    test r12, r12
    js .block
    test rbx, rbx
    jle .slow
.check:                             ; ended already, or not our child?
    mov rdi, rbx
    mov rsi, rsp
    mov edx, WNOHANG
    xor r10d, r10d
    mov eax, SYS_wait4
    syscall
    cmp rax, -EINTR
    je .check
    test rax, rax
    js .ret                         ; -ECHILD
    jnz .got
    mov rdi, rbx
    xor esi, esi
    mov eax, SYS_pidfd_open
    syscall
    test rax, rax
    js .slow
    mov r13, rax
    call now_ms
    lea r14, [rax + r12]            ; deadline
.poll:
    call now_ms
    mov rdx, r14
    sub rdx, rax
    jns .left
    xor edx, edx
.left:
    mov eax, 0x7fffffff             ; poll takes an int
    cmp rdx, rax
    jbe .arm
    mov rdx, rax
.arm:
    mov [rsp + 8], r13d
    mov dword [rsp + 12], POLLIN
    lea rdi, [rsp + 8]
    mov esi, 1
    mov eax, SYS_poll
    syscall
    cmp rax, -EINTR
    je .poll
    mov r15, rax
    mov rdi, r13
    mov eax, SYS_close
    syscall
    test r15, r15
    jz .timeout
    jns .block                      ; it has ended: collect it
    mov rax, r15
    jmp .ret
.block:
    mov rdi, rbx
    mov rsi, rsp
    xor edx, edx
    xor r10d, r10d
    mov eax, SYS_wait4
    syscall
    cmp rax, -EINTR
    je .block
    test rax, rax
    js .ret
.got:
    mov r13, rax
    mov edi, [rsp]
    call decode
    mov rdx, r13
    jmp .ret
.timeout:
    mov rax, -ETIMEDOUT
    mov rdx, rbx
    jmp .ret
.slow:
    call now_ms
    lea r14, [rax + r12]
    mov r15d, 1                     ; next sleep, ms
.try:
    mov rdi, rbx
    mov rsi, rsp
    mov edx, WNOHANG
    xor r10d, r10d
    mov eax, SYS_wait4
    syscall
    cmp rax, -EINTR
    je .try
    test rax, rax
    js .ret
    jnz .got
    call now_ms
    cmp rax, r14
    jge .timeout
    mov rcx, r14
    sub rcx, rax
    cmp rcx, r15
    jbe .nap
    mov rcx, r15
.nap:
    mov rax, rcx
    xor edx, edx
    mov ecx, 1000
    div rcx
    mov [rsp + 16], rax
    imul rdx, rdx, 1000000
    mov [rsp + 24], rdx
    lea rdi, [rsp + 16]
    xor esi, esi
    mov eax, SYS_nanosleep
    syscall
    shl r15, 1
    cmp r15, 32
    jbe .try
    mov r15d, 32
    jmp .try
.ret:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_kill_pid(pid, sig) -> 0 or -errno
; -----------------------------------------------------------------------------
nk_kill_pid:
    mov eax, SYS_kill
    syscall
    ret

; -----------------------------------------------------------------------------
; nk_run(argv) -> status
; -----------------------------------------------------------------------------
nk_run:
    mov rsi, -1
    mov rdx, -1
    mov rcx, -1
    call nk_spawn_io
    test rax, rax
    js .ret
    mov rdi, rax
    mov rsi, -1
    jmp nk_wait_pid
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_run_timeout(argv, ms) -> status, or -ETIMEDOUT (killed with SIGKILL and
; reaped). rdx = pid.
; -----------------------------------------------------------------------------
nk_run_timeout:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov rsi, -1
    mov rdx, -1
    mov rcx, -1
    call nk_spawn_io
    test rax, rax
    js .ret
    mov rbx, rax
    mov rdi, rbx
    mov rsi, r12
    call nk_wait_pid
    cmp rax, -ETIMEDOUT
    jne .ret
    mov rdi, rbx
    mov esi, SIGKILL
    mov eax, SYS_kill
    syscall
    mov rdi, rbx
    mov rsi, -1
    call nk_wait_pid
    mov rax, -ETIMEDOUT
    mov rdx, rbx
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_run_shell(cmd) -> status of /bin/sh -c cmd
; -----------------------------------------------------------------------------
nk_run_shell:
    sub rsp, 40
    lea rax, [sh_path]
    mov [rsp], rax
    lea rax, [sh_c]
    mov [rsp + 8], rax
    mov [rsp + 16], rdi
    mov qword [rsp + 24], 0
    mov rdi, rsp
    call nk_run
    add rsp, 40
    ret

; -----------------------------------------------------------------------------
; nk_run_cmd(str) -> status: nk_cmd_split, nk_run, free
; -----------------------------------------------------------------------------
nk_run_cmd:
    push rbx
    push r12
    push r13
    xor r13d, r13d
    call nk_cmd_split
    test rax, rax
    js .ret
    mov rbx, rax
    mov r12, -ENOENT                ; nothing to run
    test rdx, rdx
    jz .free
    mov rdi, rbx
    call nk_run
    mov r12, rax
    mov r13, rdx
.free:
    mov rdi, rbx
    call nk_mem_free
    mov rax, r12
    mov rdx, r13
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_cmd_split(str) -> rax = argv block (mem_alloc) or -errno, rdx = argc
;   The rules of Python's shlex.split / a POSIX shell's quoting, nothing
;   else: blanks (space, tab, CR, LF) separate words; '...' is literal;
;   "..." is literal except \" and \\; outside quotes \x is x. Quoted parts
;   join the word they touch (a'b c'd = "ab cd"); '' is an empty word.
;   One block: the pointer array, then the words' text.
; -----------------------------------------------------------------------------
nk_cmd_split:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    call nk_strlen
    mov r12, rax                    ; length
    mov r13, r12
    shr r13, 1
    add r13, 2
    shl r13, 3                      ; room for len/2 + 1 words and the 0
    lea rdi, [r13 + r12 + 1]
    call nk_mem_alloc
    test rax, rax
    jz .nomem
    mov r14, rax                    ; array
    lea rdi, [rax + r13]            ; output text
    mov rsi, rbx                    ; input
    xor r15d, r15d                  ; argc
    xor r8d, r8d                    ; 1 = inside a word
    mov r9, rdi                     ; start of the current word
.plain:
    movzx eax, byte [rsi]
    inc rsi
    test al, al
    jz .end
    cmp al, ' '
    je .blank
    cmp al, 9
    je .blank
    cmp al, 10
    je .blank
    cmp al, 13
    je .blank
    mov r8d, 1
    cmp al, "'"
    je .single
    cmp al, '"'
    je .double
    cmp al, '\'
    je .escape
    stosb
    jmp .plain
.blank:
    test r8d, r8d
    jz .plain
    call .finish
    jmp .plain
.escape:
    movzx eax, byte [rsi]
    test al, al
    jz .bad                         ; backslash at the very end
    inc rsi
    stosb
    jmp .plain
.single:
    movzx eax, byte [rsi]
    inc rsi
    test al, al
    jz .bad
    cmp al, "'"
    je .plain
    stosb
    jmp .single
.double:
    movzx eax, byte [rsi]
    inc rsi
    test al, al
    jz .bad
    cmp al, '"'
    je .plain
    cmp al, '\'
    jne .dstore
    movzx ecx, byte [rsi]
    test cl, cl
    jz .bad
    cmp cl, '"'
    je .dquoted
    cmp cl, '\'
    jne .dstore                     ; \x stays \x inside "..."
.dquoted:
    mov eax, ecx
    inc rsi
.dstore:
    stosb
    jmp .double
.end:
    test r8d, r8d
    jz .done
    call .finish
.done:
    mov qword [r14 + r15*8], 0
    mov rax, r14
    mov rdx, r15
    jmp .ret
.finish:                            ; end the current word
    mov byte [rdi], 0
    inc rdi
    mov [r14 + r15*8], r9
    inc r15
    mov r9, rdi
    xor r8d, r8d
    ret
.bad:
    mov rdi, r14
    call nk_mem_free
    mov rax, -EINVAL
    jmp .ret
.nomem:
    mov rax, -ENOMEM
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_pipe_run(argv1, argv2) -> rax = status of argv2, rdx = status of argv1
;   argv1's stdout is connected to argv2's stdin, like "a | b".
; -----------------------------------------------------------------------------
nk_pipe_run:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12, rdi
    mov r13, rsi
    mov rdi, rsp
    mov esi, O_CLOEXEC
    mov eax, SYS_pipe2
    syscall
    test rax, rax
    js .ret
    movsxd r14, dword [rsp]         ; read end
    movsxd r15, dword [rsp + 4]     ; write end
    mov rdi, r12
    mov rsi, -1
    mov rdx, r15
    mov rcx, -1
    call nk_spawn_io
    mov rbx, rax                    ; pid of the writer
    test rax, rax
    js .close
    mov rdi, r13
    mov rsi, r14
    mov rdx, -1
    mov rcx, -1
    call nk_spawn_io
    mov r12, rax                    ; pid of the reader
.close:
    mov rdi, r14                    ; our copies must go, or the reader
    call close_fd                   ; never sees the end of its input
    mov rdi, r15
    call close_fd
    mov rax, rbx
    test rbx, rbx
    js .ret
    mov rdi, rbx
    mov rsi, -1
    call nk_wait_pid
    mov r13, rax                    ; status of the writer
    mov rax, r12
    test r12, r12
    js .ret_both
    mov rdi, r12
    mov rsi, -1
    call nk_wait_pid
.ret_both:
    mov rdx, r13
.ret:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_run_capture(argv, buf, size, input, inlen)
;   -> rax = status, rdx = bytes stored (<= size), rcx = bytes written in all
; nk_run_capture_alloc(argv, input, inlen)
;   -> rax = status, rdx = mem_alloc block (NUL-terminated) or 0, rcx = length
;
; Output and input are handled in one poll loop, so a program that writes a
; lot before reading all of its input cannot dead-lock with us. SIGPIPE is
; ignored while we write (a program that stops reading gives us EPIPE, not
; a dead parent), and restored afterwards.
; -----------------------------------------------------------------------------
%define C_ARGV    rbp - 48
%define C_BUF     rbp - 56
%define C_SIZE    rbp - 64          ; capacity of the block when growing
%define C_IN      rbp - 72
%define C_INLEN   rbp - 80
%define C_GROW    rbp - 88
%define C_STORED  rbp - 96
%define C_TOTAL   rbp - 104
%define C_DONE    rbp - 112         ; input bytes written
%define C_PID     rbp - 120
%define C_OUTP    rbp - 128         ; int[2] output pipe
%define C_INP     rbp - 136         ; int[2] input pipe
%define C_POLL    rbp - 152         ; 2 x pollfd
%define C_OLDACT  rbp - 184         ; SIGPIPE action to restore
%define C_NEWACT  rbp - 216
%define C_FLAGS   rbp - 224         ; bit 0: SIGPIPE changed, bit 1: no memory
%define C_STATUS  rbp - 232
%define C_DISCARD rbp - 232 - DISCARD
%define C_FRAME   (232 - 40 + DISCARD)

nk_run_capture_alloc:
    mov r8, rdx                     ; (argv, input, inlen) -> core args
    mov rcx, rsi
    xor esi, esi
    xor edx, edx
    mov r9d, 1
    jmp capture
nk_run_capture:
    xor r9d, r9d
capture:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, C_FRAME
    mov [C_ARGV], rdi
    mov [C_BUF], rsi
    mov [C_SIZE], rdx
    mov [C_IN], rcx
    mov [C_INLEN], r8
    mov [C_GROW], r9
    xor eax, eax
    mov [C_STORED], rax
    mov [C_TOTAL], rax
    mov [C_DONE], rax
    mov [C_FLAGS], rax
    mov rbx, -1                     ; our end of the output pipe
    mov r12, -1                     ; our end of the input pipe
    test r9, r9
    jz .pipes
    mov edi, 4096
    call nk_mem_alloc
    mov qword [C_STATUS], -ENOMEM
    test rax, rax
    jz .finish
    mov [C_BUF], rax
    mov qword [C_SIZE], 4096

.pipes:
    lea rdi, [C_OUTP]
    mov esi, O_CLOEXEC
    mov eax, SYS_pipe2
    syscall
    mov [C_STATUS], rax
    test rax, rax
    js .finish
    mov r14, -1                     ; child's stdin: inherit
    cmp qword [C_IN], 0
    je .start
    lea rdi, [C_INP]
    mov esi, O_CLOEXEC
    mov eax, SYS_pipe2
    syscall
    mov [C_STATUS], rax
    test rax, rax
    js .close_out_pipe
    movsxd r14, dword [C_INP]
    movsxd r12, dword [C_INP + 4]
.start:
    movsxd rbx, dword [C_OUTP]
    movsxd r15, dword [C_OUTP + 4]
    mov rdi, [C_ARGV]
    mov rsi, r14
    mov rdx, r15
    mov rcx, -1
    call nk_spawn_io
    mov [C_PID], rax
    mov [C_STATUS], rax
    mov rdi, r15                    ; the child's ends: only the child keeps
    call close_fd                   ; them, so we see EOF when it is done
    mov rdi, r14
    call close_fd
    cmp qword [C_PID], 0
    jl .close_ours

    test r12, r12
    js .loop
    cmp qword [C_INLEN], 0
    jne .feed
    mov rdi, r12                    ; empty input: EOF straight away
    call close_fd
    mov r12, -1
    jmp .loop
.feed:
    mov rdi, r12
    mov esi, F_SETFL
    mov edx, O_NONBLOCK
    mov eax, SYS_fcntl
    syscall
    xor eax, eax
    mov qword [C_NEWACT], SIG_IGN
    mov [C_NEWACT + 8], rax
    mov [C_NEWACT + 16], rax
    mov [C_NEWACT + 24], rax
    mov edi, SIGPIPE
    lea rsi, [C_NEWACT]
    lea rdx, [C_OLDACT]
    mov r10d, 8
    mov eax, SYS_rt_sigaction
    syscall
    test rax, rax
    jnz .loop
    or qword [C_FLAGS], 1

.loop:
    mov rax, rbx
    and rax, r12
    js .reap                        ; both closed (-1 & -1 < 0 needs both)
    mov [C_POLL], ebx
    mov dword [C_POLL + 4], POLLIN
    mov [C_POLL + 8], r12d
    mov dword [C_POLL + 12], POLLOUT
    lea rdi, [C_POLL]
    mov esi, 2
    mov rdx, -1
    mov eax, SYS_poll
    syscall
    cmp rax, -EINTR
    je .loop
    test rax, rax
    js .close_ours
    cmp word [C_POLL + 6], 0
    je .write
    call .read_some
.write:
    cmp word [C_POLL + 14], 0
    je .loop
    call .write_some
    jmp .loop

.read_some:
    cmp qword [C_GROW], 0
    jne .grow
    mov rdx, [C_SIZE]
    sub rdx, [C_STORED]
    jbe .discard
    mov rsi, [C_BUF]
    add rsi, [C_STORED]
    jmp .read
.grow:
    test qword [C_FLAGS], 2
    jnz .discard
    mov rdx, [C_SIZE]
    sub rdx, [C_STORED]
    dec rdx                         ; keep a byte for the NUL
    cmp rdx, 1024
    jae .grown
    mov rdi, [C_BUF]
    mov rsi, [C_SIZE]
    shl rsi, 1
    call nk_mem_realloc
    test rax, rax
    jz .out_of_memory
    mov [C_BUF], rax
    shl qword [C_SIZE], 1
    jmp .grow
.out_of_memory:
    or qword [C_FLAGS], 2
    jmp .discard
.grown:
    mov rsi, [C_BUF]
    add rsi, [C_STORED]
    jmp .read
.discard:
    lea rsi, [C_DISCARD]
    mov edx, DISCARD
.read:
    mov r13, rsi
    mov rdi, rbx
    mov eax, SYS_read
    syscall
    cmp rax, -EINTR
    je .rd_ret
    cmp rax, -EAGAIN
    je .rd_ret
    test rax, rax
    jle .rd_eof                     ; end of output (or an error)
    add [C_TOTAL], rax
    lea rcx, [C_DISCARD]
    cmp r13, rcx
    je .rd_ret
    add [C_STORED], rax
.rd_ret:
    ret
.rd_eof:
    mov rdi, rbx
    call close_fd
    mov rbx, -1
    ret

.write_some:
    mov rsi, [C_IN]
    add rsi, [C_DONE]
    mov rdx, [C_INLEN]
    sub rdx, [C_DONE]
    mov rdi, r12
    mov eax, SYS_write
    syscall
    cmp rax, -EINTR
    je .wr_ret
    cmp rax, -EAGAIN
    je .wr_ret
    test rax, rax
    jle .wr_close                   ; EPIPE: it stopped reading; fine
    add [C_DONE], rax
    mov rax, [C_DONE]
    cmp rax, [C_INLEN]
    jb .wr_ret
.wr_close:
    mov rdi, r12
    call close_fd
    mov r12, -1
.wr_ret:
    ret

.close_ours:                        ; error path: drop our pipe ends
    mov rdi, rbx
    call close_fd
    mov rbx, -1
    mov rdi, r12
    call close_fd
    mov r12, -1
.reap:
    mov rdi, [C_PID]
    test rdi, rdi
    jle .restore
    mov rsi, -1
    call nk_wait_pid
    mov [C_STATUS], rax
.restore:
    test qword [C_FLAGS], 1
    jz .finish
    mov edi, SIGPIPE
    lea rsi, [C_OLDACT]
    xor edx, edx
    mov r10d, 8
    mov eax, SYS_rt_sigaction
    syscall
    jmp .finish

.close_out_pipe:
    movsxd rdi, dword [C_OUTP]
    call close_fd
    movsxd rdi, dword [C_OUTP + 4]
    call close_fd
.finish:
    mov rax, [C_STATUS]
    cmp qword [C_GROW], 0
    jne .finish_grow
    mov rdx, [C_STORED]
    mov rcx, [C_TOTAL]
    jmp .ret
.finish_grow:
    test qword [C_FLAGS], 2
    jz .grow_ok
    test rax, rax
    js .grow_fail
    mov rax, -ENOMEM
    mov [C_STATUS], rax
.grow_ok:
    test rax, rax
    js .grow_fail
    mov rdx, [C_BUF]
    mov rcx, [C_STORED]
    mov byte [rdx + rcx], 0
    jmp .ret
.grow_fail:
    mov rdi, [C_BUF]                ; 0 is fine for nk_mem_free
    call nk_mem_free
    mov rax, [C_STATUS]
    xor edx, edx
    xor ecx, ecx
.ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
