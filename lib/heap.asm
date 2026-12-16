; =============================================================================
;  lib/heap.asm - memory allocator for heap.inc (no libc needed)     (nasmkit)
; =============================================================================
;  void *nk_mem_alloc(size)          -> block of >= size bytes, 16-aligned; 0
;                                       if out of memory. Contents undefined.
;  void *nk_mem_alloc_zero(size)     -> same, filled with zeros
;  void  nk_mem_free(p)              -> give the block back (p = 0: nothing)
;  void *nk_mem_realloc(p, size)     -> resize, keeping the contents; may
;                                       move; 0 if out of memory (p unchanged)
;  long  nk_mem_size(p)              -> usable bytes in the block
;
;  Every block has a 16-byte header:
;      [p - 16]  capacity (usable bytes)
;      [p - 8]   tag: HEAP_LIVE | class (0..7, CLASS_BIG, CLASS_MMAP)
;  A freed block's tag becomes HEAP_FREED, so freeing it again, or freeing a
;  pointer that did not come from nk_mem_alloc, is reported and the program
;  is stopped with SIGABRT instead of silently corrupting memory.
;
;  SMALL blocks (up to 2048 bytes) come from 8 size classes (16 ... 2048),
;  carved from 64 KiB chunks. A freed small block is not reused at once: it
;  waits in a holding area (HOLD_BYTES in all, oldest out first), filled with
;  FREE_FILL. When it leaves, the fill is checked (a write through a stale
;  pointer is reported) and the block goes onto its class's free list. So a
;  second free is caught unless 1 MiB of other small blocks was freed in
;  between.
;
;  BIG blocks (over 2048 bytes) come from a REGION: 1 TiB of address space
;  reserved with no access and no memory behind it (MAP_NORESERVE). Blocks
;  are handed out in increasing order, each followed by an inaccessible
;  guard page, and an address is NEVER handed out twice. Freeing gives the
;  memory back (madvise) and removes all access (mprotect): any use of a
;  freed big block faults at once, running off the end faults at the guard
;  page, and a second free is always recognised, because a bitmap (one bit
;  per page of the region) marks the first page of every live block. When
;  a region is used up another is reserved (up to MAX_REGIONS); if address
;  space runs out (ulimit -v) or the kernel's mapping limit is reached, big
;  blocks fall back to plain mmap/munmap (CLASS_MMAP).
;
;  DEBUG MODE: with NK_HEAP_DEBUG=1 in the environment, EVERY block is a
;  region block, placed at the END of its pages so its last byte touches
;  the guard page (like Electric Fence). Every use after free and every
;  write past a block (beyond the 16-byte rounding) crashes at the faulty
;  instruction. It costs at least 4 KiB of memory per block: a mode for
;  finding bugs, not for normal runs.
;  Thread-safe: once a second thread exists (nk_threads_active), every call
;  takes one mutex; before that there is no locking at all.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

%define CHUNK           65536
%define NCLASSES        8
%define MAX_SMALL       2048
%define HEAP_LIVE       0x4E4B4C4956450000      ; "NKLIVE" in the high bytes
%define HEAP_FREED      0x4E4B465245454400      ; "NKFREED"
%define TAG_MASK        0xFFFFFFFFFFFF0000
%define CLASS_BIG       0xFF                    ; a block in a region
%define CLASS_MMAP      0xFE                    ; a big block of its own (fallback)
%define SIGABRT         6
%define REGION          (1 << 40)               ; 1 TiB of addresses per region
%define REGION_PAGES    (REGION >> 12)
%define BITMAP_BYTES    (REGION_PAGES >> 3)     ; 32 MiB, touched sparsely
%define MAX_REGIONS     64
%define MAP_NORESERVE   0x4000
%define HOLD_BYTES      (1 << 20)               ; freed small blocks held back
%define HOLD_MAX        (HOLD_BYTES / 16)       ; entries (a power of two)
%define FREE_FILL       0xDD
%define FREE_FILL8      0xDDDDDDDDDDDDDDDD
%define SMALL_AREA      (1 << 36)               ; 64 GiB of addresses for small blocks
%define MODE_NORMAL     1
%define MODE_DEBUG      2

section .bss
free_lists: resq NCLASSES               ; head of each class's free list
chunk_next: resq 1                      ; carving position in current chunk
chunk_end:  resq 1
reg_start:  resq MAX_REGIONS            ; each region: first address,
reg_bits:   resq MAX_REGIONS            ;   its live-block bitmap
reg_count:  resq 1
reg_next:   resq 1                      ; next free address in the newest region
reg_end:    resq 1
no_regions: resb 1                      ; 1 = reserving failed: use plain mmap
heap_mode:  resb 1                      ; 0 = not decided yet
small_state: resb 1                     ; 0: not yet, 1: the area exists, 2: none
alignb 8
small_start: resq 1                     ; the small-block area: chunks are
small_next:  resq 1                     ; handed out up to small_next
small_end:   resq 1
alignb 8
hold_ring:  resq HOLD_MAX               ; freed small blocks, oldest first
hold_first: resq 1                      ; index of the oldest
hold_count: resq 1
hold_bytes: resq 1                      ; their capacities, added up
alignb 8
heap_lock:  resq 1                      ; the mutex (a dword; used once threads exist)

section .rodata
msg_double:  db "nasmkit: mem_free/mem_realloc: block already freed (double free): "
msg_double_len equ $ - msg_double
msg_invalid: db "nasmkit: mem_free/mem_realloc: not a block from mem_alloc: "
msg_invalid_len equ $ - msg_invalid
msg_unmapped: db "nasmkit: mem_free/mem_realloc/mem_size: not a live block (a big block freed already, or a wild pointer): "
msg_unmapped_len equ $ - msg_unmapped
msg_written: db "nasmkit: a block was written after mem_free (use after free; run with NK_HEAP_DEBUG=1 to stop at the write): "
msg_written_len equ $ - msg_written
msg_debug:   db "nasmkit: NK_HEAP_DEBUG=1: every block on its own pages (slow; much more memory)", 10
msg_debug_len equ $ - msg_debug
environ_path: db "/proc/self/environ", 0
debug_var:   db "NK_HEAP_DEBUG=1", 0       ; matched with its NUL
debug_var_len equ $ - debug_var

section .text
global nk_mem_alloc, nk_mem_alloc_zero, nk_mem_free, nk_mem_realloc, nk_mem_size
extern nk_fput_hex, nk_mem_set, nk_mem_copy, nk_mutex_lock, nk_mutex_unlock, nk_threads_active

; size_class(rdi = size) -> rax = class 0..7, or -1 for a big block
;   rcx = class capacity
size_class:
    xor eax, eax
    mov ecx, 16
.next:
    cmp rdi, rcx
    jbe .done
    inc eax
    shl ecx, 1
    cmp ecx, MAX_SMALL
    jbe .next
    mov rax, -1
.done:
    ret

; heap_init() - decide the mode once: NK_HEAP_DEBUG=1 in the environment?
;   Reads /proc/self/environ, so it works whether or not the program called
;   args_init. Clobbers caller-saved registers.
heap_init:
    push rbx
    push r12
    push r13
    sub rsp, 4096 + 8                   ; read buffer (keeps 16-alignment)
    mov byte [heap_mode], MODE_NORMAL
    mov eax, SYS_open
    lea rdi, [environ_path]
    xor esi, esi                        ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .out
    mov rbx, rax                        ; fd
    xor r12d, r12d                      ; how much of debug_var matches (-1: no)
.read:
    mov eax, SYS_read
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 4096
    syscall
    test rax, rax
    jle .close
    xor r13d, r13d                      ; position in the buffer
.byte:
    cmp r13, rax
    jae .read
    movzx ecx, byte [rsp + r13]
    inc r13
    test r12, r12
    js .skip
    lea rdx, [debug_var]
    cmp cl, [rdx + r12]
    jne .nomatch
    inc r12
    cmp r12, debug_var_len
    jne .byte
    mov byte [heap_mode], MODE_DEBUG    ; the whole entry matched
    jmp .close
.nomatch:
    mov r12, -1
.skip:
    test ecx, ecx                       ; a NUL starts the next entry
    jnz .byte
    xor r12d, r12d
    jmp .byte
.close:
    mov rdi, rbx
    mov eax, SYS_close
    syscall
    cmp byte [heap_mode], MODE_DEBUG
    jne .out
    mov edi, STDERR
    lea rsi, [msg_debug]
    mov edx, msg_debug_len
    mov eax, SYS_write
    syscall
.out:
    add rsp, 4096 + 8
    pop r13
    pop r12
    pop rbx
    ret

; small_chunk() -> rax = a new CHUNK of readable, writable memory, or -errno
;   Chunks come one after another from one reserved area (SMALL_AREA bytes
;   of addresses, memory only when touched: MAP_NORESERVE), so check_block
;   can tell a small block's address from two comparisons. If the area
;   cannot be reserved (ulimit -v) or is full, a chunk gets its own mapping
;   (and check_block asks the kernel instead).
small_chunk:
    cmp byte [small_state], 1
    je .take
    ja .own                             ; 2: no area
    ; reserve the area, once
    xor edi, edi
    mov rsi, SMALL_AREA
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    test rax, rax
    js .no_area
    mov [small_start], rax
    mov [small_next], rax
    ; no transparent huge pages here: one would make the first small block
    ; cost 2 MiB of memory; 4 KiB pages are used as they are touched
    push rax
    mov rdi, rax
    mov rsi, SMALL_AREA
    mov edx, 15                         ; MADV_NOHUGEPAGE
    mov eax, SYS_madvise
    syscall
    pop rax
    mov rcx, SMALL_AREA
    add rcx, rax
    mov [small_end], rcx
    mov byte [small_state], 1
.take:
    mov rax, [small_next]
    lea rcx, [rax + CHUNK]
    cmp rcx, [small_end]
    ja .own                             ; full: plain mappings from now on
    mov [small_next], rcx
    ret
.no_area:
    mov byte [small_state], 2
.own:
    xor edi, edi
    mov esi, CHUNK
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    ret

; find_region(rdi = user pointer) -> rax = index of the region holding it,
;   or -1; clobbers rcx, rdx
find_region:
    mov rcx, [reg_count]
.next:
    dec rcx
    js .none
    mov rax, rdi
    sub rax, [reg_start + rcx*8]
    jb .next
    mov rdx, REGION
    cmp rax, rdx
    jae .next
    mov rax, rcx
    ret
.none:
    mov rax, -1
    ret

; new_region() -> rax = 0, or -1 if no address space is left (then
;   no_regions is set and big blocks use plain mmap from now on)
new_region:
    cmp qword [reg_count], MAX_REGIONS
    jae .fail
    xor edi, edi
    mov rsi, REGION
    mov edx, PROT_NONE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    test rax, rax
    js .fail
    push rax
    xor edi, edi
    mov esi, BITMAP_BYTES
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    pop rdx                             ; region start
    test rax, rax
    js .fail_unmap
    mov rcx, [reg_count]
    mov [reg_start + rcx*8], rdx
    mov [reg_bits + rcx*8], rax
    inc qword [reg_count]
    mov [reg_next], rdx
    mov rax, REGION
    add rax, rdx
    mov [reg_end], rax
    xor eax, eax
    ret
.fail_unmap:
    mov rdi, rdx
    mov rsi, REGION
    mov eax, SYS_munmap
    syscall
.fail:
    mov byte [no_regions], 1
    mov rax, -1
    ret

; region_take(rdi = length, whole pages) -> rax = first page of a fresh,
;   accessible block in the region (marked live, guard page after it), or 0
;   if the region cannot be used (then use own_mapping); rdx = the length
region_take:
    push rbx
    push r12
    mov r12, rdi
    cmp byte [no_regions], 0
    jne .fail
    mov rax, REGION / 2
    cmp r12, rax
    jae .fail                           ; enormous: does not fit a region
    mov rax, [reg_next]
    lea rax, [rax + r12 + 4096]
    cmp rax, [reg_end]
    jbe .room
    call new_region
    test rax, rax
    js .fail
.room:
    mov rbx, [reg_next]
    lea rax, [rbx + r12 + 4096]         ; the next block starts after a guard
    mov [reg_next], rax
    mov rdi, rbx
    mov rsi, r12
    mov edx, PROT_READ | PROT_WRITE
    mov eax, SYS_mprotect
    syscall
    test rax, rax
    jnz .fail                           ; usually vm.max_map_count reached
    mov rcx, [reg_count]
    dec rcx
    mov rax, rbx
    sub rax, [reg_start + rcx*8]
    shr rax, 12
    mov rdx, [reg_bits + rcx*8]
    bts [rdx], rax                      ; live
    mov rax, rbx
    mov rdx, r12
    pop r12
    pop rbx
    ret
.fail:
    xor eax, eax
    mov rdx, r12
    pop r12
    pop rbx
    ret

; own_mapping(rdi = length, whole pages) -> rax = user pointer of a block
;   with a mapping of its own (CLASS_MMAP), or 0
own_mapping:
    push rdi
    mov rsi, rdi
    xor edi, edi
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    pop rsi
    test rax, rax
    js .oom
    sub rsi, 16
    mov [rax], rsi                      ; capacity
    mov rdx, HEAP_LIVE | CLASS_MMAP
    mov [rax + 8], rdx
    add rax, 16
    ret
.oom:
    xor eax, eax
    ret

; check_block(rdi = user pointer) -> rax = its tag (al = class) if it is a
;   live block; otherwise reports and stops the program. Keeps rdi, rsi.
check_block:
    test dil, 15
    jnz .unmapped                       ; blocks are 16-byte aligned
    cmp rdi, 4096
    jb .unmapped
    ; in the small-block area, below what has been handed out? Then its
    ; header can be read: no system call needed (the common case)
    mov rax, rdi
    sub rax, 16
    cmp rax, [small_start]
    jb .not_small
    cmp rdi, [small_next]
    jbe .read_tag
.not_small:
    ; inside a region? Then the bitmap knows whether the block whose header
    ; is on this page is live (a freed block must not be read: no access)
    call find_region                    ; rax = region index, or -1
    test rax, rax
    js .not_region
    lea rcx, [rdi - 16]
    and rcx, -4096
    sub rcx, [reg_start + rax*8]
    shr rcx, 12                         ; page number in the region
    mov rax, [reg_bits + rax*8]
    bt [rax], rcx
    jnc .double                         ; not live: freed already
    jmp .read_tag
.not_region:
    ; the header must be readable: a wild pointer would fault here
    push rdi
    push rsi
    push rdx
    sub rsp, 8
    lea rdi, [rdi - 16]
    and rdi, -4096
    mov esi, 1
    mov rdx, rsp
    mov eax, SYS_mincore                ; -ENOMEM if not mapped
    syscall
    add rsp, 8
    pop rdx
    pop rsi
    pop rdi
    test rax, rax
    jnz .unmapped
.read_tag:
    mov rax, [rdi - 8]
    mov rcx, rax
    mov rdx, TAG_MASK
    and rcx, rdx
    mov rdx, HEAP_LIVE
    cmp rcx, rdx
    jne .bad
    ret
.double:
    lea rsi, [msg_double]
    mov edx, msg_double_len
    jmp report
.unmapped:
    lea rsi, [msg_unmapped]
    mov edx, msg_unmapped_len
    jmp report
.bad:
    mov rdx, HEAP_FREED
    cmp rax, rdx
    lea rsi, [msg_double]
    mov edx, msg_double_len
    je report
    lea rsi, [msg_invalid]
    mov edx, msg_invalid_len
    ; fall through

; report(rsi = message, edx = its length, rdi = pointer) - print, then stop
;   the program with SIGABRT (a crash_report shows where)
report:
    push rdi
    mov edi, STDERR
    mov eax, SYS_write
    syscall
    pop rsi
    mov edi, STDERR
    mov edx, 1
    call nk_fput_hex                    ; the pointer
    push 10
    mov edi, STDERR
    mov rsi, rsp
    mov edx, 1
    mov eax, SYS_write
    syscall
    pop rax
    mov eax, SYS_getpid
    syscall
    mov rdi, rax
    mov esi, SIGABRT
    mov eax, SYS_kill
    syscall
    mov edi, 134                        ; (if SIGABRT is ignored)
    mov eax, SYS_exit_group
    syscall

; -----------------------------------------------------------------------------
m_alloc:
    movzx eax, byte [heap_mode]
    cmp eax, MODE_NORMAL
    je .normal
    test eax, eax
    jnz .debug
    push rdi
    call heap_init
    pop rdi
    jmp m_alloc
.normal:
    call size_class
    test rax, rax
    js .big
    ; small: pop from the free list, or carve from the chunk
    lea rdx, [free_lists]
    mov r8, [rdx + rax*8]
    test r8, r8
    jz .carve
    mov r9, [r8]                        ; next free block
    mov [rdx + rax*8], r9
    jmp .tag
.carve:
    mov r8, [chunk_next]
    lea r9, [r8 + rcx + 16]             ; header + capacity
    cmp r9, [chunk_end]
    jbe .take
    ; new chunk (the rest of the old one is left unused): the next piece of
    ; the small-block area, or, without one, a mapping of its own
    push rax
    push rcx
    push rdi
    call small_chunk
    pop rdi
    pop rcx
    test rax, rax
    js .oom_pop
    mov r8, rax
    add rax, CHUNK
    mov [chunk_end], rax
    pop rax
    lea r9, [r8 + rcx + 16]
.take:
    mov [chunk_next], r9
    add r8, 16                          ; user pointer
.tag:
    mov [r8 - 16], rcx                  ; capacity
    mov rdx, HEAP_LIVE
    or rdx, rax
    mov [r8 - 8], rdx
    mov rax, r8
    ret
.oom_pop:
    pop rax
.oom:
    xor eax, eax
    ret
.big:
    ; header + size, rounded up to whole pages; the block fills them
    mov rsi, rdi
    add rsi, 16 + 4095
    jc .oom                             ; size near 2^64: cannot exist
    and rsi, -4096
    mov rdi, rsi
    push rdi
    call region_take
    pop rdi
    test rax, rax
    jz own_mapping
    lea rcx, [rdx - 16]
    mov [rax], rcx                      ; capacity
    mov rdx, HEAP_LIVE | CLASS_BIG
    mov [rax + 8], rdx
    add rax, 16
    ret
.debug:
    ; every block on its own pages, ending exactly at the guard page
    mov rsi, rdi
    add rsi, 15
    jc .oom
    and rsi, -16                        ; capacity: size rounded up to 16
    jnz .sized
    mov esi, 16
.sized:
    mov rdi, rsi
    add rdi, 16 + 4095
    jc .oom
    and rdi, -4096
    push rsi
    push rdi
    call region_take
    pop rdi
    pop rsi
    test rax, rax
    jz own_mapping                      ; (then it starts at its page)
    add rax, rdx
    sub rax, rsi                        ; user pointer: capacity before the end
    mov [rax - 16], rsi
    mov rdx, HEAP_LIVE | CLASS_BIG
    mov [rax - 8], rdx
    ret

; ---- the public entry points: locked once threads exist ----------------------
; Single-threaded programs (nk_threads_active = 0) go straight to the code;
; once thread_start has run, one mutex keeps the heap consistent.
%macro locked 1                         ; the routine doing the work
    cmp byte [nk_threads_active], 0
    je %1
    push rdi
    push rsi
    lea rdi, [heap_lock]
    call nk_mutex_lock
    pop rsi
    pop rdi
    call %1
    push rax
    push rdx
    lea rdi, [heap_lock]
    call nk_mutex_unlock
    pop rdx
    pop rax
    ret
%endmacro
nk_mem_alloc:   locked m_alloc
nk_mem_free:    locked m_free
nk_mem_realloc: locked m_realloc
nk_mem_size:    locked m_size

; -----------------------------------------------------------------------------
nk_mem_alloc_zero:
    push rdi
    call nk_mem_alloc
    pop rdx
    test rax, rax
    jz .done
    push rax
    mov rdi, rax
    xor esi, esi
    call nk_mem_set                     ; recycled blocks are not zero
    pop rax
.done:
    ret

; -----------------------------------------------------------------------------
m_free:
    test rdi, rdi
    jz .done
    call check_block
    movzx eax, al                       ; class
    cmp eax, CLASS_BIG
    je .region
    cmp eax, CLASS_MMAP
    je .own
    ; small: mark freed, fill, and hold it back before it can be reused
    mov rdx, HEAP_FREED
    mov [rdi - 8], rdx
    push rdi
    mov rdx, [rdi - 16]
    mov esi, FREE_FILL
    call nk_mem_set
    pop rdi
    jmp hold
.done:
    ret
.region:
    ; memory back to the system, addresses kept with no access, live bit
    ; cleared: the address is never handed out again
    push rbx
    push r12
    push r13
    mov rbx, rdi                        ; user pointer
    lea r12, [rdi - 16]
    and r12, -4096                      ; the block's first page
    mov r13, rdi
    add r13, [rdi - 16]
    sub r13, r12                        ; length: up to the end of its pages
    call find_region
    mov rcx, r12
    sub rcx, [reg_start + rax*8]
    shr rcx, 12
    mov rax, [reg_bits + rax*8]
    btr [rax], rcx
    mov rdi, r12
    mov rsi, r13
    mov edx, MADV_DONTNEED
    mov eax, SYS_madvise
    syscall
    mov rdi, r12
    mov rsi, r13
    mov edx, PROT_NONE
    mov eax, SYS_mprotect
    syscall
    pop r13
    pop r12
    pop rbx
    ret
.own:
    ; a fallback block with its own mapping
    mov rdx, HEAP_FREED
    mov [rdi - 8], rdx
    mov rsi, [rdi - 16]
    add rsi, 16
    sub rdi, 16
    mov eax, SYS_munmap
    syscall
    ret

; hold(rdi = freed small block) - put it at the end of the holding area;
;   while the area is over its limit, the oldest block leaves: its fill is
;   checked and it goes onto its class's free list
hold:
    mov rcx, [hold_first]
    add rcx, [hold_count]
    and rcx, HOLD_MAX - 1
    lea rax, [hold_ring]
    mov [rax + rcx*8], rdi
    inc qword [hold_count]
    mov rax, [rdi - 16]
    add [hold_bytes], rax
.trim:
    cmp qword [hold_bytes], HOLD_BYTES
    ja .release
    cmp qword [hold_count], HOLD_MAX
    jae .release
    ret
.release:
    mov rcx, [hold_first]
    lea rax, [hold_ring]
    mov rdi, [rax + rcx*8]
    inc rcx
    and rcx, HOLD_MAX - 1
    mov [hold_first], rcx
    dec qword [hold_count]
    mov rax, [rdi - 16]
    sub [hold_bytes], rax
    ; still exactly as it was left? (tag and fill)
    mov rax, [rdi - 8]
    mov rdx, HEAP_FREED
    cmp rax, rdx
    jne .written
    mov rcx, [rdi - 16]
    shr rcx, 3
    mov rax, FREE_FILL8
    mov rdx, rdi
.check:
    cmp [rdx], rax
    jne .written
    add rdx, 8
    dec rcx
    jnz .check
    ; onto the free list of its class
    push rdi
    mov rdi, [rdi - 16]
    call size_class
    pop rdi
    lea rdx, [free_lists]
    mov rcx, [rdx + rax*8]
    mov [rdi], rcx
    mov [rdx + rax*8], rdi
    jmp .trim
.written:
    lea rsi, [msg_written]
    mov edx, msg_written_len
    jmp report

; -----------------------------------------------------------------------------
m_size:
    push rdi
    call check_block
    pop rdi
    mov rax, [rdi - 16]
    ret

; -----------------------------------------------------------------------------
m_realloc:
    test rdi, rdi
    jnz .have
    mov rdi, rsi
    jmp m_alloc                    ; realloc(0, n) = alloc(n)
.have:
    test rsi, rsi
    jnz .resize
    call m_free                    ; realloc(p, 0) = free(p), 0
    xor eax, eax
    ret
.resize:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    call check_block
    cmp r12, [rbx - 16]
    jbe .same                           ; still fits
    movzx eax, al
    cmp eax, CLASS_MMAP                 ; region blocks: new block + copy, so
    jne .move                           ; old addresses are never reused
    cmp r12, MAX_SMALL
    jbe .move
    cmp byte [heap_mode], MODE_DEBUG
    je .move
    ; a fallback big block -> bigger: let the kernel move the pages
    mov rdx, r12
    add rdx, 16 + 4095
    jc .oom                             ; size near 2^64
    and rdx, -4096
    push rdx
    lea rdi, [rbx - 16]
    mov rsi, [rbx - 16]
    add rsi, 16
    mov r10d, MREMAP_MAYMOVE
    mov eax, SYS_mremap
    syscall
    pop rdx
    test rax, rax
    js .oom
    sub rdx, 16
    mov [rax], rdx
    add rax, 16
    jmp .ret
.move:
    mov rdi, r12
    call m_alloc
    test rax, rax
    jz .ret
    mov r12, rax
    mov rdi, rax
    mov rsi, rbx
    mov rdx, [rbx - 16]                 ; old capacity < new size
    call nk_mem_copy
    mov rdi, rbx
    call m_free
    mov rax, r12
    jmp .ret
.oom:
    xor eax, eax
    jmp .ret
.same:
    mov rax, rbx
.ret:
    pop r12
    pop rbx
    ret
