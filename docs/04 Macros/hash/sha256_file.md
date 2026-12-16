---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# sha256_file

The SHA-256 digest of a whole file: `rax` = 0 or `-errno`, 32 bytes at `OUT`. Reads 64 KiB at a time (any size of file).

## Syntax
```nasm
sha256_file PATH, OUT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of the path (NUL-terminated) | label, register, `qword [mem]`, `"literal"` |
| `OUT` | address of 32 bytes for the digest | label, register, `qword [mem]` |

## Result
- `rax` = 0 and the digest at `OUT`, or `rax` = `-errno` (`-ENOENT`, `-EACCES`, `-EISDIR` ...) and `OUT` unchanged.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sha256_file.asm - a small sha256sum: one line per file named on the command line
%include "hash.inc"
%include "fmt.inc"
%include "args.inc"

section .bss
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1

section .text
global _start
_start:
    args_init
    mov ebx, 1                          ; argv index
.next:
    arg rbx
    test rax, rax
    jz .done
    mov r12, rax                        ; the path
    sha256_file r12, digest
    .if rax < 0
        push rax
        push rax
        eprint "%s: ", r12
        pop rax
        pop rax
        eprint_errno
        eprint "\n"
    .else
        hex_encode hex, digest, SHA256_LEN
        print "%s  %s\n", hex, r12
    .endif
    inc rbx
    jmp .next
.done:
    sys_exit 0
```
```text
$ ./sha256_file hello.txt empty missing /tmp
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  hello.txt
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  empty
missing: No such file or directory
/tmp: Is a directory
$ sha256sum hello.txt empty missing /tmp
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  hello.txt
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  empty
sha256sum: missing: No such file or directory
sha256sum: /tmp: Is a directory
```

## Notes
- `hello.txt` holds `hello` and a newline, `empty` is empty.
- The digest is the one `sha256sum` prints; [[Example - sha256sum]] is a complete clone (stdin, `-`, escaped names) that the tests compare with the real one.
- Interrupted reads (`EINTR`) are retried.

## Under the hood
[[nk_sha256_file]] opens the file (`O_RDONLY | O_CLOEXEC`), calls [[nk_sha256_fd]] and closes it.

## See also
- [[sha256_fd]], [[sha256]], [[hex_encode]], [[xxh64_file]]
- [[Example - sha256sum]], [[hash.inc]]
