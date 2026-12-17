; =============================================================================
;  syscalls.inc - Linux x86-64 system call macros for NASM          (nasmkit)
; =============================================================================
;
;  Usage:      %include "syscalls.inc"
;
;  Every macro takes its arguments in the same order as the C prototype in
;  man section 2, e.g.   sys_write STDOUT, msg, msg_len
;
;  Arguments may be 64-bit registers (rax, rbx, ... r15), immediates in the
;  signed 32-bit range, labels (non-PIE build, which nkbuild does), or 64-bit
;  memory operands:   sys_close qword [fd]
;  Anything narrower (eax, ax, al, dword [x]...) or a too-large immediate is
;  an assembly error, because arguments travel through 8-byte push/pop.
;
;  Arguments are passed through the stack (push all, pop into rdi, rsi, rdx,
;  r10, r8, r9), so you never need to care which register holds what: e.g.
;  "sys_write rsi, rdi, rdx" does the right thing. Do not use rsp-relative
;  memory operands as arguments: the pushes move rsp.
;
;  Result:     rax  (a negative value -4095..-1 is -errno)
;  Clobbers:   rax, rcx, r11 and the argument registers used
;
;  One macro per call (sys_read, sys_write, sys_open ...; the list is in
;  docs/03 Layers/syscalls.inc.md), and
;    sys NUMBER [, ARG1 ... ARG6]   any other call:  sys SYS_getpid
;    alloc_pages LEN      rax = LEN bytes of zeroed read/write memory (mmap)
;
;  Also here: struc Stat (struct stat with every field: [rbx + Stat.st_size],
;  Stat_size bytes), S_IFMT S_IFREG S_IFDIR ..., and
;    stat_type ST         rax = DT_* type of the struct stat at address ST
;  cstr, print_lit, eprint_lit (data helpers at the end).
;
; =============================================================================

%ifndef NASMKIT_SYSCALLS_INC
%define NASMKIT_SYSCALLS_INC

; Plain [label] memory operands become RIP-relative (smaller code, and what
; NASM 3 expects you to choose explicitly). Write "default abs" after the
; %include if you really want absolute addressing.
default rel

; ---------------------------------------------------------------- numbers ---
%define SYS_read             0
%define SYS_write            1
%define SYS_open             2
%define SYS_close            3
%define SYS_stat             4
%define SYS_fstat            5
%define SYS_poll             7
%define SYS_lseek            8
%define SYS_mmap             9
%define SYS_mprotect        10
%define SYS_munmap          11
%define SYS_brk             12
%define SYS_ioctl           16
%define SYS_pread64         17
%define SYS_pwrite64        18
%define SYS_readv           19
%define SYS_writev          20
%define SYS_access          21
%define SYS_pipe            22
%define SYS_select          23
%define SYS_sched_yield     24
%define SYS_mremap          25
%define SYS_mincore         27
%define SYS_madvise         28
%define SYS_dup             32
%define SYS_dup2            33
%define SYS_nanosleep       35
%define SYS_getpid          39
%define SYS_socket          41
%define SYS_connect         42
%define SYS_accept          43
%define SYS_sendto          44
%define SYS_recvfrom        45
%define SYS_bind            49
%define SYS_listen          50
%define SYS_setsockopt      54
%define SYS_getsockopt      55
%define SYS_fork            57
%define SYS_execve          59
%define SYS_exit            60
%define SYS_wait4           61
%define SYS_kill            62
%define SYS_fcntl           72
%define SYS_fsync           74
%define SYS_ftruncate       77
%define SYS_getcwd          79
%define SYS_chdir           80
%define SYS_rename          82
%define SYS_mkdir           83
%define SYS_rmdir           84
%define SYS_link            86
%define SYS_unlink          87
%define SYS_symlink         88
%define SYS_readlink        89
%define SYS_chmod           90
%define SYS_umask           95
%define SYS_gettimeofday    96
%define SYS_getuid         102
%define SYS_getgid         104
%define SYS_geteuid        107
%define SYS_getegid        108
%define SYS_getppid        110
%define SYS_setsid         112
%define SYS_getdents64     217
%define SYS_clock_gettime  228
%define SYS_clock_nanosleep 230
%define SYS_exit_group     231
%define SYS_epoll_wait     232
%define SYS_epoll_ctl      233
%define SYS_waitid         247
%define SYS_openat         257
%define SYS_mkdirat        258
%define SYS_newfstatat     262
%define SYS_unlinkat       263
%define SYS_faccessat      269
%define SYS_epoll_create1  291
%define SYS_pipe2          293
%define SYS_getrandom      318

; -------------------------------------------------------------- constants ---
%define STDIN            0
%define STDOUT           1
%define STDERR           2

%define O_RDONLY         0
%define O_WRONLY         1
%define O_RDWR           2
%define O_CREAT       0x40
%define O_EXCL        0x80
%define O_TRUNC      0x200
%define O_APPEND     0x400
%define O_NONBLOCK   0x800
%define O_DIRECTORY 0x10000
%define O_CLOEXEC  0x80000
%define AT_FDCWD      -100
%define AT_SYMLINK_NOFOLLOW 0x100     ; fstatat: do not follow a final symlink
%define AT_REMOVEDIR  0x200     ; unlinkat: remove a directory (like rmdir)

%define F_OK             0      ; access/faccessat: the path exists
%define X_OK             1      ;   may execute / search
%define W_OK             2      ;   may write
%define R_OK             4      ;   may read

%define SEEK_SET         0
%define SEEK_CUR         1
%define SEEK_END         2

%define PROT_NONE        0
%define PROT_READ        1
%define PROT_WRITE       2
%define PROT_EXEC        4
%define MAP_SHARED    0x01
%define MAP_PRIVATE   0x02
%define MAP_ANONYMOUS 0x20
%define MREMAP_MAYMOVE   1      ; mremap: the block may move to a new address
%define MADV_NORMAL      0      ; madvise advice values
%define MADV_RANDOM      1
%define MADV_SEQUENTIAL  2
%define MADV_WILLNEED    3
%define MADV_DONTNEED    4

%define F_GETFL          3
%define F_SETFL          4

%define AF_UNIX          1
%define AF_INET          2
%define SOCK_STREAM      1
%define SOCK_DGRAM       2
%define SOL_SOCKET       1
%define SO_REUSEADDR     2

%define CLOCK_REALTIME   0
%define CLOCK_MONOTONIC  1
%define TIMER_ABSTIME    1      ; clock_nanosleep: REQ is a deadline, not a duration

%define POLLIN      0x0001
%define POLLOUT     0x0004

%define FD_SETSIZE    1024      ; select: bits in an fd_set (128 bytes)

%define EPOLL_CLOEXEC   0x80000 ; epoll_create1 flag (= O_CLOEXEC)
%define EPOLL_CTL_ADD    1      ; epoll_ctl operations
%define EPOLL_CTL_DEL    2
%define EPOLL_CTL_MOD    3
%define EPOLLIN     0x0001      ; epoll_event.events bits
%define EPOLLOUT    0x0004
%define EPOLLERR    0x0008
%define EPOLLHUP    0x0010
%define EPOLLET 0x80000000      ; edge-triggered (does not fit a signed imm32)
%define EPOLL_EVENT_SIZE 12     ; packed: u32 events at +0, u64 data at +4

%define SIGHUP           1
%define SIGINT           2
%define SIGQUIT          3
%define SIGKILL          9
%define SIGTERM         15
%define SIGCHLD         17

%define WNOHANG          1
%define WSTOPPED         2      ; waitid options
%define WEXITED          4
%define WNOWAIT  0x01000000     ; leave the child waitable
%define P_ALL            0      ; waitid idtype
%define P_PID            1
%define P_PGID           2
%define CLD_EXITED       1      ; siginfo si_code after waitid
%define CLD_KILLED       2
%define CLD_DUMPED       3
%define SIGINFO_SIZE   128      ; sizeof(siginfo_t)
%define si_signo         0      ; siginfo_t field offsets (dword each)
%define si_code          8
%define si_pid          16
%define si_status       24

%define GRND_NONBLOCK    1      ; getrandom flags
%define GRND_RANDOM      2

; errno values (syscalls return -errno in rax)
%define EPERM            1
%define ENOENT           2
%define EINTR            4
%define EIO              5
%define EBADF            9
%define ECHILD          10
%define EAGAIN          11
%define ENOMEM          12
%define EACCES          13
%define EFAULT          14
%define EEXIST          17
%define ENOTDIR         20
%define EISDIR          21
%define EINVAL          22
%define EMFILE          24
%define ENOSPC          28
%define EPIPE           32
%define ENOSYS          38
%define EADDRINUSE      98
%define ECONNRESET     104
%define ETIMEDOUT      110
%define ECONNREFUSED   111
%define ESRCH            3
%define ENXIO            6
%define E2BIG            7
%define ENOEXEC          8
%define ENOTBLK         15
%define EBUSY           16
%define EXDEV           18
%define ENODEV          19
%define ENFILE          23
%define ENOTTY          25
%define ETXTBSY         26
%define EFBIG           27
%define ESPIPE          29
%define EROFS           30
%define EMLINK          31
%define EDOM            33
%define ERANGE          34
%define EDEADLK         35
%define ENAMETOOLONG    36
%define ENOLCK          37
%define ENOTEMPTY       39
%define ELOOP           40
%define ENOTSOCK        88
%define EDESTADDRREQ    89
%define EMSGSIZE        90
%define EPROTOTYPE      91
%define ENOPROTOOPT     92
%define EPROTONOSUPPORT 93
%define EOPNOTSUPP      95
%define EAFNOSUPPORT    97
%define EADDRNOTAVAIL   99
%define ENETDOWN       100
%define ENETUNREACH    101
%define ECONNABORTED   103
%define ENOBUFS        105
%define EISCONN        106
%define ENOTCONN       107
%define EHOSTUNREACH   113
%define EALREADY       114
%define EINPROGRESS    115

; byte-order helpers for constants (sockaddr_in port / address)
%define htons(x)  ((((x) >> 8) & 0xFF) | (((x) & 0xFF) << 8))
%define INADDR_ANY        0
%define INADDR_LOOPBACK   0x0100007F    ; 127.0.0.1 as stored in memory

; struct stat of x86-64 Linux (stat, fstat, fstatat), every field with its
; real size, so [rbx + Stat.st_size] reads 8 bytes and [rbx + Stat.st_mode]
; 4 (nklint checks the sizes). Reserve Stat_size (144) bytes for one.
struc Stat
  .st_dev:        resq 1        ; device of the file system
  .st_ino:        resq 1        ; inode number
  .st_nlink:      resq 1        ; names (hard links) the file has
  .st_mode:       resd 1        ; type (S_IFMT bits) and permissions
  .st_uid:        resd 1        ; owner
  .st_gid:        resd 1        ; group
  .pad0:          resd 1
  .st_rdev:       resq 1        ; the device, for a device file
  .st_size:       resq 1        ; bytes (a symbolic link: its target's length)
  .st_blksize:    resq 1        ; good block size for I/O
  .st_blocks:     resq 1        ; 512-byte blocks really used on disk
  .st_atime:      resq 1        ; last access: seconds since 1970
  .st_atime_nsec: resq 1        ;   and nanoseconds
  .st_mtime:      resq 1        ; last change of the contents
  .st_mtime_nsec: resq 1
  .st_ctime:      resq 1        ; last change of the inode (owner, mode, links)
  .st_ctime_nsec: resq 1
  .unused:        resq 3
endstruc

; the older names (numbers, so they also work in %if and `local st:STAT_SIZE`);
; tests/checks/small.sh checks they equal the Stat offsets
%define STAT_SIZE      144     ; sizeof(struct stat) = Stat_size
%define st_mode         24     ; = Stat.st_mode
%define st_size         48     ; = Stat.st_size

; st_mode: the type is (st_mode & S_IFMT); (st_mode >> 12) & 15 is the DT_*
; number of dir.inc (stat_type gives it)
%define S_IFMT    0o170000
%define S_IFSOCK  0o140000
%define S_IFLNK   0o120000
%define S_IFREG   0o100000
%define S_IFBLK   0o060000
%define S_IFDIR   0o040000
%define S_IFCHR   0o020000
%define S_IFIFO   0o010000

; struct iovec (readv/writev): u64 base at +0, u64 len at +8
%define IOVEC_SIZE      16

; ------------------------------------------------------------- internals ---
; __nk_check_arg ARG - assembly-time guard used by every argument-loading
; macro: arguments travel through 8-byte push/pop, so anything that is not
; 64 bits would silently corrupt the stack or be truncated. Rejects 8/16/32-
; bit registers, byte/word/dword memory operands, numeric immediates
; outside the signed 32-bit range (push sign-extends a 32-bit immediate),
; and anything that uses rsp (the pushes move it).
%macro __nk_inlist 2-*.nolist
  %define %%needle %1
  %assign __nk_found 0
  %rep %0 - 1
    %rotate 1
    %ifidni %%needle, %1
      %assign __nk_found 1
    %endif
  %endrep
%endmacro
; __nk_mentions_rsp TEXT-STRING -> __nk_found = 1 if the register rsp occurs
; in it as a whole word (so a label such as "rspx" does not count)
%macro __nk_is_sep 1.nolist           ; __nk_sep = 1 if %1 is "" or a separator
  %assign __nk_sep 0
  %ifidn %1, ""
    %assign __nk_sep 1
  %else
    __nk_inlist %1, "[", "]", " ", "+", "-", "*", ":", ","
    %assign __nk_sep __nk_found
  %endif
%endmacro
%macro __nk_mentions_rsp 1.nolist
  %assign %%hit 0
  %strlen %%len %1
  %if %%len >= 3
    %assign %%i 1
    %rep %%len - 2
      %substr %%three %1 %%i, 3
      %ifidni %%three, "rsp"
        %if %%i > 1
          %substr %%before %1 %%i - 1, 1
        %else
          %define %%before ""
        %endif
        %if %%i + 3 <= %%len
          %substr %%after %1 %%i + 3, 1
        %else
          %define %%after ""
        %endif
        __nk_is_sep %%before
        %assign %%ok1 __nk_sep
        __nk_is_sep %%after
        %if %%ok1 && __nk_sep
          %assign %%hit 1
        %endif
      %endif
      %assign %%i %%i + 1
    %endrep
  %endif
  %assign __nk_found %%hit
%endmacro

%macro __nk_check_arg 1.nolist
  ; rsp, or memory addressed through rsp: the argument pushes move rsp, so
  ; the value read would not be the one meant
  %defstr %%all %1
  __nk_mentions_rsp %%all
  %if __nk_found
    %strcat %%m "nasmkit macro argument ", %%all, " uses rsp, which the macro's own pushes change: copy it first (mov rax, rsp / lea rax, [rsp+N]) and pass rax"
    %error %%m
  %endif
  %ifid %1
    __nk_inlist %1, eax,ebx,ecx,edx,esi,edi,ebp,esp,r8d,r9d,r10d,r11d,r12d,r13d,r14d,r15d, \
      ax,bx,cx,dx,si,di,bp,sp,r8w,r9w,r10w,r11w,r12w,r13w,r14w,r15w, \
      al,bl,cl,dl,sil,dil,bpl,spl,r8b,r9b,r10b,r11b,r12b,r13b,r14b,r15b,ah,bh,ch,dh
    %defstr %%t %1
    %if __nk_found
      %strcat %%m "nasmkit macro argument ", %%t, " is not 64 bits: use the 64-bit register (movzx/movsx into it first if needed)"
      %error %%m
    %else
      %substr %%w %%t 1,5
      %ifidni %%w, "byte "
        %assign __nk_found 1
      %elifidni %%w, "word "
        %assign __nk_found 1
      %elifidni %%w, "dword"
        %assign __nk_found 1
      %endif
      %if __nk_found
        %strcat %%m "nasmkit macro argument ", %%t, " is not 64 bits: memory arguments must be qword (movzx/movsx a smaller value into a register first)"
        %error %%m
      %endif
    %endif
  %elifnum %1
    %if ((%1) > 0x7FFFFFFF) || ((%1) < -0x80000000)
      %defstr %%t %1
      %strcat %%m "nasmkit macro argument ", %%t, " does not fit in a signed 32-bit immediate: mov it into a 64-bit register first"
      %error %%m
    %endif
  %endif
%endmacro

; __nk_push_arg ARG - push one macro argument. A "double-quoted" or
; `backquoted` string literal becomes a pointer to that text (stored
; NUL-terminated in .rodata), so  str_eq rbx, "quit"  works; a 'single-quoted'
; literal stays a character constant (a number), as in NASM:  str_chr s, 'o'
%macro __nk_push_arg 1.nolist
  %assign %%isstr 0
  %ifstr %1
    %defstr %%t %1
    %substr %%q %%t 1,1
    %ifidn %%q, '"'
      %assign %%isstr 1
    %elifidn %%q, '`'
      %assign %%isstr 1
    %endif
  %endif
  %if %%isstr
    [section .rodata]
    %%s: db %1, 0
    __SECT__
    push %%s
  %else
    __nk_check_arg %1
    push %1
  %endif
%endmacro

; __nk_load a1, ..., a6  ->  rdi, rsi, rdx, r10, r8, r9   (syscall order)
%macro __nk_load_sys 0-6.nolist
  %rep %0
    __nk_push_arg %1
    %rotate 1
  %endrep
  %if %0 >= 6
    pop r9
  %endif
  %if %0 >= 5
    pop r8
  %endif
  %if %0 >= 4
    pop r10
  %endif
  %if %0 >= 3
    pop rdx
  %endif
  %if %0 >= 2
    pop rsi
  %endif
  %if %0 >= 1
    pop rdi
  %endif
%endmacro

; __nk_load_c a1, ..., a6  ->  rdi, rsi, rdx, rcx, r8, r9   (C ABI order)
%macro __nk_load_c 0-6.nolist
  %rep %0
    __nk_push_arg %1
    %rotate 1
  %endrep
  %if %0 >= 6
    pop r9
  %endif
  %if %0 >= 5
    pop r8
  %endif
  %if %0 >= 4
    pop rcx
  %endif
  %if %0 >= 3
    pop rdx
  %endif
  %if %0 >= 2
    pop rsi
  %endif
  %if %0 >= 1
    pop rdi
  %endif
%endmacro

; ----------------------------------------------------------- generic call ---
; sys NUMBER [, arg1 ... arg6]
%macro sys 1-7.nolist
  %if %0 > 1
    __nk_load_sys %{2:-1}
  %endif
  mov eax, %1
  syscall
%endmacro

; ---------------------------------------------------------- file / I/O ---
%macro sys_read 3.nolist
  sys SYS_read, %1, %2, %3                    ; fd, buf, count
%endmacro
%macro sys_write 3.nolist
  sys SYS_write, %1, %2, %3                   ; fd, buf, count
%endmacro
%macro sys_open 2-3.nolist 0
  sys SYS_open, %1, %2, %3                    ; path, flags [, mode]
%endmacro
%macro sys_openat 3-4.nolist 0
  sys SYS_openat, %1, %2, %3, %4              ; dirfd, path, flags [, mode]
%endmacro
%macro sys_close 1.nolist
  sys SYS_close, %1                           ; fd
%endmacro
%macro sys_stat 2.nolist
  sys SYS_stat, %1, %2                        ; path, statbuf
%endmacro
%macro sys_fstat 2.nolist
  sys SYS_fstat, %1, %2                       ; fd, statbuf
%endmacro
%macro sys_lseek 3.nolist
  sys SYS_lseek, %1, %2, %3                   ; fd, offset, whence
%endmacro
%macro sys_ioctl 3.nolist
  sys SYS_ioctl, %1, %2, %3                   ; fd, request, arg
%endmacro
%macro sys_fcntl 3.nolist
  sys SYS_fcntl, %1, %2, %3                   ; fd, cmd, arg
%endmacro
%macro sys_poll 3.nolist
  sys SYS_poll, %1, %2, %3                    ; fds, nfds, timeout_ms
%endmacro
%macro sys_access 2.nolist
  sys SYS_access, %1, %2                      ; path, mode
%endmacro
%macro sys_dup 1.nolist
  sys SYS_dup, %1                             ; oldfd
%endmacro
%macro sys_dup2 2.nolist
  sys SYS_dup2, %1, %2                        ; oldfd, newfd
%endmacro
%macro sys_pipe 1.nolist
  sys SYS_pipe, %1                            ; int fds[2]
%endmacro
%macro sys_pipe2 2.nolist
  sys SYS_pipe2, %1, %2                       ; int fds[2], flags
%endmacro
%macro sys_pread 4.nolist
  sys SYS_pread64, %1, %2, %3, %4             ; fd, buf, count, offset
%endmacro
%macro sys_pwrite 4.nolist
  sys SYS_pwrite64, %1, %2, %3, %4            ; fd, buf, count, offset
%endmacro
%macro sys_readv 3.nolist
  sys SYS_readv, %1, %2, %3                   ; fd, iov*, iovcnt
%endmacro
%macro sys_writev 3.nolist
  sys SYS_writev, %1, %2, %3                  ; fd, iov*, iovcnt
%endmacro
%macro sys_fsync 1.nolist
  sys SYS_fsync, %1                           ; fd
%endmacro
%macro sys_ftruncate 2.nolist
  sys SYS_ftruncate, %1, %2                   ; fd, length
%endmacro
%macro sys_select 5.nolist
  sys SYS_select, %1, %2, %3, %4, %5          ; nfds, rd*, wr*, ex*, timeval*
%endmacro
%macro sys_epoll_create1 1.nolist
  sys SYS_epoll_create1, %1                   ; flags (0 or EPOLL_CLOEXEC)
%endmacro
%macro sys_epoll_ctl 4.nolist
  sys SYS_epoll_ctl, %1, %2, %3, %4           ; epfd, op, fd, event*
%endmacro
%macro sys_epoll_wait 4.nolist
  sys SYS_epoll_wait, %1, %2, %3, %4          ; epfd, events*, max, timeout_ms
%endmacro

; ---------------------------------------------------------- filesystem ---
%macro sys_getcwd 2.nolist
  sys SYS_getcwd, %1, %2                      ; buf, size
%endmacro
%macro sys_chdir 1.nolist
  sys SYS_chdir, %1                           ; path
%endmacro
%macro sys_mkdir 2.nolist
  sys SYS_mkdir, %1, %2                       ; path, mode
%endmacro
%macro sys_rmdir 1.nolist
  sys SYS_rmdir, %1                           ; path
%endmacro
%macro sys_unlink 1.nolist
  sys SYS_unlink, %1                          ; path
%endmacro
%macro sys_rename 2.nolist
  sys SYS_rename, %1, %2                      ; old, new
%endmacro
%macro sys_link 2.nolist
  sys SYS_link, %1, %2                        ; existing, newpath
%endmacro
%macro sys_symlink 2.nolist
  sys SYS_symlink, %1, %2                     ; target, linkpath
%endmacro
%macro sys_readlink 3.nolist
  sys SYS_readlink, %1, %2, %3                ; path, buf, size (no NUL added)
%endmacro
%macro sys_chmod 2.nolist
  sys SYS_chmod, %1, %2                       ; path, mode
%endmacro
%macro sys_umask 1.nolist
  sys SYS_umask, %1                           ; mask -> rax = old mask
%endmacro
%macro sys_getdents64 3.nolist
  sys SYS_getdents64, %1, %2, %3              ; dirfd, buf, size
%endmacro
%macro sys_mkdirat 3.nolist
  sys SYS_mkdirat, %1, %2, %3                 ; dirfd, path, mode
%endmacro
%macro sys_fstatat 3-4.nolist 0
  sys SYS_newfstatat, %1, %2, %3, %4          ; dirfd, path, statbuf [, flags]
%endmacro
%macro sys_unlinkat 2-3.nolist 0
  sys SYS_unlinkat, %1, %2, %3                ; dirfd, path [, flags]
%endmacro
%macro sys_faccessat 3.nolist
  sys SYS_faccessat, %1, %2, %3               ; dirfd, path, mode
%endmacro

; -------------------------------------------------------------- memory ---
%macro sys_mmap 6.nolist
  sys SYS_mmap, %1, %2, %3, %4, %5, %6        ; addr, len, prot, flags, fd, off
%endmacro
%macro sys_munmap 2.nolist
  sys SYS_munmap, %1, %2                      ; addr, len
%endmacro
%macro sys_brk 1.nolist
  sys SYS_brk, %1                             ; new break (0 = query)
%endmacro
%macro sys_mprotect 3.nolist
  sys SYS_mprotect, %1, %2, %3                ; addr, len, prot
%endmacro
%macro sys_mremap 4-5.nolist 0
  sys SYS_mremap, %1, %2, %3, %4, %5          ; old, old_len, new_len, flags [, new]
%endmacro
%macro sys_madvise 3.nolist
  sys SYS_madvise, %1, %2, %3                 ; addr, len, advice
%endmacro
%macro sys_mincore 3.nolist
  sys SYS_mincore, %1, %2, %3                 ; addr, len, vec (1 byte per page)
%endmacro
; alloc_pages LEN  -> rax = anonymous private RW mapping (or -errno)
%macro alloc_pages 1.nolist
  sys_mmap 0, %1, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0
%endmacro

; ------------------------------------------------------------- process ---
%macro sys_exit 1.nolist
  sys SYS_exit_group, %1                      ; status (ends all threads)
%endmacro
%macro sys_exit_thread 1.nolist
  sys SYS_exit, %1                            ; status (ends this thread only)
%endmacro
%macro sys_getpid 0.nolist
  sys SYS_getpid
%endmacro
%macro sys_getppid 0.nolist
  sys SYS_getppid                             ; rax = parent's pid
%endmacro
%macro sys_setsid 0.nolist
  sys SYS_setsid                              ; rax = new session id
%endmacro
%macro sys_sched_yield 0.nolist
  sys SYS_sched_yield
%endmacro
%macro sys_fork 0.nolist
  sys SYS_fork
%endmacro
%macro sys_execve 3.nolist
  sys SYS_execve, %1, %2, %3                  ; path, argv, envp
%endmacro
%macro sys_wait4 4.nolist
  sys SYS_wait4, %1, %2, %3, %4               ; pid, status*, options, rusage*
%endmacro
%macro sys_wait 1.nolist
  sys SYS_wait4, -1, %1, 0, 0                 ; status* : wait for any child
%endmacro
%macro sys_waitid 4-5.nolist 0
  sys SYS_waitid, %1, %2, %3, %4, %5          ; idtype, id, siginfo*, options [, rusage*]
%endmacro
%macro sys_kill 2.nolist
  sys SYS_kill, %1, %2                        ; pid, signal
%endmacro
%macro sys_getuid 0.nolist
  sys SYS_getuid
%endmacro
%macro sys_geteuid 0.nolist
  sys SYS_geteuid
%endmacro
%macro sys_getgid 0.nolist
  sys SYS_getgid
%endmacro
%macro sys_getegid 0.nolist
  sys SYS_getegid
%endmacro

; ---------------------------------------------------------------- time ---
%macro sys_nanosleep 2.nolist
  sys SYS_nanosleep, %1, %2                   ; req*, rem*
%endmacro
%macro sys_clock_gettime 2.nolist
  sys SYS_clock_gettime, %1, %2               ; clock_id, timespec*
%endmacro
%macro sys_gettimeofday 2.nolist
  sys SYS_gettimeofday, %1, %2                ; timeval*, tz* (0)
%endmacro
%macro sys_clock_nanosleep 4.nolist
  sys SYS_clock_nanosleep, %1, %2, %3, %4     ; clock_id, flags, req*, rem*
%endmacro
%macro sys_getrandom 3.nolist
  sys SYS_getrandom, %1, %2, %3               ; buf, len, flags
%endmacro

; ------------------------------------------------------------- sockets ---
%macro sys_socket 3.nolist
  sys SYS_socket, %1, %2, %3                  ; domain, type, protocol
%endmacro
%macro sys_connect 3.nolist
  sys SYS_connect, %1, %2, %3                 ; fd, addr*, addrlen
%endmacro
%macro sys_bind 3.nolist
  sys SYS_bind, %1, %2, %3                    ; fd, addr*, addrlen
%endmacro
%macro sys_listen 2.nolist
  sys SYS_listen, %1, %2                      ; fd, backlog
%endmacro
%macro sys_accept 3.nolist
  sys SYS_accept, %1, %2, %3                  ; fd, addr*, addrlen*
%endmacro
%macro sys_sendto 6.nolist
  sys SYS_sendto, %1, %2, %3, %4, %5, %6      ; fd, buf, len, flags, addr*, alen
%endmacro
%macro sys_recvfrom 6.nolist
  sys SYS_recvfrom, %1, %2, %3, %4, %5, %6    ; fd, buf, len, flags, addr*, alen*
%endmacro
%macro sys_send 3.nolist
  sys SYS_sendto, %1, %2, %3, 0, 0, 0         ; fd, buf, len
%endmacro
%macro sys_recv 3.nolist
  sys SYS_recvfrom, %1, %2, %3, 0, 0, 0       ; fd, buf, len
%endmacro
%macro sys_setsockopt 5.nolist
  sys SYS_setsockopt, %1, %2, %3, %4, %5      ; fd, level, opt, val*, len
%endmacro
%macro sys_getsockopt 5.nolist
  sys SYS_getsockopt, %1, %2, %3, %4, %5      ; fd, level, opt, val*, len*
%endmacro

; stat_type ST  - rax = the DT_* type (dir.inc: DT_REG, DT_DIR, DT_LNK ...)
;                 of the struct stat at address ST: (st_mode >> 12) & 15.
;                 Clobbers rdi.
%macro stat_type 1.nolist
  __nk_load_c %1
  mov eax, [rdi + Stat.st_mode]
  shr eax, 12
  and eax, 15
%endmacro

; ----------------------------------------------------------- data helpers ---
; cstr  label, "text" [, more db items]  - NUL-terminated string in .rodata
;                                           (also defines label_len, w/o NUL)
;   The name is defined with equ, so cstr can sit between a label and its
;   .local labels without breaking them.
%macro cstr 2+.nolist
  [section .rodata]
  %%s: db %2
  %1 equ %%s
  %1_len equ $ - %%s
  db 0
  __SECT__
%endmacro

; print_lit "text", 10   - write a literal to stdout (fd 1)
; eprint_lit "text", 10  - write a literal to stderr (fd 2)
%macro __nk_lit 2+.nolist
  [section .rodata]
  %%s: db %2
  %%len equ $ - %%s
  __SECT__
  sys_write %1, %%s, %%len
%endmacro
%macro print_lit 1+.nolist
  __nk_lit STDOUT, %1
%endmacro
%macro eprint_lit 1+.nolist
  __nk_lit STDERR, %1
%endmacro

%endif ; NASMKIT_SYSCALLS_INC
