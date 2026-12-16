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
;  Blocks up to 2048 bytes come from 8 size classes (16, 32 ... 2048) kept
;  on free lists and carved from 64 KiB chunks. Every block has a 16-byte
;  header:
;      [p - 16]  capacity (usable bytes)
;      [p - 8]   tag: HEAP_LIVE | class (0..7, CLASS_BIG, CLASS_MMAP)
;  A freed block's tag becomes HEAP_FREED, so freeing it again, or freeing a
;  pointer that did not come from nk_mem_alloc, is reported and the program
;  is stopped with SIGABRT instead of silently corrupting memory.
;
;  Big blocks (over 2048 bytes) come from a REGION: 1 TiB of address space
;  reserved once with no access and no memory behind it (MAP_NORESERVE).
;  Blocks are handed out from it in increasing order, each followed by an
;  inaccessible guard page, and an address is NEVER handed out twice. Freeing
;  gives the memory back (madvise) and makes the block inaccessible again
;  (mprotect), so: any use of a freed big block faults at once, running off
;  the end of a big block faults at the guard page, and a second free is
;  always recognised, because a bitmap (one bit per page of the region) says
;  which blocks are live. When a region is used up another is reserved (up to
;  MAX_REGIONS); if address space runs out (ulimit -v) big blocks fall back
;  to plain mmap/munmap (CLASS_MMAP), with the weaker checks of a header tag.
;  Not thread-safe.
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

section .rodata
msg_double:  db "nasmkit: mem_free/mem_realloc: block already freed (double free): "
msg_double_len equ $ - msg_double
msg_invalid: db "nasmkit: mem_free/mem_realloc: not a block from mem_alloc: "
msg_invalid_len equ $ - msg_invalid
msg_unmapped: db "nasmkit: mem_free/mem_realloc/mem_size: not a live block (a big block freed already, or a wild pointer): "
msg_unmapped_len equ $ - msg_unmapped

section .text
global nk_mem_alloc, nk_mem_alloc_zero, nk_mem_free, nk_mem_realloc, nk_mem_size
extern nk_fput_hex, nk_mem_set, nk_mem_copy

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

; -----------------------------------------------------------------------------
nk_mem_alloc:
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
    ; new chunk (the rest of the old one is left unused)
    push rax
    push rcx
    push rdi
    xor edi, edi
    mov esi, CHUNK
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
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
    ; header + size, rounded up to whole pages
    mov rsi, rdi
    add rsi, 16 + 4095
    jc .oom                             ; size near 2^64: cannot exist
    and rsi, -4096
    cmp byte [no_regions], 0
    jne .own_mapping
    mov rax, REGION / 2
    cmp rsi, rax
    jae .own_mapping                    ; enormous: does not fit a region
    ; from the region: pages [reg_next, +rsi), then one guard page
    mov rax, [reg_next]
    lea rax, [rax + rsi + 4096]
    cmp rax, [reg_end]
    jbe .room
    push rsi
    call new_region
    pop rsi
    test rax, rax
    js .own_mapping
.room:
    push rbx
    push r12
    mov rbx, [reg_next]                 ; the block's first page
    mov r12, rsi                        ; its length
    lea rax, [rbx + r12 + 4096]
    mov [reg_next], rax
    mov rdi, rbx
    mov rsi, r12
    mov edx, PROT_READ | PROT_WRITE
    mov eax, SYS_mprotect
    syscall
    test rax, rax
    jnz .region_oom
    ; mark it live: bit (page number) in the newest region's bitmap
    mov rcx, [reg_count]
    dec rcx
    mov rax, rbx
    sub rax, [reg_start + rcx*8]
    shr rax, 12
    mov rdx, [reg_bits + rcx*8]
    bts [rdx], rax
    lea rax, [r12 - 16]
    mov [rbx], rax                      ; capacity
    mov rdx, HEAP_LIVE | CLASS_BIG
    mov [rbx + 8], rdx
    lea rax, [rbx + 16]
    pop r12
    pop rbx
    ret
.region_oom:
    ; usually the kernel's limit on memory mappings (vm.max_map_count, one
    ; per live region block and its guard): give this block a plain mapping
    mov rsi, r12
    pop r12
    pop rbx
.own_mapping:
    push rsi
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

; check_block(rdi = p): returns rax = tag (live); aborts on a bad pointer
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

check_block:
    ; the header must be readable: a big block that was already freed (its
    ; pages are returned to the system) or a wild pointer would fault here
    test dil, 15
    jnz .unmapped                       ; blocks are 16-byte aligned
    cmp rdi, 4096
    jb .unmapped
    ; inside a big-block region? Then the bitmap knows whether it is live
    ; (a freed block's memory must not be read: it has no access)
    call find_region                    ; rax = region index, or -1
    test rax, rax
    js .not_region
    mov rcx, rdi
    sub rcx, 16
    test ecx, 4095
    jnz .invalid_region                 ; region blocks start on a page
    sub rcx, [reg_start + rax*8]
    shr rcx, 12                         ; page number in the region
    mov rax, [reg_bits + rax*8]
    bt [rax], rcx
    jnc .double                         ; not live: freed already
    jmp .read_tag
.invalid_region:
    lea rsi, [msg_invalid]
    mov edx, msg_invalid_len
    jmp .report
.not_region:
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
    jmp .report
.unmapped:
    lea rsi, [msg_unmapped]
    mov edx, msg_unmapped_len
    jmp .report
.bad:
    mov rdx, HEAP_FREED
    cmp rax, rdx
    lea rsi, [msg_double]
    mov edx, msg_double_len
    je .report
    lea rsi, [msg_invalid]
    mov edx, msg_invalid_len
.report:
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
nk_mem_free:
    test rdi, rdi
    jz .done
    call check_block
    movzx eax, al                       ; class
    cmp eax, CLASS_BIG
    je .big
    cmp eax, CLASS_MMAP
    je .own
    mov rdx, HEAP_FREED
    mov [rdi - 8], rdx
    lea rdx, [free_lists]
    mov rcx, [rdx + rax*8]
    mov [rdi], rcx                      ; push on the class's free list
    mov [rdx + rax*8], rdi
.done:
    ret
.big:
    ; a region block: memory back to the system, addresses kept, no access,
    ; and its live bit cleared (the address is never handed out again)
    push rbx
    push r12
    mov rbx, rdi                        ; user pointer
    mov r12, [rdi - 16]
    add r12, 16                         ; length in pages
    call find_region
    mov rcx, rbx
    sub rcx, 16
    sub rcx, [reg_start + rax*8]
    shr rcx, 12
    mov rax, [reg_bits + rax*8]
    btr [rax], rcx
    lea rdi, [rbx - 16]
    mov rsi, r12
    mov edx, MADV_DONTNEED
    mov eax, SYS_madvise
    syscall
    lea rdi, [rbx - 16]
    mov rsi, r12
    mov edx, PROT_NONE
    mov eax, SYS_mprotect
    syscall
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

; -----------------------------------------------------------------------------
nk_mem_size:
    push rdi
    call check_block
    pop rdi
    mov rax, [rdi - 16]
    ret

; -----------------------------------------------------------------------------
nk_mem_realloc:
    test rdi, rdi
    jnz .have
    mov rdi, rsi
    jmp nk_mem_alloc                    ; realloc(0, n) = alloc(n)
.have:
    test rsi, rsi
    jnz .resize
    call nk_mem_free                    ; realloc(p, 0) = free(p), 0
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
    call nk_mem_alloc
    test rax, rax
    jz .ret
    mov r12, rax
    mov rdi, rax
    mov rsi, rbx
    mov rdx, [rbx - 16]                 ; old capacity < new size
    call nk_mem_copy
    mov rdi, rbx
    call nk_mem_free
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
