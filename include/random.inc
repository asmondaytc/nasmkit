; =============================================================================
;  random.inc - pseudo-random numbers                               (nasmkit)
; =============================================================================
;    rand_seed [SEED]   no SEED: seed from the operating system (getrandom),
;                       different every run. With SEED: the same sequence
;                       every run (for tests and replays).
;    rand               rax = 64 random bits (seeds from the OS automatically
;                       if rand_seed was never used)
;    rand_range N       rax = random integer 0 .. N-1, every value equally
;                       likely (no modulo bias); N = 0 gives 0
;    rand_double        xmm0 = random double in [0, 1); rax = the same value's
;                       bits (ready for print "%f", rax)
;  Generator: xoshiro256** (fast, good statistics). NOT for passwords or keys.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 (rand_double: xmm0, xmm1).
; =============================================================================

%ifndef NASMKIT_RANDOM_INC
%define NASMKIT_RANDOM_INC

%include "syscalls.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_rand_seed, nk_rand_seed_os, nk_rand, nk_rand_range, nk_rand_double
%endif

%macro rand_seed 0-1.nolist
  %if %0
    __nk_load_c %1
    call nk_rand_seed
  %else
    call nk_rand_seed_os
  %endif
%endmacro
%macro rand 0.nolist
  call nk_rand
%endmacro
%macro rand_range 1.nolist
  __nk_load_c %1
  call nk_rand_range
%endmacro
%macro rand_double 0.nolist
  call nk_rand_double
%endmacro

%endif ; NASMKIT_RANDOM_INC
