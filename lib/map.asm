; =============================================================================
;  lib/map.asm - hash map: string keys -> 64-bit values, for map.inc (nasmkit)
; =============================================================================
;  struct Map { Slot *slots; long cap; long count; long used; }  (32 bytes)
;  struct Slot { char *key; long klen; long hash; long value; }  (32 bytes)
;     key = 0: empty, key = 1: deleted (tombstone), else an owned copy of the
;     key (NUL-terminated, so it can be printed with %s)
;
;  Keys are byte strings given as pointer + length (the *n routines) or as
;  NUL-terminated strings. Open addressing, linear probing, FNV-1a hash,
;  grows (doubles) when 3/4 full. Out of memory stops the program.
;
;  void  nk_map_init(Map *m)
;  long *nk_map_slotn(Map *m, ptr, len)   -> address of the value, inserting
;                                            the key with value 0 if new;
;                                            rdx = 1 if it was inserted
;  void  nk_map_setn(Map *m, ptr, len, value)
;  long  nk_map_getn(Map *m, ptr, len)     -> rax = value (0 if absent),
;                                            rdx = 1 if found, 0 if not
;  long  nk_map_deln(Map *m, ptr, len)     -> rax = 1 if it was there
;  char *nk_map_next(Map *m, long *iter)   -> rax = key (0 at the end),
;                                            rdx = value, rcx = key length;
;                                            *iter starts at 0
;  void  nk_map_free(Map *m)
;  and the same with NUL-terminated keys: nk_map_slot/set/get/del(m, key ...)
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "map.inc"

%define FNV_OFFSET 0xcbf29ce484222325
%define FNV_PRIME  0x100000001b3
%define MIN_CAP    16

struc Slot
  .key:   resq 1
  .klen:  resq 1
  .hash:  resq 1
  .value: resq 1
endstruc

section .text
global nk_map_init, nk_map_slotn, nk_map_setn, nk_map_getn, nk_map_deln
global nk_map_next, nk_map_free
global nk_map_slot, nk_map_set, nk_map_get, nk_map_del
extern nk_mem_alloc, nk_mem_alloc_zero, nk_mem_free, nk_mem_copy, nk_mem_eq
extern nk_strlen, nk_oom

nk_map_init:
    xor eax, eax
    mov [rdi + Map.slots], rax
    mov [rdi + Map.cap], rax
    mov [rdi + Map.count], rax
    mov [rdi + Map.used], rax
    ret

; hash(rsi = ptr, rdx = len) -> rax  (FNV-1a, 64-bit); clobbers rcx, r8
hash:
    mov rax, FNV_OFFSET
    mov r8, FNV_PRIME
    xor ecx, ecx
.loop:
    cmp rcx, rdx
    jae .done
    movzx r9d, byte [rsi + rcx]
    xor rax, r9
    imul rax, r8
    inc rcx
    jmp .loop
.done:
    ret

; find(rbx = map, r12 = ptr, r13 = len, r14 = hash)
;   -> rax = slot holding the key, or 0
;      rdx = first slot where the key could be inserted (empty or deleted)
;   map must have slots. Clobbers rcx, rsi, rdi, r8-r11.
find:
    push r15
    mov r15, [rbx + Map.cap]
    dec r15                             ; mask (cap is a power of two)
    mov rcx, r14
    and rcx, r15                        ; index
    xor edx, edx                        ; insertion point not found yet
.probe:
    mov rax, rcx
    shl rax, 5                          ; * 32
    add rax, [rbx + Map.slots]
    mov r8, [rax + Slot.key]
    test r8, r8
    jz .empty
    cmp r8, 1
    je .tomb
    cmp r14, [rax + Slot.hash]
    jne .next
    cmp r13, [rax + Slot.klen]
    jne .next
    ; same hash and length: compare bytes
    push rax
    push rcx
    push rdx
    mov rdi, r8
    mov rsi, r12
    mov rdx, r13
    call nk_mem_eq
    mov r9, rax
    pop rdx
    pop rcx
    pop rax
    test r9, r9
    jnz .found
    jmp .next
.tomb:
    test rdx, rdx
    jnz .next
    mov rdx, rax                        ; remember the first deleted slot
.next:
    inc rcx
    and rcx, r15
    jmp .probe
.empty:
    test rdx, rdx
    jnz .missing
    mov rdx, rax
.missing:
    xor eax, eax
.found:
    pop r15
    ret

; rehash(rbx = map, rsi = new capacity)
rehash:
    push r12
    push r13
    push r14
    push r15
    mov r12, [rbx + Map.slots]          ; old slots
    mov r13, [rbx + Map.cap]            ; old capacity
    mov [rbx + Map.cap], rsi
    mov rdi, rsi
    shl rdi, 5
    call nk_mem_alloc_zero
    test rax, rax
    jz nk_oom
    mov [rbx + Map.slots], rax
    mov rax, [rbx + Map.count]
    mov [rbx + Map.used], rax           ; tombstones are dropped
    mov r15, [rbx + Map.cap]
    dec r15
    xor r14d, r14d                      ; old index
.each:
    cmp r14, r13
    jae .done
    mov rsi, r14
    shl rsi, 5
    add rsi, r12                        ; old slot
    cmp qword [rsi + Slot.key], 1
    jbe .skip                           ; empty or deleted
    mov rcx, [rsi + Slot.hash]
.place:
    and rcx, r15
    mov rdi, rcx
    shl rdi, 5
    add rdi, [rbx + Map.slots]
    cmp qword [rdi + Slot.key], 0
    je .copy
    inc rcx
    jmp .place
.copy:
    mov rax, [rsi + Slot.key]
    mov [rdi + Slot.key], rax
    mov rax, [rsi + Slot.klen]
    mov [rdi + Slot.klen], rax
    mov rax, [rsi + Slot.hash]
    mov [rdi + Slot.hash], rax
    mov rax, [rsi + Slot.value]
    mov [rdi + Slot.value], rax
.skip:
    inc r14
    jmp .each
.done:
    mov rdi, r12
    call nk_mem_free
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; -----------------------------------------------------------------------------
nk_map_slotn:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rsi, r12
    mov rdx, r13
    call hash
    mov r14, rax
    ; an existing key: return its slot without touching the table
    cmp qword [rbx + Map.cap], 0
    je .check_room
    call find
    test rax, rax
    jz .check_room
    lea rax, [rax + Slot.value]
    xor edx, edx
    jmp .ret
.check_room:
    ; a new key: make sure there is room: used + 1 <= 3/4 cap
    mov rax, [rbx + Map.used]
    inc rax
    shl rax, 2
    mov rcx, [rbx + Map.cap]
    lea rcx, [rcx + rcx*2]
    cmp rax, rcx
    jbe .room
    ; double only if the live keys need it; if the table is full of
    ; deleted-key markers, rebuild it at the same size instead
    mov rsi, [rbx + Map.cap]
    mov rax, [rbx + Map.count]
    inc rax
    shl rax, 1                          ; (count + 1) * 2 > cap: grow
    cmp rax, rsi
    jbe .samecap
    shl rsi, 1
.samecap:
    cmp rsi, MIN_CAP
    jae .newcap
    mov esi, MIN_CAP
.newcap:
    call rehash
.room:
    call find                           ; (not there) rdx = where to insert
.insert:
    ; rdx = slot to use; copy the key (with a NUL after it)
    push rdx
    lea rdi, [r13 + 1]
    call nk_mem_alloc
    test rax, rax
    jz nk_oom
    mov byte [rax + r13], 0
    push rax
    mov rdi, rax
    mov rsi, r12
    mov rdx, r13
    call nk_mem_copy
    pop rax                             ; key copy
    pop rdx                             ; slot
    cmp qword [rdx + Slot.key], 0
    jne .reuse                          ; a tombstone: already counted in used
    inc qword [rbx + Map.used]
.reuse:
    mov [rdx + Slot.key], rax
    mov [rdx + Slot.klen], r13
    mov [rdx + Slot.hash], r14
    mov qword [rdx + Slot.value], 0
    inc qword [rbx + Map.count]
    lea rax, [rdx + Slot.value]
    mov edx, 1
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

nk_map_setn:
    push rcx
    call nk_map_slotn
    pop rcx
    mov [rax], rcx
    ret

nk_map_getn:
    cmp qword [rdi + Map.count], 0
    je .absent
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    call hash
    mov r14, rax
    call find
    pop r14
    pop r13
    pop r12
    pop rbx
    test rax, rax
    jz .absent
    mov rax, [rax + Slot.value]
    mov edx, 1
    ret
.absent:
    xor eax, eax
    xor edx, edx
    ret

nk_map_deln:
    cmp qword [rdi + Map.count], 0
    je .absent
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    call hash
    mov r14, rax
    call find
    test rax, rax
    jz .absent_pop
    push rax
    mov rdi, [rax + Slot.key]
    call nk_mem_free
    pop rax
    mov qword [rax + Slot.key], 1       ; tombstone
    dec qword [rbx + Map.count]
    mov eax, 1
    jmp .ret
.absent_pop:
    xor eax, eax
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.absent:
    xor eax, eax
    ret

nk_map_next:
    mov rcx, [rsi]
.scan:
    cmp rcx, [rdi + Map.cap]
    jae .end
    mov rax, rcx
    shl rax, 5
    add rax, [rdi + Map.slots]
    inc rcx
    cmp qword [rax + Slot.key], 1
    jbe .scan
    mov [rsi], rcx
    mov rdx, [rax + Slot.value]
    mov rcx, [rax + Slot.klen]
    mov rax, [rax + Slot.key]
    ret
.end:
    mov [rsi], rcx
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    ret

nk_map_free:
    push rbx
    push r12
    mov rbx, rdi
    xor r12d, r12d
.each:
    cmp r12, [rbx + Map.cap]
    jae .slots
    mov rax, r12
    shl rax, 5
    add rax, [rbx + Map.slots]
    mov rdi, [rax + Slot.key]
    cmp rdi, 1
    jbe .next
    call nk_mem_free
.next:
    inc r12
    jmp .each
.slots:
    mov rdi, [rbx + Map.slots]
    call nk_mem_free
    mov rdi, rbx
    call nk_map_init
    pop r12
    pop rbx
    ret

; ---- NUL-terminated key versions: compute the length, then the *n routine
%macro cstr_key_wrapper 2               ; NAME, TARGET   (key in rsi)
%1:
    push rdi
    push rsi
    push rdx                            ; (value for set)
    mov rdi, rsi
    call nk_strlen
    pop rcx                             ; value -> 4th argument
    pop rsi
    pop rdi
    mov rdx, rax                        ; len
    jmp %2
%endmacro
cstr_key_wrapper nk_map_slot, nk_map_slotn
cstr_key_wrapper nk_map_set,  nk_map_setn
cstr_key_wrapper nk_map_get,  nk_map_getn
cstr_key_wrapper nk_map_del,  nk_map_deln
