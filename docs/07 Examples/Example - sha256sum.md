---
tags: [example, layer/hash]
source: examples/sha256sum.asm
---
# Example - sha256sum

A clone of coreutils `sha256sum` (without `-c`): one line `DIGEST  NAME` per file, standard input for no arguments or `-`, errors reported on stderr while the other files are still done, exit status 1 if anything failed. The output is byte for byte the same as the real one; `tests/checks/hash.sh` compares them, also for names with a backslash or a newline (written escaped, with a `\` at the start of the line, as coreutils does). No libc.

**Shows:** [[sha256_file]], [[sha256_fd]] for standard input, [[hex_encode]], [[eprint_errno]] after a failed call, a [[proc]] with [[uses]] and early [[return]], and the SHA-NI / plain choice of [[sha256_impl]] through `NK_NO_SHANI`.

## Build and run

```sh
tools/nkbuild examples/sha256sum.asm
examples/build/sha256sum FILE...
printf 'hello\n' | examples/build/sha256sum
```

```text
$ examples/build/sha256sum hello.txt empty 'back\slash' missing dir; echo "exit=$?"
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  hello.txt
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  empty
\2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881  back\\slash
sha256sum: missing: No such file or directory
sha256sum: dir: Is a directory
exit=1
$ sha256sum hello.txt empty 'back\slash' missing dir; echo "exit=$?"
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  hello.txt
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  empty
\2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881  back\\slash
sha256sum: missing: No such file or directory
sha256sum: dir: Is a directory
exit=1
$ printf 'hello\n' | examples/build/sha256sum
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  -
$ printf 'hello\n' | NK_NO_SHANI=1 examples/build/sha256sum - empty
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  -
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  empty
```

On this machine it hashes a cached 1 GiB file in about 0.5 s with SHA-NI, as fast as coreutils; with `NK_NO_SHANI=1` it takes about 3.3 s.

## The source

```nasm
; sha256sum.asm - print SHA-256 checksums, like coreutils sha256sum
;   sha256sum [FILE]...     no FILE, or '-': standard input
; Output: 64 hex digits, two spaces, the name ("HASH  FILE"). A name with
; a backslash or newline is written escaped (\\ and \n) and the line then
; starts with '\', as coreutils does. A file that cannot be read is
; reported on stderr ("sha256sum: NAME: No such file or directory"); the
; others are still done and the exit status is 1.
; Shows: hash.inc - sha256_file, sha256_fd (stdin), hex_encode; and the
; SHA-NI instructions when the CPU has them (NK_NO_SHANI=1: plain code).

%include "hash.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .bss
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1
status: resq 1                          ; exit status: 1 if any file failed

section .text
global _start
_start:
    args_init
    cmp qword [nk_argc], 1
    ja .files
    mov rdi, stdin_name                 ; no arguments: standard input
    call sum_one
    quit qword [status]
.files:
    mov r12d, 1                         ; argv index
.next:
    cmp r12, [nk_argc]
    jae .done
    arg r12
    mov rdi, rax
    call sum_one
    inc r12
    jmp .next
.done:
    quit qword [status]

section .rodata
stdin_name: db "-", 0
section .text

; sum_one(name) - print the line for one file ("-" = stdin)
proc sum_one, name
    uses rbx
    mov rbx, [name]
    str_eq rbx, "-"
    .if rax
        sha256_fd STDIN, digest
    .else
        sha256_file rbx, digest
    .endif
    .if rax != 0                        ; -errno: report it, go on
        push rax
        push rax
        eprint "sha256sum: %s: ", rbx
        pop rax
        pop rax
        eprint_errno
        eprint "\n"
        mov qword [status], 1
        return
    .endif
    hex_encode hex, digest, SHA256_LEN
    call needs_escape
    .if rax
        print "\\%s  ", hex
        call print_escaped
    .else
        print "%s  %s", hex, rbx
    .endif
    print "\n"
endproc

; needs_escape - rax = 1 if the name in rbx has a backslash or a newline
needs_escape:
    mov rsi, rbx
    xor eax, eax
.loop:
    mov cl, [rsi]
    test cl, cl
    jz .ret
    inc rsi
    cmp cl, '\'
    je .yes
    cmp cl, 10
    jne .loop
.yes:
    mov eax, 1
.ret:
    ret

; print_escaped - print the name in rbx with \ as \\ and newline as \n
print_escaped:
    push r12
    push r12
    mov r12, rbx
.loop:
    movzx eax, byte [r12]
    test eax, eax
    jz .ret
    inc r12
    .if eax == '\'
        print "\\\\"
    .elseif eax == 10
        print "\\n"
    .else
        print "%c", rax
    .endif
    jmp .loop
.ret:
    pop r12
    pop r12
    ret
```

## How it works
- **Arguments:** [[args_init]] records `argc`/`argv`; with only the program name, `sum_one` gets `"-"`.
- **One file:** `sum_one` picks [[sha256_fd]] `STDIN` for `-` and [[sha256_file]] for anything else; both read 64 KiB at a time, so the size of the file does not matter.
- **Errors:** the routines return `-errno`; it is kept on the stack across [[eprint]] (which clobbers `rax`) and printed with [[eprint_errno]], so the message reads `sha256sum: NAME: No such file or directory`. The exit status is set to 1 and the loop goes on.
- **Escaping:** a name with `\` or a newline would make the line ambiguous; coreutils then prints `\` first and writes the name with `\\` and `\n`. `needs_escape` and `print_escaped` do the same.

## See also
- [[hash.inc]], [[sha256_file]], [[sha256_fd]], [[hex_encode]]
- [[Example - cat]] (the same argument loop with raw system calls)
