; syscalls2_test.asm - the syscall macros added in the second round:
; pread/pwrite, readv/writev, fsync, ftruncate, fstatat, faccessat, chmod,
; umask, mkdirat, symlink/readlink, getdents64, unlinkat, mprotect, mincore,
; madvise, mremap, epoll_*, select, waitid, setsid, exit_thread, getppid,
; sched_yield, clock_nanosleep, getrandom.
; Output compared with syscalls2_test.expected (one line per check).
%include "io.inc"

section .data
iov_out:                        ; two struct iovec for writev
    dq part1, 3
    dq part2, 4
part1:  db "abc"
part2:  db "defg"
digits: db "0123456789"
ev_in:                          ; struct epoll_event (packed, 12 bytes)
    dd EPOLLIN
    dq 1234
nap1ms: dq 0, 1000000           ; struct timespec: 1 ms
past:   dq 0, 0                 ; an absolute time long gone

section .bss
dirpath:  resb 64               ; "/tmp/nksys2.<pid>"
filepath: resb 80               ; dirpath + "/data"
linkpath: resb 80               ; dirpath + "/link"
buf:      resb 256
st:       resb STAT_SIZE
iov_in:   resq 4
ev_out:   resb EPOLL_EVENT_SIZE * 4
rdset:    resb FD_SETSIZE / 8
tv:       resq 2
info:     resb SIGINFO_SIZE
pfd:      resd 2
vec:      resb 4
dents:    resb 4096

section .text
global _start

; show "TEXT" : print "TEXT: " then r15 in decimal and a newline
%macro show 1
    print_lit %1, ": "
    print_sdec r15
    print_nl
%endmacro

; append_str: copy NUL-terminated rsi to rdi, rdi ends on the NUL
append_str:
.l: mov al, [rsi]
    mov [rdi], al
    test al, al
    jz .d
    inc rsi
    inc rdi
    jmp .l
.d: ret

_start:
    ; ---- process basics
    sys_getppid
    mov r15, rax
    test r15, r15
    jle .bad
    print_lit "getppid > 0: yes", 10
    sys_sched_yield
    mov r15, rax
    show "sched_yield"
    sys_umask 027o
    mov rbx, rax                ; old mask
    sys_umask rbx
    mov r15, rax
    print_lit "umask round-trip (027o = 0x17): "
    print_hex r15
    print_nl
    sys_umask 022o              ; known mask for the file modes below

    ; ---- build "/tmp/nksys2.<pid>" and the two paths inside it
    lea rdi, [dirpath]
    lea rsi, [prefix]
    call append_str
    mov rbx, rdi                ; end of prefix
    sys_getpid
    lea rdi, [buf + 32]         ; digits backwards from buf+32
    mov byte [rdi], 0
    mov ecx, 10
.itoa:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rdi
    mov [rdi], dl
    test rax, rax
    jnz .itoa
    mov rsi, rdi
    mov rdi, rbx
    call append_str
    lea rdi, [filepath]
    lea rsi, [dirpath]
    call append_str
    lea rsi, [s_data]
    call append_str
    lea rdi, [linkpath]
    lea rsi, [dirpath]
    call append_str
    lea rsi, [s_link]
    call append_str

    ; ---- directory and file through dirfd
    sys_mkdirat AT_FDCWD, dirpath, 0700o
    mov r15, rax
    show "mkdirat"
    sys_open dirpath, O_RDONLY | O_DIRECTORY
    or_die "open dir"
    mov r12, rax                ; r12 = dirfd
    sys_openat r12, "data", O_RDWR | O_CREAT | O_EXCL, 0666o
    or_die "openat data"
    mov r13, rax                ; r13 = file fd

    sys_pwrite r13, "hello world", 11, 100
    mov r15, rax
    show "pwrite at 100"
    sys_pread r13, buf, 5, 106
    mov r15, rax
    show "pread at 106"
    sys_write STDOUT, buf, 5
    print_nl
    sys_fstat r13, st
    mov r15, [st + st_size]
    show "size after pwrite"
    sys_ftruncate r13, 4096
    sys_fstat r13, st
    mov r15, [st + st_size]
    show "size after ftruncate 4096"
    sys_ftruncate r13, 0
    sys_lseek r13, 0, SEEK_SET
    sys_writev r13, iov_out, 2
    mov r15, rax
    show "writev"
    sys_fsync r13
    mov r15, rax
    show "fsync"
    sys_pread r13, buf, 64, 0
    mov r15, rax
    show "pread back"
    sys_write STDOUT, buf, r15
    print_nl
    sys_close r13

    ; ---- metadata
    sys_fstatat r12, "data", st
    mov r15, [st + st_size]
    show "fstatat size"
    mov eax, [st + st_mode]
    and eax, 0777o
    mov r15, rax
    print_lit "mode 0666o after umask 022 (0644o = 0x1a4): "
    print_hex r15
    print_nl
    sys_chmod filepath, 0640o
    mov r15, rax
    show "chmod"
    sys_fstatat r12, "data", st, 0
    mov eax, [st + st_mode]
    and eax, 0777o
    mov r15, rax
    print_lit "mode after chmod 0640o (0x1a0): "
    print_hex r15
    print_nl
    sys_faccessat r12, "data", R_OK | W_OK
    mov r15, rax
    show "faccessat data R_OK|W_OK"
    sys_faccessat r12, "nope", F_OK
    mov r15, rax
    show "faccessat nope (-ENOENT)"

    ; ---- symlinks
    sys_symlink "data", linkpath
    mov r15, rax
    show "symlink"
    sys_readlink linkpath, buf, 64
    mov r15, rax
    show "readlink length"
    sys_write STDOUT, buf, r15
    print_nl
    sys_fstatat r12, "link", st, AT_SYMLINK_NOFOLLOW
    mov eax, [st + st_mode]
    and eax, 0xF000
    mov r15, rax
    print_lit "link file type: "
    print_hex r15
    print_nl
    sys_fstatat r12, "link", st, 0
    mov eax, [st + st_mode]
    and eax, 0xF000
    mov r15, rax
    print_lit "target file type: "
    print_hex r15
    print_nl

    ; ---- getdents64: count entries (., .., data, link)
    xor r14d, r14d
.dents:
    sys_getdents64 r12, dents, 4096
    or_die "getdents64"
    test rax, rax
    jz .dents_done
    xor ecx, ecx
.dent:
    inc r14
    movzx edx, word [dents + rcx + 16]  ; d_reclen
    add rcx, rdx
    cmp rcx, rax
    jb .dent
    jmp .dents
.dents_done:
    mov r15, r14
    show "getdents64 entries"

    ; ---- clean up with unlinkat
    sys_unlinkat r12, "link"
    mov r15, rax
    show "unlinkat link"
    sys_unlinkat r12, "data", 0
    mov r15, rax
    show "unlinkat data"
    sys_close r12
    sys_unlinkat AT_FDCWD, dirpath, AT_REMOVEDIR
    mov r15, rax
    show "unlinkat dir AT_REMOVEDIR"

    ; ---- memory
    alloc_pages 8192
    or_die "mmap"
    mov rbx, rax
    mov byte [rbx], 42          ; first page resident
    sys_mincore rbx, 8192, vec
    mov r15, rax
    show "mincore"
    movzx r15d, byte [vec]
    and r15d, 1
    show "page 0 resident"
    movzx r15d, byte [vec + 1]
    and r15d, 1
    show "page 1 resident"
    sys_madvise rbx, 4096, MADV_DONTNEED
    mov r15, rax
    show "madvise DONTNEED"
    movzx r15d, byte [rbx]
    show "byte after DONTNEED"
    sys_mprotect rbx, 4096, PROT_READ
    mov r15, rax
    show "mprotect"
    lea rcx, [rbx + 1]
    sys_mprotect rcx, 4096, PROT_READ
    mov r15, rax
    show "mprotect misaligned"
    sys_mprotect rbx, 4096, PROT_READ | PROT_WRITE
    mov byte [rbx + 8191], 7
    sys_mremap rbx, 8192, 65536, MREMAP_MAYMOVE
    or_die "mremap"
    mov rbx, rax
    movzx r15d, byte [rbx + 8191]
    show "mremap kept data"
    mov byte [rbx + 65535], 1   ; the new end is usable
    sys_mremap rbx, 65536, 4096, 0
    mov r15, rax
    sub r15, rbx
    show "mremap shrink in place (offset)"
    sys_munmap rbx, 4096
    sys_mincore rbx, 4096, vec
    mov r15, rax
    show "mincore unmapped (-ENOMEM)"

    ; ---- epoll on a pipe with data
    sys_pipe pfd
    or_die "pipe"
    mov eax, [pfd]
    mov r12, rax                ; read end
    mov eax, [pfd + 4]
    mov r13, rax                ; write end
    sys_write r13, "x", 1
    sys_epoll_create1 EPOLL_CLOEXEC
    or_die "epoll_create1"
    mov r14, rax
    sys_epoll_ctl r14, EPOLL_CTL_ADD, r12, ev_in
    mov r15, rax
    show "epoll_ctl ADD"
    sys_epoll_wait r14, ev_out, 4, 1000
    mov r15, rax
    show "epoll_wait ready"
    mov r15d, [ev_out]
    show "events (EPOLLIN=1)"
    mov r15, [ev_out + 4]
    show "data"

    ; ---- select on the same pipe
    mov rax, r12
    bts [rdset], rax
    mov qword [tv], 0
    mov qword [tv + 8], 0
    lea rdi, [r12 + 1]
    sys_select rdi, rdset, 0, 0, tv
    mov r15, rax
    show "select ready"
    mov rax, r12
    xor r15d, r15d
    bt [rdset], rax
    setc r15b
    show "fd still in set"

    sys_read r12, buf, 1        ; drain the pipe
    sys_epoll_wait r14, ev_out, 4, 0
    mov r15, rax
    show "epoll_wait empty"
    sys_epoll_ctl r14, EPOLL_CTL_DEL, r12, 0
    mov r15, rax
    show "epoll_ctl DEL"
    sys_close r14
    sys_close r12
    sys_close r13

    ; ---- waitid on a child that ends with exit_thread 7
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    mov rbx, rax
    sys_waitid P_PID, rbx, info, WEXITED
    mov r15, rax
    show "waitid"
    mov r15d, [info + si_code]
    show "si_code (CLD_EXITED=1)"
    mov r15d, [info + si_status]
    show "si_status"
    xor r15d, r15d
    mov eax, [info + si_pid]
    cmp rax, rbx
    sete r15b
    show "si_pid matches"
    sys_waitid P_ALL, 0, info, WEXITED
    mov r15, rax
    show "waitid no children (-ECHILD)"

    ; ---- setsid in a child (it is not a group leader)
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child2
    sys_waitid P_ALL, 0, info, WEXITED
    mov r15d, [info + si_status]
    show "child setsid == getpid"

    ; ---- time and randomness
    sys_clock_nanosleep CLOCK_MONOTONIC, 0, nap1ms, 0
    mov r15, rax
    show "clock_nanosleep 1 ms"
    sys_clock_nanosleep CLOCK_MONOTONIC, TIMER_ABSTIME, past, 0
    mov r15, rax
    show "clock_nanosleep past deadline"
    sys_getrandom buf, 16, 0
    mov r15, rax
    show "getrandom"
    sys_getrandom buf, 16, GRND_NONBLOCK
    mov r15, rax
    show "getrandom nonblock"

    print_lit "done", 10
    sys_exit 0

.child:
    sys_exit_thread 7
.child2:
    sys_setsid
    mov rbx, rax
    sys_getpid
    xor edi, edi
    cmp rax, rbx
    sete dil
    sys_exit_thread rdi
.bad:
    fail "unexpected result"

section .rodata
prefix: db "/tmp/nksys2.", 0
s_data: db "/data", 0
s_link: db "/link", 0
