---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# print_cstr

Print a NUL-terminated string (a C string) to stdout. The length is measured for you; the NUL is not printed.

## Syntax
```nasm
print_cstr PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | address of the first byte of a string ending in a 0 byte | label, register, `qword [mem]` holding a pointer |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- The bytes before the first 0 are written to stdout with one `write` system call. No newline is added.
- `rax` = the `write` result.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rbx, [rsp + 8]          ; argv[0]: a NUL-terminated string
    print_lit "I am "
    print_cstr rbx
    print_nl
    cstr greeting, "Hello"      ; defines greeting (NUL-terminated) in .rodata
    print_cstr greeting
    print_nl
    sys_exit 0
```
```text
I am ./build/print_cstr
Hello
```
`argv[0]` is the name the program was started with.

## Notes
- Command-line arguments, environment strings, [[read_file]] data and most C library results are NUL-terminated, so they print directly.
- A label as `PTR` passes its address: `print_cstr greeting`. A memory operand passes the pointer stored there: `print_cstr qword [name_ptr]`.
- A missing NUL makes it print whatever follows in memory, or crash. [[cstr]] adds the NUL for you; `db "text"` alone does not.
- For a string with a known length, [[sys_write]] is cheaper. For a constant string, [[print_lit]] is shorter.
- A string of length 0 makes a `write` of 0 bytes, which is harmless.

## Under the hood
```nasm
    push STDOUT
    push PTR
    pop rsi
    pop rdi
    call nk_fput_cstr     ; nk_strlen, then one write
```
See [[nk_fput_cstr]].

## See also
- [[eprint_cstr]]: same, to stderr
- [[strlen]]: just the length
- [[cstr]]: define a NUL-terminated string
- [[Strings - Length vs NUL-terminated]]
