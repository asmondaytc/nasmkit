---
tags: [layer]
---
# hash.inc

Fingerprints of data: **xxHash64**, a very fast 64-bit hash for telling data apart, and **SHA-256**, the slower cryptographic digest that `sha256sum` prints. Both work on memory (one shot or streamed in pieces), on open file descriptors and on files of any size. System calls only, no libc.

```nasm
%include "hash.inc"
    xxh64 buf, len, 0               ; rax = 64-bit hash
    sha256 buf, len, digest         ; 32 bytes at digest
    xxh64_file path, 4096           ; rax = 0 / -errno, rdx = hash of the first 4 KiB
    sha256_file path, digest        ; rax = 0 / -errno
    hex_encode hex, digest, 32      ; 64 hex digits + NUL
```

## When to use which
| | xxHash64 | SHA-256 |
|---|---|---|
| Speed here (Ryzen 5 5600X) | about 16 GB/s in memory, 8 GB/s from a cached file | 2.3 GB/s with SHA-NI, 0.33 GB/s without |
| Size | 64 bits, a number in `rax` | 256 bits, 32 bytes in memory |
| Chance that two different files match by accident | 1 in 2^64 per pair | none known |
| Someone *makes* two files match on purpose | easy | not possible today |
| Use it for | finding candidates fast, hash tables, caches, "did this change?" | checksums people compare (`sha256sum -c`), downloads, signatures, anything an attacker could tamper with |

**xxh64 to find candidates, SHA-256 when it must be tamper-proof.** xxHash is built for speed: equal data always give equal hashes, and different data almost always give different ones, but it has no secret and no defence, so anyone can craft two files with the same value. SHA-256 is designed so that nobody can find two inputs with the same digest; that costs about 7 to 50 times the time.

**Why a duplicate finder still compares bytes at the end.** A hash maps many inputs onto one value, so equal hashes only make "same" overwhelmingly likely. With xxh64 an accidental match among a million files is still about 1 in 37 million, and a deliberately made match is trivial: if the program deletes files that "look equal", the last word must be the bytes themselves. By then only files with equal size and equal hash are left, nearly always true duplicates, so the comparison is short work that confirms instead of searching. SHA-256 instead of the byte check would cost more time than the comparison and still rest on probability.

The order that makes it fast: compare **sizes** first (no reading), then **xxh64 of the first 4 KiB** (one page per file), then **xxh64 of the whole file**, then the **bytes**. The program below does exactly that for two files.

## What it includes and needs
- Includes [[io.inc]] and [[proc.inc]] (so [[jerr]], [[or_die]], `.if` are there). The examples also include [[fmt.inc]] for [[print]].
- Runtime: `lib/hash.asm` in `libnasmkit.a`, which uses [[cpu_has]] (`lib/simd.asm`) and [[env_get]] (`lib/args.asm`). No libc.
- SHA-256 uses the CPU's SHA extensions (`sha256rnds2`, `sha256msg1`, `sha256msg2`) when [[cpu_has]] `CPU_SHA` says so, else plain code; `NK_NO_SHANI=1` in the environment forces the plain code (see [[sha256_impl]]). xxh64 is plain 64-bit integer code that runs on every x86-64 CPU.

## Macros
| Macro | Does | Result |
|---|---|---|
| [[xxh64]] `BUF, LEN, SEED` | xxHash64 of memory | `rax` = hash |
| [[xxh64_init]] `STATE, SEED` | start a streamed hash (`resb Xxh64_size`) | — |
| [[xxh64_update]] `STATE, BUF, LEN` | add bytes | — |
| [[xxh64_final]] `STATE` | the hash so far (the state may go on) | `rax` = hash |
| [[xxh64_file]] `PATH, LIMIT` | hash of a file's first `LIMIT` bytes (-1: all) | `rax` = 0 / -errno, `rdx` = hash |
| [[xxh64_fd]] `FD, LIMIT` | the same from an open descriptor | `rax` = 0 / -errno, `rdx` = hash |
| [[sha256]] `BUF, LEN, OUT` | SHA-256 of memory | 32 bytes at `OUT` |
| [[sha256_init]] `CTX` | start a streamed digest (`resb Sha256_size`) | — |
| [[sha256_update]] `CTX, BUF, LEN` | add bytes | — |
| [[sha256_final]] `CTX, OUT` | finish | 32 bytes at `OUT` |
| [[sha256_file]] `PATH, OUT` | digest of a whole file | `rax` = 0 / -errno |
| [[sha256_fd]] `FD, OUT` | digest of everything readable from a descriptor | `rax` = 0 / -errno |
| [[sha256_impl]] `MODE` | choose the SHA-NI or the plain block routine | `rax` = `SHA_PLAIN` / `SHA_SHANI` |
| [[hex_encode]] `DST, SRC, LEN` | bytes → lowercase hex text + NUL | `rax` = `DST` |

Constants: `SHA256_LEN` (32), `SHA256_HEX_LEN` (64), `SHA_AUTO`, `SHA_PLAIN`, `SHA_SHANI`; structures `Xxh64` and `Sha256` (use `Xxh64_size`, `Sha256_size`).

## A complete program
Are two files the same? Each step only runs when the cheaper one before it could not tell:

```nasm
; samefile.asm - are two files the same? The way a duplicate finder decides:
;   1. sizes differ            -> different (no reading at all)
;   2. xxh64 of the first 4 KiB differs -> different (one page read)
;   3. xxh64 of everything differs      -> different
;   4. hashes equal: compare the bytes  -> same, or a (very rare) collision
%include "hash.inc"
%include "dir.inc"
%include "file.inc"
%include "fmt.inc"
%include "args.inc"

section .bss
hash: resq 1

section .text
global _start
_start:
    args_init
    arg 2
    test rax, rax
    jz .usage
    mov r13, rax                        ; B
    arg 1
    mov r12, rax                        ; A

    file_size r12
    or_die "first file"
    mov rbx, rax
    file_size r13
    or_die "second file"
    .if rax != rbx
        print "different: sizes %d and %d\n", rbx, rax
        sys_exit 1
    .endif

    xxh64_file r12, 4096
    or_die "first file"
    mov rbx, rdx
    xxh64_file r13, 4096
    or_die "second file"
    .if rdx != rbx
        print "different: first 4 KiB %016x and %016x\n", rbx, rdx
        sys_exit 1
    .endif

    xxh64_file r12, -1
    or_die "first file"
    mov rbx, rdx
    xxh64_file r13, -1
    or_die "second file"
    .if rdx != rbx
        print "different: xxh64 %016x and %016x\n", rbx, rdx
        sys_exit 1
    .endif
    mov [hash], rbx

    read_file r12                       ; same hash: now the bytes decide
    or_die "first file"
    mov r14, rax
    mov r15, rdx                        ; size
    read_file r13
    or_die "second file"
    mov rbx, rax
    mem_eq r14, rbx, r15
    .if rax == 0
        print "different, but the same xxh64: a collision!\n"
        sys_exit 1
    .endif
    print "same: %d bytes, xxh64 %016x\n", r15, qword [hash]
    sys_exit 0
.usage:
    fail "usage: samefile A B"
```
```text
$ ./samefile photo.jpg other.jpg
different: sizes 20000 and 1234
$ ./samefile photo.jpg edited.jpg
different: first 4 KiB 0dd258e19c9f4a0c and 8683e4740d7352ff
$ ./samefile photo.jpg tail.jpg
different: xxh64 784c591518e80b90 and 1cb8a514b8b75118
$ ./samefile photo.jpg copy.jpg
same: 20000 bytes, xxh64 784c591518e80b90
$ ./samefile photo.jpg nope.jpg
second file: No such file or directory (errno 2)
```
(`edited.jpg` has one byte changed at offset 100, `tail.jpg` at offset 15000, `copy.jpg` is a copy.) The exit status is 0 for "same", 1 otherwise, so `./samefile a b && rm b` works in scripts. A real finder does the same over many files: group by size, then by first-4-KiB hash, then by full hash, and compare bytes only within the last groups. For files bigger than memory, compare them in pieces instead of [[read_file]].

## Speed
Measured on this machine (AMD Ryzen 5 5600X, `tests/build/hash_test bench 256 8`, and a 2 GiB file in the page cache):

| | MB/s |
|---|---|
| [[xxh64]], 256 MiB in memory | 16 400 |
| [[xxh64_file]], 2 GiB file from the page cache (reads included) | 7 900 |
| [[sha256]] with SHA-NI | 2 280 (Python's `hashlib`: 2 230) |
| [[sha256]], plain code (`NK_NO_SHANI=1`) | 325 |

xxh64 is limited by its two 64-bit multiplies per 8 bytes; the four lanes keep four multiplies in flight. From disk, files are read at the disk's speed, far below either hash.

## Pitfalls
- **Not a security check:** never use xxh64 where someone could choose the data (uploads, downloads, passwords). Use SHA-256.
- **Equal hash is not equal data.** Compare the bytes before deleting or merging anything.
- **[[sha256_final]] uses the context up;** [[xxh64_final]] does not. Init again before the next message.
- **Seeds:** [[xxh64_file]] and [[xxh64_fd]] use seed 0, like `xxhsum`. Hashes made with different seeds cannot be compared.
- The SHA-256 macros ([[sha256]], [[sha256_init]], [[sha256_update]], [[sha256_final]], [[sha256_file]], [[sha256_fd]]) clobber the `xmm` registers (they use `xmm0`-`xmm10`); keep doubles in memory across them. The xxh64 macros, [[hex_encode]] and [[sha256_impl]] keep them.
- `NK_NO_SHANI` is only seen by programs that ran [[args_init]] / [[args_init_main]].

## See also
- [[Example - sha256sum]]
- [[file_size]], [[dir_walk]], [[mem_eq]], [[read_file]]
- [[cpu_has]], [[CPU Feature Detection]]
- [[libnasmkit Routines#lib/hash.asm]]
