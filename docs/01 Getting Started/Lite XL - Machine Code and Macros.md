---
tags: [getting-started, editor]
aliases: [Machine Code Column, Expand Macro]
---
# Lite XL - Machine Code and Macros

nasmkit's macros ([[print]], [[proc]], [[.if]], [[invoke]] ...) keep programs short, but you should still be able to see what each line costs. Two commands of the Lite XL plugin show it, straight from NASM's own listing (`nasm -l`), so what you see is exactly what the assembler produced:

| Key | Command | What it does |
|---|---|---|
| Ctrl+Alt+L | `nasmkit:toggle-machine-code` | a column right of the code: each line's offset and bytes; a macro line's total size |
| Ctrl+Alt+E | `nasmkit:expand-macro` | a panel with every instruction the caret's line becomes, with offsets and bytes |

Both are also in the command palette (Ctrl+Shift+P, type `nasmkit`). On the command line, [[nklist]] prints the same facts.

## The machine-code column (Ctrl+Alt+L)

Press Ctrl+Alt+L in a `.asm` file. A dim column appears to the right of the code (at character column 48, or further right after a long line), so the code itself stays as it was. For `tests/nklist/small.asm`:

```text
proc add2, a, b                                 0000  proc: 16 bytes
    mov rax, [a]                                0010  48 8B 45 F8
    add rax, [b]                                0014  48 03 45 F0
    .if rax > 5                                 0018  .if: 6 bytes
        inc rax                                 001E  48 FF C0
    .endif
endproc                                         0021  endproc: 2 bytes

_start:
    invoke add2, 4, 3                           0023  invoke: 26 bytes
    mov rbx, rax                                003D  48 89 C3
    print "sum=%d\n", rbx                       0040  print: 31 bytes (+9 in .rodata)
    mov eax, 60                                 005F  B8 3C 00 00 00
    xor edi, edi                                0064  31 FF
    syscall                                     0066  0F 05
```

What the column shows:

- **The offset** of the line's first byte in its section, in hex. In `.text` just the number; in other sections the section's name too: `.data+0003`. These are offsets in the object file, before linking; add the section's address to get the address in the program (`readelf -S`; `tools/nkaddr` gives the address of a source line in the built program).
- **An instruction**: its bytes, up to 8 (then `…` and the total). Bytes the linker fills in (the address of a symbol in another section or file, such as `call nk_vfprint`) show as `??`.
- **A macro call**, [[proc]], `endproc`, [[.if]] or [[.while]]: the total size of everything it expanded to in this section, `print: 31 bytes`. Bytes it put in other sections are added: [[print]] keeps its format string in `.rodata`, so `(+9 in .rodata)`. A `%include` of a file with code and a `%rep` block are counted the same way.
- **Data** (`db`, `dq`, `times`): its bytes, and the size when there are more than 8: `.data+0003  01 00 00 00 00 00 00 00 … (24 bytes)`.
- **Reserved space** (`resb`, `resq` in `.bss`): `.bss+0000  16 bytes reserved`. The fields of a `struc` show their offset in it the same way: `absolute+0008  8 bytes reserved`.
- Lines that make no code (comments, labels on their own, `section`, `%define`, `.endif`) have no column.

### The status bar: the size of a proc

With the column on, the status bar (right side) gives the size of the proc the caret is in, the sum of all its lines:

```text
nasmkit: machine code: proc add2 = 35 bytes
```

Outside a proc it gives the caret's line: `nasmkit: machine code: line 29 = 31 bytes (+9 in .rodata)`. Clicking it opens the expansion panel.

### When it is updated

The column describes the file **as saved**. Every time you save it (F7, F5 and F9 save first, and so does build on save), it is worked out again in the background (NASM takes about a second for a large program such as `apps/seek`). Saving any `.asm` or `.inc` file also updates it, since a macro may have changed.

While the file has changes that are not saved yet, the column is hidden (its offsets would be wrong for every line below the change) and the status bar says `nasmkit: machine code: save to update`. Undoing back to the saved text brings it back at once.

If the saved file does not assemble, there is no column, and the status bar shows NASM's first error: ``nasmkit: machine code: small.asm:30: error: symbol `nosuchlabel' not defined``. F7 marks all of the errors in the code.

In a project (a folder with an `nkproject` file, see [[Multi-file Projects]]) each source is assembled on its own, with the project's include folders, just as [[Building with nkbuild|nkbuild]] does.

## What a line becomes (Ctrl+Alt+E)

Put the caret on any line and press Ctrl+Alt+E. The panel "nasmkit expansion" opens under the editor with every instruction and data line the line turned into. Macros that use other macros are flattened: you see the final instructions, in order, with the arguments filled in. For the `print` line above:

```text
small.asm:29: print "sum=%d\n", rbx   (macro, 31 bytes in .text, 9 in .rodata)
  .text    00000040  53                                    push rbx
  .text    00000041  6A 01                                 push 1
  .rodata                                                  [section .rodata]
  .rodata  00000000  73 75 6D 3D 25 64 5C 6E 00            ..@80.s: db "sum=%d\n", 0
  .text                                                    [section .text]
  .text    00000043  4C 8D 1D ?? ?? ?? ??                  lea r11, [..@80.s]
  .text    0000004A  5F                                    pop rdi
  .text    0000004B  4C 89 DE                              mov rsi, r11
  .text    0000004E  48 89 E2                              mov rdx, rsp
  .text    00000051  B9 01 00 00 00                        mov ecx, 3 - 2
  .text    00000056  E8 ?? ?? ?? ??                        call nk_vfprint
  .text    0000005B  48 83 C4 08                           add rsp, 8 * (3 - 2)
```

A [[proc]] line shows its prologue (the label, `push rbp`, `mov rbp, rsp`, the stack frame, the arguments stored), an [[.if]] its compare and jump:

```text
small.asm:21: .if rax > 5   (macro, 6 bytes in .text)
  .text    00000018  48 83 F8 05                           cmp rax, 5
  .text    0000001C  7E 03                                 jle ..@29.next0
```

A plain instruction shows its own encoding (`mov eax, 60` is `B8 3C 00 00 00`); a line that makes nothing says so. Labels such as `..@29.next0` are the names NASM gives a macro's local labels. Double-click a line of the panel (or press Enter on it) to go back to the source line.

Ctrl+Alt+E works on unsaved text too: when the file has changes, the text in the editor is assembled (in the file's own folder, with the same include paths), so you can try a different way of writing a line and see what it costs before saving.

## Settings

In `~/.config/lite-xl/init.lua`:

```lua
config.plugins.nasmkit.machine_code = true         -- the column on at start-up (default false)
config.plugins.nasmkit.machine_code_column = 56    -- where it starts, in characters (default 48)
config.plugins.nasmkit.machine_code_bytes = 6      -- bytes shown per line (default 8)
```

## Limits

- The column is for `.asm` files. An `.inc` file has no code of its own: its macros show up where they are used.
- Offsets are section offsets in the object file, not run-time addresses.
- A line that switches section in the middle (a macro that puts data in `.rodata`) is counted in the section it started in, plus "(+N in ...)".
- Lines of a `%rep` block are charged to the lines inside the block; a macro's lines to the line that calls it.

## See also

- [[nklist]] - the same on the command line
- [[Lite XL Workflow]] - everything else the plugin does
- [[Building with nkbuild]]
