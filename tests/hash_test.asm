; hash_test.asm - checks for hash.inc (run by tests/checks/hash.sh)
;   hash_test batch FILE IMPL   IMPL = plain | ni | auto: choose the SHA-256
;                               routine, print "impl N", then for each
;                               record in FILE print "ONESHOT STREAMED"
;                               (hex). Records (little-endian):
;                                 u8 'x' or 's', u64 seed, u64 len,
;                                 u32 nchunks, nchunks * u32 chunk sizes
;                                 (they add up to len), len data bytes
;   hash_test file PATH LIMIT   "xxh RC HASH" (xxh64_file PATH, LIMIT) and
;                               "sha RC HEX" (sha256_file PATH)
;   hash_test bench MIB REPS    xxh64 and sha256 speed on a MIB buffer
;   hash_test abi               every routine keeps rbx, rbp, r12-r15, rsp, DF
%include "hash.inc"
%include "fmt.inc"
%include "args.inc"
%include "file.inc"
%include "heap.inc"
%include "time.inc"

section .bss
xst:      resb Xxh64_size + 7         ; + 7: also used at an odd address
sctx:     resb Sha256_size + 7
digest:   resb 32
digest2:  resb 32
hexbuf:   resb 65
hexbuf2:  resb 65
saved_rsp: resq 1
abi_rax:  resq 1
abi_bad:  resq 1
abi_n:    resq 1
bench_ns: resq 1

section .text
global _start
_start:
    args_init
    arg 1
    test rax, rax
    jz .usage
    mov rbx, rax
    str_eq rbx, "batch"
    test rax, rax
    jnz batch_mode
    str_eq rbx, "file"
    test rax, rax
    jnz file_mode
    str_eq rbx, "bench"
    test rax, rax
    jnz bench_mode
    str_eq rbx, "abi"
    test rax, rax
    jnz abi_mode
.usage:
    fail "usage: hash_test batch|file|bench|abi ..."

; ---------------------------------------------------------------- batch ---
; r12 = cursor in the file, r13 = end, r14 = record: chunk table, r15 = data
batch_mode:
    arg 3
    mov rbx, rax
    mov r12d, SHA_AUTO
    str_eq rbx, "plain"
    test rax, rax
    jz .not_plain
    mov r12d, SHA_PLAIN
.not_plain:
    str_eq rbx, "ni"
    test rax, rax
    jz .not_ni
    mov r12d, SHA_SHANI
.not_ni:
    sha256_impl r12
    print "impl %d\n", rax
    arg 2
    read_file rax
    or_die "read batch file"
    mov r12, rax
    lea r13, [rax + rdx]
.record:
    cmp r12, r13
    jae .done
    movzx ebx, byte [r12]               ; op
    mov r14d, [r12 + 17]                ; nchunks
    lea r15, [r12 + 21 + r14*4]         ; data
    cmp bl, 's'
    je .sha
    ; xxh64: one shot, then streamed at a misaligned state
    xxh64 r15, qword [r12 + 9], qword [r12 + 1]
    print "%016x ", rax
    xxh64_init xst + 3, qword [r12 + 1]
    call .feed_xxh
    xxh64_final xst + 3
    print "%016x\n", rax
    jmp .next
.sha:
    sha256 r15, qword [r12 + 9], digest
    hex_encode hexbuf, digest, 32
    sha256_init sctx + 5
    call .feed_sha
    sha256_final sctx + 5, digest2
    hex_encode hexbuf2, digest2, 32
    print "%s %s\n", hexbuf, hexbuf2
.next:
    mov rax, [r12 + 9]
    add r15, rax
    mov r12, r15
    jmp .record
.done:
    quit 0

; the chunks of the record at r12 (data at r15) into xst + 3 / sctx + 5
%macro FEED 1
    push rbx
    push rbp
    lea rbx, [r12 + 21]                 ; chunk sizes
    mov rbp, r15                        ; data
    mov ecx, [r12 + 17]
%%loop:
    test ecx, ecx
    jz %%end
    push rcx
    push rcx
    mov eax, [rbx]
    %1 rbp, rax
    mov eax, [rbx]
    add rbp, rax
    add rbx, 4
    pop rcx
    pop rcx
    dec ecx
    jmp %%loop
%%end:
    pop rbp
    pop rbx
    ret
%endmacro
%macro FEED_XXH 2
    xxh64_update xst + 3, %1, %2
%endmacro
%macro FEED_SHA 2
    sha256_update sctx + 5, %1, %2
%endmacro
.feed_xxh:
    FEED FEED_XXH
.feed_sha:
    FEED FEED_SHA

; ----------------------------------------------------------------- file ---
file_mode:
    arg 3
    parse_sdec rax
    mov rbx, rax                        ; LIMIT
    arg 2
    mov r12, rax                        ; PATH
    xxh64_file r12, rbx
    print "xxh %d %016x\n", rax, rdx
    sha256_file r12, digest
    mov rbx, rax
    hex_encode hexbuf, digest, 32
    .if rbx != 0
        mov byte [hexbuf], 0
    .endif
    print "sha %d %s\n", rbx, hexbuf
    quit 0

; ---------------------------------------------------------------- bench ---
; prints "xxh64 MB/s" and "sha256-IMPL MB/s" (MB = 10^6 bytes)
bench_mode:
    arg 2
    parse_udec rax
    shl rax, 20
    mov r12, rax                        ; bytes
    arg 3
    parse_udec rax
    mov r13, rax                        ; repetitions
    mem_alloc r12
    test rax, rax
    jz .oom
    mov r14, rax
    mem_set r14, 0x5A, r12              ; touch every page first
    time_mono
    mov r15, rax
    mov rbx, r13
.x:
    xxh64 r14, r12, 0
    dec rbx
    jnz .x
    call .rate
    print "xxh64 %d MB/s\n", rax
    sha256_impl SHA_AUTO
    mov rbx, rax
    print "sha256 impl %d ", rbx
    time_mono
    mov r15, rax
    mov rbx, r13
.s:
    sha256 r14, r12, digest
    dec rbx
    jnz .s
    call .rate
    print "%d MB/s\n", rax
    quit 0
.oom:
    fail "out of memory"
; rax = r12 * r13 bytes / (now - r15 ns) in MB/s
.rate:
    time_mono
    sub rax, r15
    mov rcx, rax
    mov rax, r12
    imul rax, r13
    mov rdx, 1000
    mul rdx                             ; bytes * 1000 / ns = MB/s
    div rcx
    ret

; ------------------------------------------------------------------ abi ---
%macro abi 1-6
  inc qword [abi_n]
  mov rbx, 0x1111111111111111
  mov rbp, 0x2222222222222222
  mov r12, 0x3333333333333333
  mov r13, 0x4444444444444444
  mov r14, 0x5555555555555555
  mov r15, 0x6666666666666666
  mov [saved_rsp], rsp
  %if %0 > 1
    __nk_load_c %{2:-1}
  %endif
  call %1
  mov [abi_rax], rax
  pushfq
  pop rax
  shr eax, 10                           ; DF
  and eax, 1
  cmp rsp, [saved_rsp]
  setne cl
  or al, cl
  mov rcx, 0x1111111111111111
  cmp rbx, rcx
  setne cl
  or al, cl
  mov rcx, 0x2222222222222222
  cmp rbp, rcx
  setne cl
  or al, cl
  mov rcx, 0x3333333333333333
  cmp r12, rcx
  setne cl
  or al, cl
  mov rcx, 0x4444444444444444
  cmp r13, rcx
  setne cl
  or al, cl
  mov rcx, 0x5555555555555555
  cmp r14, rcx
  setne cl
  or al, cl
  mov rcx, 0x6666666666666666
  cmp r15, rcx
  setne cl
  or al, cl
  jz %%ok
  mov rsp, [saved_rsp]
  cld
  inc qword [abi_bad]
  eprint "ABI FAIL %s\n", %%name
  [section .rodata]
  %%name: db %str(%1), 0
  __SECT__
%%ok:
  mov rax, [abi_rax]
%endmacro

abi_mode:
  %assign pass 0
  %rep 2                                ; the SHA-NI routine (if any), then plain
    abi nk_xxh64, _start, 0, 7
    abi nk_xxh64, _start, 1000, 7
    abi nk_xxh64_init, xst, 5
    abi nk_xxh64_update, xst, _start, 20
    abi nk_xxh64_update, xst, _start, 1000
    abi nk_xxh64_final, xst
    abi nk_sha256, _start, 0, digest
    abi nk_sha256, _start, 1000, digest
    abi nk_sha256_init, sctx
    abi nk_sha256_update, sctx, _start, 30
    abi nk_sha256_update, sctx, _start, 1000
    abi nk_sha256_final, sctx, digest
    abi nk_hex_encode, hexbuf, digest, 32
    abi nk_xxh64_file, "/etc/passwd", -1
    abi nk_xxh64_file, "/nonexistent/x", -1
    abi nk_xxh64_file, "/", -1
    abi nk_sha256_file, "/etc/passwd", digest
    abi nk_sha256_file, "/", digest
    abi nk_xxh64_fd, 0, 100
    abi nk_sha256_fd, 0, digest
    abi nk_sha256_impl, SHA_PLAIN
  %endrep
    abi nk_sha256_impl, SHA_AUTO
    print "abi: %d calls, %d failures\n", qword [abi_n], qword [abi_bad]
    quit 0
