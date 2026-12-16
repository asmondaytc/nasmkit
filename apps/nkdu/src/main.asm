; main.asm - nkdu: where has the disk space gone?
;
;   nkdu [options] [DIR]
;
; Reads the tree below DIR on all cores, then shows it on a full screen,
; biggest first, to walk through and clean up (see ui.asm). With -o it
; writes a report instead (tab-separated: size, items, path).
%include "nkdu.inc"
%include "opts.inc"
%include "args.inc"
%include "file.inc"
%include "debug.inc"

opts_begin nkdu_opts, "nkdu [options] [DIR]", `Show what uses the disk space below DIR (default: the current directory),\nbiggest first, and browse it on a full screen.`
  opts_operands 0, 1
  opts_epilog `Sizes are the disk space really used (512-byte blocks), like du; with\n--apparent-size the bytes in the files. Hidden files are counted (like du).\nA file with several names (hard links) is counted once, under the name\nthat comes first; symbolic links are counted as links, never followed.\n-e matches the name of a file or directory (not its path); what it matches\nis not counted and not entered.\nThe report (-o) has one line per directory (with -a also per file):\nsize in bytes, entries below it, path; separated by tabs, biggest first.\nKeys: arrows/PgUp/PgDn/Home/End move, Enter or Right opens, Left or\nBackspace goes up, s sorts by name/size, g changes the graph, d deletes\n(after a question), q quits.\nExit status: 0, 1 if something could not be read, 2 a bad option.`
  opt_flag   'x', "one-file-system", opt_xdev, "stay on DIR's file system (mount points are not counted)"
  opt_flag   's', "skip-hidden", opt_hidden, "leave out names starting with '.'"
  opt_list   'e', "exclude", nexclude, excludes, MAX_EXCLUDE, "GLOB", "leave out names matching GLOB ('*.o', 'node_modules'; repeatable)"
  opt_number 'j', "jobs", opt_jobs, "N", "read with N threads (default: one per CPU)", 0, 1024
  opt_flag   0,   "apparent-size", opt_apparent, "count the bytes in the files, not the disk space used"
  opt_string 'o', "output", opt_out, "FILE", "no screen: write the report to FILE ('-' for standard output)"
  opt_flag   'a', "all", opt_all, "with -o: a line for every file too, not only directories"
opts_end

; one line of the report
struc Row
    .size:  resq 1
    .items: resq 1
    .path:  resq 1                      ; heap copy
endstruc

section .bss
opt_out:  resq 1
opt_all:  resq 1
rows:     resb Vec_size
out:      resb NkBuf_size
pathbuf:  resb PATH_MAX

section .rodata
units: db "KiB", 0, "MiB", 0, "GiB", 0, "TiB", 0, "PiB", 0

section .text
global main

; human(n, buf) -> buf = "123 B", "4.5 KiB", "1.2 MiB" ... (32 bytes)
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
        .break r12 >= 4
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
    .if rax >= 1024                     ; 1023.96 KiB rounds to 1.0 MiB
        .if r12 < 4
            inc r12
            mov eax, 1
            xor edx, edx
        .endif
    .endif
    lea rcx, [units + r12*4]
    sprint qword [buf], 32, "%d.%d %s", rax, rdx, rcx
endproc

; collect(node) - a Row for the node and everything below it
proc collect, node
    uses rbx, r12, r13
    mov rbx, [node]
    mov r12, [rbx + Node.kids]
    .if r12 == 0
        .if qword [opt_all] == 0
            return
        .endif
    .endif
    invoke node_path, rbx, pathbuf, PATH_MAX
    lea r13, [rax + 1]
    mem_alloc r13
    mem_copy rax, pathbuf, r13
    mov r13, rax
    vec_add rows
    mov [rax + Row.path], r13
    mov rcx, [rbx + Node.size]
    mov [rax + Row.size], rcx
    mov rcx, [rbx + Node.items]
    mov [rax + Row.items], rcx
    .if r12 == 0
        return
    .endif
    xor r13d, r13d
    .while r13 < qword [r12 + Vec.len]
        mov rax, [r12 + Vec.data]
        invoke collect, qword [rax + r13*8]
        inc r13
    .endw
endproc

; cmp_row(a, b) - biggest first, then by path
proc cmp_row, a, b
    mov rax, [a]
    mov rcx, [b]
    mov rdx, [rcx + Row.size]
    .if rdx u> qword [rax + Row.size]
        return 1
    .endif
    .if rdx u< qword [rax + Row.size]
        return -1
    .endif
    str_cmp qword [rax + Row.path], qword [rcx + Row.path]
endproc

; write_report() -> rax = 0 or -errno: the -o report
proc write_report
    uses rbx
    vec_init rows, Row_size
    invoke collect, qword [top_node]
    vec_sort rows, cmp_row
    xor ebx, ebx
    .while rbx < qword [rows + Vec.len]
        vec_at rows, rbx
        buf_print out, "%u\t%u\t%s\n", qword [rax + Row.size], qword [rax + Row.items], qword [rax + Row.path]
        inc rbx
    .endw
    str_eq qword [opt_out], "-"
    .if rax != 0
        buf_write out, STDOUT
    .else
        write_file qword [opt_out], qword [out + NkBuf.data], qword [out + NkBuf.len]
    .endif
endproc

cfunc main
    args_init_main
    crash_report
    opts_parse nkdu_opts                ; rax = operands (0 or 1)
    mov rbx, dot
    .if rax != 0
        mov rbx, [rdx]
    .endif
    ; the directory: a link to one is followed (only this one)
    file_type rbx
    .if rax < 0
        mov r12, rax
        eprint "nkdu: %s: ", rbx
        mov rax, r12
        eprint_errno
        eprint_lit 10
        mov eax, 1
        cret
    .endif
    .if rax == DT_LNK
        is_dir rbx
        .if rax != 0                    ; "link/" makes the kernel follow it
            strlen rbx
            lea r12, [rax + 2]
            mem_alloc r12
            mov r13, rax
            sprint r13, r12, "%s/", rbx     ; (rax = the length)
            mov rbx, r13
            mov rax, DT_DIR
        .endif
    .endif
    .if rax != DT_DIR
        eprint "nkdu: %s: Not a directory\n", rbx
        mov eax, 1
        cret
    .endif
    invoke scan_tree, rbx, 0
    .if rax == 0
        mov eax, 1
        cret
    .endif
    mov [top_node], rax
    .if qword [opt_out] != 0
        invoke write_report
        .if rax < 0
            mov rbx, rax
            eprint "nkdu: %s: ", qword [opt_out]
            mov rax, rbx
            eprint_errno
            eprint_lit 10
            mov eax, 1
            cret
        .endif
    .else
        invoke browse
    .endif
    xor eax, eax
    .if qword [errors] != 0
        mov eax, 1
    .endif
    cret

section .rodata
dot: db ".", 0
