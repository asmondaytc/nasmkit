; =============================================================================
;  map.inc - hash map from string keys to 64-bit values             (nasmkit)
; =============================================================================
;  A Map is a 32-byte struct you put anywhere:
;      section .bss
;      counts: resb Map_size
;      ...
;      map_init counts
;      map_slotn counts, rax, rdx        ; key = pointer + length (a token)
;      inc qword [rax]                   ; count it
;
;    map_init M
;    map_set  M, KEY, VALUE      store (key copied; a NUL-terminated string)
;    map_get  M, KEY             rax = value (0 if absent), rdx = 1 if found
;    map_slot M, KEY             rax = ADDRESS of the value, adding the key
;                                with value 0 if new (rdx = 1 if it was new)
;    map_del  M, KEY             rax = 1 if the key was there
;    map_setn/map_getn/map_slotn/map_deln M, PTR, LEN [, VALUE]
;                                same, key given as pointer + length
;    map_next M, ITER            walk all entries: ITER is a qword holding 0
;                                at the start; rax = key (0 when done),
;                                rdx = value, rcx = key length. Order is
;                                arbitrary. Do not add keys while walking.
;    map_free M                  release everything
;  [M + Map.count] = number of keys. Keys are copied, so the caller's string
;  can change afterwards. A value address from map_slot is valid until a
;  NEW key is added (setting or reading existing keys never moves anything).
;  Memory comes from heap.inc; out of memory stops the program. Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
;  NOT thread-safe: a map used by several threads at once needs a lock
;  (mutex_lock around every call), or give each thread its own map and merge
;  them when the threads are done. Reading one map from many threads is fine
;  while nobody changes it.
; =============================================================================

%ifndef NASMKIT_MAP_INC
%define NASMKIT_MAP_INC

%include "syscalls.inc"

struc Map
  .slots: resq 1
  .cap:   resq 1
  .count: resq 1
  .used:  resq 1
endstruc

%ifndef NASMKIT_BUILDING_LIB
extern nk_map_init, nk_map_slotn, nk_map_setn, nk_map_getn, nk_map_deln
extern nk_map_next, nk_map_free, nk_map_slot, nk_map_set, nk_map_get, nk_map_del
%endif

%macro map_init 1.nolist
  __nk_load_c %1
  call nk_map_init
%endmacro
%macro map_set 3.nolist
  __nk_load_c %1, %2, %3
  call nk_map_set
%endmacro
%macro map_get 2.nolist
  __nk_load_c %1, %2
  call nk_map_get
%endmacro
%macro map_slot 2.nolist
  __nk_load_c %1, %2
  call nk_map_slot
%endmacro
%macro map_del 2.nolist
  __nk_load_c %1, %2
  call nk_map_del
%endmacro
%macro map_setn 4.nolist
  __nk_load_c %1, %2, %3, %4
  call nk_map_setn
%endmacro
%macro map_getn 3.nolist
  __nk_load_c %1, %2, %3
  call nk_map_getn
%endmacro
%macro map_slotn 3.nolist
  __nk_load_c %1, %2, %3
  call nk_map_slotn
%endmacro
%macro map_deln 3.nolist
  __nk_load_c %1, %2, %3
  call nk_map_deln
%endmacro
%macro map_next 2.nolist
  __nk_load_c %1, %2
  call nk_map_next
%endmacro
%macro map_free 1.nolist
  __nk_load_c %1
  call nk_map_free
%endmacro

%endif ; NASMKIT_MAP_INC
