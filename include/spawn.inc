; =============================================================================
;  spawn.inc - run other programs                                   (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a, system calls only (no libc): works in _start and
;  main programs. Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
;
;  ARGV is always the address of an array of string pointers ending with a
;  0 pointer (what execve wants). ARGV[0] without a '/' is searched in PATH
;  (like execvp). STATUS below means: 0-255 = the exit status, 128+N = killed
;  by signal N (like the shell's $?), negative = -errno (it could not run:
;  -ENOENT = not found, -EACCES = not executable ...).
;
;  Defining an argv array in .rodata:
;    def_argv NAME, "prog", "arg1", ...   NAME = the array (0-terminated)
;
;  Run and wait
;    run ARGV                   rax = STATUS
;    run_cmd "ls -l '/my dir'"  split like the shell (' " \ quoting, no
;                               $VAR, no globs, no | > <), run; rax = STATUS
;                               (-EINVAL: unbalanced quote; -ENOENT: empty)
;    run_shell "ls | wc -l"     /bin/sh -c "..."; rax = STATUS
;    run_timeout ARGV, MS       rax = STATUS, or -ETIMEDOUT: after MS
;                               milliseconds it was killed (SIGKILL) and reaped
;    pipe_run ARGV1, ARGV2      ARGV1 | ARGV2; rax = STATUS of ARGV2,
;                               rdx = STATUS of ARGV1
;  Capture the output (stdout; stderr goes where yours goes)
;    run_capture ARGV, BUF, SIZE [, INPUT, INLEN]
;                               rax = STATUS, rdx = bytes stored in BUF
;                               (never more than SIZE; no NUL added),
;                               rcx = bytes the program wrote in all
;                               (rcx > rdx: the rest was read and dropped).
;                               INPUT (address, INLEN bytes) is fed to its
;                               stdin; INPUT = 0: it reads your stdin.
;    run_capture_alloc ARGV [, INPUT, INLEN]
;                               rax = STATUS, rdx = mem_alloc block with all
;                               the output, NUL-terminated (free it with
;                               mem_free), rcx = its length; rdx = 0 when
;                               rax < 0
;  In the background
;    spawn ARGV                 rax = pid, or -errno; reap it with wait_pid
;    spawn_io ARGV, IN, OUT [, ERR]
;                               same, with these file descriptors as the
;                               child's stdin/stdout/stderr (-1 = inherit)
;    wait_pid PID [, MS]        rax = STATUS, rdx = PID; MS = -1 (default)
;                               waits for ever; else -ETIMEDOUT after MS
;                               milliseconds (it keeps running)
;    wait_any [MS]              the same for whichever child ends first;
;                               rdx = its pid; -ECHILD = no children left
;    kill_pid PID, SIG          send a signal; rax = 0 or -errno
;  Helpers
;    cmd_split STR              rax = argv array (mem_alloc block: mem_free
;                               it), rdx = argc; or -EINVAL (unbalanced
;                               quote, trailing backslash)
;    spawn_env ENVP             environment for every later child; 0 =
;                               the default (see the layer note)
; =============================================================================

%ifndef NASMKIT_SPAWN_INC
%define NASMKIT_SPAWN_INC

%include "syscalls.inc"
%include "io.inc"                ; jerr, or_die, fail, quit, strlen ...

; ------------------------------------------- numbers syscalls.inc lacks ---
%ifndef SYS_clone
%define SYS_clone            56
%endif
%ifndef SYS_rt_sigaction
%define SYS_rt_sigaction     13
%endif
%ifndef SYS_rt_sigprocmask
%define SYS_rt_sigprocmask   14
%endif
%ifndef SYS_pidfd_open
%define SYS_pidfd_open      434      ; Linux 5.3+: a file descriptor for a pid
%endif
%ifndef CLONE_VM
%define CLONE_VM         0x100       ; share memory with the parent
%endif
%ifndef CLONE_VFORK
%define CLONE_VFORK     0x4000       ; parent sleeps until the child execs/exits
%endif
%ifndef F_DUPFD_CLOEXEC
%define F_DUPFD_CLOEXEC   1030
%endif
%ifndef F_GETFD
%define F_GETFD              1
%endif
%ifndef F_SETFD
%define F_SETFD              2
%endif
%ifndef FD_CLOEXEC
%define FD_CLOEXEC           1
%endif
%ifndef SIGPIPE
%define SIGPIPE             13
%endif
%ifndef SIGALRM
%define SIGALRM             14
%endif
%ifndef SIGUSR1
%define SIGUSR1             10
%endif
%ifndef SIGSEGV
%define SIGSEGV             11
%endif
%ifndef SIGABRT
%define SIGABRT              6
%endif
%ifndef SIGSTOP
%define SIGSTOP             19
%endif
%ifndef SIG_SETMASK
%define SIG_SETMASK          2       ; rt_sigprocmask: replace the mask
%endif
%ifndef SIG_DFL
%define SIG_DFL              0
%endif
%ifndef SIG_IGN
%define SIG_IGN              1
%endif
%ifndef POLLERR
%define POLLERR         0x0008
%endif
%ifndef POLLHUP
%define POLLHUP         0x0010
%endif
%ifndef ESTALE
%define ESTALE             116
%endif

%ifndef NASMKIT_BUILDING_LIB
extern nk_run, nk_run_cmd, nk_run_shell, nk_run_timeout, nk_pipe_run
extern nk_run_capture, nk_run_capture_alloc
extern nk_spawn_io, nk_wait_pid, nk_wait_any, nk_kill_pid
extern nk_cmd_split, nk_spawn_env
%endif

; def_argv NAME, "prog", "arg", ...  - a 0-terminated argv array in .rodata
%macro def_argv 2-*.nolist
  [section .rodata]
  align 8
  %1:
  %assign %%i 0
  %rep %0 - 1
    dq %%s%[%%i]
    %assign %%i %%i + 1
  %endrep
  dq 0
  %rotate 1
  %assign %%i 0
  %rep %0 - 1
    %%s%[%%i]: db %1, 0
    %rotate 1
    %assign %%i %%i + 1
  %endrep
  __SECT__
%endmacro

%macro run 1.nolist
  __nk_load_c %1
  call nk_run
%endmacro
%macro run_cmd 1.nolist
  __nk_load_c %1
  call nk_run_cmd
%endmacro
%macro run_shell 1.nolist
  __nk_load_c %1
  call nk_run_shell
%endmacro
%macro run_timeout 2.nolist
  __nk_load_c %1, %2
  call nk_run_timeout
%endmacro
%macro pipe_run 2.nolist
  __nk_load_c %1, %2
  call nk_pipe_run
%endmacro
%macro run_capture 3-5.nolist 0, 0
  __nk_load_c %1, %2, %3, %4, %5
  call nk_run_capture
%endmacro
%macro run_capture_alloc 1-3.nolist 0, 0
  __nk_load_c %1, %2, %3
  call nk_run_capture_alloc
%endmacro
%macro spawn 1.nolist
  __nk_load_c %1, -1, -1, -1
  call nk_spawn_io
%endmacro
%macro spawn_io 3-4.nolist -1
  __nk_load_c %1, %2, %3, %4
  call nk_spawn_io
%endmacro
%macro wait_pid 1-2.nolist -1
  __nk_load_c %1, %2
  call nk_wait_pid
%endmacro
%macro wait_any 0-1.nolist -1
  __nk_load_c %1
  call nk_wait_any
%endmacro
%macro kill_pid 2.nolist
  __nk_load_c %1, %2
  call nk_kill_pid
%endmacro
%macro cmd_split 1.nolist
  __nk_load_c %1
  call nk_cmd_split
%endmacro
%macro spawn_env 1.nolist
  __nk_load_c %1
  call nk_spawn_env
%endmacro

%endif ; NASMKIT_SPAWN_INC
