---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# strlen

Count the bytes of a NUL-terminated string, not counting the terminating 0.

## Syntax
```nasm
strlen PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | address of a 0-terminated string | label, register, `qword [mem]` holding a pointer |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- `rax` = the number of bytes before the first 0 byte. An empty string gives 0.
- Nothing is written.

## Registers
- **Clobbers:** rax (result), rcx, rdx, rsi, rdi, r8–r11, flags. This is the contract of every `io.inc` call macro; the current routine only changes rax and rdi, but do not rely on that.
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Turn a C string into a pointer and length for [[sys_write]]:
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rbx, [rsp + 8]          ; argv[0]
    strlen rbx
    mov r12, rax                ; keep the length: the next macro clobbers rax
    print_lit "argv[0] is "
    print_udec r12
    print_lit " bytes long", 10
    sys_write STDOUT, rbx, r12  ; strlen gives the count sys_write needs
    print_nl
    sys_exit 0
```
```text
argv[0] is 14 bytes long
./build/strlen
```

## Notes
- The count is in bytes. A UTF-8 character outside ASCII takes 2 to 4 bytes.
- The string must end in 0. Without one, the scan runs past the end into other data or crashes.
- The scan uses SSE2 and looks at 16 bytes per step: about 30 ns for 1000 bytes on a Ryzen 5 5600X, 8 times faster than a byte loop. It reads only aligned 16-byte blocks, so it never touches a page the string does not reach (see [[Lesson 14 - SIMD, Many Numbers at Once#7. Reading past the end, safely]]).
- In a libc program the C function is still reachable: after `extern strlen`, `ccall strlen, rbx` calls libc's `strlen`. NASM prints a harmless warning, ``multi-line macro `strlen' exists, but not taking 0 parameters``, and the program works.
- [[cstr]] gives the length of a constant string at assembly time as `name_len`, so no run-time count is needed there.

## Under the hood
```nasm
    push PTR
    pop rdi
    call nk_strlen        ; rax = length
```
See [[nk_strlen]]: it changes only `rax` (it saves the `xmm0`, `xmm1`, `rcx`, `rdx` it uses), so the `xmm` registers survive the call as [[Clobbered Registers]] promises.

## See also
- [[print_cstr]]: print a NUL-terminated string
- [[cstr]]: define one, with its length
- [[parse_udec]]
- [[Strings - Length vs NUL-terminated]]
