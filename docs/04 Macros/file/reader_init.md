---
tags: [macro, layer/file]
layer: "[[file.inc]]"
---
# reader_init

Set up a buffered line reader (an `NkReader`) on an open file descriptor. After this, [[read_line]] returns one line per call. Use it for stdin, pipes, sockets and files too big to load whole.

## Syntax
```nasm
reader_init READER, FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `READER` | address of `NkReader_size` bytes of memory | label (usually in `.bss`), register |
| `FD` | an open file descriptor to read from | register, immediate (`STDIN`), `qword [mem]` |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- The reader is reset: it remembers `FD` and has an empty buffer.
- `rax` = 0. There is nothing to check; `reader_init` cannot fail.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## The NkReader structure
`file.inc` defines it with `struc`, so `NkReader_size` and the field offsets are assembly-time constants:

| Field | Offset | Size | Holds |
|---|---|---|---|
| `NkReader.fd` | 0 | 8 | the file descriptor |
| `NkReader.pos` | 8 | 8 | index of the next unread byte in `buf` |
| `NkReader.len` | 16 | 8 | number of valid bytes in `buf` |
| `NkReader.eof` | 24 | 8 | 1 once `read` has returned 0 |
| `NkReader.buf` | 32 | `NK_READER_BUFSZ` | the data |

`NK_READER_BUFSZ` is 65536, so `NkReader_size` is 65568 bytes. Reserve it in `.bss`, where it costs nothing in the executable:
```nasm
section .bss
rd: resb NkReader_size
```
Treat the fields as private: [[read_line]] keeps them consistent. Reading `NkReader.fd` is fine.

## Example
Count the lines of a file. Open it, wrap it in a reader, read lines until 0:
```nasm
; count the lines of a file without loading it all into memory
%include "syscalls.inc"
%include "io.inc"
%include "file.inc"

section .bss
rd: resb NkReader_size          ; 65568 bytes: header + NK_READER_BUFSZ buffer

section .text
global _start
_start:
    cmp qword [rsp], 2
    jb .usage
    mov rbx, [rsp + 16]
    sys_open rbx, O_RDONLY
    or_die "open"
    mov rbx, rax                ; fd
    reader_init rd, rbx         ; the reader does not open or close files
    xor r12d, r12d
.line:
    read_line rd
    test rax, rax
    jz .done                    ; 0: end of input
    jerr .error                 ; -errno: read failed
    inc r12
    jmp .line
.done:
    sys_close rbx
    print_udec r12
    print_lit " lines", 10
    sys_exit 0
.error:
    die "read"
.usage:
    fail "usage: reader_init FILE"
```
```text
$ ./build/reader_init notes.txt
4 lines
$ ./build/reader_init /etc/passwd
39 lines
```
The second count matches `wc -l /etc/passwd` on the test machine. `notes.txt` has 3 newlines but 4 lines; the last has no newline.

## Notes
- `reader_init` does not open or close anything. Open the file with [[sys_open]] first and close it with [[sys_close]] after.
- One reader per descriptor. To read another file, call `reader_init` again on the same memory; any unread data from the old file is dropped.
- Do not mix [[read_line]] with direct [[sys_read]] calls on the same descriptor: the reader has probably read ahead, and those bytes are in its buffer, not in the file.
- The reader is 64 KiB. Several readers fit in `.bss` easily. Do not put one in a small stack frame.
- Lines longer than `NK_READER_BUFSZ` come back in pieces; see [[read_line]].

## Under the hood
```nasm
    push READER
    push FD
    pop rsi
    pop rdi
    call nk_reader_init   ; fd = FD; pos = len = eof = 0
```
See [[nk_reader_init]].

## See also
- [[read_line]]: read the lines
- [[next_line]]: lines of a buffer already in memory
- [[Recipe - Read a File Line by Line]]
- [[Example - wc]]: a complete program that uses both
- [[file.inc]]
