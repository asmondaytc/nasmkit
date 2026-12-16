---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# xxh64_file

The xxHash64 (seed 0) of a file, or of its first `LIMIT` bytes: `rax` = 0 or `-errno`, `rdx` = the hash. Reads 64 KiB at a time, so files of any size work, also ones bigger than memory.

## Syntax
```nasm
xxh64_file PATH, LIMIT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of the path (NUL-terminated) | label, register, `qword [mem]`, `"literal"` |
| `LIMIT` | hash at most this many bytes from the start; -1 for the whole file | immediate, register, `qword [mem]` |

## Result
- `rax` = 0 and `rdx` = the hash, or `rax` = `-errno` (`-ENOENT`, `-EACCES`, `-EISDIR` for a directory ...) and `rdx` = 0.
- A file shorter than `LIMIT` is hashed whole; the value is then the same as with -1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; xxh64_file.asm - fingerprints of a file: its first 4 KiB, and all of it
%include "hash.inc"
%include "file.inc"
%include "fmt.inc"
%include "heap.inc"

cstr path, "/tmp/nk_xxh_demo.bin"
%define SIZE 100000

section .text
global _start
_start:
    mem_alloc_zero SIZE                 ; 100000 zero bytes, then the file
    mov rbx, rax
    write_file path, rbx, SIZE
    or_die "write_file"
    xxh64_file path, 4096
    or_die "xxh64_file"
    print "first 4096 bytes: %016x\n", rdx
    xxh64 rbx, 4096, 0                  ; the same bytes in memory
    print "the same, xxh64:  %016x\n", rax
    xxh64_file path, -1
    or_die "xxh64_file"
    print "whole file:       %016x\n", rdx
    sys_unlink path
    xxh64_file path, -1
    .if rax < 0
        mov rbx, rax                    ; eprint clobbers rax
        eprint "after unlink: "
        mov rax, rbx
        eprint_errno
        eprint "\n"
    .endif
    sys_exit 0
```
```text
first 4096 bytes: ac869b6f32d8bbdb
the same, xxh64:  ac869b6f32d8bbdb
whole file:       2c9fd5b2f34e23db
after unlink: No such file or directory
```

## Notes
- **Finding duplicate files:** files of different sizes cannot be equal ([[file_size]]); among files of the same size, `xxh64_file path, 4096` reads only one page and separates most of them; only the ones still alike need the whole file hashed, and in the end the bytes compared (see [[hash.inc]]).
- The value is the plain XXH64 of the bytes, the same as [[xxh64]] of them in memory and as `xxhsum` prints.
- Interrupted reads (`EINTR`) are retried. A FIFO or a terminal would be read until its end, like any file.

## Under the hood
[[nk_xxh64_file]] opens with `openat(AT_FDCWD, PATH, O_RDONLY | O_CLOEXEC)`, calls [[nk_xxh64_fd]] and closes. The 64 KiB buffer is on the stack, touched one page at a time from the top so the stack guard page is never jumped over.

## See also
- [[xxh64_fd]], [[xxh64]], [[sha256_file]], [[file_size]], [[dir_walk]]
- [[hash.inc]]
