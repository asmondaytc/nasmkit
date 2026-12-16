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
%include "opts.inc"

%define OUTSZ 65536

opts_begin ff_opts, "ff [DIR...] [-name GLOB] [-type f|d|l|p|s|c|b] [-size [+|-]N[c|k|M|G]] [-maxdepth N]", `Find files: walk the directory trees (default: the current one) and print\nthe paths that pass every test given, in directory order.`
  opts_mode OPTS_OPERANDS_FIRST + OPTS_LONG_ONLY    ; like find: -name, DIRs first
  opts_status 1                                     ; find's status for mistakes
  opt_string 0, "name",     name_glob, "GLOB", `the last part of the path matches GLOB\n(* ? [abc] [!a] \\x)`
  opt_choice 0, "type",     want_type, "f|d|l|p|s|c|b", `f file, d directory, l symbolic link, p fifo,\ns socket, c / b character / block device`
  opt_call   0, "size",     set_size,  "[+|-]N", `bigger than N bytes (+N), smaller (-N), or N;\nsuffixes: c bytes (the default), k KiB, M MiB, G GiB`
  opt_number 0, "maxdepth", maxdepth,  "N", "at most N levels below DIR (0: DIR only)"
opts_end

section .data
newline:   db 10
maxdepth:  dq -1                ; -1: no limit
want_type: dq -1                ; -1: any type (else first an index into
types:     db DT_REG, DT_DIR, DT_LNK, DT_FIFO, DT_SOCK, DT_CHR, DT_BLK  ; these)
size_op:   dq 0                 ; 0: no -size test, else '+', '-' or '='

section .bss
name_glob: resq 1               ; 0: no -name test
size_n:    resq 1
failed:    resq 1               ; 1 once anything went wrong
outlen:    resq 1
outbuf:    resb OUTSZ
namebuf:   resb PATH_MAX
statbuf:   resb STAT_SIZE
reason:    resb 128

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

; set_size(text) -> rax = 0, or the reason it is not a size (for opts.inc)
proc set_size, text
    uses rbx
    mov rbx, [text]
    mov qword [size_op], '='
    movzx eax, byte [rbx]
    .if eax == '+' || eax == '-'
        mov [size_op], rax
        inc rbx
    .endif
    parse_udec rbx
    .if rdx == rbx
        jmp .bad
    .endif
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
    return 0
.bad:
    sprint reason, 128, "'%s' is not a size (like +10k, -500, 4096c)", qword [text]
    return reason
endproc

proc main
    uses rbx
    opts_parse ff_opts                  ; rax = how many DIRs, rdx = them
    mov rbx, rdx
    mov rax, [want_type]
    .if rax != -1
        movzx eax, byte [types + rax]
        mov [want_type], rax
    .endif
    .if qword [rbx] == 0
        dir_walk ".", visit, 0
    .else
        .while qword [rbx] != 0
            dir_walk qword [rbx], visit, 0
            add rbx, 8
        .endw
    .endif
    invoke flush
    return qword [failed]
endproc

_start:
    args_init
    invoke main
    quit rax
