; main.asm - dupes, report mode only (-p), for the benchmark: the same
; scan.asm and match.asm as apps/dupes, with a minimal main, so it does
; exactly what the C++ and Python versions do (apps/dupes also has the
; delete/link modes, the full-screen chooser and crash reports).
;   dupes_report [--hash xxh64|sha256] [-j N] -p DIR   (-j 0 / default: all CPUs)
%include "dupes.inc"

section .text
global _start
_start:
    args_init
    mov qword [opt_min], 1
    mov qword [opt_depth], -1
    vec_init files, File_size
    xor r12d, r12d                      ; the folder
    mov rbx, 1
    .while rbx < qword [nk_argc]
        arg rbx
        mov r13, rax
        str_eq r13, "-j"
        .if rax != 0
            inc rbx
            arg rbx
            parse_udec rax
            mov [opt_jobs], rax
            inc rbx
            .continue
        .endif
        str_eq r13, "--hash"
        .if rax != 0
            inc rbx
            arg rbx
            str_eq rax, "sha256"
            mov [opt_sha], rax
        .else
            str_eq r13, "-p"
            .if rax == 0
                mov r12, r13
            .endif
        .endif
        inc rbx
    .endw
    .if r12 == 0
        fail "usage: dupes_report [--hash xxh64|sha256] -p DIR"
    .endif
    invoke scan_root, r12
    invoke match_files
    ; "GROUP SIZE PATH" for every file that is not another name of one
    xor ebx, ebx
    .while rbx < qword [groups + Vec.len]
        vec_at groups, rbx
        mov r12, rax
        xor r13d, r13d
        .while r13 < qword [r12 + Group.total]
            mov rax, [r12 + Group.first]
            add rax, r13
            imul rax, File_size
            add rax, [files + Vec.data]
            .if qword [rax + File.state] != FS_LINK
                lea rcx, [rbx + 1]
                print "%d %d %s\n", rcx, qword [r12 + Group.size], qword [rax + File.path]
            .endif
            inc r13
        .endw
        inc rbx
    .endw
    .if qword [errors] != 0
        sys_exit 1
    .endif
    sys_exit 0
