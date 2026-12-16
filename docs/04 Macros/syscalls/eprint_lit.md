---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# eprint_lit

Write a literal string to stderr. Identical to [[print_lit]] except for the file descriptor. Use it for error messages and diagnostics.

**Syscall:** number 1 (`SYS_write`) · `man 2 write` · `write(2, text, length)`

## Syntax
```nasm
eprint_lit ITEM [, ITEM ...]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ITEM`s | the bytes to write, as for `db` | `"text"`, `'text'`, `` `text\n` ``, byte values such as `10` |

## Result
- The bytes are written to stderr (fd 2).
- `rax` = bytes written, or `-errno`.

## Registers
- **Clobbers:** rax, rcx, r11, rdi, rsi, **rdx**
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    print_lit "normal output", 10
    eprint_lit "warning: this goes to stderr", 10
    sys_exit 0
```
```sh
./build/eprint_lit
./build/eprint_lit 2>/dev/null     # hide stderr
```
```text
normal output
warning: this goes to stderr
normal output
```

## Notes
- **Why stderr:** messages there still reach the terminal when stdout is redirected to a file or a pipe (`prog > out.txt`), and they do not corrupt the program's real output.
- **It overwrites `rax`.** This matters when printing an error: after a failed call, `rax` holds `-errno`, and `eprint_lit "open: "` replaces it with 6. Save `rax` before and restore it before [[eprint_errno]]:
  ```nasm
      mov r15, rax                ; -errno from the failed call
      eprint_lit "open: "
      mov rax, r15
      eprint_errno
      eprint_lit 10
  ```
  [[or_die]] and [[die]] do this correctly for you.
- Like [[print_lit]], it also clobbers rdx, rsi and rdi.

## Under the hood
```nasm
    ; eprint_lit "warning", 10  expands to:
    [section .rodata]
    ..@7.s: db "warning", 10
    ..@7.len equ $ - ..@7.s
    __SECT__
    sys_write STDERR, ..@7.s, ..@7.len
```

## See also
- [[print_lit]]: same, to stdout
- [[eprint_errno]], [[eprint_cstr]], [[eprint_udec]]
- [[fail]], [[die]], [[or_die]]
- [[Error Handling]]
