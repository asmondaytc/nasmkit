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
  .path:  resb PATH_MAX ; the current path
  .hand:  resq NK_WALK_MAX_DEPTH + 1    ; one NkDir per level, kept for
endstruc                                ; the whole walk (allocated once)

section .text
global nk_dir_open, nk_dir_open_at, nk_dir_next, nk_dir_close, nk_dir_walk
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
; -----------------------------------------------------------------------------
nk_dir_walk:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, Walk_size + STAT_SIZE
    and rsp, -16
    mov rbx, rsp                        ; rbx = Walk state
    mov [rbx + Walk.cb], rsi
    mov [rbx + Walk.ctx], rdx
    xor eax, eax
    mov [rbx + Walk.err], rax
    mov [rbx + Walk.stop], rax
    mov r12, rdi                        ; the path as given
    lea rdi, [rbx + Walk.hand]          ; no handles yet
    mov ecx, NK_WALK_MAX_DEPTH + 1
    xor eax, eax
    rep stosq
    mov rdi, r12
    call nk_strlen
    mov r13, rax                        ; its length
    cmp rax, PATH_MAX
    jb .fits
    mov rdi, rbx
    mov rsi, r12
    mov rdx, -ENAMETOOLONG
    xor ecx, ecx
    call cb_call
    jmp .ret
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
    mov rdi, rbx
    lea rsi, [rbx + Walk.path]
    mov rdx, rax
    xor ecx, ecx
    call cb_call
    jmp .ret
.stat_ok:
    mov r14d, [rbx + Walk_size + st_mode]
    shr r14d, 12
    and r14d, 15                        ; DT_* type
    mov rdi, rbx
    lea rsi, [rbx + Walk.path]
    mov rdx, r14
    xor ecx, ecx
    call cb_call
    cmp r14d, DT_DIR
    jne .ret
    cmp rax, WALK_SKIP
    je .ret
    cmp qword [rbx + Walk.stop], 0
    jne .ret
    mov rdi, rbx
    mov rsi, AT_FDCWD
    lea rdx, [rbx + Walk.path]
    mov ecx, 1
    mov r8, r13
    call walk_dir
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

; cb_call(walk, path, type, depth) -> rax = what the callback returned.
; Counts errors (type < 0), notes WALK_STOP, calls with rsp 16-aligned.
cb_call:
    push rbx
    push rbp
    mov rbp, rsp
    and rsp, -16
    mov rbx, rdi
    test rdx, rdx
    jns .call
    inc qword [rbx + Walk.err]
.call:
    mov rdi, rsi
    mov rsi, rdx
    mov rdx, rcx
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

; walk_dir(walk, dirfd, name, depth, len): report everything in the
; directory NAME (opened relative to DIRFD; its path is Walk.path, len
; bytes long) at DEPTH, going down into subdirectories.
walk_dir:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov rbx, rdi                        ; walk state
    mov r12, rcx                        ; depth of the entries
    mov r13, r8                         ; length of this directory's path
    mov r14, [rbx + Walk.hand + rcx * 8]    ; this level's handle
    test r14, r14
    jnz .have_handle
    push rsi
    push rdx
    mov edi, NkDir_size
    call nk_mem_alloc
    pop rdx
    pop rsi
    mov r14, rax
    mov [rbx + Walk.hand + r12 * 8], rax
    test rax, rax
    jnz .have_handle
    mov rdx, -ENOMEM
    jmp .error
.have_handle:
    mov rdi, rsi
    mov rsi, rdx
    mov edx, OPEN_DIR_FLAGS | O_NOFOLLOW
    mov eax, SYS_openat
    syscall
    test rax, rax
    jns .opened
    mov rdx, rax
    jmp .error
.opened:
    mov [r14 + NkDir.fd], rax
    xor eax, eax
    mov [r14 + NkDir.pos], rax
    mov [r14 + NkDir.len], rax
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
    mov ebp, edx                        ; type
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
    xor esi, esi
.copy:
    mov al, [r15 + rsi]
    mov [rcx + rsi], al
    inc rsi
    test al, al
    jnz .copy
    mov rdi, rbx
    lea rsi, [rbx + Walk.path]
    mov edx, ebp
    mov rcx, r12
    call cb_call
    cmp ebp, DT_DIR
    jne .next
    cmp rax, WALK_SKIP
    je .next
    cmp qword [rbx + Walk.stop], 0
    jne .close
    cmp r12, NK_WALK_MAX_DEPTH
    jb .down
    mov rdi, rbx
    lea rsi, [rbx + Walk.path]
    mov rdx, -ELOOP
    mov rcx, r12
    call cb_call
    jmp .next
.down:
    lea rdi, [rbx + Walk.path]
    call nk_strlen
    mov r8, rax                         ; the subdirectory's path length
    mov rdi, rbx
    mov rsi, [r14 + NkDir.fd]
    mov rdx, r15
    lea rcx, [r12 + 1]
    call walk_dir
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
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
; report error rdx for this directory (its path, its own depth)
.report_dir:
    mov rdi, rbx
    lea rsi, [rbx + Walk.path]
    lea rcx, [r12 - 1]
    jmp cb_call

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
