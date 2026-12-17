; =============================================================================
;  hash.inc - xxHash64 and SHA-256 of memory, files and streams     (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a, system calls only (no libc). Macros clobber rax,
;  rcx, rdx, rsi, rdi, r8-r11 (like other library calls); the sha256 ones
;  (not sha256_impl) also the xmm registers, xmm0-xmm10. The xxh64 ones and
;  hex_encode keep them. Errors come back as -errno in rax (test with jerr).
;  Includes io.inc and proc.inc.
;
;  xxHash64 - very fast, NOT secure: finding candidates, hash tables
;    xxh64 BUF, LEN, SEED        rax = 64-bit hash of LEN bytes at BUF
;    xxh64_init STATE, SEED      start a streaming hash; STATE is
;                                resb Xxh64_size (any alignment)
;    xxh64_update STATE, BUF, LEN   add LEN more bytes (any sizes, any
;                                number of pieces: same result as one shot)
;    xxh64_final STATE           rax = hash of everything added so far
;                                (STATE is not changed: more updates may
;                                follow)
;
;  SHA-256 (FIPS 180-4) - slower, tamper-proof: checksums, signatures
;    sha256 BUF, LEN, OUT        32-byte digest at OUT
;    sha256_init CTX             start; CTX is resb Sha256_size
;    sha256_update CTX, BUF, LEN add LEN more bytes
;    sha256_final CTX, OUT       32-byte digest at OUT (CTX is used up:
;                                sha256_init it again to start over)
;    sha256_impl MODE            choose the block routine: SHA_AUTO (SHA-NI
;                                if the CPU has it and $NK_NO_SHANI is not
;                                set), SHA_PLAIN, SHA_SHANI (falls back to
;                                plain without the CPU feature);
;                                rax = the one now used: SHA_PLAIN/SHA_SHANI
;
;  Files and file descriptors (read in 64 KiB pieces; EINTR is retried;
;  any size, also bigger than memory)
;    xxh64_file PATH, LIMIT      rax = 0 or -errno, rdx = xxh64 (seed 0) of
;                                the first LIMIT bytes (-1: the whole file)
;    xxh64_fd FD, LIMIT          the same from an open fd (reads from the
;                                current position; the fd stays open)
;    sha256_file PATH, OUT       rax = 0 or -errno; 32 bytes at OUT
;    sha256_fd FD, OUT           the same from an open fd (stdin, a pipe)
;
;  Printing
;    hex_encode DST, SRC, LEN    2*LEN lowercase hex digits + NUL at DST
;                                (DST needs 2*LEN+1 bytes); rax = DST
;
;  $NK_NO_SHANI (any value but "" and "0") makes SHA_AUTO pick the plain
;  routine; it is read once, and only if args_init / args_init_main ran.
; =============================================================================

%ifndef NASMKIT_HASH_INC
%define NASMKIT_HASH_INC

%include "syscalls.inc"
%include "io.inc"                ; jerr, or_die, fail, quit, strlen ...
%include "proc.inc"              ; proc, .if, .while ... come along

%define SHA256_LEN       32      ; bytes in a SHA-256 digest
%define SHA256_HEX_LEN   64      ; its hex form (plus 1 for the NUL)

%define SHA_AUTO         0       ; sha256_impl modes / results
%define SHA_PLAIN        1
%define SHA_SHANI        2

struc Xxh64
  .total:   resq 1      ; bytes added so far
  .v:       resq 4      ; the four lanes
  .seed:    resq 1
  .memlen:  resq 1      ; bytes waiting in mem (0..31)
  .mem:     resb 32
endstruc

struc Sha256
  .h:       resd 8      ; the state H0..H7
  .total:   resq 1      ; bytes added so far
  .buflen:  resq 1      ; bytes waiting in buf (0..63)
  .buf:     resb 64
endstruc

%ifndef NASMKIT_BUILDING_LIB
extern nk_xxh64, nk_xxh64_init, nk_xxh64_update, nk_xxh64_final
extern nk_sha256, nk_sha256_init, nk_sha256_update, nk_sha256_final
extern nk_sha256_impl, nk_hex_encode
extern nk_xxh64_file, nk_xxh64_fd, nk_sha256_file, nk_sha256_fd
%endif

%macro xxh64 3.nolist
  __nk_load_c %1, %2, %3
  call nk_xxh64
%endmacro
%macro xxh64_init 2.nolist
  __nk_load_c %1, %2
  call nk_xxh64_init
%endmacro
%macro xxh64_update 3.nolist
  __nk_load_c %1, %2, %3
  call nk_xxh64_update
%endmacro
%macro xxh64_final 1.nolist
  __nk_load_c %1
  call nk_xxh64_final
%endmacro
%macro sha256 3.nolist
  __nk_load_c %1, %2, %3
  call nk_sha256
%endmacro
%macro sha256_init 1.nolist
  __nk_load_c %1
  call nk_sha256_init
%endmacro
%macro sha256_update 3.nolist
  __nk_load_c %1, %2, %3
  call nk_sha256_update
%endmacro
%macro sha256_final 2.nolist
  __nk_load_c %1, %2
  call nk_sha256_final
%endmacro
%macro sha256_impl 1.nolist
  __nk_load_c %1
  call nk_sha256_impl
%endmacro
%macro hex_encode 3.nolist
  __nk_load_c %1, %2, %3
  call nk_hex_encode
%endmacro
%macro xxh64_file 2.nolist
  __nk_load_c %1, %2
  call nk_xxh64_file
%endmacro
%macro xxh64_fd 2.nolist
  __nk_load_c %1, %2
  call nk_xxh64_fd
%endmacro
%macro sha256_file 2.nolist
  __nk_load_c %1, %2
  call nk_sha256_file
%endmacro
%macro sha256_fd 2.nolist
  __nk_load_c %1, %2
  call nk_sha256_fd
%endmacro

%endif ; NASMKIT_HASH_INC
