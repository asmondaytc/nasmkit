; small_test.asm - checks for the small helpers (run by tests/checks/small.sh)
;   small_test sizes < NUMBERS   one decimal number per line; prints
;                                "FMT|LEN|BUF" for each: fmt_size's text, its
;                                rax, and buf_size's text (small_model.py
;                                compares with Python)
;   small_test stat              struc Stat: every field's offset, Stat_size,
;                                and the old names (STAT_SIZE st_mode st_size)
;   small_test types PATH...     stat_type of each path (not following a
;                                final symbolic link): "PATH TYPE"
;   small_test errno             errno_str for -errno, errno, 0, unknown
;   small_test tty               is_tty for fds 0, 1, 2 and a closed fd 99
;   small_test locals            frame layout of locals sized by struc sizes
;                                (defined further down: forward references)
;                                and of the same sizes as plain numbers
;   small_test abi               fmt_size, buf_size, is_tty, errno_str keep
;                                rbx, rbp, r12-r15
%include "fmt.inc"
%include "buf.inc"
%include "file.inc"
%include "args.inc"
%include "str.inc"
%include "dir.inc"

section .bss
rd:       resb NkReader_size
b:        resb NkBuf_size
st:       resb Stat_size
text:     resb FMT_SIZE_MAX

section .text
global _start
_start:
    args_init
    arg 1
    test rax, rax
    jz .usage
    mov rbx, rax
    str_eq rbx, "sizes"
    test rax, rax
    jnz sizes_mode
    str_eq rbx, "stat"
    test rax, rax
    jnz stat_mode
    str_eq rbx, "types"
    test rax, rax
    jnz types_mode
    str_eq rbx, "errno"
    test rax, rax
    jnz errno_mode
    str_eq rbx, "tty"
    test rax, rax
    jnz tty_mode
    str_eq rbx, "locals"
    test rax, rax
    jnz locals_mode
    str_eq rbx, "abi"
    test rax, rax
    jnz abi_mode
.usage:
    fail "usage: small_test sizes|stat|types PATH...|errno|tty|locals|abi"

; ------------------------------------------------------------------ sizes
sizes_mode:
    reader_init rd, STDIN
.next:
    read_line rd
    test rax, rax
    jz .done
    parse_udec rax
    mov r12, rax                        ; the size
    ; a guard byte after the text: fmt_size must write at most 11 bytes
    mov byte [text + 11], 0x5A
    fmt_size text, r12
    mov r13, rax
    .if byte [text + 11] != 0x5A
        fail "fmt_size wrote past 11 bytes"
    .endif
    buf_clear b
    buf_str b, "x"                      ; buf_size appends: after something
    buf_size b, r12
    buf_cstr b
    lea r14, [rax + 1]
    print "%s|%d|%s\n", text, r13, r14
    jmp .next
.done:
    quit 0

; ------------------------------------------------------------------- stat
stat_mode:
    print "st_dev %d\n", Stat.st_dev
    print "st_ino %d\n", Stat.st_ino
    print "st_nlink %d\n", Stat.st_nlink
    print "st_mode %d\n", Stat.st_mode
    print "st_uid %d\n", Stat.st_uid
    print "st_gid %d\n", Stat.st_gid
    print "pad0 %d\n", Stat.pad0
    print "st_rdev %d\n", Stat.st_rdev
    print "st_size %d\n", Stat.st_size
    print "st_blksize %d\n", Stat.st_blksize
    print "st_blocks %d\n", Stat.st_blocks
    print "st_atime %d\n", Stat.st_atime
    print "st_atime_nsec %d\n", Stat.st_atime_nsec
    print "st_mtime %d\n", Stat.st_mtime
    print "st_mtime_nsec %d\n", Stat.st_mtime_nsec
    print "st_ctime %d\n", Stat.st_ctime
    print "st_ctime_nsec %d\n", Stat.st_ctime_nsec
    print "unused %d\n", Stat.unused
    print "size %d\n", Stat_size
    print "old %d %d %d\n", STAT_SIZE, st_mode, st_size
    print "ifmt %o %o %o %o %o %o %o %o\n", S_IFMT, S_IFREG, S_IFDIR, S_IFLNK, S_IFIFO, S_IFSOCK, S_IFCHR, S_IFBLK
    ; a real file: the size through Stat.st_size and through st_size agree
    sys_stat "/proc/self/exe", st
    or_die "stat"
    mov rax, [st + Stat.st_size]
    mov rcx, [st + st_size]
    .if rax == rcx
        print "exe size ok\n"
    .endif
    quit 0

; ------------------------------------------------------------------ types
types_mode:
    mov r12d, 2
.next:
    arg r12
    test rax, rax
    jz .done
    mov r13, rax
    sys_fstatat AT_FDCWD, r13, st, AT_SYMLINK_NOFOLLOW
    .if rax != 0
        print "%s error\n", r13
    .else
        stat_type st
        mov r14, rax
        lea rbx, [tn_unknown]
        .if r14 == DT_REG
            lea rbx, [tn_reg]
        .elseif r14 == DT_DIR
            lea rbx, [tn_dir]
        .elseif r14 == DT_LNK
            lea rbx, [tn_lnk]
        .elseif r14 == DT_FIFO
            lea rbx, [tn_fifo]
        .elseif r14 == DT_CHR
            lea rbx, [tn_chr]
        .elseif r14 == DT_SOCK
            lea rbx, [tn_sock]
        .elseif r14 == DT_BLK
            lea rbx, [tn_blk]
        .endif
        ; the same answer from the S_IF* bits
        mov eax, [st + Stat.st_mode]
        and eax, S_IFMT
        shr eax, 12
        .if rax != r14
            print "%s S_IFMT disagrees\n", r13
        .endif
        print "%s %s\n", r13, rbx
    .endif
    inc r12
    jmp .next
.done:
    quit 0

section .rodata
tn_unknown: db "unknown", 0
tn_reg:  db "reg", 0
tn_dir:  db "dir", 0
tn_lnk:  db "lnk", 0
tn_fifo: db "fifo", 0
tn_chr:  db "chr", 0
tn_sock: db "sock", 0
tn_blk:  db "blk", 0
section .text

; ------------------------------------------------------------------ errno
errno_mode:
    errno_str -ENOENT
    print "-ENOENT: %s\n", rax
    errno_str ENOENT
    print "ENOENT: %s\n", rax
    mov rbx, -EACCES
    errno_str rbx
    print "-EACCES: %s\n", rax
    errno_str 0
    print "0: %s\n", rax
    errno_str 9999
    print "9999: %s\n", rax
    errno_str -9999
    print "-9999: %s\n", rax
    sys_open "/nonexistent/x", O_RDONLY
    errno_str rax                       ; straight from a system call
    print "open: %s\n", rax
    quit 0

; -------------------------------------------------------------------- tty
tty_mode:
    is_tty 0
    mov r12, rax
    is_tty 1
    mov r13, rax
    is_tty 2
    mov r14, rax
    is_tty 99
    print "%d %d %d %d\n", r12, r13, r14, rax
    quit 0

; ----------------------------------------------------------------- locals
%macro show 1
    lea rax, [%1]
    sub rax, rbp
    print "%d ", rax
%endmacro

proc symbolic, a
    local s1:Later_size, n1, s2:Later_size * 2, sb:20, n2, s3:Tiny_size, s4:Item_size, s5:Item_size + 1
    show a
    show s1
    show n1
    show s2
    show sb
    show n2
    show s3
    show s4
    show s5
    lea rax, [s5]                       ; 16-byte aligned (17 -> 24 bytes)
    and rax, 15
    print "| %d\n", rax
    ; the whole frame is usable: fill every local, then check the args
    lea rdi, [s5]
    lea rcx, [a]
    sub rcx, rdi
    mov al, 0xEE
    rep stosb
    .if qword [a] != 7
        print "argument overwritten\n"
    .endif
endproc

proc numeric, a
    local s1:40, n1, s2:80, sb:20, n2, s3:4, s4:16, s5:17
    show a
    show s1
    show n1
    show s2
    show sb
    show n2
    show s3
    show s4
    show s5
    lea rax, [s5]
    and rax, 15
    print "| %d\n", rax
endproc

locals_mode:
    invoke symbolic, 7
    invoke numeric, 7
    quit 0

; -------------------------------------------------------------------- abi
%macro abi_call 1+
    mov rbx, 0x1111
    mov rbp, 0x2222
    mov r12, 0x3333
    mov r13, 0x4444
    mov r14, 0x5555
    mov r15, 0x6666
    %1
    .if rbx != 0x1111 || rbp != 0x2222 || r12 != 0x3333 || r13 != 0x4444 || r14 != 0x5555 || r15 != 0x6666
        inc qword [abi_bad]
    .endif
    inc qword [abi_n]
%endmacro

abi_mode:
    abi_call fmt_size text, 5
    abi_call fmt_size text, 123456789
    abi_call fmt_size text, -1
    abi_call buf_size b, 1048575
    abi_call is_tty 1
    abi_call errno_str -2
    print "abi: %d calls, %d failures\n", qword [abi_n], qword [abi_bad]
    quit 0

section .bss
abi_n:   resq 1
abi_bad: resq 1

; defined after the procs that use their sizes
struc Later
    .a: resb 40
endstruc
struc Tiny
    .a: resd 1
endstruc
struc Item
    .a: resq 2
endstruc
