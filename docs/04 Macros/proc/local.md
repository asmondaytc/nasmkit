---
tags: [macro, layer/proc]
layer: "[[proc.inc]]"
---
# local

Declare named variables on the stack, inside a [[proc]]: 8-byte values by default, or buffers of any size.

## Syntax
```nasm
local NAME [, NAME, ...]
local NAME:BYTES [, ...]
local count, line:256, total     ; any mix
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | an 8-byte variable | an identifier |
| `NAME:BYTES` | a buffer of `BYTES` bytes, rounded up to a multiple of 8 | identifier, colon, a constant expression (`64`, `BUFSZ`, `4*16`), also with a struc size (`Stat_size`, `Item_size * 4`) |

## Result
Each name means the address of its slot, `rbp - OFFSET`, from here to [[endproc]]: `mov qword [count], 0`, `lea rdi, [line]`. Offsets continue after the arguments: argument 1 is `[rbp-8]`, so with one argument the first local is `[rbp-16]`.

- Buffers of 16 bytes or more are placed on a **16-byte boundary**, ready for SSE (`movdqa`, `movaps`).
- The memory is **not initialised**: it holds whatever was on the stack.
- The space is reserved by the [[proc]] prologue (the frame size is fixed at [[endproc]]), so `local` emits no code and may appear anywhere in the proc.

## Registers
- **Clobbers:** nothing (no code is emitted)
- **Preserves:** everything

## Example
```nasm
; locals.asm - frame layout: where arguments, locals and buffers live
%include "proc.inc"
%include "io.inc"

section .data
total:  dq 1000                 ; a global with the same name as a local below

section .text
global _start

proc layout, arg
    uses rbx
    local total, buf:20, last
    lea rbx, [arg]
    sub rbx, rbp
    print_lit "arg   at rbp"
    print_sdec rbx
    print_nl
    lea rbx, [total]
    sub rbx, rbp
    print_lit "total at rbp"
    print_sdec rbx
    print_nl
    lea rbx, [buf]
    sub rbx, rbp
    print_lit "buf   at rbp"
    print_sdec rbx
    lea rbx, [buf]
    and rbx, 15
    print_lit " (address mod 16 = "
    print_udec rbx
    print_lit ")", 10
    lea rbx, [last]
    sub rbx, rbp
    print_lit "last  at rbp"
    print_sdec rbx
    print_nl
    mov qword [total], 5        ; the local, not the global
endproc

_start:
    invoke layout, 1
    print_lit "global total is still "
    print_udec qword [total]    ; after endproc, "total" is the label again
    print_nl
    sys_exit 0
```
```text
arg   at rbp-8
total at rbp-16
buf   at rbp-48 (address mod 16 = 0)
last  at rbp-56
global total is still 1000
```

`buf:20` takes 24 bytes (rounded to 8), aligned down to a 16-byte boundary: it occupies `rbp-48` up to `rbp-25`, and the 8 bytes above it are padding.

### Locals sized by a struc
A struct on the stack: `BYTES` can be a struc's size, or an expression with one, even for a struc defined further down in the file:
```nasm
; local_struc.asm - locals sized by strucs: a struct stat and an array
%include "fmt.inc"

section .text
global _start

; file_info(path) - size and inode of a file, from a struct stat on the stack
proc file_info, path
    local st:Stat_size, pairs:Pair_size * 4     ; Pair is defined below
    lea rax, [st]
    sys_stat qword [path], rax
    .if rax != 0
        return rax
    .endif
    print "%s: %d bytes, inode %d\n", qword [path], qword [st + Stat.st_size], qword [st + Stat.st_ino]
    lea rax, [pairs]
    sub rax, rbp
    lea rcx, [st]
    sub rcx, rbp
    print "st at rbp%d, pairs at rbp%d (%d bytes)\n", rcx, rax, Pair_size * 4
    return 0
endproc

_start:
    invoke file_info, path
    sys_exit 0

section .rodata
path:   db "/etc/hostname", 0

struc Pair                          ; after its use in file_info: fine
    .key:   resq 1
    .value: resq 1
endstruc
```
```text
$ ./build/local_struc
/etc/hostname: 11 bytes, inode 6817851
st at rbp-160, pairs at rbp-224 (64 bytes)
```
`st` takes 144 bytes after the argument (`rbp-8`): 152, aligned to 160. The 64 bytes of `pairs` follow at 224.

## Notes
- **Struc sizes are assembler symbols** (`Stat_size equ 144`), not preprocessor numbers. When `BYTES` names one, `local` leaves the arithmetic to NASM: that local and every later one of the proc get their offset as a symbol (`..@nkprocN_oK equ ...`), computed with the same rules (rounded to 8, 16-byte aligned from 16 bytes). The machine code is the same as with the number written out: all 241 source files of the kit assembled to the same bytes when this came in, and `make test` compares the layout of struc-sized locals (struc defined further down) with the same sizes written as numbers. Plain numbers and `%define`d constants (`PATH_MAX`, `STAT_SIZE`) are computed by the preprocessor as before.
- **Shadowing is safe.** Inside the proc, `total` means the local; after [[endproc]] the name is removed and `total` is the global label again, as the last line shows. The same names can be reused in every proc.
- **Give a size** when writing an immediate: `mov qword [count], 0`. A bare `mov [count], 0` writes one byte in NASM 3.01; [[Building with nkbuild#The size check|nkbuild]] warns about it.
- Locals live only while the proc runs. Never return the address of a local buffer.
- Large buffers make a large frame on the stack (8 MiB by default for the whole program on Linux). For big or long-lived memory use [[alloc_pages]] or `.bss`.
- A register name is refused: `local count, ecx` gives `fatal: local ecx is a register name: pick another name`.
- Outside a proc: `fatal: local outside a proc`.

## See also
- [[proc]], [[endproc]], [[uses]]
- [[Sections and Data]]: `.bss` for buffers that outlive a call
- [[proc.inc]]
