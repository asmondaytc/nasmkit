---
tags: [recipe]
---
# Recipe - Dynamic Arrays

**Goal:** keep a list of records whose number is only known at run time: append records, read them by index, remove some while walking, and release the memory. Here: players given on the command line as `NAME:SCORE`; the program prints them, works out the average, removes everyone below it and prints the rest.

Ingredients: a [[vec.inc|vector]] of structs ([[vec_init]] with the struct size, [[vec_add]] to append a zeroed record, [[vec_at]] to read one, [[vec_remove]] to delete), [[str_chr]] and [[parse_sdec]] to parse each argument, [[print]] with `%S` to print a name given as pointer + length.

## The program

```nasm
; scores.asm - a vector of structs: keep players at or above the average
;   usage: scores NAME:SCORE ...
%include "proc.inc"
%include "str.inc"
%include "fmt.inc"
%include "vec.inc"

struc Player                        ; 24 bytes per item
  .name:  resq 1                    ; pointer to the name (inside argv)
  .nlen:  resq 1                    ; its length
  .score: resq 1
endstruc

section .bss
players: resb Vec_size

section .text
global _start

; parse "name:score" into a new Player; rax = 1 if it worked
proc add_player, arg
    uses rbx, r12
    str_chr qword [arg], ':'
    .if rax == 0
        eprint "skipping %s: expected NAME:SCORE\n", qword [arg]
        return 0
    .endif
    mov rbx, rax                    ; the ':'
    lea rax, [rbx + 1]
    parse_sdec rax
    mov r12, rax                    ; the score
    vec_add players                 ; rax = new zeroed Player
    mov rcx, [arg]
    mov [rax + Player.name], rcx
    sub rbx, rcx
    mov [rax + Player.nlen], rbx
    mov [rax + Player.score], r12
    return 1
endproc

proc show, title
    uses rbx
    print "%s:\n", qword [title]
    xor ebx, ebx
    .while rbx u< [players + Vec.len]
        vec_at players, rbx
        print "  %-8S %4d\n", qword [rax + Player.name], qword [rax + Player.nlen], qword [rax + Player.score]
        inc rbx
    .endw
endproc

proc run, argc, argv
    uses rbx, r12
    vec_init players, Player_size
    mov rbx, 1
    .while rbx u< [argc]
        mov rax, [argv]
        invoke add_player, qword [rax + rbx*8]
        inc rbx
    .endw
    .if qword [players + Vec.len] == 0
        eprint "no players\n"
        return 1
    .endif
    invoke show, "all"
    ; average
    xor eax, eax
    xor ebx, ebx
    .while rbx u< [players + Vec.len]
        push rax
        vec_at players, rbx
        mov rcx, [rax + Player.score]
        pop rax
        add rax, rcx
        inc rbx
    .endw
    cqo
    idiv qword [players + Vec.len]
    mov r12, rax
    print "average %d\n", r12
    ; remove from the end backwards, so indexes still to visit stay valid
    mov rbx, [players + Vec.len]
    .while rbx u> 0
        dec rbx
        vec_at players, rbx
        .if qword [rax + Player.score] < r12
            vec_remove players, rbx
        .endif
    .endw
    invoke show, "at or above average"
    vec_free players
    return 0
endproc

_start:
    mov rdi, [rsp]
    lea rsi, [rsp + 8]
    invoke run, rdi, rsi
    quit rax
```
```text
$ ./build/scores ann:72 bob:55 cy:90 dee:61 bogus eve:80
skipping bogus: expected NAME:SCORE
all:
  ann        72
  bob        55
  cy         90
  dee        61
  eve        80
average 71
at or above average:
  ann        72
  cy         90
  eve        80
```

## How it works

1. **The record.** `struc Player` defines the fields; `Player_size` (24) is what [[vec_init]] gets as the item size. The name is not copied: `.name` points into the argument string itself (which stays valid for the whole run) and `.nlen` is its length up to the `:`.
2. **Appending.** [[vec_add]] makes room (the vector grows by doubling) and returns the address of a new, all-zero `Player`; the fields are stored through `rax` right away, before anything else is added, because adding can move the items.
3. **Reading.** [[vec_at]] gives the address of record `rbx` (or 0 when out of range); the `print` reads the fields straight from it. `%-8S` prints the name from pointer + length, left-aligned in 8 columns.
4. **The average** uses the same loop and `cqo` + [[IDIV]] (signed division).
5. **Removing while walking.** The loop runs **backwards**: [[vec_remove]] moves the records after the removed one down by one place. Going backwards, those are records already checked, so no record is skipped. (Walking forwards you would have to not advance the index after a removal.)
6. **Release** with [[vec_free]].

String literals passed to macros and [[invoke]] — `invoke show, "all"` — become pointers to the text, which is why `show` can print its title with `%s`.

## Variations

- **Sort the records:** [[vec_sort]] `players, by_score` with a comparison [[proc]] that gets the addresses of two records and returns a negative, zero or positive `rax` (for example `.score` of the second minus `.score` of the first: highest first), as in [[Recipe - Count Words with a Map]]. [[vec_sort_unstable]] sorts in place without memory if the order of equal scores does not matter.
- **Records that own their strings:** copy the name with [[mem_alloc]] + [[mem_copy]] into each record, and free those blocks before [[vec_free]].
- **A vector of pointers** (8-byte items) to records allocated one by one with [[mem_alloc]]: moving pointers is cheaper than moving big records when sorting or removing.
- **Stack:** [[vec_push]] and [[vec_pop]] on 8-byte items.

## See also
- [[vec.inc]], [[vec_sort]], [[heap.inc]], [[Structures and Alignment]]
- [[Recipe - Process Command-Line Arguments]]
