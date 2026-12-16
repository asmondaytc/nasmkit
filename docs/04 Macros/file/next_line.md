---
tags: [macro, layer/file]
layer: "[[file.inc]]"
---
# next_line

Walk through a NUL-terminated buffer in memory one line at a time. Each call returns the next line and moves a cursor past it. Made for data from [[read_file]].

## Syntax
```nasm
next_line CURSOR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `CURSOR` | the **address** of a qword that holds the current position in the buffer | label of a `resq 1` / `dq` variable, register holding that address |

Before the first call, store the start of the buffer in the qword: `mov [cursor], rax`. Pass the address, `next_line cursor`, not the contents, `next_line qword [cursor]`.

## Result
- `rax` = address of the first byte of the line, or **0 when there are no more lines**.
- `rdx` = length of the line in bytes, **without** the newline.
- `rcx` = 1 if a newline ended the line, 0 if it is the last line and the buffer has no final newline.
- The qword at `CURSOR` now points past the line and its newline.
- At the end, `rax`, `rdx` and `rcx` are all 0, and further calls keep returning 0.

## Registers
- **Clobbers:** rax (line), rdx (length), rcx (newline flag), rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Number the lines of a file, like `cat -n`:
```nasm
; number the lines of a file, like cat -n
%include "syscalls.inc"
%include "io.inc"
%include "file.inc"

section .bss
cursor: resq 1                  ; next_line keeps its position here

section .text
global _start
_start:
    cmp qword [rsp], 2
    jb .usage
    mov rbx, [rsp + 16]         ; argv[1]
    read_file rbx
    or_die "read_file"
    mov [cursor], rax           ; start at the beginning of the data
    xor r12d, r12d              ; line number
.line:
    next_line cursor            ; the ADDRESS of the cursor qword
    test rax, rax
    jz .done                    ; rax = 0: no more lines
    mov r13, rax                ; line start
    mov r14, rdx                ; length, without the newline
    mov r15, rcx                ; 1 if a newline ended the line
    inc r12
    print_udec r12
    print_lit 9                 ; tab
    sys_write STDOUT, r13, r14
    print_nl
    test r15, r15
    jnz .line
    print_lit "(no newline at end of file)", 10
    jmp .line
.done:
    sys_exit 0
.usage:
    fail "usage: next_line FILE"
```
```text
$ ./build/next_line notes.txt
1	first line
2	second line
3	
4	last line, no newline
(no newline at end of file)
```

## Notes
- **An empty line is not the end.** An empty line gives `rax` ≠ 0 and `rdx` = 0. Only `rax` = 0 means the end.
- **Lines are not NUL-terminated.** The line is `rdx` bytes at `rax`; the byte after it is the newline. Use [[sys_write]] with the length, not [[print_cstr]]. Since [[read_file]] data is writable, you can write a 0 over the newline at `[rax + rdx]` (when `rcx` = 1) to make a C string.
- **Windows line endings:** `\r\n` files keep the `\r` at the end of each line. Check `byte [rax + rdx - 1]` for 13 if that matters.
- **A 0 byte ends the buffer.** Binary data with 0 bytes in it stops early. `next_line` scans for 0, not for the size `read_file` returned.
- The buffer is only read, never written, so read-only data works too. Any NUL-terminated buffer works, not only [[read_file]] data.
- To start again, store the buffer start in the cursor again. Several cursors can walk the same buffer.
- Keep the original pointer from [[read_file]] for [[free_file]]; the cursor moves.
- `rcx` lets you count bytes exactly: `rdx + rcx` is the number of bytes the line used in the buffer.

## Under the hood
```nasm
    push CURSOR
    pop rdi
    call nk_next_line
```
[[nk_next_line]] scans from `[CURSOR]` for byte 10 or byte 0. It does no system calls.

## See also
- [[read_file]]: get a buffer to walk
- [[read_line]]: lines from a file descriptor instead of memory
- [[Recipe - Read a File Line by Line]]
- [[Strings - Length vs NUL-terminated]]
- [[file.inc]]
