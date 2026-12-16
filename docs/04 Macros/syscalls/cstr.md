---
tags: [macro, layer/syscalls, data]
layer: "[[syscalls.inc]]"
---
# cstr

Define a NUL-terminated string constant in `.rodata`, together with a `NAME_len` constant holding its length. Can be written anywhere, even in the middle of code.

## Syntax
```nasm
cstr NAME, ITEM [, ITEM ...]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | label for the first byte of the string | a new label name |
| `ITEM`s | the contents: anything `db` accepts, separated by commas | `"text"`, `'text'`, `` `text with \n escapes` ``, byte values such as `10` (newline) or `9` (tab) |

## Result
Defines, in the `.rodata` section:
- `NAME`: the bytes of all `ITEM`s, followed by a 0 byte.
- `NAME_len`: an `equ` constant = the number of bytes **without** the terminating 0.

No code is generated and no registers change. The current section is restored afterwards.

## Registers
- **Clobbers:** none (it emits only data)
- **Preserves:** everything

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    cstr greeting, "Hello, ", "world"   ; several db items are fine
    cstr path, "/etc/hostname"

    print_cstr greeting         ; NUL-terminated: works with print_cstr
    print_nl
    print_lit "greeting_len = "
    print_udec greeting_len     ; 12: the NUL is not counted
    print_nl
    sys_write STDOUT, path, path_len
    print_nl
    sys_exit 0
```
```text
Hello, world
greeting_len = 12
/etc/hostname
```

## Notes
- **One string, two uses.** The trailing 0 makes it usable as a C string: [[print_cstr]], paths for [[sys_open]], arguments for [[sys_execve]] or [[ccall]]. `NAME_len` makes it usable with length-based calls such as [[sys_write]]. See [[Strings - Length vs NUL-terminated]].
- **`cstr` can go anywhere, even between a label and its local labels.** `NAME` is defined with `equ`, not as an ordinary label, so it does not start a new local-label scope: a `jmp .loop` back past a `cstr` still finds `_start.loop`. (Before this was fixed, an ordinary label here turned `.loop` into `msg.loop`.)
- **Each `NAME` can be defined only once.** Using `cstr` inside a `%rep` or a macro that is expanded twice gives ``label `a' inconsistently redefined``.
- **Multi-part data:** items are joined in order: `cstr line, "total: ", 9, "done", 10` gives `total: <tab>done<newline>` plus the 0. `NAME_len` counts every byte of every item.
- Only backquoted strings process escapes such as `\n` and `\t`; in `"..."` and `'...'` a backslash is an ordinary character.
- The string is read-only: writing to it crashes with a segmentation fault. For a modifiable buffer use `section .data` or `.bss`.

## Under the hood
```nasm
    ; cstr greeting, "Hello, ", "world"  expands to (nasm -E):
    [section .rodata]
    ..@2.s: db "Hello, ", "world"    ; macro-local label: no new local scope
    greeting equ ..@2.s
    greeting_len equ $ - ..@2.s
    db 0
    [section .text]          ; __SECT__: back to the section you were in
```
The `[section ...]` form switches sections without changing what `__SECT__` refers to, so the macro returns to your section, whichever it was. See [[Sections and Data]].

## See also
- [[print_lit]], [[eprint_lit]]: write a literal without naming it
- [[print_cstr]], [[strlen]]
- [[Strings - Length vs NUL-terminated]]
- [[Sections and Data]]
