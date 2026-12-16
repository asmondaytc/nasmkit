; main.asm - dupes: find files with identical contents
;
;   dupes [options] [DIR|FILE ...]
;
; Prints each group of identical files (most space wasted first) and a
; summary. With -D or -L it also removes the extra copies (deleting them, or
; replacing them with hard links), after showing the plan and asking.
%include "dupes.inc"
%include "opts.inc"
%include "debug.inc"

; The options: a table read by opts_parse (opts.inc). Most set the
; variables of scan.asm, match.asm and act.asm directly; -k and --hash are
; choices whose index is RULE_* and opt_sha. -D, -i and -L set one flag each
; and _start turns them into opt_mode (only one of them may be given).
opts_begin dupes_opts, "dupes [options] [DIR|FILE ...]", `Find files with identical contents below each DIR (default: the current\nfolder) and report them, most space wasted first.`
  opts_epilog `Without -D, -i or -L nothing is changed on disk. With them the plan is\nalways shown first, then you are asked (unless --yes). Just before a copy\nis removed it is checked again: it must still be the same file, unchanged\nsince the scan, with the same bytes as the copy kept. Anything else is\nleft alone.\nFiles are compared by size, then by a hash of their start, then of all of\ntheir contents, and finally byte by byte. Hard links count as one file.\nSymbolic links are not followed.\nExit status: 0, 1 if a file or folder could not be read, 2 a bad option.`
  opt_size   'm', "min-size",  opt_min, "SIZE", "only files of at least SIZE bytes (10k, 2M, 1G); default 1"
  opt_flag   'z', "empty",     opt_min, "include empty files (all empty files are identical)", 0
  opt_string 'n', "name",      opt_name, "GLOB", "only files whose name matches GLOB ('*.jpg', 'IMG_????.*')"
  opt_number 'd', "depth",     opt_depth, "DEPTH", `go at most DEPTH folders down (0: only the files named\nor those in the folders named)`
  opt_flag   's', "skip-hidden", opt_hidden, "skip hidden files and folders (names starting with '.')"
  opt_flag   'p', "porcelain", opt_porcelain, `machine-readable: one line per file, "GROUP SIZE PATH"`
  opt_flag   'q', "quiet",     opt_quiet, "only the summary"
  opt_flag   'v', "verbose",   opt_verbose, "also statistics on stderr (files, hard links, bytes read)"
  opt_number 'j', "jobs",      opt_jobs, "N", `hash and compare with N threads (default: one per CPU;\n-j 1 for a spinning hard disk, where parallel reads seek)`
  opt_choice 0,   "hash",      opt_sha, "xxh64|sha256", "xxh64 (default, fast) or sha256 (for comparison; same results)"
  opt_flag   'D', "delete",    want_delete, "delete the extra copies, keeping one file of each group"
  opt_flag   'i', "interactive", want_choose, "choose on a full screen which copies to delete or link"
  opt_flag   'L', "link",      want_link, `replace the extra copies with hard links to the one kept\n(frees the space, every name stays; same file system only)`
  opt_choice 'k', "keep",      opt_rule, "oldest|newest|shortest|first", "which copy to keep (default oldest)"
  opt_list   'K', "prefer",    nprefer, opt_prefer, MAX_PREFER, "DIR", "prefer keeping copies inside DIR (up to 16 times)"
  opt_flag   0,   "dry-run",   opt_dry, "show the plan and stop"
  opt_flag   0,   "yes",       opt_yes, "do not ask (for scripts)"
opts_end

section .bss
opt_porcelain: resq 1
opt_quiet:     resq 1
opt_verbose:   resq 1
opt_dry:       resq 1
opt_yes:       resq 1
want_delete:   resq 1                   ; -D, -i, -L: made into opt_mode
want_choose:   resq 1
want_link:     resq 1
nroots:        resq 1                   ; the folders and files to search
roots:         resq 1                   ; (the operands: an array of pointers)
sizebuf: resb 32
sizebuf2: resb 32

section .text
global _start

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
    vec_init files, File_size
    opts_parse dupes_opts               ; rax = how many DIRs, rdx = them
    mov [nroots], rax
    mov [roots], rdx
    ; what the table cannot say: which options go together
    mov rax, [want_delete]
    add rax, [want_choose]
    add rax, [want_link]
    .if rax > 1
        opts_fail "-D, -i and -L do not mix"
    .endif
    .if qword [want_delete] != 0
        mov qword [opt_mode], MODE_DELETE
    .elseif qword [want_choose] != 0
        mov qword [opt_mode], MODE_CHOOSE
    .elseif qword [want_link] != 0
        mov qword [opt_mode], MODE_LINK
    .endif
    .if qword [opt_porcelain] != 0
        .if qword [opt_quiet] != 0
            opts_fail "-p and -q do not mix"
        .endif
    .endif
    .if qword [opt_mode] != MODE_REPORT
        mov rax, [opt_porcelain]
        or rax, [opt_quiet]
        .if rax != 0
            opts_fail "-p and -q do not go with -D, -i or -L (the plan is always shown in full)"
        .endif
    .else
        mov rax, [opt_dry]
        or rax, [opt_yes]
        or rax, [nprefer]
        .if rax != 0
            opts_fail "--dry-run, --yes and -K need -D, -i or -L"
        .endif
    .endif
    .if qword [nroots] == 0
        mov qword [roots], here         ; the current folder
        mov qword [nroots], 1
    .endif
    xor ebx, ebx
    .while rbx < qword [nroots]
        mov rax, [roots]
        invoke scan_root, qword [rax + rbx*8]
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
dot:  db ".", 0
here: dq dot
