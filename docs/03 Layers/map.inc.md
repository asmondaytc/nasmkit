---
tags: [layer]
---
# map.inc

Hash maps from string keys to 64-bit values: counting words, looking up names, settings, symbol tables.

```nasm
%include "map.inc"
```

Includes [[syscalls.inc]]; memory comes from [[heap.inc]] (linked automatically, no libc needed).

## The Map struct

A map is a 32-byte header you place anywhere (`resb Map_size`). `[M + Map.count]` is the number of keys. The other fields (`.slots`, `.cap`, `.used`) belong to the implementation.

## Macros

Keys can be NUL-terminated strings (left column) or pointer + length (right column), which is what [[next_token]], [[str_trim]] and [[read_line]] give.

| NUL-terminated key | pointer + length key | What it does |
|---|---|---|
| [[map_set]] `M, KEY, VALUE` | [[map_setn]] `M, PTR, LEN, VALUE` | store, adding or replacing |
| [[map_get]] `M, KEY` | [[map_getn]] `M, PTR, LEN` | rax = value, rdx = 1 if found |
| [[map_slot]] `M, KEY` | [[map_slotn]] `M, PTR, LEN` | rax = address of the value (added with 0 if new) |
| [[map_del]] `M, KEY` | [[map_deln]] `M, PTR, LEN` | remove; rax = 1 if it was there |

and [[map_init]], [[map_next]] (walk all entries), [[map_free]].

## How it works

- **Hashing:** FNV-1a (64-bit) over the key's bytes.
- **Table:** open addressing in one array of 32-byte slots (`key`, `length`, `hash`, `value`); the slot count is a power of two (16 at first). A key's search starts at `hash & (cap - 1)` and moves to the next slot until it finds the key or an empty slot (linear probing). Comparing the stored hash and length first means the bytes are compared only for real candidates.
- **Deleting** leaves a marker (a *tombstone*) in the slot, so keys that were placed after it are still found; new keys can reuse marked slots.
- **Growing:** when keys plus markers would fill more than 3/4 of the table, it is rebuilt and every key is placed again; markers disappear. It doubles only if the live keys need the room (more than half full); a table full of markers is rebuilt at the same size. The check happens only when a **new** key is added: setting, reading or getting the slot of an existing key never moves anything.
- **Keys are copied** (with a NUL appended) into heap blocks the map owns: the caller's buffer can be reused right away, and keys returned by [[map_next]] print with `%s`. Values are plain qwords and are never freed by the map.

## Rules

- A value address from [[map_slot]] stays valid until a **new** key is added to that map (which may grow the table and move every entry). Setting or reading existing keys, and deleting, never move entries.
- [[map_next]] walks in **arbitrary order**; sort the entries yourself if order matters (see [[Recipe - Count Words with a Map]]).
- Do not add **new** keys during a walk (`map_set`/`map_slot` with a key that is not there); changing the value of an existing key, reading and deleting are fine.
- Running out of memory stops the program with a message (exit status 1).
- **Not thread-safe.** A map has no lock of its own: two threads ([[thread.inc]]) that use the same map at the same time, even one writing while the other only reads, can corrupt it or read a moved entry. Either guard every call on a shared map with one [[mutex_lock]] / [[mutex_unlock]] pair, or (faster, no waiting) give each thread a map of its own and merge them at the end, after [[parallel_for]] or [[thread_join]]: walk each thread's map with [[map_next]] and add its entries to the main one with [[map_slot]] (`add [rax], rdx` for counts). Several threads may only *read* one map at the same time if nobody changes it meanwhile. The heap underneath ([[mem_alloc]]) is safe from several threads.

## A complete program

The environment variables (`envp`, after `argv` on the stack at [[Program Entry - _start vs main|_start]]) as a map from name to value, with keys given as pointer + length so nothing is copied by hand:

```nasm
; map_env.asm - the environment as a map: NAME -> pointer to the value
%include "map.inc"
%include "str.inc"
%include "fmt.inc"

section .bss
env:    resb Map_size

section .text
global _start
_start:
    map_init env
    mov rax, [rsp]                  ; argc
    lea rbx, [rsp + 16 + rax*8]     ; envp: after argv and its NULL
.each:
    mov r12, [rbx]                  ; "NAME=value"
    test r12, r12
    jz .ask
    str_chr r12, '='
    test rax, rax
    jz .next
    lea rcx, [rax + 1]              ; the value
    sub rax, r12                    ; length of NAME
    map_setn env, r12, rax, rcx
.next:
    add rbx, 8
    jmp .each
.ask:
    print "%d variables\n", qword [env + Map.count]
    map_get env, "HOME"
    print "HOME  = %s\n", rax
    map_get env, "SHELL"
    print "SHELL = %s\n", rax
    map_get env, "NOPE"
    print "NOPE  found: %d\n", rdx
    map_free env
    sys_exit 0
```
```text
$ ./build/map_env
3 variables
HOME  = /home/you
SHELL = /bin/bash
NOPE  found: 0
```

(Run here with `env -i HOME=/home/you SHELL=/bin/bash LANG=C ./build/map_env`.)

## See also
- [[Recipe - Count Words with a Map]]
- [[vec.inc]], [[heap.inc]], [[str.inc]]
