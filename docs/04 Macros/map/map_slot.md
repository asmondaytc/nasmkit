---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_slot

Get the **address** of a key's value, adding the key with value 0 if it is new. The building block for counting and accumulating.

## Syntax
```nasm
map_slot M, KEY
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `KEY` | a NUL-terminated string: a label, a register holding its address, or a `"literal"` | label, register, `qword [mem]`, string literal |

## Result
- `rax` = address of the value (a qword). `rdx` = 1 if the key was just added (its value is 0), 0 if it was already there.
- Running out of memory stops the program with `nasmkit: out of memory (vec)` (the collections share one message), exit status 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_slot.asm - tally votes: get the value's address, add to it
%include "map.inc"
%include "fmt.inc"

section .rodata
votes:  dq v_yes, v_no, v_yes, v_maybe, v_yes, v_no
NVOTES  equ ($ - votes) / 8
v_yes:  db "yes", 0
v_no:   db "no", 0
v_maybe: db "maybe", 0

section .bss
tally:  resb Map_size

section .text
global _start
_start:
    map_init tally
    xor ebx, ebx
.vote:
    map_slot tally, qword [votes + rbx*8]
    inc qword [rax]                 ; a new key starts at 0
    inc rbx
    cmp rbx, NVOTES
    jb .vote
    map_get tally, "yes"
    mov rbx, rax
    map_get tally, "no"
    mov r12, rax
    map_get tally, "maybe"
    print "yes %d, no %d, maybe %d\n", rbx, r12, rax
    map_free tally
    sys_exit 0
```
```text
$ ./build/map_slot
yes 3, no 2, maybe 1
```

## Notes
- Counting is one instruction on the result: `inc qword [rax]`; summing: `add [rax], rcx`.
- The address stays valid until a **new** key is added to this map ([[map_set]], [[map_slot]] or their `n` forms with a key that was not there): only then can the table grow and move every entry. Setting or reading existing keys never moves anything.
- With tokens (pointer + length) use [[map_slotn]]: it is what word counting usually needs.

## Under the hood
[[nk_map_slot]] → [[nk_map_slotn]].

## See also
- [[map_slotn]], [[map_get]], [[Recipe - Count Words with a Map]], [[map.inc]]
