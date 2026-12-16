; scan.asm - walk the folders and collect the regular files
;   With -j 1 one thread walks depth first (dir_walk); otherwise
;   dir_walk_parallel reads several folders at once, so on_entry runs on
;   several threads: adding to `files` and reporting take scan_lock.
;   The order of `files` then varies, but every later step sorts it.
%include "dupes.inc"

section .data
opt_min:    dq 1                        ; smallest size counted (-m, -z)
opt_depth:  dq -1                       ; deepest level walked (-d; -1: no limit)

section .bss
files:      resb Vec_size               ; File items
opt_name:   resq 1                      ; glob pattern for names, or 0
opt_hidden: resq 1                      ; 1 = skip names starting with '.'
errors:     resq 1                      ; files or folders that could not be read
scan_lock:  resd 1

section .text

; report(path, -errno) - "dupes: PATH: reason" on stderr, and count it
proc report, path, err
    mutex_lock scan_lock                ; one whole line at a time
    eprint "dupes: %s: ", qword [path]
    mov rax, [err]
    eprint_errno
    eprint_lit 10
    inc qword [errors]
    mutex_unlock scan_lock
endproc

; on_entry(path, type, depth, context) - dir_walk's callback
proc on_entry, path, type, depth, ctx
    uses rbx, r12
    local st:Stat_size                  ; on the stack: one per thread
    mov rax, [type]
    .if rax < 0                         ; a folder that could not be read
        invoke report, qword [path], rax
        return WALK_CONTINUE
    .endif
    ; hidden names (not the starting folder itself)
    .if qword [opt_hidden] != 0
        .if qword [depth] > 0
            path_base qword [path]
            .if byte [rax] == '.'
                .if qword [type] == DT_DIR
                    return WALK_SKIP
                .endif
                return WALK_CONTINUE
            .endif
        .endif
    .endif
    .if qword [type] == DT_DIR
        mov rax, [opt_depth]
        .if rax >= 0
            .if qword [depth] > rax
                return WALK_SKIP        ; deeper than -d allows
            .endif
        .endif
        return WALK_CONTINUE
    .endif
    .if qword [type] != DT_REG          ; links, devices, pipes: not files
        return WALK_CONTINUE
    .endif
    .if qword [opt_name] != 0
        path_base qword [path]
        glob_match qword [opt_name], rax
        .if rax == 0
            return WALK_CONTINUE
        .endif
    .endif
    lea rbx, [st]
    sys_fstatat AT_FDCWD, qword [path], rbx, AT_SYMLINK_NOFOLLOW
    .if rax < 0
        invoke report, qword [path], rax
        return WALK_CONTINUE
    .endif
    mov rax, [rbx + Stat.st_size]
    .if rax < qword [opt_min]
        return WALK_CONTINUE
    .endif
    ; keep a copy of the path (dir_walk reuses its buffer)
    strlen qword [path]
    lea r12, [rax + 1]
    mem_alloc r12
    .if rax == 0
        fail "dupes: out of memory"
    .endif
    mem_copy rax, qword [path], r12
    mov r12, rax
    mutex_lock scan_lock
    vec_add files                       ; a zeroed File
    mov [rax + File.path], r12
    mov rcx, [rbx + Stat.st_size]
    mov [rax + File.size], rcx
    mov rcx, [rbx + Stat.st_dev]
    mov [rax + File.dev], rcx
    mov rcx, [rbx + Stat.st_ino]
    mov [rax + File.ino], rcx
    mov rcx, [rbx + Stat.st_mtime]
    mov [rax + File.mtime], rcx
    mov rcx, [rbx + Stat.st_mtime_nsec]
    mov [rax + File.mtns], rcx
    mov rcx, [rbx + Stat.st_nlink]
    mov [rax + File.nlink], rcx
    mutex_unlock scan_lock
    return WALK_CONTINUE
endproc

; scan_root(path) - add the files below path (or path itself, if it is a file)
proc scan_root, root
    file_type qword [root]
    .if rax < 0
        invoke report, qword [root], rax
        return
    .endif
    .if rax == DT_REG                   ; a single file given by name
        invoke on_entry, qword [root], DT_REG, 0, 0
        return
    .endif
    .if qword [opt_jobs] == 1
        dir_walk qword [root], on_entry, 0
    .else
        dir_walk_parallel qword [root], on_entry, 0, qword [opt_jobs]
    .endif
endproc
