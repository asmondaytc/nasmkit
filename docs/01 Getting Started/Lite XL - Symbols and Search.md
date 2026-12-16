---
tags: [getting-started, editor]
---
# Lite XL - Symbols and Search

Four helpers of the nasmkit plugin for working with the names of a program: a small box that tells what the word under the mouse is, a list of every place a name is used, renaming a name everywhere at once, and a search through the whole project. They live in `editor/lite-xl/nasmkit/symbols.lua`, which the plugin loads by itself (see [[Lite XL Workflow]]).

| Key | Command | What it does |
|---|---|---|
| (mouse) | | rest the mouse on a word for half a second: what it is, in a box near the mouse |
| Shift+F12 | `nasmkit:find-references` | every use of the name at the caret, in the panel "nasmkit references" |
| F2 | `nasmkit:rename-symbol` | rename the name at the caret everywhere in the program |
| Ctrl+Alt+G | `nasmkit:search-project` | search the project's files with [[Application - seek\|seek]], results in the panel "nasmkit search" |

All three commands are also in the command palette (Ctrl+Shift+P, type `nasmkit`).

## Hover: what is this word?

Rest the mouse on a word of a `.asm` or `.inc` file for half a second and a box appears next to the mouse. It goes away as soon as the mouse moves, you type, or the view scrolls. Words in comments and strings are left alone. What the box says depends on the word:

**A number** (`123`, `0x7b`, `7bh`, `0b1111011`, `1111011b`, `0o173`, `1_000`, or a character constant `'A'`): the value in decimal, hex, binary and as characters (when they are printable). Written with a minus (`mov r9, -5`), it is shown as a signed and as an unsigned 64-bit number, which is what the register will hold (the long binary line is shortened here):

```text
123                       -5 (signed 64-bit)
hex 0x7b                  18446744073709551611 (unsigned 64-bit)
binary 0b111_1011         hex 0xfffffffffffffffb
char '{'                  binary 0b1111_1111_..._1111_1011
```

**A register** (`rax`, `ecx`, `r12d`, `xmm3` ...): what [[nklint]] knows about it just before this line. This is the same knowledge that finds the "value destroyed by a macro" bug, shown on demand:

```text
rcx: changed by `print` on line 8
rbx: your value, set on line 6
rax: the result of `invoke` on line 63
r13: your value, set on lines 55 or 58
ebx (part of rbx): nothing known (after the label after, line 17 (reached from elsewhere))
```

"Changed by" means reading it here is the classic bug (see [[Clobbered Registers]]); "your value" means your code set it on that line and nothing has changed it since, on every path that leads here; "nothing known" means nklint cannot say (after a label that other code jumps or calls to, at the start of a proc, after a macro of your own).

**Struct.field** (`Item.done`, `NkBuf.len`, also `Item` and `Item_size`): the field's offset and size, from the `struc` in your project's files or in the kit's `include/` folder. A field's size is the distance to the next field (the last one: to the end of the struc).

```text
Item.done: offset 8 (0x8), size 8
in struc Item (16 bytes), include/todo.inc:15
```

```text
struc Item: 16 bytes, 2 fields
  .text      offset 0, size 8
  .done      offset 8, size 8
include/todo.inc:13
```

**A label or proc** of your program: where it is defined, and a proc's arguments. A constant (`equ`, `%define`, `%assign`) shows its value; an argument or `local` of the proc around the line says so.

```text
proc list_add(text, len)
src/list.asm:20: proc list_add, text, len
```

**A nasmkit macro**: its syntax line and the first sentence of its note (F1 opens the whole note), the same text as the status bar shows for the macro of the caret's line:

```text
print FMT [, ARG1 ... ARG10]
Format text and numbers, like C's `printf`, and write the result to stdout in one go.
```

An instruction shows the summary of its note.

## Find references (Shift+F12)

Put the caret on a name and press Shift+F12. The panel "nasmkit references" lists every line of the project's `.asm` and `.inc` files that uses it, the definition first, marked with `*`. Double-click a line (or press Enter on it) to go there; the name is selected.

```text
references to list_toggle: 3 in 3 files (* = definition; double-click or Enter: go there)
* src/list.asm:108: proc list_toggle, index
  include/todo.inc:24: extern list_toggle              ; list_toggle(index)
  src/ui.asm:212: invoke list_toggle, qword [sel]
```

- Only whole words count, and never words inside strings or comments (the comment on the `extern` line above is not a use; the line is listed for the `extern`).
- **The program** is what the name can belong to:
  - In a project (a folder with an `nkproject` file above the current file, see [[Multi-file Projects]]): every `.asm` and `.inc` file of the project folder and its include folders; `build/` and hidden folders are skipped.
  - Without an `nkproject` (a single-file program in a folder of programs): only the current file and the files it `%include`s, at any depth (found next to the including file, next to the current file, or in its `include/` folder; the kit's own `include/` is left out). When the name is defined in one of those included files, the other files in the folder (and below) that include that file count too, since they use the same name. Other programs in the same folder or its subfolders are never searched or changed, even when they use a name that is spelled the same.
- **Local labels** (`.ret`) count only inside their own label or proc in the same file, together with the long form `list_load.ret`.
- **Arguments and locals** of a [[proc]] (`proc list_load, path`, `local buf`) count only inside that proc.
- **A struc's name** also finds `Item.text`, `Item.done` and `Item_size`; `Item.done` finds the field.
- A name of the kit (`NkBuf`, a library routine) also shows its definition in `include/`.

## Rename (F2)

Put the caret on a name and press F2. The prompt says how much will change, and which files are not open (those are written to disk, with no undo):

```text
Rename list_toggle (3 places in 3 files; 1 not open, written to disk: include/todo.inc) to:
Rename buffer (3 places in 1 file) to:
```

Type the new name and press Enter. Exactly the places Shift+F12 lists change: whole words, never inside strings or comments, local labels only in their scope, arguments only in their proc.

- **Open files** are changed in the editor and not saved: you see the changes, and **one Ctrl+Z** in a file undoes all of that file's changes. F7 saves them as usual.
- **Files that are not open** are written to disk at once (opening one later shows the new text); the prompt names them first (the first three, then `...`), so you can press Escape and open them if you want an undo.
- The status line reports it: `nasmkit: renamed list_toggle to list_flip: 3 places in 3 files; edited, not saved: src/list.asm, src/ui.asm; written: include/todo.inc`.

A new name is refused (with the reason in the status line, and the prompt stays open) when it is not a name, is already used in the program or defined in the kit's include files (`list_add already exists (src/list.asm:20)`), or is a register, an instruction or directive, or a macro name. Names of the kit itself (`print`, `NkBuf`) and registers or instructions cannot be renamed. A local label's new name must start with a dot.

## Search the project (Ctrl+Alt+G)

Ctrl+Alt+G asks for a text (the selected text is filled in) and searches every file of the project (the `nkproject` folder of the current file, else Lite XL's project folder) with the kit's own [[Application - seek|seek]], on all CPU cores. The results are grouped by file in the panel "nasmkit search"; double-click a line (or Enter) to go there with the match selected.

```text
search "list_add" in ~/development/nasmkit/apps/todo: 6 lines in 4 files (double-click or Enter: go there)
include/todo.inc
    22: extern list_add                 ; list_add(text, len)
src/list.asm
    19: ; list_add(text, len) -> rax = the new Item (not done, with a copy of text)
    20: proc list_add, text, len
    63:         invoke list_add, rbx, r12
src/main.asm
    88:             invoke list_add, rbx, rax
src/ui.asm
   148:         invoke list_add, inputbuf, rbx
```

- Plain text by default. Start with `-i ` to ignore the case of letters, with `re:` (or `-E `) for a regular expression (grep -E syntax): `-i re:list_(add|swap)\b`.
- Hidden files and folders are skipped and binary files left out, as seek does. It searches the files as saved (save first if you changed them).
- Which seek: the kit's `bin/seek` (an installed kit), else the checkout's `apps/seek/build/seek` (built with nkbuild by the first search if only its sources are there: a few seconds), else `seek` on your PATH. If none is found, the panel says so instead of showing results:

  ```text
  search list_add: nasmkit: seek not found: tried ~/nasmkit/bin/seek, ~/nasmkit/apps/seek/build/seek, seek on the PATH
  ```

  A seek that cannot be started (`nasmkit: cannot run ... (exit 126): ... Permission denied`) or that reports an error shows that message too; "0 lines" always means seek ran and found nothing.
- At most 2000 result lines are shown (`config.plugins.nasmkit.search_max`).

## Settings

In `~/.config/lite-xl/init.lua`:

```lua
config.plugins.nasmkit.hover = false        -- no hover box (default true)
config.plugins.nasmkit.hover_delay = 0.8    -- seconds the mouse rests first (default 0.5)
config.plugins.nasmkit.search_max = 5000    -- result lines shown (default 2000)
```

## Limits

- Names are found by reading the source text, not by assembling it: a name made by a macro of your own (`%define`d names put together, `%%` labels) is not seen, and struc sizes that depend on something the text does not show are given as `?`.
- References and rename cover the program's own files (see "The program" above); the kit's `include/` files are never changed. Without an `nkproject`, a file that includes the current file is only found when the name is defined in a shared include file; to rename across several separate files, make them a project.
- The register box runs nklint on the file's current text (saved or not), which takes a tenth of a second; it knows what nklint knows (see [[nklint#What it checks]]).

## See also
- [[Lite XL Workflow]], [[nklint]], [[Application - seek]], [[Multi-file Projects]], [[Clobbered Registers]]
