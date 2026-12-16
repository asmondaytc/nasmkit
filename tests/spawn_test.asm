; spawn_test.asm - checks for spawn.inc (run by tests/checks/spawn.sh)
;   spawn_test            the main list; output compared with spawn_test.expected
;   spawn_test split      stdin: NUL-separated command lines; prints each
;                         cmd_split result: words separated by \1, then \2
;                         (or "ERR n\2")
;   spawn_test lift       with fds 0 and 1 closed: run_capture still works
;   spawn_test lift0      with fd 0 closed
;   spawn_test noenv      the environment from /proc/self/environ
;   spawn_test abi        every routine keeps rbx, rbp, r12-r15, rsp, DF
; Expects (set by spawn.sh): cwd = a directory holding nkspawn-cwd, PATH =
; noexec:bin:/usr/bin:/bin with the helper scripts, NKSPAWN_X=hello.
%include "spawn.inc"
%include "fmt.inc"
%include "args.inc"
%include "time.inc"
%include "heap.inc"
%include "file.inc"

%define BIG 1048576

def_argv a_true,   "true"
def_argv a_false,  "false"
def_argv a_exit42, "sh", "-c", "exit 42"
def_argv a_exit255, "sh", "-c", "exit 255"
def_argv a_term,   "sh", "-c", "kill -TERM $$"
def_argv a_kill,   "sh", "-c", "kill -KILL $$"
def_argv a_segv,   "sh", "-c", "kill -SEGV $$"
def_argv a_none,   "nkspawn-no-such-command"
def_argv a_nopath, "/no/such/program"
def_argv a_passwd, "/etc/passwd"
def_argv a_dir,    "/tmp"
def_argv a_empty,  ""
def_argv a_hello,  "nkspawn-hello", "one", "two words"
def_argv a_noexec, "nkspawn-noexec"
def_argv a_both,   "nkspawn-both"
def_argv a_nosheb, "nkspawn-noshebang", "x"
def_argv a_cwd,    "nkspawn-cwd"
def_argv a_printenv, "printenv", "NKSPAWN_X"
def_argv a_abc,    "printf", "abcdefgh"
def_argv a_zero,   "head", "-c", "1048576", "/dev/zero"
def_argv a_yes,    "sh", "-c", "yes 0123456789abcde | head -c 1048576"
def_argv a_cat,    "cat"
def_argv a_wc,     "wc", "-c"
def_argv a_sigblk, "grep", "SigBlk", "/proc/self/status"
def_argv a_psigblk, "sh", "-c", "grep SigBlk /proc/$PPID/status"
def_argv a_psigign, "sh", "-c", "grep SigIgn /proc/$PPID/status"
def_argv a_sleep5, "sleep", "5"
def_argv a_sleep03, "sleep", "0.3"
def_argv a_exit7,  "sh", "-c", "exit 7"
def_argv a_ex1,    "sh", "-c", "exit 1"
def_argv a_ex2,    "sh", "-c", "exit 2"
def_argv a_ex3,    "sh", "-c", "exit 3"
def_argv a_rd4,    "sh", "-c", "cat >/dev/null; exit 4"
def_argv a_bac,    "printf", "b\na\nc\n"
def_argv a_sort,   "sort"
def_argv a_yes1,   "yes"
def_argv a_head1,  "head", "-n", "1"
def_argv a_fds,    "ls", "/proc/self/fd"
def_argv a_pfds,   "sh", "-c", "ls /proc/$PPID/fd | tr '\n' ' '"
def_argv a_join,   "tr", "\n", " "

section .data
env_custom: dq e1, e2, 0
env_nopath: dq e3, 0
env_cwd:    dq e4, 0
e1: db "NKSPAWN_X=custom", 0
e2: db "PATH=/usr/bin:/bin", 0
e3: db "NKSPAWN_X=nopath", 0
e4: db "PATH=/nonexistent::/also/not", 0

section .bss
buf:    resb 256
buf2:   resb 256
big:    resb BIG
pids:   resq 3
saved_rsp: resq 1
abi_rax:   resq 1
abi_bad:   resq 1
abi_n:     resq 1

section .text
global _start
_start:
    args_init
    mov ebx, 3                          ; close inherited fds: leaks we see
.close:                                 ; are then our own
    sys_close rbx
    inc ebx
    cmp ebx, 1024
    jb .close
    arg 1
    test rax, rax
    jz main_list
    mov rbx, rax
    str_eq rbx, "split"
    test rax, rax
    jnz split_mode
    str_eq rbx, "lift"
    test rax, rax
    jnz lift_mode
    str_eq rbx, "lift0"
    test rax, rax
    jnz lift0_mode
    str_eq rbx, "noenv"
    test rax, rax
    jnz noenv_mode
    str_eq rbx, "abi"
    test rax, rax
    jnz abi_mode
    fail "unknown mode"

%macro st 2                             ; st "label", argv: run and print
    run %2
    print "%s: %d\n", %1, rax
%endmacro
%macro cap 2                            ; cap "label", argv: capture, print
    run_capture %2, buf, 255
    print "%s: %d [%S]\n", %1, rax, buf, rdx
%endmacro

main_list:
    ; ---- exit statuses and signals
    st "true", a_true
    st "false", a_false
    st "exit 42", a_exit42
    st "exit 255", a_exit255
    st "SIGTERM", a_term
    st "SIGKILL", a_kill
    st "SIGSEGV", a_segv
    ; ---- could not start
    st "not in PATH", a_none
    st "no such path", a_nopath
    st "not executable", a_passwd
    st "a directory", a_dir
    st "empty name", a_empty
    run 0
    print "null argv: %d\n", rax
    wait_any 0
    print "no zombies: %d\n", rax
    ; ---- PATH search
    cap "PATH", a_hello
    st "only non-executable", a_noexec
    cap "skips non-executable", a_both
    cap "no #! line", a_nosheb
    cap "env", a_printenv
    spawn_env env_custom
    cap "spawn_env", a_printenv
    spawn_env env_nopath
    cap "default PATH", a_printenv
    spawn_env env_cwd
    cap "empty PATH entry", a_cwd
    spawn_env 0
    cap "env again", a_printenv
    ; ---- capture sizes
    run_capture a_abc, buf, 8
    print "exact: %d %d %d [%S]\n", rax, rdx, rcx, buf, rdx
    run_capture a_abc, buf, 5
    print "short: %d %d %d [%S]\n", rax, rdx, rcx, buf, rdx
    run_capture a_abc, buf, 0
    print "none: %d %d %d\n", rax, rdx, rcx
    mov byte [buf + 16], '#'
    run_capture a_zero, buf, 16
    movzx r8d, byte [buf + 16]
    print "1 MiB into 16: %d %d %d guard %c\n", rax, rdx, rcx, r8
    run_capture_alloc a_yes
    mov r12, rax
    mov rbx, rdx
    mov r13, rcx
    xor r14d, r14d                      ; newlines
    xor ecx, ecx
.nl:
    cmp rcx, r13
    jae .nl_done
    cmp byte [rbx + rcx], 10
    jne .nl_next
    inc r14
.nl_next:
    inc rcx
    jmp .nl
.nl_done:
    movzx r15d, byte [rbx + r13]
    print "alloc 1 MiB: %d %d lines %d nul %d\n", r12, r13, r14, r15
    mem_free rbx
    run_capture_alloc a_none
    print "alloc failed: %d %d %d\n", rax, rdx, rcx
    ; ---- stdin
    run_capture a_wc, buf, 255, "abc", 3
    print "wc: %d [%S]\n", rax, buf, rdx
    run_capture a_cat, buf, 255, buf2, 0
    print "empty input: %d %d\n", rax, rdx
    xor ecx, ecx                        ; 1 MiB of a pattern
.fill:
    mov eax, ecx
    imul eax, eax, 7
    shr eax, 3
    mov [big + rcx], al
    inc ecx
    cmp ecx, BIG
    jb .fill
    run_capture a_psigign, buf2, 255
    mov r15, rdx
    run_capture_alloc a_cat, big, BIG
    mov r12, rax
    mov rbx, rdx
    mov r13, rcx
    mem_eq rbx, big, BIG
    print "cat 1 MiB both ways: %d %d same %d\n", r12, r13, rax
    mem_free rbx
    run_capture a_true, buf, 255, big, BIG
    print "input not read: %d %d\n", rax, rdx
    run_capture a_psigign, buf, 255
    mov rbx, rdx
    xor eax, eax
    cmp rbx, r15
    jne .sigign
    mem_eq buf, buf2, rbx
.sigign:
    print "SIGPIPE action restored: %d\n", rax
    run_capture a_sigblk, buf, 255
    mov rbx, rdx
    run_capture a_psigblk, buf2, 255
    xor eax, eax
    cmp rbx, rdx
    jne .sigblk
    mem_eq buf, buf2, rbx
.sigblk:
    print "child has our signal mask: %d\n", rax
    ; ---- timeouts, background
    time_mono
    mov rbx, rax
    run_timeout a_sleep5, 200
    mov r12, rax
    time_mono
    sub rax, rbx
    xor edx, edx
    cmp rax, 2000000000
    setb dl
    cmp rax, 150000000
    jae .slow_enough
    xor edx, edx
.slow_enough:
    print "run_timeout: %d in time %d\n", r12, rdx
    run_timeout a_exit7, 5000
    print "run_timeout finished: %d\n", rax
    spawn a_sleep5
    mov rbx, rax
    xor ecx, ecx
    test rax, rax
    setg cl
    print "spawn: pid > 0 %d\n", rcx
    wait_pid rbx, 0
    print "wait_pid 0 ms: %d\n", rax
    wait_pid rbx, 100
    xor ecx, ecx
    cmp rdx, rbx
    sete cl
    print "wait_pid 100 ms: %d pid %d\n", rax, rcx
    kill_pid rbx, SIGTERM
    print "kill_pid: %d\n", rax
    wait_pid rbx
    print "wait_pid: %d\n", rax
    wait_pid rbx
    print "wait_pid again: %d\n", rax
    wait_pid rbx, 5000
    print "wait_pid again, with a limit: %d\n", rax
    wait_pid 1, 5000
    print "wait_pid on init: %d\n", rax
    spawn a_ex1
    mov [pids], rax
    spawn a_ex2
    mov [pids + 8], rax
    spawn a_ex3
    mov [pids + 16], rax
    xor r12d, r12d                      ; sum of statuses
    xor r13d, r13d                      ; pids recognised
    mov ebx, 3
.any:
    wait_any
    add r12, rax
    cmp rdx, [pids]
    je .known
    cmp rdx, [pids + 8]
    je .known
    cmp rdx, [pids + 16]
    jne .any_next
.known:
    inc r13
.any_next:
    dec ebx
    jnz .any
    wait_any
    print "wait_any: sum %d pids %d then %d\n", r12, r13, rax
    spawn a_sleep03
    mov rbx, rax
    wait_any 50
    print "wait_any 50 ms: %d\n", rax
    wait_any 5000
    xor ecx, ecx
    cmp rdx, rbx
    sete cl
    print "wait_any 5 s: %d pid %d\n", rax, rcx
    ; ---- pipelines
    pipe_run a_bac, a_sort
    print "sort: %d %d\n", rax, rdx
    pipe_run a_ex3, a_rd4
    print "statuses: %d %d\n", rax, rdx
    pipe_run a_yes1, a_head1
    print "yes | head: %d %d\n", rax, rdx
    pipe_run a_none, a_cat
    print "missing writer: %d\n", rax
    pipe_run a_true, a_none
    print "missing reader: %d\n", rax
    wait_any 0
    print "no zombies: %d\n", rax
    ; ---- no descriptor leaks
    run_capture a_fds, buf, 255
    print "child fds: [%S]\n", buf, rdx
    run_capture a_fds, buf, 255, "x", 1
    print "child fds with input: [%S]\n", buf, rdx
    pipe_run a_fds, a_join
    print_nl
    print_lit "our fds: "               ; (during run_capture we would
    run a_pfds                          ; see our end of its pipe)
    print_nl
    ; ---- run_cmd, run_shell
    run_cmd `printf "%s|" 'a b' c\\ d "e\\"f" ''`
    print " %d\n", rax
    run_cmd "printf 'it''s'"
    print " %d\n", rax
    run_cmd "sh -c 'exit 9'"
    print "run_cmd status: %d\n", rax
    run_cmd "echo 'unbalanced"
    print "unbalanced: %d\n", rax
    run_cmd "   "
    print "blank: %d\n", rax
    run_cmd "nkspawn-no-such-command a b"
    print "not found: %d\n", rax
    run_shell "echo hi | tr a-z A-Z"
    run_shell "exit 5"
    print "run_shell: %d\n", rax
    wait_any 0
    print "no zombies: %d\n", rax
    sys_exit 0

; ---- cmd_split against Python's shlex
split_mode:
    read_file "/dev/stdin"
    or_die "stdin"
    mov rbx, rax                        ; record
    lea r15, [rax + rdx]                ; end
.rec:
    cmp rbx, r15
    jae .done
    cmd_split rbx
    test rax, rax
    jns .words
    neg rax
    print `ERR %d\x02`, rax
    jmp .next
.words:
    mov r12, rax
    mov r13, rax
.w:
    mov r14, [r13]
    test r14, r14
    jz .wdone
    print `%s\x01`, r14
    add r13, 8
    jmp .w
.wdone:
    print_lit 2
    mem_free r12
.next:
    strlen rbx
    lea rbx, [rbx + rax + 1]
    jmp .rec
.done:
    sys_exit 0

lift_mode:
    sys_close STDOUT
lift0_mode:
    sys_close STDIN
    run_capture a_cat, buf, 255, "lift ok", 7
    eprint "%d [%S]\n", rax, buf, rdx
    run_capture a_fds, buf, 255, "x", 1
    eprint "%d [%S]\n", rax, buf, rdx
    sys_exit 0

noenv_mode:
    mov qword [nk_envp], 0              ; as if args_init had not run
    cap "from /proc/self/environ", a_printenv
    cap "again (cached)", a_printenv
    sys_exit 0

; ---- System V promises, checked with sentinel values around every call
%macro abi 1-6
  inc qword [abi_n]
  mov rbx, 0x1111111111111111
  mov rbp, 0x2222222222222222
  mov r12, 0x3333333333333333
  mov r13, 0x4444444444444444
  mov r14, 0x5555555555555555
  mov r15, 0x6666666666666666
  mov [saved_rsp], rsp
  %if %0 > 1
    __nk_load_c %{2:-1}
  %endif
  call %1
  mov [abi_rax], rax
  pushfq
  pop rax
  shr eax, 10                           ; DF
  and eax, 1
  cmp rsp, [saved_rsp]
  setne cl
  or al, cl
  mov rcx, 0x1111111111111111
  cmp rbx, rcx
  setne cl
  or al, cl
  mov rcx, 0x2222222222222222
  cmp rbp, rcx
  setne cl
  or al, cl
  mov rcx, 0x3333333333333333
  cmp r12, rcx
  setne cl
  or al, cl
  mov rcx, 0x4444444444444444
  cmp r13, rcx
  setne cl
  or al, cl
  mov rcx, 0x5555555555555555
  cmp r14, rcx
  setne cl
  or al, cl
  mov rcx, 0x6666666666666666
  cmp r15, rcx
  setne cl
  or al, cl
  jz %%ok
  mov rsp, [saved_rsp]
  cld
  inc qword [abi_bad]
  eprint "ABI FAIL %s\n", %%name
  [section .rodata]
  %%name: db %str(%1), 0
  __SECT__
%%ok:
  mov rax, [abi_rax]
%endmacro

abi_mode:
    abi nk_run, a_true
    abi nk_run, a_none
    abi nk_run, a_hello                 ; PATH search, not found or found
    abi nk_run_cmd, "true x"
    abi nk_run_cmd, "'"
    abi nk_run_shell, "true"
    abi nk_run_timeout, a_sleep5, 50
    abi nk_run_timeout, a_true, 5000
    abi nk_pipe_run, a_true, a_cat
    abi nk_pipe_run, a_none, a_cat
    abi nk_run_capture, a_abc, buf, 4, 0, 0
    abi nk_run_capture, a_cat, buf, 255, big, 100000
    abi nk_run_capture_alloc, a_abc, 0, 0
    mem_free rax
    abi nk_spawn_io, a_sleep5, -1, -1, -1
    mov [pids], rax
    abi nk_wait_pid, qword [pids], 10
    abi nk_kill_pid, qword [pids], SIGKILL
    abi nk_wait_pid, qword [pids], -1
    abi nk_spawn_io, a_true, -1, -1, -1
    abi nk_wait_any, 5000
    abi nk_wait_any, -1
    abi nk_cmd_split, "a 'b c' d"
    mem_free rax
    abi nk_spawn_env, env_custom
    abi nk_spawn_env, 0
    mov qword [nk_envp], 0
    abi nk_run, a_true                  ; environment read from /proc
    print "%d routines called, %d ABI failures\n", qword [abi_n], qword [abi_bad]
    sys_exit 0
