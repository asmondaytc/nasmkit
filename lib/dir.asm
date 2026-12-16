; =============================================================================
;  lib/dir.asm - directories, tree walks, paths and patterns for dir.inc
;                                                                  (nasmkit)
; =============================================================================
;  System V ABI: args rdi, rsi, rdx, rcx; results rax (+ rdx); rbx, rbp,
;  r12-r15 preserved. Only system calls: works with or without libc.
;  Handles come from the kit's heap (nk_mem_alloc).
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "dir.inc"

extern nk_mem_alloc, nk_mem_free, nk_strlen

%define OPEN_DIR_FLAGS  (O_RDONLY | O_DIRECTORY | O_CLOEXEC)

; the state of one dir_walk, on its stack
struc Walk
  .cb:    resq 1
  .ctx:   resq 1
  .err:   resq 1        ; errors reported so far
  .stop:  resq 1        ; 1 once the callback said WALK_STOP
  .flags: resq 1        ; WALK_POST
  .path:  resb PATH_MAX ; the current path
  .hand:  resq NK_WALK_MAX_DEPTH + 1    ; one NkDir per level, kept for
endstruc                                ; the whole walk (allocated once)

; the state of one remove_tree, on its stack
struc Rm
  .first:   resq 1      ; -errno of the first failure, or 0
  .fails:   resq 1      ; entries not removed
  .pending: resq 1      ; why the directory whose after call comes next
                        ; could not be read (counted only if it stays)
  .started: resq 1      ; 1 after the first before call
  .xdev:    resq 1      ; REMOVE_XDEV
  .dev:     resq 1      ; st_dev of the top
  .path:    resb PATH_MAX       ; the path without trailing slashes
endstruc
%define ST_DEV 0                        ; struct stat: st_dev (8 bytes)

section .text
global nk_dir_open, nk_dir_open_at, nk_dir_next, nk_dir_close, nk_dir_walk
global nk_dir_walk_ex, nk_remove_tree
global nk_path_join, nk_path_base, nk_path_dir, nk_path_ext
global nk_file_type, nk_file_size, nk_is_dir, nk_glob_match

; -----------------------------------------------------------------------------
; nk_dir_open(path) -> rax = handle or -errno
; nk_dir_open_at(dirfd, name) -> rax = handle or -errno
; -----------------------------------------------------------------------------
nk_dir_open:
    mov rsi, rdi
    mov rdi, AT_FDCWD
nk_dir_open_at:
    mov edx, OPEN_DIR_FLAGS
    ; fall through
; open_flags(dirfd, name, flags): the shared part (flags differ for walks)
open_flags:
    push rbx
    mov eax, SYS_openat
    syscall
    test rax, rax
    js .ret
    mov rbx, rax                ; fd
    mov edi, NkDir_size
    call nk_mem_alloc
    test rax, rax
    jz .nomem
    mov [rax + NkDir.fd], rbx
    xor ecx, ecx
    mov [rax + NkDir.pos], rcx
    mov [rax + NkDir.len], rcx
.ret:
    pop rbx
    ret
.nomem:
    mov rdi, rbx
    mov eax, SYS_close
    syscall
    mov rax, -ENOMEM
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_dir_next(h) -> rax = name (0 at end, -errno on error), rdx = DT_* type
; -----------------------------------------------------------------------------
nk_dir_next:
    push rbx
    push r12
    sub rsp, STAT_SIZE + 8
    mov rbx, rdi
.again:
    mov rax, [rbx + NkDir.pos]
    cmp rax, [rbx + NkDir.len]
    jb .record
    mov rdi, [rbx + NkDir.fd]   ; buffer used up: read the next batch
    lea rsi, [rbx + NkDir.buf]
    mov edx, NK_DIR_BUFSZ
    mov eax, SYS_getdents64
    syscall
    test rax, rax
    jle .ret                    ; 0 = end, < 0 = -errno
    mov [rbx + NkDir.len], rax
    xor eax, eax
    mov [rbx + NkDir.pos], rax
.record:
    lea r12, [rbx + NkDir.buf + rax]    ; struct linux_dirent64
    movzx ecx, word [r12 + 16]          ; d_reclen
    add rax, rcx
    mov [rbx + NkDir.pos], rax
    cmp byte [r12 + 19], '.'            ; skip "." and ".."
    jne .wanted
    cmp byte [r12 + 20], 0
    je .again
    cmp byte [r12 + 20], '.'
    jne .wanted
    cmp byte [r12 + 21], 0
    je .again
.wanted:
    movzx edx, byte [r12 + 18]          ; d_type
    test edx, edx
    jnz .typed
    mov rdi, [rbx + NkDir.fd]           ; DT_UNKNOWN: ask the inode
    lea rsi, [r12 + 19]
    mov rdx, rsp
    mov r10d, AT_SYMLINK_NOFOLLOW
    mov eax, SYS_newfstatat
    syscall
    xor edx, edx
    test rax, rax
    js .typed                           ; vanished meanwhile: stays unknown
    mov edx, [rsp + st_mode]
    shr edx, 12
    and edx, 15
.typed:
    lea rax, [r12 + 19]
.ret:
    add rsp, STAT_SIZE + 8
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_dir_close(h) -> rax = 0 or -errno (from close)
; -----------------------------------------------------------------------------
nk_dir_close:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi
    mov rdi, [rbx + NkDir.fd]
    mov eax, SYS_close
    syscall
    mov r12, rax
    mov rdi, rbx
    call nk_mem_free
    mov rax, r12
    add rsp, 8
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_dir_walk(path, callback, context) -> rax = 0 / 1 (stopped), rdx = errors
; nk_dir_walk_ex(path, callback, context, flags): the same, with WALK_POST
;   callback(path, type, depth, context, entry) - entry: an NkWalkEntry
; -----------------------------------------------------------------------------
nk_dir_walk:
    xor ecx, ecx
nk_dir_walk_ex:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, Walk_size + STAT_SIZE + NkWalkEntry_size
    and rsp, -16
    mov rbx, rsp                        ; rbx = Walk state
    mov [rbx + Walk.cb], rsi
    mov [rbx + Walk.ctx], rdx
    mov [rbx + Walk.flags], rcx
    xor eax, eax
    mov [rbx + Walk.err], rax
    mov [rbx + Walk.stop], rax
    mov r12, rdi                        ; the path as given
    lea r14, [rbx + Walk_size + STAT_SIZE]  ; r14 = the top's entry
    lea rdi, [r14]
    mov ecx, NkWalkEntry_size / 8
    rep stosq                           ; parent, data, after, depth: 0
    lea rax, [rbx + Walk.path]
    mov [r14 + NkWalkEntry.path], rax
    mov [r14 + NkWalkEntry.name], rax
    mov qword [r14 + NkWalkEntry.dirfd], AT_FDCWD
    lea rdi, [rbx + Walk.hand]          ; no handles yet
    mov ecx, NK_WALK_MAX_DEPTH + 1
    xor eax, eax
    rep stosq
    mov rdi, r12
    call nk_strlen
    mov r13, rax                        ; its length
    cmp rax, PATH_MAX
    jb .fits
    mov [r14 + NkWalkEntry.path], r12
    mov [r14 + NkWalkEntry.name], r12
    mov rax, -ENAMETOOLONG
    jmp .top_error
.fits:
    xor ecx, ecx                        ; copy it, with its NUL
.copy:
    mov al, [r12 + rcx]
    mov [rbx + Walk.path + rcx], al
    inc rcx
    cmp rcx, r13
    jbe .copy
    mov rdi, AT_FDCWD                   ; the start point itself: not followed
    lea rsi, [rbx + Walk.path]
    lea rdx, [rbx + Walk_size]
    mov r10d, AT_SYMLINK_NOFOLLOW
    mov eax, SYS_newfstatat
    syscall
    test rax, rax
    jns .stat_ok
.top_error:
    mov [r14 + NkWalkEntry.type], rax
    mov rdi, rbx
    mov rsi, r14
    call cb_call
    jmp .ret
.stat_ok:
    mov eax, [rbx + Walk_size + st_mode]
    shr eax, 12
    and eax, 15                         ; DT_* type
    mov [r14 + NkWalkEntry.type], rax
    mov rdi, rbx
    mov rsi, r14
    call cb_call
    cmp qword [r14 + NkWalkEntry.type], DT_DIR
    jne .ret
    cmp rax, WALK_SKIP
    je .ret
    cmp qword [rbx + Walk.stop], 0
    jne .ret
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_dir
    mov rdi, rbx
    mov rsi, r14
    call after_call
.ret:
    xor r12d, r12d                      ; free the handles
.free:
    mov rdi, [rbx + Walk.hand + r12 * 8]
    test rdi, rdi
    jz .freed
    call nk_mem_free
.freed:
    inc r12
    cmp r12, NK_WALK_MAX_DEPTH
    jbe .free
    mov rax, [rbx + Walk.stop]
    mov rdx, [rbx + Walk.err]
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; cb_call(walk, entry) -> rax = what the callback returned.
; Counts errors (type < 0), notes WALK_STOP, calls with rsp 16-aligned.
cb_call:
    push rbx
    push rbp
    mov rbp, rsp
    and rsp, -16
    mov rbx, rdi
    mov r8, rsi                         ; 5th argument: the entry
    mov rsi, [r8 + NkWalkEntry.type]
    test rsi, rsi
    jns .call
    inc qword [rbx + Walk.err]
.call:
    mov rdi, [r8 + NkWalkEntry.path]
    mov rdx, [r8 + NkWalkEntry.depth]
    mov rcx, [rbx + Walk.ctx]
    call [rbx + Walk.cb]
    cmp rax, WALK_STOP
    jne .ret
    mov qword [rbx + Walk.stop], 1
.ret:
    mov rsp, rbp
    pop rbp
    pop rbx
    ret

; after_call(walk, entry): the after call of a directory (WALK_POST, not
; stopped); its type is DT_DIR again even if an error was reported
after_call:
    test qword [rdi + Walk.flags], WALK_POST
    jz .ret
    cmp qword [rdi + Walk.stop], 0
    jne .ret
    mov qword [rsi + NkWalkEntry.type], DT_DIR
    mov qword [rsi + NkWalkEntry.after], 1
    jmp cb_call
.ret:
    ret

; walk_dir(walk, dentry, len): report everything in the directory of the
; entry DENTRY (opened as its .name relative to its .dirfd; its path is
; Walk.path, len bytes long), going down into subdirectories.
; The entries' NkWalkEntry is on this frame (at rsp).
walk_dir:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, NkWalkEntry_size + 8
    mov rbx, rdi                        ; walk state
    mov rbp, rsi                        ; the directory's entry
    mov r13, rdx                        ; length of this directory's path
    mov r12, [rbp + NkWalkEntry.depth]
    inc r12                             ; depth of the entries
    mov r14, [rbx + Walk.hand + r12 * 8]    ; this level's handle
    test r14, r14
    jnz .have_handle
    mov edi, NkDir_size
    call nk_mem_alloc
    mov r14, rax
    mov [rbx + Walk.hand + r12 * 8], rax
    test rax, rax
    jnz .have_handle
    mov rdx, -ENOMEM
    jmp .error
.have_handle:
    mov rdi, [rbp + NkWalkEntry.dirfd]
    mov rsi, [rbp + NkWalkEntry.name]
    mov edx, OPEN_DIR_FLAGS | O_NOFOLLOW
    mov eax, SYS_openat
    syscall
    test rax, rax
    jns .opened
    mov rdx, rax
    jmp .error
.opened:
    mov [r14 + NkDir.fd], rax
    mov [rsp + NkWalkEntry.dirfd], rax  ; the entries' entry
    xor eax, eax
    mov [r14 + NkDir.pos], rax
    mov [r14 + NkDir.len], rax
    mov [rsp + NkWalkEntry.depth], r12
    mov rax, [rbp + NkWalkEntry.data]
    mov [rsp + NkWalkEntry.parent], rax
    lea rax, [rbx + Walk.path]
    mov [rsp + NkWalkEntry.path], rax
.next:
    mov byte [rbx + Walk.path + r13], 0 ; back to this directory's path
    cmp qword [rbx + Walk.stop], 0
    jne .close
    mov rdi, r14
    call nk_dir_next
    test rax, rax
    jz .close
    jns .entry
    mov rdx, rax                        ; reading failed
    call .report_dir
    jmp .close
.entry:
    mov r15, rax                        ; name
    mov [rsp + NkWalkEntry.type], rdx
    mov rdi, rax
    call nk_strlen
    lea rcx, [rbx + Walk.path + r13]    ; where the name goes
    test r13, r13
    jz .no_slash
    cmp byte [rcx - 1], '/'
    je .no_slash
    mov byte [rcx], '/'
    inc rcx
.no_slash:
    lea rdx, [rcx + rax]                ; where its NUL goes
    lea rsi, [rbx + Walk.path + PATH_MAX - 1]
    cmp rdx, rsi
    jbe .room
    mov byte [rbx + Walk.path + r13], 0
    mov rdx, -ENAMETOOLONG
    call .report_dir
    jmp .next
.room:
    mov [rsp + NkWalkEntry.name], rcx
    lea rax, [rbx + Walk.path]
    sub rdx, rax                        ; rdx = the entry's path length
    xor esi, esi
.copy_name:
    mov al, [r15 + rsi]
    mov [rcx + rsi], al
    inc rsi
    test al, al
    jnz .copy_name
    mov r15, rdx
    xor eax, eax
    mov [rsp + NkWalkEntry.data], rax
    mov [rsp + NkWalkEntry.after], rax
    mov rdi, rbx
    mov rsi, rsp
    call cb_call
    cmp qword [rsp + NkWalkEntry.type], DT_DIR
    jne .next
    cmp rax, WALK_SKIP
    je .next
    cmp qword [rbx + Walk.stop], 0
    jne .close
    cmp r12, NK_WALK_MAX_DEPTH
    jb .down
    mov qword [rsp + NkWalkEntry.type], -ELOOP
    mov rdi, rbx
    mov rsi, rsp
    call cb_call
    jmp .after
.down:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r15
    call walk_dir
.after:
    mov rdi, rbx                        ; (Walk.path is this entry's path
    mov rsi, rsp                        ; again)
    call after_call
    jmp .next
.close:
    mov byte [rbx + Walk.path + r13], 0
    mov rdi, [r14 + NkDir.fd]           ; the handle stays for the next
    mov eax, SYS_close                  ; directory at this level
    syscall
    jmp .ret
.error:
    call .report_dir
.ret:
    add rsp, NkWalkEntry_size + 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
; report error rdx for this directory (its own entry, its path)
.report_dir:
    mov [rbp + NkWalkEntry.type], rdx
    mov rdi, rbx
    mov rsi, rbp
    call cb_call
    mov qword [rbp + NkWalkEntry.type], DT_DIR
    ret

; -----------------------------------------------------------------------------
; nk_remove_tree(path, flags) -> rax = 0 or -errno of the first failure,
;   rdx = entries not removed. rm -r with dir_walk (WALK_POST): files are
;   unlinked in their before call, directories in their after call, always
;   with unlinkat relative to the directory they are in.
; -----------------------------------------------------------------------------
nk_remove_tree:
    push rbx
    push r12
    push r13
    sub rsp, Rm_size
    mov rbx, rsp
    xor eax, eax
    mov [rbx + Rm.first], rax
    mov [rbx + Rm.fails], rax
    mov [rbx + Rm.pending], rax
    mov [rbx + Rm.started], rax
    mov [rbx + Rm.dev], rax
    and esi, REMOVE_XDEV
    mov [rbx + Rm.xdev], rsi
    mov r12, rdi
    call nk_strlen
    mov r13, rax
    test rax, rax
    jz .invalid                         ; ""
    cmp rax, PATH_MAX
    jb .fits
    mov rax, -ENAMETOOLONG
    jmp .refused
.fits:
    lea rdi, [rbx + Rm.path]
    mov rsi, r12
    lea rcx, [r13 + 1]
    rep movsb
.strip:                                 ; trailing slashes: a link stays a link
    cmp r13, 1
    jbe .stripped
    cmp byte [rbx + Rm.path + r13 - 1], '/'
    jne .stripped
    dec r13
    mov byte [rbx + Rm.path + r13], 0
    jmp .strip
.stripped:
    cmp byte [rbx + Rm.path + r13 - 1], '/'
    je .invalid                         ; "/" (only slashes)
    lea rdi, [rbx + Rm.path]
    call nk_path_base
    cmp byte [rax], '.'
    jne .walk
    cmp byte [rax + 1], 0
    je .invalid                         ; "."
    cmp byte [rax + 1], '.'
    jne .walk
    cmp byte [rax + 2], 0
    je .invalid                         ; ".."
.walk:
    lea rdi, [rbx + Rm.path]
    lea rsi, [rm_entry]
    mov rdx, rbx
    mov ecx, WALK_POST
    call nk_dir_walk_ex
    mov rax, [rbx + Rm.first]
    mov rdx, [rbx + Rm.fails]
    jmp .ret
.invalid:
    mov rax, -EINVAL
.refused:
    xor edx, edx
.ret:
    add rsp, Rm_size
    pop r13
    pop r12
    pop rbx
    ret

; rm_failed(rm, err): one more entry stays; the first reason is kept
rm_failed:
    inc qword [rdi + Rm.fails]
    cmp qword [rdi + Rm.first], 0
    jne .ret
    mov [rdi + Rm.first], rsi
.ret:
    ret

; rm_entry(path, type, depth, rm, entry) - remove_tree's callback
rm_entry:
    push rbx
    push r12
    sub rsp, STAT_SIZE + 8
    mov rbx, rcx                        ; the Rm state
    mov r12, r8                         ; the entry
    test rsi, rsi
    jns .no_error
    ; an error: a directory that could not be opened or read is counted
    ; only if it is still there after its after call (which comes next);
    ; the top that is not there, or a name too long, at once
    cmp qword [rbx + Rm.started], 0
    je .fail_now
    cmp rsi, -ENAMETOOLONG
    je .fail_now
    mov [rbx + Rm.pending], rsi
    jmp .go_on
.fail_now:
    mov rdi, rbx
    call rm_failed
    jmp .go_on
.no_error:
    cmp qword [r12 + NkWalkEntry.after], 0
    jne .after
    mov qword [rbx + Rm.started], 1
    cmp rsi, DT_DIR
    je .dir
    mov rdi, [r12 + NkWalkEntry.dirfd]  ; anything else: one unlink
    mov rsi, [r12 + NkWalkEntry.name]
    xor edx, edx
    mov eax, SYS_unlinkat
    syscall
    test rax, rax
    jns .go_on
    mov rsi, rax
    jmp .fail_now
.dir:
    mov rax, [rbx + Rm.fails]           ; failures so far: if more come
    mov [r12 + NkWalkEntry.data], rax   ; from inside, ENOTEMPTY is no news
    cmp qword [rbx + Rm.xdev], 0
    je .go_on
    mov rdi, [r12 + NkWalkEntry.dirfd]
    mov rsi, [r12 + NkWalkEntry.name]
    mov rdx, rsp
    mov r10d, AT_SYMLINK_NOFOLLOW
    mov eax, SYS_newfstatat
    syscall
    test rax, rax
    js .skip_failed
    mov rax, [rsp + ST_DEV]
    cmp qword [r12 + NkWalkEntry.depth], 0
    jne .other_fs
    mov [rbx + Rm.dev], rax             ; the top's file system
    jmp .go_on
.other_fs:
    cmp rax, [rbx + Rm.dev]
    je .go_on
    mov rax, -EXDEV                     ; a mount point: not entered
.skip_failed:
    mov rdi, rbx
    mov rsi, rax
    call rm_failed
    mov eax, WALK_SKIP
    jmp .ret
.after:                                 ; all in it is done: the directory
    mov rdi, [r12 + NkWalkEntry.dirfd]
    mov rsi, [r12 + NkWalkEntry.name]
    mov edx, AT_REMOVEDIR
    mov eax, SYS_unlinkat
    syscall
    mov rsi, [rbx + Rm.pending]
    mov qword [rbx + Rm.pending], 0
    test rax, rax
    jns .go_on
    test rsi, rsi
    jnz .fail_now                       ; it stays because it could not be read
    mov rsi, rax
    cmp rax, -ENOTEMPTY
    jne .fail_now
    mov rax, [rbx + Rm.fails]
    cmp rax, [r12 + NkWalkEntry.data]
    je .fail_now                        ; something new appeared in it
.go_on:
    xor eax, eax                        ; WALK_CONTINUE
.ret:
    add rsp, STAT_SIZE + 8
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_path_join(dst, a, b, size) -> rax = length of the full result
;   dst = a, one '/', b (b's leading slashes dropped; no '/' added if a is
;   empty or already ends in '/'). Never writes more than size bytes.
; -----------------------------------------------------------------------------
nk_path_join:
    xor eax, eax                        ; length so far
    lea r8, [rcx - 1]                   ; last byte we may use for text
    cmp byte [rsi], 0
    je .b_whole
.a:
    mov r9b, [rsi]
    test r9b, r9b
    jz .a_done
    call .put
    inc rsi
    jmp .a
.a_done:
    cmp byte [rsi - 1], '/'
    je .b_skip
    mov r9b, '/'
    call .put
.b_skip:
    cmp byte [rdx], '/'
    jne .b_whole
    inc rdx
    jmp .b_skip
.b_whole:
    mov r9b, [rdx]
    test r9b, r9b
    jz .end
    call .put
    inc rdx
    jmp .b_whole
.end:
    test rcx, rcx
    jz .ret
    mov r9, rax
    cmp r9, r8
    jbe .nul
    mov r9, r8
.nul:
    mov byte [rdi + r9], 0
.ret:
    ret
.put:                                   ; byte r9b at position rax, if it fits
    test rcx, rcx
    jz .skip
    cmp rax, r8
    jae .skip
    mov [rdi + rax], r9b
.skip:
    inc rax
    ret

; -----------------------------------------------------------------------------
; nk_path_base(s) -> rax = pointer after the last '/' (or s)
; -----------------------------------------------------------------------------
nk_path_base:
    mov rax, rdi
.loop:
    mov cl, [rdi]
    test cl, cl
    jz .ret
    inc rdi
    cmp cl, '/'
    jne .loop
    mov rax, rdi
    jmp .loop
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_path_dir(dst, s, size) -> rax = length of the directory part
;   Like Python's os.path.dirname: s up to its last '/', trailing slashes
;   removed unless it is only slashes.
; -----------------------------------------------------------------------------
nk_path_dir:
    push rdi
    push rdx
    mov rdi, rsi
    call nk_path_base
    pop rdx
    pop rdi
    mov rcx, rax
    sub rcx, rsi                        ; length of the head (with slash)
    mov r8, rcx
.strip:
    test r8, r8
    jz .all_slashes
    cmp byte [rsi + r8 - 1], '/'
    jne .copy_len
    dec r8
    jmp .strip
.all_slashes:
    mov r8, rcx                         ; "/" or "//": keep them
.copy_len:
    mov rax, r8                         ; result: the full length
    test rdx, rdx
    jz .ret
    dec rdx
    cmp r8, rdx
    jbe .copy
    mov r8, rdx                         ; cut to size - 1
.copy:
    xor ecx, ecx
.byte:
    cmp rcx, r8
    jae .nul
    mov r9b, [rsi + rcx]
    mov [rdi + rcx], r9b
    inc rcx
    jmp .byte
.nul:
    mov byte [rdi + rcx], 0
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_path_ext(s) -> rax = pointer to the last '.' of the last component, or
;   to the NUL if there is none or only leading dots come before it
;   (Python's os.path.splitext)
; -----------------------------------------------------------------------------
nk_path_ext:
    call nk_path_base
    mov rsi, rax                        ; component start
    xor edx, edx                        ; last dot
    xor r8d, r8d                        ; 1 once a non-dot was seen
    xor r9d, r9d                        ; ... before the last dot
.loop:
    mov cl, [rax]
    test cl, cl
    jz .end
    cmp cl, '.'
    jne .other
    mov rdx, rax
    mov r9d, r8d
    inc rax
    jmp .loop
.other:
    mov r8d, 1
    inc rax
    jmp .loop
.end:
    test rdx, rdx
    jz .ret                             ; no dot: rax is at the NUL
    test r9d, r9d
    jz .ret                             ; only dots before it
    mov rax, rdx
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_file_type(path) -> rax = DT_* (lstat) or -errno
; nk_file_size(path) -> rax = size (stat) or -errno
; nk_is_dir(path)    -> rax = 1 / 0 (stat)
; -----------------------------------------------------------------------------
nk_file_type:
    mov r10d, AT_SYMLINK_NOFOLLOW
    sub rsp, STAT_SIZE + 8
    call stat_path
    test rax, rax
    js .ret
    mov eax, [rsp + st_mode]
    shr eax, 12
    and eax, 15                         ; S_IFMT >> 12 is the DT_* number
.ret:
    add rsp, STAT_SIZE + 8
    ret
nk_file_size:
    xor r10d, r10d
    sub rsp, STAT_SIZE + 8
    call stat_path
    test rax, rax
    js .ret
    mov rax, [rsp + st_size]
.ret:
    add rsp, STAT_SIZE + 8
    ret
nk_is_dir:
    xor r10d, r10d
    sub rsp, STAT_SIZE + 8
    call stat_path
    test rax, rax
    js .no
    mov eax, [rsp + st_mode]
    and eax, 0xF000
    cmp eax, 0x4000                     ; S_IFDIR
    jne .no
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    add rsp, STAT_SIZE + 8
    ret

; stat_path: fstatat(AT_FDCWD, rdi, the caller's [rsp], r10)
stat_path:
    lea rdx, [rsp + 8]
    mov rsi, rdi
    mov rdi, AT_FDCWD
    mov eax, SYS_newfstatat
    syscall
    ret

; -----------------------------------------------------------------------------
; nk_glob_match(pattern, s) -> rax = 1 if s matches, else 0
;   fnmatch(pattern, s, 0) rules, byte by byte: * ? [set] [!set] [^set] \x.
;   One remembered '*' is enough: on a mismatch the last '*' takes one more
;   byte and matching restarts after it.
; -----------------------------------------------------------------------------
nk_glob_match:
    xor r8d, r8d                        ; r8 = pattern after the last '*'
    xor r9d, r9d                        ; r9 = where that '*' match ends in s
.loop:
    movzx eax, byte [rdi]
    cmp al, '*'
    je .star
    test al, al
    jz .pattern_end
    movzx r10d, byte [rsi]              ; the byte to match
    test r10d, r10d
    jz .no                              ; s ended, the pattern did not
    cmp al, '?'
    je .one
    cmp al, '['
    je .set
    cmp al, '\'
    jne .literal
    movzx eax, byte [rdi + 1]           ; \x: the character x
    test al, al
    jz .no                              ; a lone '\' at the end never matches
    inc rdi
.literal:
    cmp eax, r10d
    jne .backtrack
.one:
    inc rdi
    inc rsi
    jmp .loop
.star:
    inc rdi
    cmp byte [rdi], '*'
    je .star
    cmp byte [rdi], 0
    je .yes                             ; a final '*' takes the rest
    mov r8, rdi
    mov r9, rsi
    jmp .loop
.pattern_end:
    cmp byte [rsi], 0
    je .yes
.backtrack:
    test r8, r8
    jz .no
    inc r9                              ; the '*' takes one more byte
    cmp byte [r9 - 1], 0
    je .no
    mov rdi, r8
    mov rsi, r9
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; [set]: rdi at '[', r10d = the byte. On a match: rdi after ']', go on.
; No closing ']': the '[' is an ordinary character.
; r11d: bit 0 = the byte is in the set, bit 1 = the set is negated.
.set:
    lea rdx, [rdi + 1]                  ; rdx walks the set
    xor r11d, r11d
    cmp byte [rdx], '!'
    je .negate
    cmp byte [rdx], '^'
    jne .first
.negate:
    mov r11d, 2
    inc rdx
.first:
    movzx eax, byte [rdx]
    cmp al, ']'                         ; a ']' first is an ordinary member
    je .member
.item:
    movzx eax, byte [rdx]
    test al, al
    jz .unclosed
    cmp al, ']'
    je .set_end
.member:
    cmp al, '\'
    jne .lo
    inc rdx                             ; \x inside a set: x
    movzx eax, byte [rdx]
    test al, al
    jz .unclosed
.lo:
    inc rdx                             ; eax = a member, or a range's low end
    cmp byte [rdx], '-'
    jne .single
    movzx ecx, byte [rdx + 1]
    cmp cl, ']'
    je .single                          ; "a-]": '-' is a member too
    test cl, cl
    jz .no                              ; "[a-" at the end: never matches
    add rdx, 2                          ; past '-' and the high end
    cmp cl, '\'
    jne .range
    movzx ecx, byte [rdx]               ; escaped high end
    test cl, cl
    jz .no
    inc rdx
.range:
    cmp r10d, eax                       ; low <= byte <= high (z-a: empty)
    jb .item
    cmp r10d, ecx
    ja .item
    or r11d, 1
    jmp .item
.single:
    cmp eax, r10d
    jne .item
    or r11d, 1
    jmp .item
.set_end:
    test r11d, r11d                     ; not in it, not negated
    jz .backtrack
    cmp r11d, 3                         ; in it, but negated
    je .backtrack
    lea rdi, [rdx + 1]
    inc rsi
    jmp .loop
.unclosed:
    mov eax, '['
    jmp .literal
