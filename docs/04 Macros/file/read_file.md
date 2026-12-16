---
tags: [macro, layer/file]
layer: "[[file.inc]]"
---
# read_file

Read a whole file into memory. You get a pointer to the data, NUL-terminated and writable, and its size. Release it with [[free_file]] when done.

## Syntax
```nasm
read_file PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of a NUL-terminated path, relative to the current directory or absolute | label, register, `qword [mem]` holding a pointer |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- **Success:** `rax` = address of the first byte of the data; `rdx` = size in bytes. A 0 byte follows the data at `[rax + rdx]`.
- **Failure:** `rax` = `-errno`, for example `-ENOENT` (no such file), `-EACCES` (permission denied), `-EISDIR` (a directory), `-ENOMEM`. `rdx` is meaningless. Nothing needs freeing.
- An empty file succeeds with `rdx` = 0 and a valid pointer to a single 0 byte.

## Registers
- **Clobbers:** rax (data or `-errno`), rdx (size), rcx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"
%include "file.inc"

section .text
global _start
_start:
    cmp qword [rsp], 2
    jb .usage
    mov rbx, [rsp + 16]         ; argv[1]: path
    read_file rbx
    or_die "read_file"          ; rax = -errno on failure
    mov r12, rax                ; data (NUL-terminated)
    mov r13, rdx                ; size in bytes
    print_lit "size: "
    print_udec r13
    print_nl
    sys_write STDOUT, r12, r13  ; the whole file
    print_nl
    free_file r12
    sys_exit 0
.usage:
    fail "usage: read_file PATH"
```
```text
$ ./build/read_file notes.txt
size: 45
first line
second line

last line, no newline
$ ./build/read_file nosuch.txt
read_file: No such file or directory (errno 2)
```

Files that report size 0, such as those in `/proc`, work too:
```nasm
%include "syscalls.inc"
%include "io.inc"
%include "file.inc"

section .text
global _start
_start:
    read_file path              ; /proc files report size 0; read_file still works
    or_die "read_file"
    mov rbx, rax
    print_lit "my name is "
    print_cstr rbx              ; the data is NUL-terminated
    free_file rbx
    sys_exit 0

section .rodata
path: db "/proc/self/comm", 0
```
```text
my name is read_proc
```
(`/proc/self/comm` ends in a newline, so none is printed.)

## Notes
- **Use `rdx` for the length**, not [[strlen]]. A binary file can contain 0 bytes; the added terminating 0 is for convenience with text.
- **The memory is private and writable.** You may change the data in place, for example replace newlines with 0 bytes to split it into C strings. The file on disk is not affected.
- **Release it with [[free_file]]**, passing the exact pointer `read_file` returned. If you move a cursor through the data, keep the original pointer in another register or variable. A short-lived program can skip `free_file`; the kernel frees everything at exit.
- **Any size.** The routine first sizes the buffer from `fstat`, then reads until `read` returns 0. If the file is bigger than reported (`/proc`, `/sys`, `/dev/stdin` on a pipe, a file that grows), the buffer is doubled with `mremap`. `/dev/stdin` works as a path, so `read_file` can slurp a pipe.
- **Memory use** is the file size plus 17 bytes, rounded up to a 4096-byte page (more after doubling). The data starts 16 bytes into a page, so it is 16-byte aligned.
- The file is opened read-only and closed before returning. `read_file` keeps no descriptor open.
- For input too big to hold in memory, or to process stdin a line at a time as it arrives, use [[reader_init]] and [[read_line]].

## Under the hood
```nasm
    push PATH
    pop rdi
    call nk_read_file
```
[[nk_read_file]] does `open(O_RDONLY)`, `fstat`, then an anonymous private `mmap` of `16 + size + 1` bytes rounded up to a page. It reads in a loop, doubling the mapping with `mremap(MREMAP_MAYMOVE)` whenever it is full. At the end it closes the file, stores the mapping's capacity in the first 8 bytes of the mapping (a 16-byte header, the other 8 bytes unused), writes the terminating 0 and returns `mapping + 16`. On a read error it unmaps and closes, so nothing leaks.

```text
mapping:  [capacity: 8 bytes][unused: 8 bytes][file data ... ][0][free space]
                                              ^ rax
```

## See also
- [[free_file]]: release the buffer
- [[next_line]]: walk the lines of the data
- [[write_file]]: the reverse
- [[read_line]]: line by line from a descriptor
- [[Recipe - Read a File Line by Line]]
- [[file.inc]], [[Error Handling]]
