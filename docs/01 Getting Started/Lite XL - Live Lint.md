---
tags: [getting-started, editor]
---
# Lite XL - Live Lint

The plugin runs [[nklint]] on the file you are editing while you type, so the classic nasmkit bug (a value kept in `rax`, `rcx`, `rdx`, `rsi`, `rdi` or `r8`-`r11` and read again after a macro changed it) is marked before you save or build. The code is `editor/lite-xl/nasmkit/live.lua`, loaded by the plugin ([[Lite XL Workflow]]).

## What you see

Type this into a new `.asm` file (or any `.asm` or `.inc` file), without saving:

```nasm
_start:
    mov rax, 6
    imul rax, rax, 7
    print_lit "6 * 7 = "
    print_udec rax
```

About 0.7 seconds after you stop typing, the `print_udec rax` line gets a yellow wavy underline and a yellow bar in the gutter, exactly like a warning of a build. With the caret on that line the status bar says:

```text
warning: rax is read here, but `print_lit` on line 4 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
```

F4 and Shift+F4 walk through these marks together with the build's. Fix the code (keep the value in `rbx`, see [[Clobbered Registers]]) and the mark is gone after the next pause. To silence one line on purpose, end it with `; nklint: ok`.

## How it works

- The check starts when you have not typed for `live_lint_delay` seconds. nklint gets the text as it is in the editor, saved or not (`nklint --stdin FILE`), and takes about 50 ms even on a big file.
- One check at a time per file. If you type while it runs, its result is thrown away and the newer text is checked after the next pause. Nothing runs while a file is not changed (opening or looking at a file starts no check).
- Each check replaces the marks of the previous one for that file, and the build's nklint warnings for that file (they describe older text). The build's other marks stay: nasm errors and warnings, nksizecheck, ld, failed test checks, and every mark in other files.
- A build (F7, build on save, F6's test programs) that assembles the file runs nklint itself; its warnings replace the live ones. A build that does not assemble the file again leaves them.
- Live marks move with inserted and deleted lines like the build's. Closing a file with unsaved changes drops its live marks (they described text that is not on the disk).
- Only `.asm` and `.inc` files that have a name are checked; an unnamed new buffer is checked once you save it under a `.asm` name and type again.

## Commands and settings

| Command | What it does |
|---|---|
| `nasmkit:toggle-live-lint` | live lint off (its marks are removed) or on again (the current file is checked at once); the status bar says `nasmkit: live lint: off` / `on` |

It has no key: use the command palette (Ctrl+Shift+P, type `live`).

| Setting | Default | Meaning |
|---|---|---|
| `config.plugins.nasmkit.live_lint` | `true` | check while typing |
| `config.plugins.nasmkit.live_lint_delay` | `0.7` | seconds without typing before the check |

## Limits

- Only nklint runs live, not nasm: syntax errors and wrong macro arguments still show up at the next build (F7, or build on save).
- nklint looks at one file. In a `.inc` file it checks the code that is in it; it does not know which program includes it.
- If nklint cannot be run (no `python3`), the status bar says `nasmkit: live lint: nklint did not run (...)` once, and the editor goes on without live marks.

## See also
- [[nklint]], [[Clobbered Registers]], [[Lite XL Workflow]], [[Lite XL - Tests and Output]]
