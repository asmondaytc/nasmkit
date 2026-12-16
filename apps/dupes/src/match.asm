; match.asm - from all files to groups of identical ones
;
; Cheapest test first: equal size, then an equal hash of the first 4 KiB,
; then an equal hash of the whole file, and finally a byte-by-byte
; comparison, so a hash collision can never put two different files in one
; group. Each step sorts all files by (state, size, h1, h2) and looks at
; runs of equal keys; a file alone in its run cannot have a copy.
%include "dupes.inc"

%define BUFSZ 65536

section .bss
groups:       resb Vec_size             ; Group items, most space wasted first
links:        resq 1                    ; extra names of the same file (hard links)
repeats:      resq 1                    ; paths found twice (ignored)
bytes_hashed: resq 1
ngroups:      resq 1
opt_sha:      resq 1                    ; --hash sha256: SHA-256 instead of xxh64
opt_jobs:     resq 1                    ; -j: threads (0 = one per CPU)
work:         resb Vec_size             ; the jobs of one step (parallel_for)

section .text

; ---- comparisons for vec_sort (arguments are item addresses) ----------------

; by device and inode, then by path: hard links of one file end up together
proc cmp_inode, a, b
    mov rcx, [a]
    mov rdx, [b]
    mov rax, [rcx + File.dev]
    mov r8, [rdx + File.dev]
    .if rax u< r8
        return -1
    .elseif rax u> r8
        return 1
    .endif
    mov rax, [rcx + File.ino]
    mov r8, [rdx + File.ino]
    .if rax u< r8
        return -1
    .elseif rax u> r8
        return 1
    .endif
    str_cmp qword [rcx + File.path], qword [rdx + File.path]
endproc

; by state (candidates first), size, h1, h2
proc cmp_key, a, b
    mov rcx, [a]
    mov rdx, [b]
    %assign off File.state
    %rep 4
        mov rax, [rcx + off]
        mov r8, [rdx + off]
        .if rax u< r8
            return -1
        .elseif rax u> r8
            return 1
        .endif
        %if off == File.state
            %assign off File.size
        %elif off == File.size
            %assign off File.h1
        %else
            %assign off File.h2
        %endif
    %endrep
    return 0
endproc

; by group (files in no group last, in any order: they are never shown),
; then by the first name's path (so a file's hard links follow it), the
; first name before the others, then path
proc cmp_group, a, b
    mov rcx, [a]
    mov rdx, [b]
    mov rax, [rcx + File.group]
    mov r8, [rdx + File.group]
    dec rax                             ; group 0 becomes the largest number
    dec r8
    .if rax u< r8
        return -1
    .elseif rax u> r8
        return 1
    .endif
    .if r8 == -1                        ; both in no group: never shown,
        return 0                        ; their order does not matter
    .endif
    push rcx
    push rdx
    str_cmp qword [rcx + File.prim], qword [rdx + File.prim]
    pop rdx
    pop rcx
    .if rax != 0
        return
    .endif
    mov rax, [rcx + File.state]
    mov r8, [rdx + File.state]
    .if rax u< r8                       ; FS_CANDIDATE/UNIQUE before FS_LINK
        return -1
    .elseif rax u> r8
        return 1
    .endif
    str_cmp qword [rcx + File.path], qword [rdx + File.path]
endproc

; groups: most bytes wasted first, then by the first file's path
proc cmp_waste, a, b
    uses rbx, r12
    mov rcx, [a]
    mov rdx, [b]
    mov rax, [rcx + Group.count]
    dec rax
    imul rax, [rcx + Group.size]
    mov r8, [rdx + Group.count]
    dec r8
    imul r8, [rdx + Group.size]
    .if rax u> r8
        return -1
    .elseif rax u< r8
        return 1
    .endif
    mov rbx, [files + Vec.data]
    mov rax, [rcx + Group.first]
    imul rax, File_size
    mov r12, [rbx + rax + File.path]
    mov rax, [rdx + Group.first]
    imul rax, File_size
    str_cmp r12, qword [rbx + rax + File.path]
endproc

; ---- helpers -----------------------------------------------------------------

; file_ptr(i) -> rax = address of files[i]
%macro file_ptr 1
    mov rax, %1
    imul rax, File_size
    add rax, [files + Vec.data]
%endmacro

; run_end(i) -> rax = the first index after i whose candidate key differs
;   from files[i] in the fields up to and including KEYEND (an offset)
proc run_end, i, keyend
    uses rbx, r12, r13
    mov rbx, [i]
    file_ptr rbx
    mov r12, rax                        ; the run's first file
    mov r13, [files + Vec.len]
    inc rbx
    .while rbx < r13
        file_ptr rbx
        .break qword [rax + File.state] != FS_CANDIDATE
        mov rcx, [rax + File.size]
        .break rcx != qword [r12 + File.size]
        .if qword [keyend] >= File.h1
            mov rcx, [rax + File.h1]
            .break rcx != qword [r12 + File.h1]
        .endif
        .if qword [keyend] >= File.h2
            mov rcx, [rax + File.h2]
            .break rcx != qword [r12 + File.h2]
        .endif
        inc rbx
    .endw
    mov rax, rbx
endproc

; complain(path, -errno) - report a file that could not be read
proc complain, path, err
    eprint "dupes: %s: ", qword [path]
    mov rax, [err]
    eprint_errno
    eprint_lit 10
    inc qword [errors]
endproc

; read_full(fd, buf, n) -> rax = bytes read (less than n only at the end of
;   the file), or -errno
proc read_full, fd, buf, n
    uses rbx
    xor ebx, ebx
    .while rbx < qword [n]
        mov rcx, [buf]
        add rcx, rbx
        mov rdx, [n]
        sub rdx, rbx
        sys_read qword [fd], rcx, rdx
        .if rax == -EINTR
            .continue
        .endif
        .if rax < 0
            return
        .endif
        .break rax == 0
        add rbx, rax
    .endw
    mov rax, rbx
endproc

; same_content(a, b) -> rax = 1 if the two files have the same bytes,
;   0 if not, -errno if one could not be read (rdx = its path)
proc same_content, pa, pb
    uses rbx, r12, r13
    local result, bad, bufa:BUFSZ, bufb:BUFSZ  ; its own buffers: threads
    mov qword [result], 1
    sys_open qword [pa], O_RDONLY, 0
    .if rax < 0
        mov rdx, [pa]
        return
    .endif
    mov r12, rax
    sys_open qword [pb], O_RDONLY, 0
    .if rax < 0
        mov rbx, rax
        sys_close r12
        mov rax, rbx
        mov rdx, [pb]
        return
    .endif
    mov r13, rax
    .while 1
        lea rcx, [bufa]
        invoke read_full, r12, rcx, BUFSZ
        mov rbx, rax
        .if rax < 0
            mov [result], rax
            mov rax, [pa]
            mov [bad], rax
            .break
        .endif
        lea rcx, [bufb]
        invoke read_full, r13, rcx, BUFSZ
        .if rax < 0
            mov [result], rax
            mov rax, [pb]
            mov [bad], rax
            .break
        .endif
        .if rax != rbx                  ; one is longer (changed meanwhile)
            mov qword [result], 0
            .break
        .endif
        .break rbx == 0                 ; both ended together: equal
        lea rcx, [bufa]
        lea rdx, [bufb]
        mem_eq rcx, rdx, rbx
        .if rax == 0
            mov qword [result], 0
            .break
        .endif
    .endw
    sys_close r12
    sys_close r13
    mov rax, [result]
    mov rdx, [bad]
endproc

; sha_head(path) -> rax = 0 or -errno, rdx = the first 8 bytes of the
;   SHA-256 of the file's first HEAD_BYTES (--hash sha256)
proc sha_head, path
    uses rbx, r12
    local head:HEAD_BYTES, dg:32
    sys_open qword [path], O_RDONLY, 0
    .if rax < 0
        return
    .endif
    mov rbx, rax
    lea rcx, [head]
    invoke read_full, rbx, rcx, HEAD_BYTES
    mov r12, rax
    sys_close rbx
    .if r12 < 0
        mov rax, r12
        return
    .endif
    lea rcx, [head]
    lea rdx, [dg]
    sha256 rcx, r12, rdx
    xor eax, eax
    mov rdx, [dg]
endproc

; hash_one(k, which) - a parallel_for job: hash file work[k]; which = 1:
;   the first HEAD_BYTES (h1), 2: the whole file (h2). An error is kept in
;   File.err and reported after the step (threads print nothing)
proc hash_one, k, which
    uses rbx, r12
    local dg:32
    mov rax, [k]
    mov rcx, [work + Vec.data]
    mov rbx, [rcx + rax*8]              ; the file's index
    file_ptr rbx
    mov r12, rax
    .if qword [which] == 1
        mov rcx, HEAD_BYTES
        mov rax, [r12 + File.size]
        .if rax u< rcx
            mov rcx, rax
        .endif
        atomic_add bytes_hashed, rcx
        .if qword [opt_sha] != 0
            invoke sha_head, qword [r12 + File.path]
        .else
            xxh64_file qword [r12 + File.path], HEAD_BYTES
        .endif
    .else
        atomic_add bytes_hashed, qword [r12 + File.size]
        .if qword [opt_sha] != 0
            lea rcx, [dg]
            sha256_file qword [r12 + File.path], rcx
            mov rdx, [dg]               ; the first 8 bytes stand for it
        .else
            xxh64_file qword [r12 + File.path], -1
        .endif
    .endif
    .if rax < 0
        mov [r12 + File.err], rax
        mov qword [r12 + File.state], FS_ERROR
    .elseif qword [which] == 1
        mov [r12 + File.h1], rdx
    .else
        mov [r12 + File.h2], rdx
    .endif
endproc

; verify_job(k, unused) - a parallel_for job: compare the run work[k]
;   (two qwords: first, end)
proc verify_job, k, unused
    mov rax, [k]
    shl rax, 4
    add rax, [work + Vec.data]
    invoke verify_run, qword [rax], qword [rax + 8]
endproc

; report_errors() - after a step: the files that could not be read
proc report_errors
    uses rbx
    xor ebx, ebx
    .while rbx < qword [files + Vec.len]
        file_ptr rbx
        mov rcx, [rax + File.err]
        .if rcx != 0
            mov qword [rax + File.err], 0
            invoke complain, qword [rax + File.path], rcx
        .endif
        inc rbx
    .endw
endproc

; narrow(keyend, which) - sort, then in every run of equal keys: a lone
;   file is unique; the others are hashed (which = 1 or 2: one job per
;   file) or, for which = 0, compared byte by byte (one job per run); the
;   jobs run on -j threads with parallel_for
proc narrow, keyend, which
    uses rbx, r12, r13
    vec_sort files, cmp_key
    vec_free work                       ; (before setting rax: it clobbers it)
    mov rax, 8
    .if qword [which] == 0
        mov rax, 16                     ; (first, end) per run
    .endif
    vec_init work, rax
    xor ebx, ebx
    .while rbx < qword [files + Vec.len]
        file_ptr rbx
        .break qword [rax + File.state] != FS_CANDIDATE   ; the rest are out
        invoke run_end, rbx, qword [keyend]
        mov r12, rax
        mov rcx, r12
        sub rcx, rbx
        .if rcx == 1
            file_ptr rbx
            mov qword [rax + File.state], FS_UNIQUE
        .elseif qword [which] == 0
            vec_add work
            mov [rax], rbx
            mov [rax + 8], r12
        .else
            mov r13, rbx
            .while r13 < r12
                file_ptr r13
                mov rcx, [rax + File.size]
                .if qword [which] == 2
                    .if rcx u<= HEAD_BYTES  ; the first hash saw it all
                        mov rcx, [rax + File.h1]
                        mov [rax + File.h2], rcx
                        inc r13
                        .continue
                    .endif
                .endif
                vec_push work, r13
                inc r13
            .endw
        .endif
        mov rbx, r12
    .endw
    .if qword [which] == 0
        parallel_for qword [work + Vec.len], verify_job, 0, qword [opt_jobs]
    .else
        parallel_for qword [work + Vec.len], hash_one, qword [which], qword [opt_jobs]
    .endif
    invoke report_errors
endproc

; verify_run(first, end) - files with equal size and hashes: compare their
;   bytes; every set of truly identical files becomes a group
proc verify_run, first, last
    uses rbx, r12, r13, r14, r15
    local k, bad
    mov rbx, [first]
    .while rbx < qword [last]
        file_ptr rbx
        mov r13, rax                    ; the reference file
        .if qword [r13 + File.group] != 0
            inc rbx
            .continue
        .endif
        .if qword [r13 + File.state] != FS_CANDIDATE
            inc rbx
            .continue
        .endif
        atomic_inc ngroups              ; a new group number (threads: atomic;
        lea r14, [rax + 1]              ; numbers may be skipped, that is fine)
        xor r12d, r12d                  ; matches found
        lea rax, [rbx + 1]
        mov [k], rax
        .while 1
            mov rax, [k]
            .break rax >= qword [last]
            file_ptr rax
            mov r15, rax                ; the other file
            .if qword [r15 + File.group] == 0
                .if qword [r15 + File.state] == FS_CANDIDATE
                    invoke same_content, qword [r13 + File.path], qword [r15 + File.path]
                    .if rax == 1
                        mov [r15 + File.group], r14
                        inc r12
                    .elseif rax < 0
                        mov [bad], rdx          ; the file that failed
                        mov rcx, rax            ; (reported after the step)
                        mov rax, [bad]
                        .if rax == qword [r13 + File.path]
                            ; the reference itself is unreadable: drop it,
                            ; the others are compared again from scratch
                            mov qword [r13 + File.state], FS_ERROR
                            mov [r13 + File.err], rcx
                            .break
                        .endif
                        mov qword [r15 + File.state], FS_ERROR
                        mov [r15 + File.err], rcx
                    .endif
                .endif
            .endif
            inc qword [k]
        .endw
        .if qword [r13 + File.state] == FS_ERROR
            ; undo this group: the files it took are compared again
            mov rax, [first]
            mov [k], rax
            .while 1
                mov rax, [k]
                .break rax >= qword [last]
                file_ptr rax
                .if qword [rax + File.group] == r14
                    mov qword [rax + File.group], 0
                .endif
                inc qword [k]
            .endw
        .elseif r12 == 0
            mov qword [r13 + File.state], FS_UNIQUE   ; no copy after all
        .else
            mov [r13 + File.group], r14
        .endif
        inc rbx
    .endw
endproc

; ---- the whole search ----------------------------------------------------------

; match_files() - fill `groups`; files are left sorted by group, then path
proc match_files
    uses rbx, r12
    vec_init groups, Group_size
    .if qword [files + Vec.len] u< 2
        return
    .endif
    ; 1. hard links: the same file under several names is one file
    vec_sort files, cmp_inode
    xor ebx, ebx
    .while rbx < qword [files + Vec.len]
        file_ptr rbx
        mov r12, rax
        mov rax, [r12 + File.path]
        mov [r12 + File.prim], rax      ; its own first name, so far
        .if rbx != 0
            lea rdx, [r12 - File_size]
            mov rcx, [r12 + File.dev]
            .if rcx == qword [rdx + File.dev]
                mov rcx, [r12 + File.ino]
                .if rcx == qword [rdx + File.ino]
                    push rdx
                    push rdx
                    str_eq qword [r12 + File.path], qword [rdx + File.path]
                    pop rdx
                    pop rdx
                    .if rax != 0                ; the very same path again
                        mov qword [r12 + File.state], FS_REPEAT
                        inc qword [repeats]
                        mov rax, [rdx + File.prim]
                        mov [r12 + File.prim], rax
                        inc rbx
                        .continue
                    .endif
                    mov qword [r12 + File.state], FS_LINK
                    mov rax, [rdx + File.prim]
                    mov [r12 + File.prim], rax
                    inc qword [links]
                .endif
            .endif
        .endif
        inc rbx
    .endw
    ; 2. sizes, 3. first 4 KiB, 4. whole file, 5. bytes
    invoke narrow, File.size, 1
    invoke narrow, File.h1, 2
    invoke narrow, File.h2, 0
    ; hard links join the group of their file (inode order again: the
    ; first name comes first, its other names right after it)
    vec_sort files, cmp_inode
    mov rbx, 1
    .while rbx < qword [files + Vec.len]
        file_ptr rbx
        .if qword [rax + File.state] == FS_LINK
            mov rcx, [rax - File_size + File.group]
            mov [rax + File.group], rcx
        .endif
        inc rbx
    .endw
    ; the groups, in order
    vec_sort files, cmp_group
    xor ebx, ebx
    .while rbx < qword [files + Vec.len]
        file_ptr rbx
        mov r12, rax
        .break qword [r12 + File.group] == 0
        vec_add groups
        mov [rax + Group.first], rbx
        mov rcx, [r12 + File.size]
        mov [rax + Group.size], rcx
        mov rdx, [r12 + File.group]
        xor ecx, ecx                    ; items
        xor r9d, r9d                    ; distinct files (not hard links)
        mov r8, r12
        .repeat
            .if qword [r8 + File.state] != FS_LINK
                inc r9
            .endif
            inc rcx
            inc rbx
            .break rbx >= qword [files + Vec.len]
            mov r8, rbx
            imul r8, File_size
            add r8, [files + Vec.data]
        .until qword [r8 + File.group] != rdx
        mov [rax + Group.total], rcx
        mov [rax + Group.count], r9
    .endw
    vec_sort groups, cmp_waste
endproc
