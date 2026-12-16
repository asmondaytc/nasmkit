---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_upper

Change the ASCII letters a–z of a string to upper case, in place. `rax` = the string.

## Syntax
```nasm
str_upper S
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of a **writable** NUL-terminated string | label, register, `qword [mem]` |

## Result
- The string is changed in place; `rax` = `S`, so `print "%s", rax` works straight after.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_upper.asm - change case in a writable buffer
%include "str.inc"
%include "fmt.inc"

cstr greeting, "Hello, World 42"

section .bss
buf:    resb 32

section .text
global _start
_start:
    str_copy buf, greeting, 32  ; cstr text is read-only: copy it first
    str_upper buf
    print "%s\n", rax
    str_lower buf
    print "%s\n", rax
    sys_exit 0
```
```text
HELLO, WORLD 42
hello, world 42
```

## Notes
- **Only writable memory.** A [[cstr]] string, and any string in `section .rodata`, is read-only. Changing it crashes:

  ```nasm
  ; str_upper_rodata.asm - WRONG: changing a cstr string in place
  %include "str.inc"

  cstr greeting, "hello"

  section .text
  global _start
  _start:
      str_upper greeting          ; .rodata is read-only: SIGSEGV
      sys_exit 0
  ```
  ```text
  Segmentation fault
  exit status 139
  ```

  Copy the text into a buffer in `.bss` or `.data` (or on the stack) with [[str_copy]] first, as in the example above.
- Only ASCII letters change. Digits, punctuation and the bytes of UTF-8 characters (such as `é`) are left alone.

## Under the hood
[[nk_str_upper]] subtracts 32 from bytes in `'a'`..`'z'`.

## See also
- [[str_lower]], [[str_copy]]
- [[Sections and Data]], [[str.inc]]
