; =============================================================================
;  vec.inc - growable arrays                                         (nasmkit)
; =============================================================================
;  A Vec is a 32-byte struct you put anywhere (.bss, a local, a heap block):
;      section .bss
;      nums: resb Vec_size
;      ...
;      vec_init nums, 8                  ; items of 8 bytes
;      vec_push nums, rax                ; append a value
;      vec_at nums, rcx                  ; rax = address of item rcx (or 0)
;      mov rdx, [nums + Vec.len]         ; number of items
;
;    vec_init V, ESIZE     empty vector of ESIZE-byte items
;    vec_push V, VALUE     append VALUE (its low ESIZE bytes, at most 8);
;                          rax = address of the new item
;    vec_add  V            append a zeroed item; rax = its address (fill it in:
;                          use this for structs)
;    vec_at   V, I         rax = address of item I, or 0 if I >= len
;    vec_pop  V            remove the last item; rax = its address (valid until
;                          the next add/push), 0 if empty
;    vec_remove V, I       delete item I, moving later items down
;    vec_clear V           len = 0, memory kept
;    vec_free V            release the memory
;    vec_sort V, CMP       sort the items; stable (equal items keep their
;                          order); CMP is a function cmp(addr_a, addr_b) ->
;                          rax < 0, 0, > 0 (C ABI: a proc works)
;    vec_sort_unstable V, CMP   the same, in place (no memory needed), but
;                          equal items may change their order
;  Fields: [V + Vec.data] (pointer to item 0), [V + Vec.len], [V + Vec.cap],
;  [V + Vec.esize]. Adding may move data: re-read addresses after vec_add/push.
;  Memory comes from heap.inc; running out stops the program with a message.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
; =============================================================================

%ifndef NASMKIT_VEC_INC
%define NASMKIT_VEC_INC

%include "syscalls.inc"

struc Vec
  .data:  resq 1
  .len:   resq 1
  .cap:   resq 1
  .esize: resq 1
endstruc

%ifndef NASMKIT_BUILDING_LIB
extern nk_vec_init, nk_vec_add, nk_vec_push, nk_vec_at, nk_vec_pop, nk_vec_sort
extern nk_vec_sort_unstable
extern nk_vec_remove, nk_vec_clear, nk_vec_free
%endif

%macro vec_init 2.nolist
  __nk_load_c %1, %2
  call nk_vec_init
%endmacro
%macro vec_push 2.nolist
  __nk_load_c %1, %2
  call nk_vec_push
%endmacro
%macro vec_add 1.nolist
  __nk_load_c %1
  call nk_vec_add
%endmacro
%macro vec_at 2.nolist
  __nk_load_c %1, %2
  call nk_vec_at
%endmacro
%macro vec_pop 1.nolist
  __nk_load_c %1
  call nk_vec_pop
%endmacro
%macro vec_remove 2.nolist
  __nk_load_c %1, %2
  call nk_vec_remove
%endmacro
%macro vec_clear 1.nolist
  __nk_load_c %1
  call nk_vec_clear
%endmacro
%macro vec_sort 2.nolist
  __nk_load_c %1, %2
  call nk_vec_sort
%endmacro
%macro vec_sort_unstable 2.nolist
  __nk_load_c %1, %2
  call nk_vec_sort_unstable
%endmacro
%macro vec_free 1.nolist
  __nk_load_c %1
  call nk_vec_free
%endmacro

%endif ; NASMKIT_VEC_INC
