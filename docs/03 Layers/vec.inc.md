---
tags: [layer]
---
# vec.inc

Growable arrays ("vectors") of items of any fixed size: numbers, pointers or structs. You append items; the memory grows by itself.

```nasm
%include "vec.inc"
```

Includes [[syscalls.inc]]; memory comes from [[heap.inc]] (linked automatically, no libc needed).

## The Vec struct

A vector is a 32-byte header you place anywhere: `.bss`, a [[local]], or a heap block. The items live in a separate heap block it points to.

```nasm
section .bss
nums:   resb Vec_size
```

| Field | Meaning |
|---|---|
| `[V + Vec.data]` | address of item 0 (0 before the first add) |
| `[V + Vec.len]` | number of items |
| `[V + Vec.cap]` | items that fit before the next grow |
| `[V + Vec.esize]` | bytes per item |

Item `i` is at `data + i * esize`.

## Macros

| Macro | What it does |
|---|---|
| [[vec_init]] | empty vector of ESIZE-byte items |
| [[vec_push]] | append a value (≤ 8 bytes); rax = item address |
| [[vec_add]] | append a zeroed item; rax = its address (for structs) |
| [[vec_at]] | rax = address of item I, or 0 if out of range |
| [[vec_pop]] | remove the last item; rax = its address, 0 if empty |
| [[vec_remove]] | delete item I, keeping the order |
| [[vec_clear]] | len = 0, memory kept |
| [[vec_free]] | release the memory |
| [[vec_sort]] | sort the items with your own comparison (stable) |
| [[vec_sort_unstable]] | sort in place, no memory needed (equal items may swap) |

## Growth, and the rule that follows from it

The first add allocates room for 8 items; whenever the vector is full, the capacity doubles ([[mem_realloc]]), so appending N items costs O(N) in total. Doubling **can move the items**: after any [[vec_push]] or [[vec_add]], addresses you obtained earlier (from [[vec_at]], [[vec_add]], or `[V + Vec.data]`) may be stale. Re-read them after adding. Running out of memory stops the program with `nasmkit: out of memory (vec)` (exit status 1), so the macros never return 0 for that reason.

## A complete program

Keep the program's arguments in a vector of pointers, then print them in reverse by popping:

```nasm
; vec_args.asm - keep the arguments in a vector, print them reversed
%include "vec.inc"
%include "fmt.inc"

section .bss
args:   resb Vec_size

section .text
global _start
_start:
    mov r12, [rsp]                  ; argc
    lea r13, [rsp + 8]              ; argv
    vec_init args, 8                ; items: pointers to the strings
    mov rbx, 1
.collect:
    cmp rbx, r12
    jae .print
    vec_push args, qword [r13 + rbx*8]
    inc rbx
    jmp .collect
.print:
    vec_pop args
    test rax, rax
    jz .done
    print "%s ", qword [rax]
    jmp .print
.done:
    print "\n"
    vec_free args
    sys_exit 0
```
```text
$ ./build/vec_args one two three
three two one
```

## See also
- [[Recipe - Dynamic Arrays]]: a vector of structs, removing while walking
- [[map.inc]], [[heap.inc]], [[Structures and Alignment]]
