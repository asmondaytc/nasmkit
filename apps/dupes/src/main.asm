; main.asm - dupes: find files with identical contents
;
;   dupes [options] [DIR|FILE ...]
;
; Prints each group of identical files (most space wasted first) and a
; summary. With -D or -L it also removes the extra copies (deleting them, or
; replacing them with hard links), after showing the plan and asking.
%include "dupes.inc"
%include "debug.inc"

section .bss
roots:   resb Vec_size                  ; folders and files to search
opt_porcelain: resq 1
opt_quiet:     resq 1
opt_verbose:   resq 1
opt_dry:       resq 1
opt_yes:       resq 1
sizebuf: resb 32
sizebuf2: resb 32

section .rodata
usage_text:
    db `usage: dupes [options] [DIR|FILE ...]   (default: the current folder)\n`
    db `  -m SIZE    only files of at least SIZE bytes (suffix k, M, G: 64k); default 1\n`
    db `  -z         include empty files (all empty files are identical)\n`
    db `  -n GLOB    only files whose name matches GLOB ('*.jpg', 'IMG_????.*')\n`
    db `  -d DEPTH   go at most DEPTH folders down (0: only the files named or the top folder)\n`
    db `  -s         skip hidden files and folders (names starting with '.')\n`
    db `  -p         machine-readable: one line per file, "GROUP SIZE PATH"\n`
    db `  -q         only the summary\n`
    db `  -v         also statistics on stderr (files, hard links, bytes read)\n`
    db `  -j N       hash and compare with N threads (default: one per CPU;\n`
    db `             -j 1 for a spinning hard disk, where parallel reads seek)\n`
    db `  --hash H   xxh64 (default, fast) or sha256 (for comparison; same results)\n`
    db `\n`
    db `Removing copies (the plan is always shown first, then you are asked):\n`
    db `  -D         delete the extra copies, keeping one file of each group\n`
    db `  -i         choose on a full screen which copies to delete or link\n`
    db `  -L         replace the extra copies with hard links to the one kept\n`
    db `             (frees the space, every name stays; same file system only)\n`
    db `  -k RULE    which copy to keep: oldest (default), newest, shortest, first\n`
    db `  -K DIR     prefer keeping copies inside DIR (may be given 16 times)\n`
    db `  --dry-run  show the plan and stop\n`
    db `  --yes      do not ask (for scripts)\n`
    db `Just before a copy is removed it is checked again: it must still be the\n`
    db `same file, unchanged since the scan, with the same bytes as the copy\n`
    db `kept. Anything else is left alone.\n`
    db `Files are compared by size, then by a hash of their start, then of all of\n`
    db `their contents, and finally byte by byte. Hard links count as one file.\n`
    db `Symbolic links are not followed. Nothing is changed on disk.\n`
    db `\n`
    db 0

section .text
global _start

usage_error:
    eprint "%s", usage_text
    sys_exit 2

; parse_size(str) -> rax = bytes, or -1 if it is not a size
proc parse_size, str
    uses rbx
    mov rax, [str]
    .if byte [rax] u< '0'
        return -1
    .endif
    .if byte [rax] u> '9'
        return -1
    .endif
    parse_udec qword [str]
    mov rbx, rax
    movzx ecx, byte [rdx]
    .if rcx == 0
        mov rax, rbx
        return
    .endif
    .if byte [rdx + 1] != 0
        return -1
    .endif
    or ecx, 0x20                        ; lower case
    .if rcx == 'k'
        shl rbx, 10
    .elseif rcx == 'm'
        shl rbx, 20
    .elseif rcx == 'g'
        shl rbx, 30
    .else
        return -1
    .endif
    mov rax, rbx
endproc

; parse_rule(str) -> rax = RULE_*, or -1
proc parse_rule, str
    str_eq qword [str], "oldest"
    .if rax != 0
        return RULE_OLDEST
    .endif
    str_eq qword [str], "newest"
    .if rax != 0
        return RULE_NEWEST
    .endif
    str_eq qword [str], "shortest"
    .if rax != 0
        return RULE_SHORTEST
    .endif
    str_eq qword [str], "first"
    .if rax != 0
        return RULE_FIRST
    .endif
    return -1
endproc

; human(n, buf) -> buf = "123 B", "4.5 KiB", "1.2 MiB" ...
proc human, n, buf
    uses rbx, r12
    mov rax, [n]
    .if rax u< 1024
        sprint qword [buf], 32, "%d B", rax
        return
    .endif
    mov rbx, 1024                       ; the unit's size
    xor r12d, r12d                      ; 0 = KiB, 1 = MiB ...
    .while 1
        mov rax, rbx
        shl rax, 10
        .break rax u> qword [n]
        .break r12 >= 3
        mov rbx, rax
        inc r12
    .endw
    ; tenths, rounded: (n * 10 + unit / 2) / unit
    mov rax, [n]
    mov rcx, 10
    mul rcx
    mov rcx, rbx
    shr rcx, 1
    add rax, rcx
    adc rdx, 0
    div rbx
    xor edx, edx
    mov rcx, 10
    div rcx
    lea rcx, [units + r12*4]
    sprint qword [buf], 32, "%d.%d %s", rax, rdx, rcx
endproc

section .rodata
units: db "KiB", 0, "MiB", 0, "GiB", 0, "TiB", 0
section .text

; file_at(group, j) -> rax = address of the j-th file of a group
%macro file_at 2
    mov rax, [%1 + Group.first]
    add rax, %2
    imul rax, File_size
    add rax, [files + Vec.data]
%endmacro

; report() - the groups and the summary on stdout
proc report
    uses rbx, r12, r13, r14, r15
    xor r14d, r14d                      ; extra copies
    xor r15d, r15d                      ; bytes wasted
    xor ebx, ebx                        ; group index
    .while rbx < qword [groups + Vec.len]
        vec_at groups, rbx
        mov r12, rax
        mov rax, [r12 + Group.count]
        dec rax
        add r14, rax
        imul rax, [r12 + Group.size]
        add r15, rax
        .if qword [opt_quiet] == 0
            .if qword [opt_porcelain] == 0
                invoke human, qword [r12 + Group.size], sizebuf
                mov rax, [r12 + Group.count]
                dec rax
                imul rax, [r12 + Group.size]
                invoke human, rax, sizebuf2
                .if rbx != 0
                    print_nl
                .endif
                print "%d identical files, %s each (%s wasted):\n", qword [r12 + Group.count], sizebuf, sizebuf2
            .endif
            xor r13d, r13d
            .while r13 < qword [r12 + Group.total]
                file_at r12, r13
                .if qword [opt_porcelain] != 0
                    .if qword [rax + File.state] != FS_LINK
                        lea rcx, [rbx + 1]
                        print "%d %d %s\n", rcx, qword [r12 + Group.size], qword [rax + File.path]
                    .endif
                .elseif qword [rax + File.state] == FS_LINK
                    print "      also named %s (a hard link: the same file)\n", qword [rax + File.path]
                .else
                    print "  %s\n", qword [rax + File.path]
                .endif
                inc r13
            .endw
        .endif
        inc rbx
    .endw
    .if qword [opt_porcelain] != 0
        return
    .endif
    .if qword [groups + Vec.len] == 0
        mov rax, [files + Vec.len]
        sub rax, [repeats]
        print "No duplicate files (%d files compared).\n", rax
        return
    .endif
    invoke human, r15, sizebuf
    .if qword [opt_quiet] == 0
        print_nl
    .endif
    mov rax, [files + Vec.len]
    sub rax, [repeats]
    print "%d groups of identical files: %d extra copies, %s wasted (%d files compared).\n", qword [groups + Vec.len], r14, sizebuf, rax
endproc

_start:
    args_init
    crash_report
    mov qword [opt_min], 1
    mov qword [opt_depth], -1
    vec_init roots, 8
    vec_init files, File_size
    mov rbx, 1                          ; argument index
    xor r12d, r12d                      ; 1 after "--"
    .while rbx < qword [nk_argc]
        arg rbx
        mov r13, rax
        .if r12 == 0
            .if byte [r13] == '-'
                .if byte [r13 + 1] != 0
                    str_eq r13, "--"
                    .if rax != 0
                        mov r12, 1
                        inc rbx
                        .continue
                    .endif
                    ; options with a value
                    .if byte [r13 + 2] == 0
                        movzx r14d, byte [r13 + 1]
                        .if r14 == 'm'
                            inc rbx
                            arg rbx
                            .if rax == 0
                                jmp usage_error
                            .endif
                            invoke parse_size, rax
                            .if rax < 0
                                jmp usage_error
                            .endif
                            mov [opt_min], rax
                        .elseif r14 == 'n'
                            inc rbx
                            arg rbx
                            .if rax == 0
                                jmp usage_error
                            .endif
                            mov [opt_name], rax
                        .elseif r14 == 'd'
                            inc rbx
                            arg rbx
                            .if rax == 0
                                jmp usage_error
                            .endif
                            invoke parse_size, rax
                            .if rax < 0
                                jmp usage_error
                            .endif
                            mov [opt_depth], rax
                        .elseif r14 == 'k'
                            inc rbx
                            arg rbx
                            .if rax == 0
                                jmp usage_error
                            .endif
                            invoke parse_rule, rax
                            .if rax < 0
                                jmp usage_error
                            .endif
                            mov [opt_rule], rax
                        .elseif r14 == 'K'
                            inc rbx
                            arg rbx
                            .if rax == 0
                                jmp usage_error
                            .endif
                            mov rcx, [nprefer]
                            .if rcx >= MAX_PREFER
                                jmp usage_error
                            .endif
                            mov [opt_prefer + rcx*8], rax
                            inc qword [nprefer]
                        .elseif r14 == 'i'
                            .if qword [opt_mode] != MODE_REPORT
                                jmp usage_error
                            .endif
                            mov qword [opt_mode], MODE_CHOOSE
                        .elseif r14 == 'D'
                            .if qword [opt_mode] != MODE_REPORT
                                jmp usage_error
                            .endif
                            mov qword [opt_mode], MODE_DELETE
                        .elseif r14 == 'L'
                            .if qword [opt_mode] != MODE_REPORT
                                jmp usage_error
                            .endif
                            mov qword [opt_mode], MODE_LINK
                        .elseif r14 == 'j'
                            inc rbx
                            arg rbx
                            .if rax == 0
                                jmp usage_error
                            .endif
                            invoke parse_size, rax
                            .if rax < 0
                                jmp usage_error
                            .endif
                            mov [opt_jobs], rax
                        .elseif r14 == 'z'
                            mov qword [opt_min], 0
                        .elseif r14 == 's'
                            mov qword [opt_hidden], 1
                        .elseif r14 == 'p'
                            mov qword [opt_porcelain], 1
                        .elseif r14 == 'q'
                            mov qword [opt_quiet], 1
                        .elseif r14 == 'v'
                            mov qword [opt_verbose], 1
                        .elseif r14 == 'h'
                            print "%s", usage_text
                            sys_exit 0
                        .else
                            jmp usage_error
                        .endif
                        inc rbx
                        .continue
                    .endif
                    str_eq r13, "--dry-run"
                    .if rax != 0
                        mov qword [opt_dry], 1
                        inc rbx
                        .continue
                    .endif
                    str_eq r13, "--hash"
                    .if rax != 0
                        inc rbx
                        arg rbx
                        .if rax == 0
                            jmp usage_error
                        .endif
                        mov r14, rax
                        str_eq r14, "sha256"
                        .if rax != 0
                            mov qword [opt_sha], 1
                        .else
                            str_eq r14, "xxh64"
                            .if rax == 0
                                jmp usage_error
                            .endif
                        .endif
                        inc rbx
                        .continue
                    .endif
                    str_eq r13, "--yes"
                    .if rax != 0
                        mov qword [opt_yes], 1
                        inc rbx
                        .continue
                    .endif
                    str_eq r13, "--help"
                    .if rax != 0
                        print "%s", usage_text
                        sys_exit 0
                    .endif
                    jmp usage_error
                .endif
            .endif
        .endif
        vec_push roots, r13
        inc rbx
    .endw
    .if qword [opt_porcelain] != 0
        .if qword [opt_quiet] != 0
            jmp usage_error             ; -p and -q do not mix
        .endif
    .endif
    .if qword [opt_mode] != MODE_REPORT
        mov rax, [opt_porcelain]
        or rax, [opt_quiet]
        .if rax != 0
            jmp usage_error             ; the plan is always shown in full
        .endif
    .else
        mov rax, [opt_dry]
        or rax, [opt_yes]
        or rax, [nprefer]
        .if rax != 0
            jmp usage_error             ; only meaningful with -D or -L
        .endif
    .endif
    .if qword [roots + Vec.len] == 0
        lea rax, [dot]
        vec_push roots, rax
    .endif
    xor ebx, ebx
    .while rbx < qword [roots + Vec.len]
        vec_at roots, rbx
        invoke scan_root, qword [rax]
        inc rbx
    .endw
    invoke match_files
    .if qword [opt_mode] == MODE_REPORT
        invoke report
    .elseif qword [groups + Vec.len] == 0
        invoke report                   ; "No duplicate files ..."
    .else
        .if qword [opt_mode] == MODE_CHOOSE
            invoke act_choose, ACT_KEEP     ; nothing marked at first
            invoke choose_ui
            .if rax == 0
                print "Nothing was changed.\n"
                jmp .end
            .endif
        .elseif qword [opt_mode] == MODE_DELETE
            invoke act_choose, ACT_DELETE
        .else
            invoke act_choose, ACT_LINK
        .endif
        invoke act_plan
        .if rax == 0
            print "Nothing was marked: nothing was changed.\n"
            jmp .end
        .endif
        .if qword [opt_dry] != 0
            print "Dry run: nothing was changed.\n"
        .else
            mov rax, [opt_yes]
            .if rax == 0
                invoke confirm
            .endif
            .if rax == 0
                print "Nothing was changed.\n"
            .else
                invoke act_apply
                .if rax != 0
                    inc qword [errors]
                .endif
            .endif
        .endif
    .endif
.end:
    .if qword [opt_verbose] != 0
        mov rax, [files + Vec.len]
        sub rax, [repeats]
        eprint "dupes: %d files, %d extra names (hard links) counted once, %d bytes read, %d errors\n", rax, qword [links], qword [bytes_hashed], qword [errors]
    .endif
    .if qword [errors] != 0
        sys_exit 1
    .endif
    sys_exit 0

section .rodata
dot: db ".", 0
