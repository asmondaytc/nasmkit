; scan.asm - walk the tree and build it in memory
;
;   dir_walk_parallel reads the directories on all cores, so on_entry runs
;   on several threads at once. It stats each entry (fstatat relative to
;   the directory the walk has open, links not followed), makes a Node for
;   it and adds it to its parent's children: the parent's Node is what the
;   parent's call stored in the walk entry's .data. No lock is needed for
;   that: all entries of one directory are reported by the one thread that
;   reads it. Only hard links share a map (`links`: device + inode -> the
;   one name that counts the size), under links_lock. tree_totals then
;   adds the sizes up the tree.
;
;   Which name of a hard-linked file counts its size must not depend on
;   the threads: it is the name with the smallest path (byte order).
%include "nkdu.inc"

KSTAT_OK equ 1 / (KStat_size == 144)    ; struct stat is 144 bytes on x86-64
%define KSTAT_BYTES 144                 ; for `local` (it needs a number)

; what the links map points to: the name that counts a hard-linked file
struc Link
    .node: resq 1
    .path: resq 1                       ; heap copy of its path
endstruc

section .data
opt_jobs:   dq 0                        ; -j (0: one thread per CPU)

section .bss
opt_xdev:     resq 1                    ; -x: stay on the top's file system
opt_hidden:   resq 1                    ; -s: skip names starting with '.'
opt_apparent: resq 1                    ; --apparent-size
nexclude:     resq 1                    ; -e patterns
excludes:     resq MAX_EXCLUDE
top_node:     resq 1                    ; the tree (the directory named)
nfiles:       resq 1                    ; entries counted
ndirs:        resq 1
errors:       resq 1                    ; entries that could not be read
links:        resb Map_size             ; dev + ino (16 bytes) -> Link
links_lock:   resd 1                    ; for links
print_lock:   resd 1                    ; error lines and the progress line
scan_parent:  resq 1                    ; parent of the walk's start (0: none)
scan_top:     resq 1                    ; the Node of the walk's start
scan_quiet:   resq 1                    ; 1: errors only marked, not printed
rescanning:   resq 1                    ; 1: scan_rescan is running
top_dev:      resq 1                    ; st_dev of the top (for -x)
progress_on:  resq 1                    ; 1: a progress line is on stderr
scan_done:    resq 1
cur_node:     resq 1                    ; the directory just found (progress)
cur_dir:      resb PATH_MAX
pline:        resb 64

section .text

; report(path, -errno) - "nkdu: PATH: reason" on stderr (unless quiet)
proc report, path, err
    mutex_lock print_lock
    inc qword [errors]
    .if qword [scan_quiet] == 0
        .if qword [progress_on] != 0
            eprint_lit `\r\e[K`         ; over the progress line
        .endif
        eprint "nkdu: %s: ", qword [path]
        mov rax, [err]
        eprint_errno
        eprint_lit 10
    .endif
    mutex_unlock print_lock
endproc

; new_node(name, type) -> rax = a zeroed Node with the name copied after it
;   (a directory gets its empty children Vec)
proc new_node, name, kind
    uses rbx, r12
    strlen qword [name]
    lea r12, [rax + 1]
    lea rax, [r12 + Node_size]
    mem_alloc_zero rax
    mov rbx, rax
    lea rax, [rbx + Node.name]
    mem_copy rax, qword [name], r12
    mov rax, [kind]
    mov [rbx + Node.type], rax
    .if rax == DT_DIR
        mem_alloc Vec_size
        mov [rbx + Node.kids], rax
        vec_init rax, 8
    .endif
    mov rax, rbx
endproc

; excluded(name) -> rax = 1 if a -e pattern matches the name
proc excluded, name
    uses rbx
    xor ebx, ebx
    .while rbx < qword [nexclude]
        glob_match qword [excludes + rbx*8], qword [name]
        .if rax != 0
            return 1
        .endif
        inc rbx
    .endw
    return 0
endproc

; hard_link(node, path) - another name of a file with several names: only
;   the name with the smallest path keeps the size. Called under links_lock.
proc hard_link, node, path, key
    uses rbx, r12
    mov rbx, [node]
    map_slotn links, qword [key], 16
    mov r12, rax                        ; the slot
    .if rdx != 0                        ; the first name seen
        mem_alloc Link_size
        mov [r12], rax
        mov r12, rax
        mov [r12 + Link.node], rbx
        strlen qword [path]
        inc rax
        mov rbx, rax
        mem_alloc rax
        mov [r12 + Link.path], rax
        mem_copy rax, qword [path], rbx
        return
    .endif
    mov r12, [r12]                      ; the Link
    str_cmp qword [path], qword [r12 + Link.path]
    .if rax == 0                        ; the same name, scanned again
        mov [r12 + Link.node], rbx
        return
    .endif
    .if rax < 0
        .if qword [rescanning] == 0     ; (a rescan never moves sizes)
            ; this name comes first: it takes the size over
            mov rcx, [r12 + Link.node]
            mov qword [rcx + Node.size], 0
            or qword [rcx + Node.flags], F_HLINK
            mov [r12 + Link.node], rbx
            mem_free qword [r12 + Link.path]
            strlen qword [path]
            inc rax
            mov rbx, rax
            mem_alloc rax
            mov [r12 + Link.path], rax
            mem_copy rax, qword [path], rbx
            return
        .endif
    .endif
    mov qword [rbx + Node.size], 0      ; counted under the other name
    or qword [rbx + Node.flags], F_HLINK
endproc

; on_entry(path, type, depth, context, entry) - the walk's callback
proc on_entry, path, kind, depth, ctx, ent
    uses rbx, r12, r13, r14
    local st:KSTAT_BYTES, key:16
    mov r14, [ent]                      ; NkWalkEntry*
    mov rax, [kind]
    .if rax < 0                         ; a directory that could not be read
        invoke report, qword [path], rax
        mov rax, [r14 + NkWalkEntry.data]   ; its Node (0: the top is missing)
        .if rax != 0
            or qword [rax + Node.flags], F_ERROR
        .endif
        return WALK_CONTINUE
    .endif
    ; the name: the last part of the path (the top: the path as given)
    mov r12, [r14 + NkWalkEntry.name]
    .if qword [depth] > 0
        .if qword [opt_hidden] != 0
            .if byte [r12] == '.'
                return WALK_SKIP
            .endif
        .endif
        invoke excluded, r12
        .if rax != 0
            return WALK_SKIP
        .endif
    .elseif qword [scan_parent] != 0    ; a rescan: the top is a child too
        path_base qword [path]
        mov r12, rax
    .endif
    lea rbx, [st]
    sys_fstatat qword [r14 + NkWalkEntry.dirfd], qword [r14 + NkWalkEntry.name], rbx, AT_SYMLINK_NOFOLLOW
    .if rax < 0
        invoke report, qword [path], rax
        invoke new_node, r12, qword [kind]
        mov r13, rax
        or qword [r13 + Node.flags], F_ERROR
        jmp .add                        ; size 0, marked
    .endif
    .if qword [opt_xdev] != 0
        .if qword [depth] > 0
            mov rax, [rbx + KStat.dev]
            .if rax != qword [top_dev]
                return WALK_SKIP        ; another file system: not counted
            .endif
        .endif
    .endif
    invoke new_node, r12, qword [kind]
    mov r13, rax
    mov rax, [rbx + KStat.dev]
    mov [r13 + Node.dev], rax
    mov rax, [rbx + KStat.ino]
    mov [r13 + Node.ino], rax
    .if qword [opt_apparent] != 0
        mov rax, [rbx + KStat.size]
    .else
        mov rax, [rbx + KStat.blocks]
        shl rax, 9                      ; 512-byte blocks
    .endif
    mov [r13 + Node.size], rax
.add:
    .if qword [depth] == 0
        mov rax, [scan_parent]
        mov [scan_top], r13
    .else
        mov rax, [r14 + NkWalkEntry.parent] ; the parent's Node
    .endif
    mov [r13 + Node.parent], rax
    .if rax != 0                        ; only this thread adds to it
        mov rcx, [rax + Node.kids]
        vec_push rcx, r13
    .endif
    atomic_inc nfiles
    .if qword [r13 + Node.type] == DT_DIR
        mov [r14 + NkWalkEntry.data], r13   ; the parent of what is in it
        atomic_inc ndirs
        mov [cur_node], r13             ; for the progress line
    .elseif qword [r13 + Node.flags] == 0
        .if qword [rbx + KStat.nlink] u> 1
            mov rax, [rbx + KStat.dev]
            mov [key], rax
            mov rax, [rbx + KStat.ino]
            mov [key + 8], rax
            mutex_lock links_lock
            lea rax, [key]
            invoke hard_link, r13, qword [path], rax
            mutex_unlock links_lock
        .endif
    .endif
    .if qword [r13 + Node.flags] != 0
        .if qword [r13 + Node.type] == DT_DIR
            return WALK_SKIP            ; could not even stat it
        .endif
    .endif
    return WALK_CONTINUE
endproc

; walker(path) - the scanning thread: the walk on all cores
proc walker, path
    dir_walk_parallel qword [path], on_entry, 0, qword [opt_jobs]
    atomic_store scan_done, 1
    xor eax, eax
endproc

; show_progress() - "N entries, M directories  current/dir" over the last one
proc show_progress
    uses rbx, r12, r13
    mov byte [cur_dir], 0
    mov rax, [cur_node]                 ; complete before it is stored there
    .if rax != 0
        invoke node_path, rax, cur_dir, PATH_MAX
    .endif
    mutex_lock print_lock
    term_size
    mov r13, rdx                        ; columns
    sprint pline, 64, "nkdu: %d entries  ", qword [nfiles]
    mov rbx, rax
    sub r13, rbx
    dec r13                             ; room for the path
    strlen cur_dir
    lea r12, [cur_dir]
    .if r13 > 3
        .if rax u> r13                  ; too long: its end, after "..."
            sub rax, r13
            add rax, 3
            add r12, rax
            .while 1                    ; not in the middle of a character
                movzx eax, byte [r12]
                and eax, 0xC0
                .break eax != 0x80
                inc r12
            .endw
            eprint "\r\e[K%s...%s", pline, r12
        .else
            eprint "\r\e[K%s%s", pline, r12
        .endif
    .else
        eprint "\r\e[K%s", pline
    .endif
    mov qword [progress_on], 1
    mutex_unlock print_lock
endproc

; stderr_tty() -> rax = 1 if stderr is a terminal
proc stderr_tty
    local tio:64
    lea rax, [tio]
    sys_ioctl STDERR, 0x5401, rax       ; TCGETS
    .if rax == 0
        return 1
    .endif
    return 0
endproc

; scan_tree(path, parent) -> rax = the Node of PATH (0 if it could not be
;   read at all). parent = 0: the first scan (all cores, with a progress
;   line on a terminal); else a rescan of one subtree, added to parent's
;   children, quietly, on this thread. The totals are added up.
proc scan_tree, path, parent
    uses rbx
    local st:KSTAT_BYTES
    mov rax, [parent]
    mov [scan_parent], rax
    mov qword [scan_top], 0
    .if qword [links + Map.slots] == 0
        map_init links
    .endif
    .if qword [parent] == 0
        lea rbx, [st]
        sys_fstatat AT_FDCWD, qword [path], rbx, 0
        .if rax >= 0
            mov rax, [rbx + KStat.dev]
            mov [top_dev], rax
        .endif
        invoke stderr_tty
        .if rax == 0
            invoke walker, qword [path]     ; no terminal: no progress
        .else
            mov qword [scan_done], 0
            thread_start walker, qword [path]
            mov rbx, rax
            .if rax < 0
                invoke walker, qword [path]
            .else
                .while 1
                    sleep_ms 100
                    .break qword [scan_done] != 0
                    invoke show_progress
                .endw
                thread_join rbx
            .endif
            .if qword [progress_on] != 0
                eprint_lit `\r\e[K`
                mov qword [progress_on], 0
            .endif
        .endif
    .else
        mov qword [scan_quiet], 1
        mov qword [rescanning], 1
        dir_walk qword [path], on_entry, 0
        mov qword [rescanning], 0
    .endif
    mov rbx, [scan_top]
    .if rbx != 0
        invoke tree_totals, rbx
    .endif
    mov rax, rbx
endproc

; tree_totals(node) - sizes and item counts of the directories, added up
;   from the bottom; F_SUBERR where something below could not be read
proc tree_totals, node
    uses rbx, r12, r13
    mov rbx, [node]
    mov r12, [rbx + Node.kids]
    .if r12 == 0
        return
    .endif
    xor r13d, r13d
    .while r13 < qword [r12 + Vec.len]
        mov rax, [r12 + Vec.data]
        mov rax, [rax + r13*8]
        push rax
        push rax
        invoke tree_totals, rax
        pop rax
        pop rax
        mov rcx, [rax + Node.size]
        add [rbx + Node.size], rcx
        mov rcx, [rax + Node.items]
        inc rcx
        add [rbx + Node.items], rcx
        .if qword [rax + Node.flags] != 0
            mov rcx, [rax + Node.flags]
            and rcx, F_ERROR | F_SUBERR
            .if rcx != 0
                or qword [rbx + Node.flags], F_SUBERR
            .endif
        .endif
        inc r13
    .endw
endproc

; node_path(node, buf, size) -> rax = length of the node's full path in
;   buf (the top's path, then the names, one '/' between); >= size: cut
proc node_path, node, buf, bufsize
    uses rbx
    mov rbx, [node]
    mov rax, [rbx + Node.parent]
    .if rax == 0
        lea rax, [rbx + Node.name]
        str_copy qword [buf], rax, qword [bufsize]
        return
    .endif
    invoke node_path, rax, qword [buf], qword [bufsize]
    .if rax u>= qword [bufsize]
        return
    .endif
    mov rcx, [buf]
    .if rax != 0
        .if byte [rcx + rax - 1] != '/'
            str_cat qword [buf], "/", qword [bufsize]
        .endif
    .endif
    lea rax, [rbx + Node.name]
    str_cat qword [buf], rax, qword [bufsize]
endproc

; cmp_size(a, b) - biggest first, then by name
proc cmp_size, a, b
    mov rax, [a]
    mov rax, [rax]
    mov rcx, [b]
    mov rcx, [rcx]
    mov rdx, [rcx + Node.size]
    .if rdx u> qword [rax + Node.size]
        return 1
    .endif
    .if rdx u< qword [rax + Node.size]
        return -1
    .endif
    lea rax, [rax + Node.name]
    lea rcx, [rcx + Node.name]
    str_cmp rax, rcx
endproc

; cmp_name(a, b) - by name (byte order)
proc cmp_name, a, b
    mov rax, [a]
    mov rax, [rax]
    mov rcx, [b]
    mov rcx, [rcx]
    lea rax, [rax + Node.name]
    lea rcx, [rcx + Node.name]
    str_cmp rax, rcx
endproc

; kids_sort(node, order) - sort a directory's children (SORT_SIZE/SORT_NAME)
proc kids_sort, node, order
    mov rax, [node]
    mov rax, [rax + Node.kids]
    .if rax == 0
        return
    .endif
    .if qword [order] == SORT_NAME
        vec_sort rax, cmp_name
    .else
        vec_sort rax, cmp_size
    .endif
endproc

; node_free_kids(node) - detach node from its parent's children and take
;   its size and items off every directory above it
proc node_free_kids, node
    uses rbx, r12, r13
    mov rbx, [node]
    mov r12, [rbx + Node.parent]
    .if r12 == 0
        return
    .endif
    mov r13, [r12 + Node.kids]
    xor ecx, ecx
    .while rcx < qword [r13 + Vec.len]
        mov rax, [r13 + Vec.data]
        .if qword [rax + rcx*8] == rbx
            vec_remove r13, rcx
            .break
        .endif
        inc rcx
    .endw
    mov rcx, [rbx + Node.items]
    inc rcx
    mov rdx, [rbx + Node.size]
    .while r12 != 0
        sub [r12 + Node.size], rdx
        sub [r12 + Node.items], rcx
        mov r12, [r12 + Node.parent]
    .endw
endproc

; scan_rescan(node, path) -> rax = the new Node read from disk again in
;   its place (0 if it is gone); the totals above it follow
proc scan_rescan, node, path
    uses rbx, r12, r13
    mov rbx, [node]
    mov r12, [rbx + Node.parent]
    invoke node_free_kids, rbx
    invoke scan_tree, qword [path], r12
    mov r13, rax
    .if r13 != 0
        mov rcx, [r13 + Node.items]
        inc rcx
        mov rdx, [r13 + Node.size]
        mov rax, r12
        .while rax != 0
            add [rax + Node.size], rdx
            add [rax + Node.items], rcx
            mov r8, [r13 + Node.flags]
            and r8, F_ERROR | F_SUBERR
            .if r8 != 0
                or qword [rax + Node.flags], F_SUBERR
            .endif
            mov rax, [rax + Node.parent]
        .endw
    .endif
    mov rax, r13
endproc
