; seek.asm - search files for a piece of text, on all CPU cores
;
;   seek [options] TEXT [PATH...]
;
;   Prints every line that contains TEXT (plain text, not a pattern) as
;   PATH:LINE:text, like grep -rnF. Folders are searched all the way down
;   by several threads at once (dir_walk_parallel), and each file with
;   SIMD (mem_find). With no PATH: the current folder, or standard input
;   if that is a pipe or a file.
;
;   Every file's lines come out together, files in no fixed order (-j 1:
;   in folder order, one file after another, like grep -r). Hidden files
;   and folders (names starting with '.') are skipped unless -. is given;
;   symbolic links inside folders are not followed (a PATH that is a link
;   is, as with grep -r). A file with a NUL byte
;   in its first 8 KiB counts as binary: instead of its lines,
;   "PATH: binary file matches" (unless -a).
;
;   Exit status: 0 something found, 1 nothing found, 2 an error (a file or
;   folder that could not be read, a bad option); with -q, 0 as soon as
;   something is found.

%include "fmt.inc"
%include "dir.inc"
%include "thread.inc"
%include "args.inc"
%include "opts.inc"
%include "regex.inc"
%include "heap.inc"
%include "debug.inc"

%define BUFSZ     (256 * 1024)  ; files up to this size are read, bigger
                                ; ones mapped into memory
%define OUTSZ     (64 * 1024)   ; output buffered per file
%define BINCHECK  8192          ; a NUL in the first 8 KiB: binary
%define MAXGLOBS  16
%define TCGETS    0x5401

struc Out                       ; one file's output, on the searching
  .len:    resq 1               ; thread's stack
  .locked: resq 1               ; 1: holds out_lock (too much for .data)
  .data:   resb OUTSZ
endstruc

opts_begin seek_opts, "seek [options] TEXT [PATH...]", `Print the lines that contain TEXT (plain text, or with -E a regular\nexpression) in the files below each PATH (default: the current folder, or standard input if it is\na pipe or a file), as PATH:LINE:text.`
  opts_operands 1, -1                   ; TEXT
  opts_epilog `Colors when the output is a terminal, unless NO_COLOR is set.\nExit status: 0 found, 1 not found, 2 error.`
  opt_flag   'E', "regex",       opt_regex,  `TEXT is a regular expression (grep -E syntax: . [a-z] \\d \\w\n\\b ^ $ ( | ) * + ? {n,m} ...)`
  opt_flag   'i', "ignore-case", opt_nocase, "ignore the case of ASCII letters"
  opt_flag   'w', "word",        opt_word,   "whole words only (no letter, digit or _ just before or after)"
  opt_flag   'l', "files-with-matches", opt_names, "only the names of the files with a match"
  opt_flag   'c', "count",       opt_counts, "only PATH:COUNT, the number of matching lines per file"
  opt_flag   'q', "quiet",       opt_quiet,  "print nothing; exit status 0 at the first match"
  opt_flag   'N', "no-line-number", opt_nonum, "no line numbers"
  opt_list   'g', "glob",        nglobs, globs, MAXGLOBS, "GLOB", `only files whose name matches GLOB, e.g. -g '*.asm'\n(up to 16 times: any of them)`
  opt_flag   '.', "hidden",      opt_hidden, "also hidden files and folders (names starting with .)"
  opt_flag   'a', "text",        opt_text,   "binary files too, as text"
  opt_number 'j', "jobs",        opt_jobs, "N", "N threads (default: one per CPU; -j 1: folder order)"
opts_end

section .data
c_path:  db 27, "[35m"
c_num:   db 27, "[32m"
c_match: db 27, "[1;31m"
c_off:   db 27, "[0m"
binmsg:  db ": binary file matches", 10
binmsg_len equ $ - binmsg
stdin_name: db "(standard input)", 0
dot:     db ".", 0

section .bss
needle:     resq 1
nlen:       resq 1
opt_regex:  resq 1          ; -E
regex:      resq 1          ; the compiled pattern (shared by the threads)
opt_nocase: resq 1
opt_word:   resq 1
opt_names:  resq 1
opt_counts: resq 1
opt_quiet:  resq 1
opt_nonum:  resq 1
opt_hidden: resq 1
opt_text:   resq 1
opt_jobs:   resq 1
globs:      resq MAXGLOBS
nglobs:     resq 1
color:      resq 1          ; 1: colors on
show_path:  resq 1          ; 1: PATH: before each line
strip:      resq 1          ; bytes to drop from paths ("./" of the default)
found:      resq 1          ; 1 once anything matched
stop:       resq 1          ; 1: -q found something, stop everything
errors:     resq 1
paths:      resq 1          ; how many PATH arguments
pathv:      resq 1          ; and where (the operands after TEXT)
out_lock:   resd 1          ; one file's output at a time on stdout
err_lock:   resd 1          ; one error line at a time on stderr

section .text
global _start

; ---- output --------------------------------------------------------------

; write_all(fd, buf, len) - all of it, or exit 2 (stdout closed, disk full)
proc write_all, fd, buf, len
    .while qword [len] > 0
        sys_write qword [fd], qword [buf], qword [len]
        .if rax == -EINTR
            .continue
        .endif
        .if rax <= 0
            sys_exit 2
        .endif
        add [buf], rax
        sub [len], rax
    .endw
endproc

; out_drain(o) - the buffer is full: from now on this file's output goes
; straight to stdout, so take the lock until out_end
proc out_drain, o
    uses rbx
    mov rbx, [o]
    .if qword [rbx + Out.locked] == 0
        mutex_lock out_lock
        mov qword [rbx + Out.locked], 1
    .endif
    lea rax, [rbx + Out.data]
    invoke write_all, 1, rax, qword [rbx + Out.len]
    mov qword [rbx + Out.len], 0
endproc

; out_end(o) - this file is done: write what is left as one piece
proc out_end, o
    uses rbx
    mov rbx, [o]
    .if qword [rbx + Out.len] == 0 && qword [rbx + Out.locked] == 0
        return
    .endif
    .if qword [rbx + Out.locked] == 0
        mutex_lock out_lock
    .endif
    lea rax, [rbx + Out.data]
    invoke write_all, 1, rax, qword [rbx + Out.len]
    mov qword [rbx + Out.len], 0
    mov qword [rbx + Out.locked], 0
    mutex_unlock out_lock
endproc

; out_put(o, ptr, len) - add bytes
proc out_put, o, ptr, len
    uses rbx, r12, r13
    mov rbx, [o]
    mov r12, [ptr]
    mov r13, [len]
    .while r13 > 0
        mov rcx, OUTSZ
        sub rcx, [rbx + Out.len]
        .if rcx == 0
            invoke out_drain, rbx
            .continue
        .endif
        .if rcx > r13
            mov rcx, r13
        .endif
        push rcx
        push rcx
        mov rdi, [rbx + Out.len]
        lea rdi, [rbx + Out.data + rdi]
        mem_copy rdi, r12, rcx
        pop rcx
        pop rcx
        add [rbx + Out.len], rcx
        add r12, rcx
        sub r13, rcx
    .endw
endproc

; out_byte(o, byte)
proc out_byte, o, value
    mov rcx, [o]
    mov rax, [rcx + Out.len]
    .if rax == OUTSZ
        invoke out_drain, rcx
        mov rcx, [o]
        mov rax, [rcx + Out.len]
    .endif
    mov dl, [value]
    mov [rcx + Out.data + rax], dl
    inc qword [rcx + Out.len]
endproc

; out_str(o, s) - a NUL-terminated string
proc out_str, o, s
    strlen qword [s]
    invoke out_put, qword [o], qword [s], rax
endproc

; out_num(o, n) - n in decimal
proc out_num, o, n
    local digits:24
    lea rcx, [digits + 24]              ; filled from the end
    mov rax, [n]
    mov r8d, 10
    .repeat
        xor edx, edx
        div r8
        add dl, '0'
        dec rcx
        mov [rcx], dl
    .until rax == 0
    lea rdx, [digits + 24]
    sub rdx, rcx
    invoke out_put, qword [o], rcx, rdx
endproc

; out_color(o, code, len) - an escape sequence, if colors are on
proc out_color, o, code, len
    .if qword [color] != 0
        invoke out_put, qword [o], qword [code], qword [len]
    .endif
endproc

; out_prefix(o, name, line) - "PATH:" and "LINE:" as wanted
proc out_prefix, o, name, line
    .if qword [show_path] != 0
        invoke out_color, qword [o], c_path, 5
        invoke out_str, qword [o], qword [name]
        invoke out_color, qword [o], c_off, 4
        invoke out_byte, qword [o], ':'
    .endif
    .if qword [opt_nonum] == 0
        invoke out_color, qword [o], c_num, 5
        invoke out_num, qword [o], qword [line]
        invoke out_color, qword [o], c_off, 4
        invoke out_byte, qword [o], ':'
    .endif
endproc

; ---- searching ---------------------------------------------------------------

; is_word_byte(b) -> rax = 1 for letters, digits, '_' and bytes >= 128
; (parts of UTF-8 letters)
proc is_word_byte, value
    movzx eax, byte [value]
    .if eax >= 128 || eax == '_'
        return 1
    .endif
    mov ecx, eax
    sub ecx, '0'
    .if ecx u<= 9
        return 1
    .endif
    or eax, 32
    sub eax, 'a'
    .if eax u<= 25
        return 1
    .endif
    return 0
endproc

; next_match(from, end, start) -> rax = the next copy of the needle in
; [from, end) that counts (-w: a whole word; `start` = where the buffer
; begins, for the byte before), or 0; rdx = its length
proc next_match, from, end, start
    uses rbx, r12
    mov rbx, [from]
    .loop:
        mov rcx, [end]
        sub rcx, rbx
        .if qword [opt_nocase] != 0
            mem_find_nocase rbx, rcx, qword [needle], qword [nlen]
        .else
            mem_find rbx, rcx, qword [needle], qword [nlen]
        .endif
        mov rdx, [nlen]
        .if rax == 0 || qword [opt_word] == 0
            return
        .endif
        mov r12, rax
        ; -w: no word byte just before or just after
        .if r12 != qword [start]
            movzx eax, byte [r12 - 1]
            invoke is_word_byte, rax
            .if rax != 0
                lea rbx, [r12 + 1]
                jmp .loop
            .endif
        .endif
        mov rax, r12
        add rax, [nlen]
        .if rax != qword [end]
            movzx eax, byte [rax]
            invoke is_word_byte, rax
            .if rax != 0
                lea rbx, [r12 + 1]
                jmp .loop
            .endif
        .endif
        mov rax, r12
        mov rdx, [nlen]
endproc

; re_match(ls, le, from) -> rax = the first match of the pattern in the
; line [ls, le) that starts at `from` or later and counts (-w: no word byte
; just before or after it, as grep -w), or 0;
; rdx = its length. The bytes before `from` still count for ^ and \b.
proc re_match, ls, le, from
    uses rbx, r12, r13
    mov rbx, [from]
    sub rbx, [ls]                       ; offset in the line
    mov r13, [le]
    sub r13, [ls]                       ; the line's length
    .loop:
        .if rbx u> r13
            return 0
        .endif
        regex_search_from qword [regex], qword [ls], r13, rbx
        .if rax != 1
            return 0
        .endif
        mov r12, rdx                    ; match start (offset)
        sub rcx, rdx
        mov rbx, rcx                    ; (its length, for now)
        .if qword [opt_word] != 0
            .if r12 != 0
                mov rax, [ls]
                movzx eax, byte [rax + r12 - 1]
                invoke is_word_byte, rax
                .if rax != 0
                    jmp .next
                .endif
            .endif
            lea rax, [r12 + rbx]
            .if rax != r13
                add rax, [ls]
                movzx eax, byte [rax]
                invoke is_word_byte, rax
                .if rax != 0
                    jmp .next
                .endif
            .endif
        .endif
        mov rdx, rbx
        mov rax, [ls]
        add rax, r12
        return
    .next:
        lea rbx, [r12 + 1]              ; try again from the next byte
        jmp .loop
endproc

; line_match(ls, le, from) -> rax = the next match in [from, le) of the
; line starting at ls (either mode), or 0; rdx = its length
proc line_match, ls, le, from
    .if qword [regex] != 0
        invoke re_match, qword [ls], qword [le], qword [from]
    .else
        invoke next_match, qword [from], qword [le], qword [ls]
    .endif
endproc

; show_line(o, ls, le, m) - the line [ls, le) with every match in it
; marked (the first one at m), then a newline
proc show_line, o, ls, le, m, mlen
    uses rbx, r12, r13
    .if qword [color] == 0
        mov rcx, [le]
        sub rcx, [ls]
        invoke out_put, qword [o], qword [ls], rcx
        invoke out_byte, qword [o], 10
        return
    .endif
    mov rbx, [ls]                       ; printed up to here
    mov r12, [m]
    mov r13, [mlen]
    .while r12 != 0
        .break r13 == 0                 ; an empty match: nothing to mark
        mov rcx, r12
        sub rcx, rbx
        invoke out_put, qword [o], rbx, rcx
        invoke out_color, qword [o], c_match, 7
        invoke out_put, qword [o], r12, r13
        invoke out_color, qword [o], c_off, 4
        lea rbx, [r12 + r13]
        invoke line_match, qword [ls], qword [le], rbx
        mov r12, rax
        mov r13, rdx
    .endw
    mov rcx, [le]
    sub rcx, rbx
    invoke out_put, qword [o], rbx, rcx
    invoke out_byte, qword [o], 10
endproc

; search(o, name, buf, len) - search one file's bytes; name = what to
; print for it. Sets found (and stop for -q).
proc search, o, name, buf, len
    uses rbx, r12, r13, r14, r15
    local endp, counted, lineno, nmatch, binary, mlen
    mov rax, [buf]
    add rax, [len]
    mov [endp], rax
    mov qword [nmatch], 0
    mov qword [binary], 0
    .if qword [opt_text] == 0 && qword [opt_names] == 0 && qword [opt_counts] == 0 && qword [opt_quiet] == 0
        mov rcx, [len]
        .if rcx > BINCHECK
            mov rcx, BINCHECK
        .endif
        mem_chr qword [buf], rcx, 0
        .if rax != 0
            mov qword [binary], 1
        .endif
    .endif
    mov rbx, [buf]                      ; where the search goes on
    mov r15, rbx                        ; start of the line rbx is in
    mov rax, [buf]
    mov [counted], rax                  ; newlines counted up to here
    mov qword [lineno], 1
    .loop:
        .if qword [regex] != 0
            ; -E: the next matching line [r13, r14), then its first match
            mov rcx, [endp]
            sub rcx, rbx
            regex_find_line qword [regex], rbx, rcx
            .if rax != 1
                jmp .done
            .endif
            lea r13, [rbx + rdx]
            lea r14, [rbx + rcx]
            invoke re_match, r13, r14, r13
            .if rax == 0                ; (-w: no match there counts)
                lea rbx, [r14 + 1]
                mov r15, rbx
                .if rbx u< qword [endp]
                    jmp .loop
                .endif
                jmp .done
            .endif
            mov r12, rax
            mov [mlen], rdx
            jmp .found
        .endif
        invoke next_match, rbx, qword [endp], qword [buf]
        .if rax == 0
            jmp .done
        .endif
        mov r12, rax                    ; the match
        mov [mlen], rdx
        ; the line around it: [r13, r14)
        mov rcx, r12
        sub rcx, r15
        mem_rchr r15, rcx, 10
        .if rax != 0
            lea r13, [rax + 1]
        .else
            mov r13, r15
        .endif
        mov rcx, [endp]
        sub rcx, r12
        mem_chr r12, rcx, 10
        .if rax != 0
            mov r14, rax
        .else
            mov r14, [endp]
        .endif
    .found:
        atomic_store found, 1
        inc qword [nmatch]
        .if qword [opt_quiet] != 0
            atomic_store stop, 1
            jmp .done
        .endif
        .if qword [opt_names] != 0 || qword [binary] != 0
            jmp .done                   ; one match is enough
        .endif
        .if qword [opt_counts] == 0
            .if qword [opt_nonum] == 0
                mov rcx, r13
                sub rcx, [counted]
                mem_count qword [counted], rcx, 10
                add [lineno], rax
                mov [counted], r13
            .endif
            invoke out_prefix, qword [o], qword [name], qword [lineno]
            invoke show_line, qword [o], r13, r14, r12, qword [mlen]
        .endif
        lea rbx, [r14 + 1]              ; on after this line
        mov r15, rbx
        .if rbx u< qword [endp]
            jmp .loop
        .endif
    .done:
    .if qword [nmatch] == 0 || qword [opt_quiet] != 0
        return
    .endif
    .if qword [opt_names] != 0
        invoke out_color, qword [o], c_path, 5
        invoke out_str, qword [o], qword [name]
        invoke out_color, qword [o], c_off, 4
        invoke out_byte, qword [o], 10
    .elseif qword [opt_counts] != 0
        .if qword [show_path] != 0
            invoke out_color, qword [o], c_path, 5
            invoke out_str, qword [o], qword [name]
            invoke out_color, qword [o], c_off, 4
            invoke out_byte, qword [o], ':'
        .endif
        invoke out_num, qword [o], qword [nmatch]
        invoke out_byte, qword [o], 10
    .elseif qword [binary] != 0
        invoke out_str, qword [o], qword [name]
        invoke out_put, qword [o], binmsg, binmsg_len
    .endif
endproc

; complain(path, -errno) - "seek: PATH: reason" on stderr
proc complain, path, err
    mutex_lock err_lock
    eprint "seek: %s: ", qword [path]
    mov rax, [err]
    eprint_errno
    eprint_lit 10
    inc qword [errors]
    mutex_unlock err_lock
endproc

; search_file(path, name) - open, read or map, search, close
proc search_file, path, name
    uses rbx, r12, r13
    local o:Out_size, st:STAT_SIZE, buf:BUFSZ
    mov qword [o + Out.len], 0
    mov qword [o + Out.locked], 0
    sys_open qword [path], O_RDONLY | O_CLOEXEC
    .if rax < 0
        invoke complain, qword [path], rax
        return
    .endif
    mov rbx, rax                        ; fd
    lea rax, [st]
    sys_fstat rbx, rax
    mov r12, [st + st_size]
    .if r12 < BUFSZ                     ; small: read it (to the end, as
        xor r13d, r13d                  ; long as it fits)
        .while r13 < BUFSZ
            lea rsi, [buf + r13]
            mov rdx, BUFSZ
            sub rdx, r13
            sys_read rbx, rsi, rdx
            .if rax == -EINTR
                .continue
            .endif
            .if rax < 0
                invoke complain, qword [path], rax
                jmp .close
            .endif
            .break rax == 0
            add r13, rax
        .endw
        .if r13 < BUFSZ                 ; (else it grew: map it below)
            lea rax, [o]
            lea rcx, [buf]
            invoke search, rax, qword [name], rcx, r13
            jmp .close
        .endif
        lea rax, [st]                   ; its size now
        sys_fstat rbx, rax
        mov r12, [st + st_size]
    .endif
    sys_mmap 0, r12, PROT_READ, MAP_PRIVATE, rbx, 0
    .if rax < 0
        invoke complain, qword [path], rax
        jmp .close
    .endif
    mov r13, rax
    lea rax, [o]
    invoke search, rax, qword [name], r13, r12
    sys_munmap r13, r12
    .close:
    sys_close rbx
    lea rax, [o]
    invoke out_end, rax
endproc

; on_entry(path, type, depth, ctx) - the walk's callback (several threads)
proc on_entry, path, type, depth, ctx
    uses rbx
    .if qword [stop] != 0
        return WALK_STOP
    .endif
    mov rax, [type]
    .if rax < 0
        invoke complain, qword [path], rax
        return WALK_CONTINUE
    .endif
    .if qword [opt_hidden] == 0 && qword [depth] > 0
        path_base qword [path]
        .if byte [rax] == '.'
            .if qword [type] == DT_DIR
                return WALK_SKIP
            .endif
            return WALK_CONTINUE
        .endif
    .endif
    .if qword [type] != DT_REG
        return WALK_CONTINUE            ; folders go on; links, devices: no
    .endif
    .if qword [nglobs] != 0
        path_base qword [path]
        mov rbx, rax
        xor ecx, ecx
        .repeat
            push rcx
            push rcx
            glob_match qword [globs + rcx*8], rbx
            pop rcx
            pop rcx
            .break rax != 0
            inc rcx
        .until rcx == qword [nglobs]
        .if rax == 0
            return WALK_CONTINUE
        .endif
    .endif
    mov rax, [path]
    add rax, [strip]
    invoke search_file, qword [path], rax
    .if qword [stop] != 0
        return WALK_STOP
    .endif
    return WALK_CONTINUE
endproc

; search_path(path) - a file, or a folder and everything below it (a
; link to a folder given here is followed, like grep -r: walked as "LINK/")
proc search_path, path
    uses rbx
    local slashed:PATH_MAX
    file_type qword [path]
    .if rax < 0
        invoke complain, qword [path], rax
        return
    .endif
    mov rbx, rax
    .if rbx == DT_LNK
        is_dir qword [path]
        .if rax != 0
            lea rbx, [slashed]
            str_copy rbx, qword [path], PATH_MAX - 1
            .if rax u>= PATH_MAX - 1
                invoke complain, qword [path], -ENAMETOOLONG
                return
            .endif
            mov word [rbx + rax], '/'   ; and the NUL
            mov [path], rbx
            mov rbx, DT_DIR
        .endif
    .endif
    .if rbx != DT_DIR
        invoke search_file, qword [path], qword [path]
        return
    .endif
    .if qword [opt_jobs] == 1
        dir_walk qword [path], on_entry, 0
    .else
        dir_walk_parallel qword [path], on_entry, 0, qword [opt_jobs]
    .endif
endproc

; search_stdin() - read all of standard input, then search it
proc search_stdin
    uses rbx, r12, r13
    local o:Out_size
    mov qword [o + Out.len], 0
    mov qword [o + Out.locked], 0
    mov r12, 1 << 20                    ; room
    mem_alloc r12
    mov rbx, rax
    xor r13d, r13d                      ; bytes read
    .repeat
        .if r13 == r12
            shl r12, 1
            mem_realloc rbx, r12
            .if rax == 0
                fail "seek: standard input: out of memory"
            .endif
            mov rbx, rax
        .endif
        lea rsi, [rbx + r13]
        mov rdx, r12
        sub rdx, r13
        sys_read STDIN, rsi, rdx
        .if rax == -EINTR
            .continue
        .endif
        .if rax < 0
            invoke complain, stdin_name, rax
            .break
        .endif
        add r13, rax
    .until rax == 0
    lea rax, [o]
    invoke search, rax, stdin_name, rbx, r13
    lea rax, [o]
    invoke out_end, rax
endproc

_start:
    args_init
    crash_report
    opts_parse seek_opts                ; rax = operands: TEXT [PATH...]
    dec rax
    mov [paths], rax
    mov rax, [rdx]
    mov [needle], rax
    add rdx, 8
    mov [pathv], rdx
    strlen qword [needle]
    mov [nlen], rax
    .if rax == 0
        opts_fail "the text to search for is empty"
    .endif
    .if qword [opt_regex] != 0
        xor ebx, ebx
        .if qword [opt_nocase] != 0
            mov ebx, REGEX_ICASE
        .endif
        regex_compile qword [needle], rbx
        .if rax == 0
            mov rbx, rdx                ; the message
            mov r12, rcx                ; where in the pattern
            eprint "seek: bad pattern: %s (at byte %d of %s)\n", rbx, r12, qword [needle]
            sys_exit 2
        .endif
        mov [regex], rax
    .endif

    ; colors: a terminal, and NO_COLOR not set
    sub rsp, 64
    mov rbx, rsp
    sys_ioctl 1, TCGETS, rbx
    add rsp, 64
    .if rax == 0
        env_get "NO_COLOR"
        .if rax == 0 || byte [rax] == 0
            mov qword [color], 1
        .endif
    .endif

    .if qword [paths] == 0
        ; standard input if it is a pipe or a file, else the current folder
        sub rsp, STAT_SIZE
        mov rbx, rsp
        sys_fstat STDIN, rbx
        mov ecx, [rsp + st_mode]
        add rsp, STAT_SIZE
        and ecx, 0xf000                 ; the file type
        .if rax != 0
            xor ecx, ecx
        .endif
        .if ecx == 0x1000 || ecx == 0x8000  ; a pipe or a file
            invoke search_stdin
        .else
            mov qword [show_path], 1
            mov qword [strip], 2        ; "./x" is shown as "x"
            invoke search_path, dot
        .endif
    .else
        ; PATH: in front unless the one PATH is a file
        mov qword [show_path], 1
        mov r14, [pathv]
        .if qword [paths] == 1
            is_dir qword [r14]
            .if rax == 0
                mov qword [show_path], 0
            .endif
        .endif
        .while qword [r14] != 0
            .break qword [stop] != 0
            invoke search_path, qword [r14]
            add r14, 8
        .endw
    .endif

    .if qword [found] != 0 && qword [opt_quiet] != 0
        sys_exit 0
    .endif
    .if qword [errors] != 0
        sys_exit 2
    .endif
    .if qword [found] == 0
        sys_exit 1
    .endif
    sys_exit 0
