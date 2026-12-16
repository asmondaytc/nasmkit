; ff.asm - find files: walk directory trees and print the paths that match
;
;   ff [DIR...] [-name GLOB] [-type f|d|l|p|s|c|b] [-size [+|-]N[c|k|M|G]]
;      [-maxdepth N]
;
;   With no DIR, the current directory ("."). Every test given must match:
;     -name GLOB    the last part of the path matches GLOB (* ? [abc] [!a] \x)
;     -type C       f file, d directory, l symbolic link, p fifo, s socket,
;                   c / b character / block device
;     -size +N      bigger than N bytes; -N smaller; N exactly N bytes.
;                   Suffixes: c bytes (the default), k KiB, M MiB, G GiB.
;     -maxdepth N   do not go more than N levels below DIR (0: DIR only)
;   Paths are printed in directory order (like find), one per line.
;   Symbolic links are listed, never followed. Unreadable directories are
;   reported on stderr; the exit status is then 1 (as with find).

%include "dir.inc"
%include "fmt.inc"
%include "args.inc"

%define OUTSZ 65536

section .data
newline:   db 10
maxdepth:  dq -1                ; -1: no limit
want_type: dq -1                ; -1: any type
size_op:   dq 0                 ; 0: no -size test, else '+', '-' or '='

section .bss
name_glob: resq 1               ; 0: no -name test
size_n:    resq 1
failed:    resq 1               ; 1 once anything went wrong
outlen:    resq 1
outbuf:    resb OUTSZ
namebuf:   resb PATH_MAX
statbuf:   resb STAT_SIZE

section .text
global _start

; ---------------------------------------------------------------- output ---
; Paths go through a 64 KiB buffer: one write() per buffer, not per line.

proc flush
    .if qword [outlen] != 0
        sys_write STDOUT, outbuf, qword [outlen]
        mov qword [outlen], 0
    .endif
endproc

; put(text, len) - add bytes to the output buffer
proc put, text, len
    uses rbx
    mov rbx, [len]
    mov rax, [outlen]
    add rax, rbx
    .if rax u> OUTSZ
        invoke flush
    .endif
    mov rax, [outlen]
    lea rdi, [outbuf + rax]
    mem_copy rdi, qword [text], rbx
    add [outlen], rbx
endproc

; warn(path, -errno) - "ff: PATH: reason" on stderr, after the paths so far
proc warn, path, err
    invoke flush
    mov qword [failed], 1
    .if qword [err] == -ELOOP
        eprint "ff: %s: too many levels of directories\n", qword [path]
    .else
        mov rax, [err]
        neg rax
        mov rdi, rax
        call nk_errno_str
        eprint "ff: %s: %s\n", qword [path], rax
    .endif
endproc

; ----------------------------------------------------------------- tests ---

; name_of(path, depth) -> rax = the name -name looks at: the last part of
; the path; for a start point, trailing slashes are ignored ("dir/" -> "dir")
proc name_of, path, depth
    mov rax, [path]
    .if qword [depth] == 0
        str_copy namebuf, rax, PATH_MAX
        lea rcx, [namebuf + rax - 1]
        .while rcx u> namebuf
            .break byte [rcx] != '/'
            mov byte [rcx], 0
            dec rcx
        .endw
        lea rax, [namebuf]
    .endif
    path_base rax
    .if byte [rax] == 0                 ; "/" itself
        mov rax, [path]
    .endif
endproc

; matches(path, type, depth) -> rax = 1 if every test given passes
proc matches, path, type, depth
    .if qword [name_glob] != 0
        invoke name_of, qword [path], qword [depth]
        glob_match qword [name_glob], rax
        .if rax == 0
            return 0
        .endif
    .endif
    .if qword [want_type] != -1
        mov rax, [type]
        .if rax != [want_type]
            return 0
        .endif
    .endif
    .if qword [size_op] != 0
        sys_fstatat AT_FDCWD, qword [path], statbuf, AT_SYMLINK_NOFOLLOW
        .if rax != 0
            invoke warn, qword [path], rax
            return 0
        .endif
        mov rax, [statbuf + st_size]
        mov rcx, [size_n]
        .if qword [size_op] == '+'
            .if rax u<= rcx
                return 0
            .endif
        .elseif qword [size_op] == '-'
            .if rax u>= rcx
                return 0
            .endif
        .else
            .if rax != rcx
                return 0
            .endif
        .endif
    .endif
    return 1
endproc

; visit(path, type, depth, ctx) - the dir_walk callback
proc visit, path, type, depth, ctx
    .if qword [type] < 0
        invoke warn, qword [path], qword [type]
        return WALK_CONTINUE
    .endif
    invoke matches, qword [path], qword [type], qword [depth]
    .if rax
        strlen qword [path]
        invoke put, qword [path], rax
        invoke put, newline, 1
    .endif
    .if qword [type] == DT_DIR
        mov rax, [depth]
        .if rax == [maxdepth]
            return WALK_SKIP
        .endif
    .endif
    return WALK_CONTINUE
endproc

; ------------------------------------------------------------- arguments ---

proc usage
    eprint "usage: ff [DIR...] [-name GLOB] [-type f|d|l|p|s|c|b] [-size [+|-]N[c|k|M|G]] [-maxdepth N]\n"
    quit 1
endproc

; option_value(i, option) -> rax = argument i, or stop with a message
proc option_value, i, option
    arg qword [i]
    .if rax == 0
        eprint "ff: missing argument to %s\n", qword [option]
        quit 1
    .endif
endproc

; number(text, option) -> rax = the decimal number at text, rdx = the first
; byte after it; stops with a message if there are no digits
proc number, text, option
    parse_udec qword [text]
    .if rdx == [text]
        eprint "ff: %s: not a number: %s\n", qword [option], qword [text]
        quit 1
    .endif
endproc

proc set_type, text
    mov rsi, [text]
    .if byte [rsi + 1] != 0
        jmp .bad
    .endif
    movzx eax, byte [rsi]
    mov ecx, DT_REG
    cmp al, 'f'
    je .ok
    mov ecx, DT_DIR
    cmp al, 'd'
    je .ok
    mov ecx, DT_LNK
    cmp al, 'l'
    je .ok
    mov ecx, DT_FIFO
    cmp al, 'p'
    je .ok
    mov ecx, DT_SOCK
    cmp al, 's'
    je .ok
    mov ecx, DT_CHR
    cmp al, 'c'
    je .ok
    mov ecx, DT_BLK
    cmp al, 'b'
    je .ok
.bad:
    eprint "ff: -type: unknown type: %s (f d l p s c b)\n", qword [text]
    quit 1
.ok:
    mov [want_type], rcx
endproc

proc set_size, text
    uses rbx
    mov rbx, [text]
    mov qword [size_op], '='
    movzx eax, byte [rbx]
    .if eax == '+' || eax == '-'
        mov [size_op], rax
        inc rbx
    .endif
    invoke number, rbx, "-size"
    mov [size_n], rax
    movzx ecx, byte [rdx]
    .if ecx != 0
        .if byte [rdx + 1] != 0
            jmp .bad
        .endif
        .if ecx == 'k'
            shl qword [size_n], 10
        .elseif ecx == 'M'
            shl qword [size_n], 20
        .elseif ecx == 'G'
            shl qword [size_n], 30
        .elseif ecx != 'c'
            jmp .bad
        .endif
    .endif
    return
.bad:
    eprint "ff: -size: bad size: %s (like +10k, -500, 4096c)\n", qword [text]
    quit 1
endproc

; options(i) - read the options from argument i on
proc options, i
    uses rbx, r12
    mov r12, [i]
    .while 1
        arg r12
        .break rax == 0
        mov rbx, rax
        inc r12
        str_eq rbx, "-name"
        .if rax
            invoke option_value, r12, rbx
            mov [name_glob], rax
            inc r12
            .continue
        .endif
        str_eq rbx, "-type"
        .if rax
            invoke option_value, r12, rbx
            invoke set_type, rax
            inc r12
            .continue
        .endif
        str_eq rbx, "-size"
        .if rax
            invoke option_value, r12, rbx
            invoke set_size, rax
            inc r12
            .continue
        .endif
        str_eq rbx, "-maxdepth"
        .if rax
            invoke option_value, r12, rbx
            invoke number, rax, rbx
            .if byte [rdx] != 0
                eprint "ff: -maxdepth: not a number: %s\n", rax
                quit 1
            .endif
            mov [maxdepth], rax
            inc r12
            .continue
        .endif
        .if byte [rbx] == '-'
            eprint "ff: unknown option: %s\n", rbx
        .else
            eprint "ff: put DIR before the options: %s\n", rbx
        .endif
        invoke usage
    .endw
endproc

proc main
    uses rbx, r12
    ; the directories come first: everything up to the first "-..."
    mov r12, 1
    .while 1
        arg r12
        .break rax == 0
        .break byte [rax] == '-'
        inc r12
    .endw
    arg 1
    .if rax
        str_eq rax, "-h"
        mov rbx, rax
        arg 1
        str_eq rax, "--help"
        or rax, rbx
        .if rax
            invoke usage
        .endif
    .endif
    invoke options, r12
    .if r12 == 1
        dir_walk ".", visit, 0
    .else
        mov rbx, 1
        .while rbx u< r12
            arg rbx
            dir_walk rax, visit, 0
            inc rbx
        .endw
    .endif
    invoke flush
    return qword [failed]
endproc

_start:
    args_init
    invoke main
    quit rax
