---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# next_token

Return the next field of a string, split at any of a set of delimiter bytes, and move a cursor past it. The string is not changed.

## Syntax
```nasm
next_token CURSOR, DELIMS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `CURSOR` | address of a qword that holds a pointer into the string; set it to the string's start before the first call | label, register |
| `DELIMS` | address of a NUL-terminated string listing the delimiter bytes | label (a [[cstr]]), register |

## Result
- `rax` = address of the next token, `rdx` = its length in bytes.
- `rax` = 0 (and `rdx` = 0) when no token is left.
- The cursor is moved to the byte after the token, so the next call continues from there.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; next_token.asm - split a line into fields
%include "str.inc"
%include "fmt.inc"

cstr line, "  mov   rax,  [rbx+8]  ; comment"
cstr seps, ` ,\t`               ; delimiters: space, comma, tab

section .bss
cursor: resq 1

section .text
global _start
_start:
    lea rax, [line]
    mov [cursor], rax           ; the cursor starts at the beginning
    xor r12d, r12d              ; field number
.next:
    next_token cursor, seps
    test rax, rax
    jz .done
    cmp byte [rax], ';'         ; a comment ends the fields
    je .done
    inc r12
    print "field %d: [%S]\n", r12, rax, rdx
    jmp .next
.done:
    sys_exit 0
```
```text
field 1: [mov]
field 2: [rax]
field 3: [[rbx+8]]
```

## Notes
- Delimiters at the start and runs of delimiters are skipped, so empty fields vanish: `"a,,b"` with `","` gives `a` and `b`. For CSV-style empty fields, split with [[str_chr]] instead.
- **`DELIMS` must be an address**, defined with [[cstr]] (`cstr seps, ` ,\t``). A string literal in the macro call (`next_token cursor, ","`) is pushed as a number and the call crashes:

  ```nasm
  ; literal_trap.asm - WRONG: a string literal where a pointer is expected
  %include "str.inc"

  cstr list, "a,b"

  section .bss
  cursor: resq 1

  section .text
  global _start
  _start:
      lea rax, [list]
      mov [cursor], rax
      next_token cursor, ","      ; pushes the byte value 44, not an address
      sys_exit 0
  ```
  ```text
  Segmentation fault
  exit status 139
  ```

- The token is not terminated: print it with `%S` ([[print]]) or copy it with [[str_copy]] (`SIZE` = `rdx + 1`).
- Splitting a whole file: `read_file`, then `next_token` with a newline delimiter, or [[next_line]] (which also reports empty lines).
- The cursor is an ordinary qword: keep it in `.bss` or in a [[local]] of a [[proc]].

## Under the hood
[[nk_next_token]] checks each byte against the delimiter list.

## See also
- [[str_trim]], [[str_chr]], [[next_line]], [[parse_sdec]]
- [[Recipe - Process Command-Line Arguments]], [[str.inc]]
