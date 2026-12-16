---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# eprint_cstr

Print a NUL-terminated string to stderr. It is [[print_cstr]] for error messages, for example to name the file that failed.

## Syntax
```nasm
eprint_cstr PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | address of a 0-terminated string | label, register, `qword [mem]` holding a pointer |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- The bytes before the 0 go to stderr (fd 2) with one `write` system call. No newline.
- `rax` = the `write` result.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A usage message that names the program:
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rbx, rsp                ; rbx -> argc, argv[0], argv[1], ...
    cmp qword [rbx], 2
    jae .have_arg
    eprint_lit "usage: "
    eprint_cstr qword [rbx + 8] ; argv[0]
    eprint_lit " NAME", 10
    sys_exit 2
.have_arg:
    print_lit "hi "
    print_cstr qword [rbx + 16] ; argv[1]
    print_nl
    sys_exit 0
```
```text
$ ./build/eprint_cstr
usage: ./build/eprint_cstr NAME
$ echo $?
2
$ ./build/eprint_cstr Ted
hi Ted
```

## Notes
- **Copy `rsp` first.** At `_start`, `argc` is at `[rsp]` and `argv[i]` at `[rsp + 8 + 8*i]`. Writing `eprint_cstr qword [rsp + 8]` does not work: the macro pushes before reading, so the operand points 8 bytes off. Load `rbx` from `rsp` once and use `[rbx + ...]`. See [[Program Entry - _start vs main]].
- [[eprint_errno]] uses `eprint_cstr` to print errno text.

## Under the hood
```nasm
    push STDERR
    push PTR
    pop rsi
    pop rdi
    call nk_fput_cstr
```
See [[nk_fput_cstr]].

## See also
- [[print_cstr]]: same, to stdout
- [[eprint_lit]]: a constant string to stderr
- [[fail]]: print a message and exit
- [[Recipe - Process Command-Line Arguments]]
