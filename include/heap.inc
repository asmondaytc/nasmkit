; =============================================================================
;  heap.inc - dynamic memory without libc                           (nasmkit)
; =============================================================================
;    mem_alloc SIZE          rax = block of at least SIZE bytes (16-byte
;                            aligned), or 0 if out of memory. Not zeroed.
;    mem_alloc_zero SIZE     same, filled with zeros
;    mem_realloc PTR, SIZE   rax = resized block (contents kept, may move);
;                            0 if out of memory (PTR is then still valid).
;                            PTR = 0 allocates; SIZE = 0 frees and gives 0.
;    mem_free PTR            release a block (PTR = 0 does nothing)
;    mem_size PTR            rax = usable bytes in the block (>= requested)
;
;  Freeing a block twice, or freeing anything that did not come from
;  mem_alloc, prints a message and stops the program (SIGABRT) instead of
;  silently corrupting memory. Freed blocks are held back before reuse, and
;  a write to one is reported. NK_HEAP_DEBUG=1 in the environment puts every
;  block on its own pages: a use after free or a write past the end then
;  crashes at the faulty instruction (slow; for finding bugs). Thread-safe
;  once a thread exists (thread_start): every call then takes one lock.
;  In libc programs you can use this or malloc/free, but never free one
;  kind of block with the other.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
; =============================================================================

%ifndef NASMKIT_HEAP_INC
%define NASMKIT_HEAP_INC

%include "syscalls.inc"
%include "str.inc"              ; mem_copy, mem_set, mem_eq come along

%ifndef NASMKIT_BUILDING_LIB
extern nk_mem_alloc, nk_mem_alloc_zero, nk_mem_free, nk_mem_realloc, nk_mem_size
%endif

%macro mem_alloc 1.nolist
  __nk_load_c %1
  call nk_mem_alloc
%endmacro
%macro mem_alloc_zero 1.nolist
  __nk_load_c %1
  call nk_mem_alloc_zero
%endmacro
%macro mem_realloc 2.nolist
  __nk_load_c %1, %2
  call nk_mem_realloc
%endmacro
%macro mem_free 1.nolist
  __nk_load_c %1
  call nk_mem_free
%endmacro
%macro mem_size 1.nolist
  __nk_load_c %1
  call nk_mem_size
%endmacro

%endif ; NASMKIT_HEAP_INC
