---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# print_lit

Write a literal string to stdout. The text is stored in `.rodata` and written with one [[sys_write]] call, so you do not need to define a label or compute a length.

**Syscall:** number 1 (`SYS_write`) · `man 2 write` · `write(1, text, length)`

## Syntax
```nasm
print_lit ITEM [, ITEM ...]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ITEM`s | the bytes to write: anything `db` accepts, separated by commas | `"text"`, `'text'`, `` `text\n` `` (backquotes process escapes), byte values such as `10` (newline), `9` (tab), `27` (escape) |

## Result
- The bytes are written to stdout (fd 1).
- `rax` = bytes written, or `-errno` (for example `-EPIPE`, 32, if stdout is a closed pipe). Usually ignored.

## Registers
- **Clobbers:** rax, rcx, r11, rdi, rsi, **rdx**
- **Preserves:** everything else, including rbx, rbp, r8–r10, r12–r15

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    print_lit "Hello"                       ; no newline
    print_lit ", world", 10                 ; text then a newline byte
    print_lit 9, "tab-indented", 10         ; any db items, in order
    print_lit `escapes work in backquotes\n`

    mov rdx, 42
    print_lit "rdx is clobbered: "          ; this sets rdx = length
    cmp rdx, 42
    je .kept
    print_lit "yes", 10
    sys_exit 0
.kept:
    print_lit "no", 10
    sys_exit 0
```
```text
Hello, world
	tab-indented
escapes work in backquotes
rdx is clobbered: yes
```

## Notes
- **It overwrites `rax`** with the byte count. A very common bug is printing a label and then the value just computed:
  ```nasm
      sys_close rbx
      print_lit "result: "
      print_sdec rax          ; WRONG: prints 8, the length of "result: "
  ```
  Save the value first (`mov r15, rax`) and print `r15`. See [[Clobbered Registers]].
- **It overwrites `rdx`, `rsi` and `rdi`** too, because it is a `write` syscall with three arguments. Do not keep values in them across a `print_lit`. Keep them in rbx, rbp or r12–r15.
- **Multi-part data:** `print_lit "text", 10` writes the text and a newline byte. Any number of items is allowed, in order. A lone `print_lit 10` writes a newline (that is what [[print_nl]] does).
- **No terminating 0 is added or needed:** the length is computed at assembly time.
- **No buffering:** each `print_lit` is a separate system call. That is fine for normal output; in a loop printing millions of lines, build the output in a buffer and write it with one [[sys_write]].
- To print to stderr, use [[eprint_lit]]. To print a string that is only known at run time, use [[print_cstr]] or [[sys_write]].
- `print_lit` is defined in `syscalls.inc`, so it works in programs that include only that file.

## Under the hood
```nasm
    ; print_lit "Hello", 10  expands to:
    [section .rodata]
    ..@12.s: db "Hello", 10           ; macro-local label
    ..@12.len equ $ - ..@12.s
    __SECT__                          ; back to your section
    sys_write STDOUT, ..@12.s, ..@12.len
```
The `..@` labels are private to each expansion and do not disturb local labels such as `.loop`, so `print_lit` can go anywhere, including inside loops.

## See also
- [[eprint_lit]]: same, to stderr
- [[print_nl]], [[print_cstr]], [[print_udec]]
- [[cstr]]: a named string you can reuse
- [[sys_write]]
- [[Clobbered Registers]]
