---
tags: [concept, data]
---
# Sections and Data

A program is made of **sections**: code in one, constant data in another, variables in a third. This note covers the sections a nasmkit program uses, the directives that define data (`db`, `dq`, `resb`, `equ`, `struc`...), how labels and `$` work, `default rel`, and the section-switching trick that [[cstr]] and [[print_lit]] use.

## The four sections

| Section | Holds | At run time | Example |
|---|---|---|---|
| `.text` | machine code | read + execute | your instructions |
| `.rodata` | constant data | read only: writing to it crashes | messages, tables, `cstr` strings |
| `.data` | variables with an initial value | read + write | `counter: dq 0` |
| `.bss` | variables without one | read + write, zero-filled | buffers: `buf: resb 4096` |

`.bss` takes no space in the executable file: the kernel provides zeroed memory when the program starts. A 1 MB buffer in `.bss` adds nothing to the file; in `.data` it would add 1 MB of zeros.

Switch sections with `section NAME`. You can switch back and forth as often as you like; NASM appends to each section.

Writing to `.rodata` is a segmentation fault:

```nasm
%include "io.inc"
section .rodata
msg: db "Hi", 10
section .text
global _start
_start:
    mov byte [msg], "h"         ; crash: .rodata is read-only
    sys_exit 0
```

```text
Segmentation fault         ./build/ro
```

## Data directives

| Directive | Size of each item | Example |
|---|---|---|
| `db` | 1 byte | `db 1, 2, 0xff`, `db "text", 10, 0` |
| `dw` | 2 bytes | `dw 1000` |
| `dd` | 4 bytes | `dd 100000`, `dd 1.5` (a `float`) |
| `dq` | 8 bytes | `dq -1`, `dq label` (an address), `dq 3.14` (a `double`) |
| `resb N`, `resw N`, `resd N`, `resq N` | reserve N items, uninitialised (use in `.bss`) | `resb 4096` |
| `times N ...` | repeat a directive or instruction | `times 4 dq 7`, `times 64 db 0` |
| `align N` | pad to a multiple of N bytes | `align 8` before a `dq` table |
| `incbin "file"` | include a file's bytes | `incbin "font.bin"` |

Little-endian: `dd 0x11223344` is stored as the bytes `44 33 22 11`.

## Labels, $, equ and %define

- `name:` gives the current address a name. Used in an instruction, `name` is the **address**; `[name]` is the **contents**.
- `$` is the address of the current line, so `$ - name` is the number of bytes since `name`. The standard length idiom:
  ```nasm
  greeting:   db "Hi", 10
  greet_len   equ $ - greeting    ; 3
  ```
- `name equ EXPR` defines a constant **once**, computed by the assembler. It takes no memory. It cannot be redefined.
- `%define NAME TEXT` is a text substitution by the preprocessor, before assembly. `%define BUFSZ 4096` and `BUFSZ equ 4096` are interchangeable for plain numbers; `%define` is needed for things that are not numbers (`%define PI 3.14159` for [[ccallf]]), and can be redefined.
- Local labels start with a dot: `.loop`. NASM attaches them to the last ordinary label, so `.loop` after `_start:` is really `_start.loop`, and each function can have its own `.loop`.

## The example program

```nasm
; data.asm - sections, data directives and a struc
%include "io.inc"

struc Point
    .x:     resq 1              ; offset 0
    .y:     resq 1              ; offset 8
    .tag:   resb 1              ; offset 16
endstruc                        ; Point_size = 17

section .data                   ; initialised, writable
counter:    dq 0
origin:
    istruc Point
        at Point.x,   dq 3
        at Point.y,   dq 4
        at Point.tag, db 'A'
    iend

section .rodata                 ; initialised, read-only
bytes:      db 1, 2, 3, 0xff
words:      dw 1000, 2000
dwords:     dd 100000
qwords:     dq 1, -1
greeting:   db "Hi", 10
greet_len   equ $ - greeting    ; 3: computed by the assembler
table:      times 4 dq 7        ; four qwords, each 7

section .bss                    ; zero-filled, takes no file space
buffer:     resb 4096
points:     resb Point_size * 10

section .text
global _start
_start:
    inc qword [counter]
    print_lit "counter = "
    print_udec qword [counter]
    print_nl

    print_lit "Point_size = "
    print_udec Point_size
    print_lit ", origin = ("
    print_udec qword [origin + Point.x]
    print_lit ", "
    print_udec qword [origin + Point.y]
    print_lit ")", 10

    movzx ebx, byte [bytes + 3]
    print_lit "bytes[3] = "
    print_udec rbx
    movzx ebx, word [words + 2]
    print_lit ", words[1] = "
    print_udec rbx
    print_lit ", qwords[1] = "
    print_sdec qword [qwords + 8]
    print_nl

    sys_write STDOUT, greeting, greet_len

    lea rbx, [points]           ; points[2].y = 99
    mov qword [rbx + 2*Point_size + Point.y], 99
    print_udec qword [rbx + 2*Point_size + Point.y]
    print_nl
    sys_exit 0
```

```text
counter = 1
Point_size = 17, origin = (3, 4)
bytes[3] = 255, words[1] = 2000, qwords[1] = -1
Hi
99
```

`size build/data` shows that `.bss` (`buffer` and `points`, 4266 bytes, rounded up to 4268) is not in the file's data:

```text
   text	   data	    bss	    dec	    hex	filename
   3652	     36	   4268	   7956	   1f14	build/data
```

## Sizes in instructions

The size of a memory access comes from the other operand, or from a size keyword:

```nasm
    mov rax, [counter]          ; 8 bytes: rax is 64-bit
    mov eax, [dwords]           ; 4 bytes
    movzx eax, byte [bytes]     ; 1 byte, zero-extended
    inc qword [counter]         ; no register: say the size
    mov qword [rbx + 8], 99
```

Without a size keyword NASM 3.01 **guesses** (often `byte`) and does not report an error: `mov [counter], 5` writes one byte. ([[Building with nkbuild#The size check|nkbuild]] warns about such lines.) Always write `byte`, `word`, `dword` or `qword` when no register operand fixes the size. See [[Troubleshooting#Unsized memory operands (operation size not specified)]]. The size keywords are reserved words, so `word:` or `byte:` cannot be labels ([[Troubleshooting#word, byte and other reserved words as labels]]).

## struc and istruc

`struc` defines field **offsets**, not memory:

```nasm
struc Point
    .x:     resq 1              ; Point.x = 0
    .y:     resq 1              ; Point.y = 8
    .tag:   resb 1              ; Point.tag = 16
endstruc                        ; Point_size = 17
```

Use the offsets with a base address: `[rbx + Point.y]`, `[origin + Point.x]`, `[rbx + 2*Point_size + Point.y]` for element 2 of an array. `istruc ... at ... iend` lays out an initialised instance in `.data` or `.rodata`.

`struc` does not pad for you. To match a C struct, insert padding fields where C would (C aligns each field to its own size) and use the C struct's total size. nasmkit's layers define C structures this way: `struc Stat` (the kernel's `struct stat`) in [[syscalls.inc]], `NkReader` in [[file.inc]], the event offsets in [[gtk.inc]] and [[sdl2.inc]]. A struc's `NAME_size` also works as the size of a [[local]] (`local st:Stat_size`), and [[nklint]] checks that each access through a field reads or writes as many bytes as the field has.

## default rel

[[syscalls.inc]] (and so every nasmkit include) sets `default rel`. Then `[label]` is encoded **RIP-relative**: as an offset from the current instruction. It is shorter than an absolute address and is what NASM 3 wants you to choose explicitly. Without it, NASM 3.01 warns on every such access:

```text
/home/you/asm/nr.asm:3: warning: implicit DEFAULT ABS is deprecated [-w+implicit-abs-deprecated]
```

A RIP-relative operand cannot have an index register, so `[table + rbx*8]` is encoded with an absolute 32-bit address instead, automatically. That works because nasmkit programs are linked non-PIE ([[How Macro Arguments Are Passed#Labels and non-PIE linking]]):

```nasm
; idx.asm - indexing a table by label + register
%include "io.inc"
section .rodata
table:  dq 10, 20, 30
section .text
global _start
_start:
    mov ebx, 2
    mov rax, [table + rbx*8]    ; absolute 32-bit address + index
    print_udec rax
    print_nl
    sys_exit 0
```

```text
30
```

## Defining data from inside code: [section] and __SECT__

[[cstr]] and [[print_lit]] define data in `.rodata` while you are writing code in `.text`. They use NASM's two forms of the section directive:

```nasm
%macro cstr 2+.nolist
  [section .rodata]             ; switch to .rodata, without changing __SECT__
  %%s: db %2                    ; the bytes, under a macro-local label
  %1 equ %%s                    ; NAME = their address
  %1_len equ $ - %%s            ; NAME_len = their length
  db 0                          ; the terminator
  __SECT__                      ; switch back to the section the user was in
%endmacro
```

`section .rodata` (the user form) also updates `__SECT__`, a macro that holds the "current user section". `[section .rodata]` (the primitive form) switches without updating it. So inside the macro, `__SECT__` still says `.text` (or wherever you were), and writing `__SECT__` on its own line switches back. Use the same pattern in your own macros that need data: see [[Recipe - Add a New Macro]].

`print_lit` uses the same trick with a macro-local label (`%%s`), so its data has no name you can see and every `print_lit` gets its own copy.

### cstr in the middle of code and local labels

A local label (`.loop`) belongs to the last **ordinary** label before it. `cstr` defines its name with `equ`, not as a label, so it does not start a new local-label scope: a `cstr` may sit between a local label and the jumps to it. The data is laid down once, at assembly time, so a `cstr` inside a loop does not run or repeat anything:

```nasm
_start:
    mov rbx, 3
.again:
    cstr msg, "tick"            ; data in .rodata; .again still belongs to _start
    print_cstr msg
    print_nl
    dec rbx
    jnz .again
    sys_exit 0
```

```text
tick
tick
tick
```

An ordinary label *does* start a new scope, including a data label written with a section switch in the middle of code:

```nasm
_start:
    jmp .done
section .rodata
msg: db "x"                     ; ordinary label: .done below becomes msg.done
section .text
.done:
    sys_exit 0
```

```text
/home/you/asm/local3.asm:5: error: symbol `_start.done' not defined
/home/you/asm/local3.asm:9: error: label `msg.done' changed during code generation (offset 0x2 -> 0x0) [-w+error=label-redef-late]
```

Use [[cstr]] for inline strings, or put data definitions before the function's label. See [[Troubleshooting#label changed during code generation]].

## See also
- [[Strings - Length vs NUL-terminated]]
- [[cstr]], [[print_lit]]
- [[Program Entry - _start vs main]]
- [[Debugging with edb and gdb#Inspecting memory]]
- [[Debug Info and .nolist Macros]]
