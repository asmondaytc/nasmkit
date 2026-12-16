---
tags: [macro, layer/file]
layer: "[[file.inc]]"
---
# read_line

Return the next line from a reader set up with [[reader_init]]. Reads from the file descriptor as needed, in 64 KiB blocks, so it works on stdin, pipes and files of any size.

## Syntax
```nasm
read_line READER
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `READER` | address of an `NkReader` prepared by [[reader_init]] | label, register |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- **A line:** `rax` = address of its first byte, `rdx` = length **without** the newline, `rcx` = 1 if a newline ended it, 0 if not (the last line of input with no final newline, or a piece of an over-long line).
- **End of input:** `rax` = 0, `rdx` = 0, `rcx` = 0. Later calls keep returning 0.
- **Read error:** `rax` = `-errno` (for example `-EBADF`, `-EINTR`, `-EISDIR`).

Check in this order: `test rax, rax` / `jz` for the end, then [[jerr]] (or `js`) for an error.

## Registers
- **Clobbers:** rax (line), rdx (length), rcx (newline flag), rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Show each line of stdin in brackets:
```nasm
; echo stdin with each line in brackets
%include "syscalls.inc"
%include "io.inc"
%include "file.inc"

section .bss
rd: resb NkReader_size

section .text
global _start
_start:
    reader_init rd, STDIN
.line:
    read_line rd
    test rax, rax
    jz .eof
    jerr .error
    mov rbx, rax                ; line (not NUL-terminated)
    mov r12, rdx                ; length
    mov r13, rcx                ; had a newline?
    print_lit "["
    sys_write STDOUT, rbx, r12
    print_lit "]"
    test r13, r13
    jnz .nl
    print_lit " (no newline)"
.nl:
    print_nl
    jmp .line
.eof:
    sys_exit 0
.error:
    die "read stdin"
```
```sh
$ printf 'alpha\n\nbeta\ngamma' | ./build/read_line
```
```text
[alpha]
[]
[beta]
[gamma] (no newline)
```

## Notes
- **The line lives in the reader's buffer and is valid only until the next `read_line`**, which may move or overwrite it. Copy the bytes out if you need them later.
- **Lines are not NUL-terminated.** Use the length in `rdx`. You may modify the `rdx` bytes in place.
- **Empty lines** give `rax` ≠ 0 and `rdx` = 0. Only `rax` = 0 is the end.
- **Over-long lines.** A line longer than `NK_READER_BUFSZ` (65536) bytes comes back in pieces of up to 65536 bytes, each with `rcx` = 0, followed by the rest with `rcx` = 1. A line of exactly 65536 bytes plus newline comes back as a 65536-byte piece (`rcx` = 0) followed by an empty line (`rcx` = 1). Programs that count lines should count only results with `rcx` = 1, plus a final unterminated piece.
- **Interactive stdin:** on a terminal, the kernel delivers input a line at a time, so `read_line` returns as soon as the user presses Enter. Ctrl-D at the start of a line ends the input.
- **Signals:** an interrupted `read` returns `-EINTR`; `read_line` passes it on and does not retry. Calling `read_line` again continues correctly.
- `\r\n` input keeps the `\r` at the end of the line.
- Byte counting: `rdx + rcx` is the number of input bytes the line used. [[Example - wc]] counts bytes this way.

## Under the hood
```nasm
    push READER
    pop rdi
    call nk_read_line
```
[[nk_read_line]] searches the unread part of the buffer for a newline with `repne scasb`. If none is found, it slides the unread bytes to the front of the buffer and calls `read` to fill the rest, then searches again. When `read` returns 0, the remaining bytes become the last line.

## See also
- [[reader_init]]: set up the reader; the `NkReader` layout
- [[next_line]]: the same for a buffer in memory
- [[read_file]]: the whole file at once
- [[Recipe - Read a File Line by Line]]
- [[Example - wc]]
- [[file.inc]]
