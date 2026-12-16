---
tags: [macro, layer/file]
layer: "[[file.inc]]"
---
# write_file

Create a file, or truncate an existing one, and write a whole buffer to it, then close it. One call for "save this data as that file".

## Syntax
```nasm
write_file PATH, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated path | label, register, `qword [mem]` |
| `BUF` | address of the bytes to write | label, register, `qword [mem]` |
| `LEN` | number of bytes | register, immediate, `equ` constant, `qword [mem]` |

No `rsp`-relative operands. Any register combination is safe. See [[How Macro Arguments Are Passed]].

## Result
- `rax` = 0 when all `LEN` bytes were written and the file was closed.
- `rax` = `-errno` on failure: from `open` (`-ENOENT` for a missing directory, `-EACCES`, `-EISDIR`), from `write` (`-ENOSPC`, `-EINTR`), or from `close`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"
%include "file.inc"

section .text
global _start
_start:
    write_file path, text, text_len
    or_die "write_file out.txt"         ; rax = 0 or -errno
    print_lit "wrote out.txt", 10
    write_file bad_path, text, text_len
    or_die "write_file /proc/nope"
    sys_exit 0

section .rodata
path:     db "out.txt", 0
bad_path: db "/proc/nope", 0
text:     db "line one", 10, "line two", 10
text_len  equ $ - text
```
```text
wrote out.txt
write_file /proc/nope: No such file or directory (errno 2)
```
```sh
$ cat out.txt
line one
line two
```

## Notes
- **The file is truncated first.** Old contents are gone as soon as `write_file` starts. If a write then fails, the file holds only part of the data. For a safe replace, write to a temporary name and [[sys_rename]] it over the original.
- **Short writes are handled:** the routine loops until every byte is written. A `write` error, including `EINTR` from a signal, stops the loop and is returned.
- **Permissions:** a new file gets mode 0644 (`rw-r--r--`) minus the process umask. An existing file keeps its mode.
- `LEN` = 0 creates (or empties) the file.
- There is no append mode. To append, use [[sys_open]] with `O_WRONLY | O_APPEND | O_CREAT`, then [[sys_write]] and [[sys_close]].
- The data need not be text and need not end in 0.

## Under the hood
```nasm
    push PATH
    push BUF
    push LEN
    pop rdx
    pop rsi
    pop rdi
    call nk_write_file
```
[[nk_write_file]] does `open(PATH, O_WRONLY | O_CREAT | O_TRUNC, 0644)`, loops on `write` until `LEN` bytes are out, then `close`, and returns the `close` result. On a write error it closes the file and returns the write error.

## See also
- [[read_file]]: the reverse
- [[sys_open]], [[sys_write]], [[sys_close]]: for appending or streaming
- [[File and IO Constants]]
- [[file.inc]], [[Error Handling]]
