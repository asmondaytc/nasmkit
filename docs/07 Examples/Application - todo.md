---
tags: [example, application]
---
# Application - todo

A complete full-screen to-do list for the terminal, in about 530 lines of assembly over three source files. It shows what a real nasmkit program looks like: a project with a shared header, a data model in a [[vec.inc|vec]] of structs, files read and written safely, and a keyboard-driven screen.

```text
 nasmkit todo  todo.txt  (3 items, 1 done)
----------------------------------------------------------------------
 [ ] buy milk
 [x] write the docs
 [ ] fix the bike



----------------------------------------------------------------------
 up/down move  space done  a add  d delete  K/J move item  q quit
```
(The selected line, `write the docs` here, is shown in reverse video.)

## Using it
```text
todo [FILE]            full-screen list (default FILE: ~/.todo.txt)
todo -l [FILE]         print the list
todo -a TEXT [FILE]    add an item
```
| Key | Action |
|---|---|
| Up / Down, `k` / `j` | move the selection |
| Home / End, PgUp / PgDn | jump |
| Space or Enter | mark done / not done |
| `a` | add an item (typed on the bottom line; Esc cancels) |
| `d` or Delete | delete the selected item |
| `K` / `J` | move the selected item up / down |
| `q` or Esc | quit |

Every change is saved immediately. The file is plain text, one item per line, so it can be edited by hand too:
```text
[ ] buy milk
[x] write the docs
[ ] fix the bike
```

## Building and running
```sh
nkbuild apps/todo              # -> apps/todo/build/todo
apps/todo/build/todo -a "buy milk" todo.txt
apps/todo/build/todo -l todo.txt
apps/todo/build/todo todo.txt   # full screen
```
In Lite XL, F7 on any of its files builds the project and F5 runs it in a terminal (see [[Multi-file Projects]]).

## How it is organised
```text
apps/todo/
  nkproject            name = todo, sources = src/*.asm, include = include
  include/todo.inc     the Item struct and every shared function (extern)
  src/main.asm         _start, command line, choosing the file
  src/list.asm         the data: load, save, add, delete, toggle, swap
  src/ui.asm           the screen and the keys
```
Each file includes `todo.inc`, which declares every shared symbol with `extern`, including in the file that defines it: NASM then makes the definition global by itself (the convention explained in [[Multi-file Projects]]).
```nasm
; todo.inc - shared definitions for the todo app
;
; The interface of each source file: functions are declared extern here and
; this header is included by every file, including the one that defines them
; (NASM then makes the definitions global by itself).

%ifndef TODO_INC
%define TODO_INC

%include "vec.inc"

; one to-do item (stored in a vec)
struc Item
  .text: resq 1                 ; NUL-terminated text (heap block)
  .done: resq 1                 ; 0 or 1
endstruc

; ---- list.asm: the data -----------------------------------------------------
extern items                    ; Vec of Item
extern list_load                ; list_load(path) -> rax = 0 or -errno
extern list_save                ; list_save(path) -> rax = 0 or -errno
extern list_add                 ; list_add(text, len)
extern list_delete              ; list_delete(index)
extern list_toggle              ; list_toggle(index)
extern list_swap                ; list_swap(index_a, index_b)
extern list_count_done          ; -> rax = number of done items

; ---- ui.asm: the screen -----------------------------------------------------
extern ui_run                   ; ui_run(path) - interactive loop until 'q'

%endif
```

## The data: list.asm
Items live in a [[vec_init|vec]] of 16-byte `Item` structs; each item's text is its own heap block from [[mem_alloc]]. Adding one copies the text and appends a zeroed struct with [[vec_add]]:
```nasm
proc list_add, text, len
    uses rbx
    mov rax, [len]
    inc rax
    mem_alloc rax
    .if rax == 0
        fail "todo: out of memory"
    .endif
    mov rbx, rax
    mem_copy rbx, qword [text], qword [len]
    mov rax, [len]
    mov byte [rbx + rax], 0
    vec_add items                   ; rax = new zeroed Item
    mov [rax + Item.text], rbx
endproc
```

Loading reads the whole file with [[read_file]] and walks it with [[next_line]]. A missing file is not an error (an empty list); any other error is returned as `-errno` to the caller, which reports it with [[or_die]]. Note the [[if|.if]] with four conditions joined by `&&`, and `.while 1` with `.break`/`.continue`:
```nasm
proc list_load, path
    uses rbx, r12, r13
    local data, cursor
    vec_init items, Item_size
    read_file qword [path]
    .if rax == -ENOENT
        return 0                    ; no file yet: empty list
    .endif
    jerr .ret                       ; any other error: report it
    mov [data], rax
    mov [cursor], rax
    .while 1
        lea rax, [cursor]
        next_line rax
        .break rax == 0
        mov rbx, rax                ; line start
        mov r12, rdx                ; line length
        .continue r12 == 0          ; skip empty lines
        xor r13d, r13d              ; done?
        .if r12 u>= 4 && byte [rbx] == '[' && byte [rbx + 2] == ']' && byte [rbx + 3] == ' '
            .if byte [rbx + 1] == 'x'
                mov r13d, 1
            .endif
            add rbx, 4              ; the text starts after "[x] "
            sub r12, 4
        .endif
        invoke list_add, rbx, r12
        mov [rax + Item.done], r13
    .endw
    free_file qword [data]
    xor eax, eax
.ret:
endproc
```

Saving writes a temporary file and then renames it over the real one, so a crash or a full disk can never leave a half-written list behind. [[fprint]] formats each line straight into the file:
```nasm
proc list_save, path
    uses rbx, r12, r13
    local fd, tmp:4096
    lea rax, [tmp]
    sprint rax, 4096, "%s.tmp", qword [path]
    lea rax, [tmp]
    sys_open rax, O_WRONLY | O_CREAT | O_TRUNC, 0644o
    jerr .ret
    mov [fd], rax
    xor ebx, ebx
    .while rbx u< [items + Vec.len]
        vec_at items, rbx
        mov r12, rax
        mov r13d, ' '
        .if qword [r12 + Item.done] != 0
            mov r13d, 'x'
        .endif
        fprint qword [fd], "[%c] %s\n", r13, qword [r12 + Item.text]
        inc rbx
    .endw
    sys_close qword [fd]
    lea rax, [tmp]
    sys_rename rax, qword [path]
.ret:
endproc
```

## The screen: ui.asm
The main loop is the whole program in miniature: draw, read one key with [[read_keycode]], act, repeat. Arrow keys arrive as `TK_*` codes, so the key handling reads like a table:
```nasm
proc ui_run, file
    uses rbx
    mov rax, [file]
    mov [path], rax
    mov qword [sel], 0
    mov qword [top], 0
    mov byte [msg], 0
    term_raw
    jerr .not_a_terminal
    term_alt_screen
    term_hide_cursor
    term_clear
    .while 1
        invoke draw
        read_keycode
        mov rbx, rax
        mov rcx, [items + Vec.len]
        .if rbx == 'q' || rbx == TK_ESC || rbx == -1
            .break
        .elseif rbx == TK_UP || rbx == 'k'
            .if qword [sel] u> 0
                dec qword [sel]
            .endif
        .elseif rbx == TK_DOWN || rbx == 'j'
            mov rax, [sel]
            inc rax
            .if rax u< rcx
                mov [sel], rax
            .endif
        .elseif rbx == TK_HOME
            mov qword [sel], 0
        .elseif rbx == TK_END
            .if rcx u> 0
                dec rcx
                mov [sel], rcx
            .endif
        .elseif rbx == TK_PGUP
            mov rax, [sel]
            sub rax, 10
            .if rax < 0
                xor eax, eax
            .endif
            mov [sel], rax
        .elseif rbx == TK_PGDN
            mov rax, [sel]
            add rax, 10
            .if rax u>= rcx
                mov rax, rcx
                dec rax
            .endif
            .if rax < 0
                xor eax, eax
            .endif
            mov [sel], rax
        .elseif rbx == ' ' || rbx == 10 || rbx == 13
            invoke list_toggle, qword [sel]
            invoke save
        .elseif rbx == 'a'
            invoke prompt_add
        .elseif rbx == 'd' || rbx == TK_DELETE
            .if rcx u> 0
                invoke list_delete, qword [sel]
                mov rax, [sel]
                .if rax u>= [items + Vec.len] && rax u> 0
                    dec qword [sel]
                .endif
                invoke save
            .endif
        .elseif rbx == 'K'
            mov rax, [sel]
            .if rax u> 0
                lea rdx, [rax - 1]
                invoke list_swap, rax, rdx
                dec qword [sel]
                invoke save
            .endif
        .elseif rbx == 'J'
            mov rax, [sel]
            lea rdx, [rax + 1]
            .if rdx u< rcx
                invoke list_swap, rax, rdx
                inc qword [sel]
                invoke save
            .endif
        .endif
    .endw
    term_cleanup                    ; mode, colours, cursor, main screen
    return 0
.not_a_terminal:
    eprint "todo: stdin is not a terminal (use -l to list, -a to add)\n"
    return 1
endproc
```

`draw` asks for the terminal size every time ([[term_size]]), so resizing the window works at the next key press; it keeps the selection on screen by moving `top`, and cuts long items to the screen width by formatting each line with [[sprint]] first. Adding an item reads text on the bottom line with [[term_read_line]]:
```nasm
proc prompt_add
    uses rbx
    term_goto qword [rows], 1
    term_clear_line
    term_show_cursor
    print " New item: "
    term_read_line inputbuf, 512
    mov rbx, rax
    term_hide_cursor
    .if rbx > 0                     ; -1 = cancelled, 0 = empty
        invoke list_add, inputbuf, rbx
        mov rax, [items + Vec.len]
        dec rax
        mov [sel], rax              ; select the new item
        invoke save
    .endif
endproc
```

The terminal is put back by one [[term_cleanup]] at the end; if the program is killed or an error stops it, the clean-up that [[term_raw]] arranged does the same (see [[term_raw]]).

## Starting: main.asm
`_start` records the arguments ([[args_init]]), installs [[crash_report]] (which also gives the terminal back before reporting a crash in full-screen mode) and hands over to a `proc`. The default file is built from `$HOME` with [[env_get]] and [[sprint]]:
```nasm
proc default_path
    env_get "HOME"
    .if rax == 0
        sprint pathbuf, 4096, ".todo.txt"
    .else
        sprint pathbuf, 4096, "%s/.todo.txt", rax
    .endif
    .if rax u>= 4096
        fail "todo: HOME is too long"
    .endif
    lea rax, [pathbuf]
endproc
```
The command-line modes compare the first argument with string literals ([[str_eq]] `rbx, "-l"`), which is also what makes the program easy to test.

## How it is tested
`make test` builds it and runs two checks (see [[Running the Tests]]):
- `todo -a` three times, then `todo -l`, compared with the expected list;
- a full-screen session in a pseudo-terminal (`script`), with keys sent by the test: Down, Space, `a` + `call mom` + Enter, `KK`, Home, `d`, `q`. The file must then contain exactly `[ ] call mom`, `[x] write the docs`, `[ ] fix the bike`.

## Things worth noticing
- **Registers across calls.** Every value that must survive a macro call is in `rbx`, `r12`–`r15` or a [[local]]; nothing important is kept in `rax`, `rcx` or `rdx` across a [[print]] (see [[Clobbered Registers]]).
- **Errors.** File errors travel back as `-errno` and are turned into messages in one place ([[or_die]] in `main.asm`, the status line in `ui.asm`).
- **No libc.** It links with `ld`; the binary is about 60 KB, most of it debug information (`strip` brings it under 30 KB).

## Ideas for extending it
- An "edit" key that puts the selected text into [[term_read_line]]'s buffer first (it would need to show existing text and handle the cursor).
- Due dates: store a [[time_now]] stamp per item and show it with [[time_format]].
- Search with [[str_find]], highlighting matches with [[term_reverse]].
- Several lists: one file per list, chosen with a key.

## See also
- [[Multi-file Projects]], [[proc.inc]], [[term_ansi.inc]], [[vec.inc]], [[file.inc]]
- [[Recipe - Interactive Terminal Program]]
- [[Application - notes]]: the GTK counterpart
