; scan.asm - walk the folders and collect the regular files
%include "dupes.inc"

section .bss
files:      resb Vec_size               ; File items
opt_min:    resq 1                      ; smallest size counted (default 1)
opt_name:   resq 1                      ; glob pattern for names, or 0
opt_hidden: resq 1                      ; 1 = skip names starting with '.'
opt_depth:  resq 1                      ; deepest level walked (-1: no limit)
errors:     resq 1                      ; files or folders that could not be read
statbuf:    resb STAT_SIZE

section .text

; report(path, -errno) - "dupes: PATH: reason" on stderr, and count it
proc report, path, err
    eprint "dupes: %s: ", qword [path]
    mov rax, [err]
    eprint_errno
    eprint_lit 10
    inc qword [errors]
endproc

; on_entry(path, type, depth, context) - dir_walk's callback
proc on_entry, path, type, depth, ctx
    uses rbx, r12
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
    sys_fstatat AT_FDCWD, qword [path], statbuf, AT_SYMLINK_NOFOLLOW_
    .if rax < 0
        invoke report, qword [path], rax
        return WALK_CONTINUE
    .endif
    mov rax, [statbuf + st_size]
    .if rax < qword [opt_min]
        return WALK_CONTINUE
    .endif
    ; keep a copy of the path (dir_walk reuses its buffer)
    strlen qword [path]
    lea rbx, [rax + 1]
    mem_alloc rbx
    .if rax == 0
        fail "dupes: out of memory"
    .endif
    mov r12, rax
    mem_copy r12, qword [path], rbx
    vec_add files                       ; a zeroed File
    mov [rax + File.path], r12
    mov rcx, [statbuf + st_size]
    mov [rax + File.size], rcx
    mov rcx, [statbuf + ST_DEV]
    mov [rax + File.dev], rcx
    mov rcx, [statbuf + ST_INO]
    mov [rax + File.ino], rcx
    mov rcx, [statbuf + ST_MTIME]
    mov [rax + File.mtime], rcx
    mov rcx, [statbuf + ST_MTIME_NS]
    mov [rax + File.mtns], rcx
    mov rcx, [statbuf + ST_NLINK]
    mov [rax + File.nlink], rcx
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
    dir_walk qword [root], on_entry, 0
endproc
