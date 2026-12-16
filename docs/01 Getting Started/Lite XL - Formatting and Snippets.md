---
tags: [getting-started, editor]
aliases: [nasmkit:format, nasmkit:insert-snippet, nasmkit_snippets.lua]
---
# Lite XL - Formatting and Snippets

Two helpers of the nasmkit plugin for writing code faster in Lite XL ([[Lite XL Workflow]]): **Ctrl+Alt+A** lines the code up in columns with [[nkfmt]], and **snippets** turn a word plus Tab into a whole construct (a `proc`, an `.if` block, a test, any nasmkit macro with its arguments) that you fill in by pressing Tab from one blank to the next. Both work in `.asm`, `.inc` and `.s` files and in new files not saved yet.

## Keys and commands

| Key | Command | What it does |
|---|---|---|
| Ctrl+Alt+A | `nasmkit:format` | line up the selected lines (whole lines), or the whole file with no selection |
| Tab | `nasmkit:expand-snippet` | after a snippet word: expand it |
| Tab | `nasmkit:next-tab-stop` | inside an expanded snippet: go to the next blank |
| Shift+Tab | `nasmkit:previous-tab-stop` | back to the previous blank |
| Esc | `nasmkit:leave-snippet` | stop jumping between blanks (Tab indents again) |
| Ctrl+Alt+S | `nasmkit:insert-snippet` | list every snippet with what it is; pick one to insert it at the cursor |
| | `nasmkit:edit-snippets` | open your own snippets file (made with an example the first time) |

Everywhere else Tab does what it always did: it accepts the autocomplete suggestion when the list is open, and indents otherwise. All the commands are in the command palette (Ctrl+Shift+P, type `nasmkit`).

## Formatting: Ctrl+Alt+A

Ctrl+Alt+A sends the file to `tools/nkfmt` and puts the result back into the editor:

- with **no selection**, the whole file;
- with a **selection**, only the lines it touches (a selection that ends at the start of a line does not take that line). nkfmt still reads the whole file, so a selected line inside a `proc` and two `.if`s gets the indentation of that place.

It is **one undo step**: Ctrl+Z puts everything back as it was. Only the lines that change are replaced; the cursor stays on its line, moved along with the indentation, so you can keep typing. A file that is already formatted is not touched (it does not even become "modified"). The status line says `nasmkit: format: 12 lines changed`.

What goes where is in [[nkfmt]]: labels at column 0, instructions at 4, each `.if`/`.while`/`.repeat` level 4 more, trailing comments after 40 characters, data lines (`name: db ...`) lined up below each other. The operands are never touched, and it never changes what NASM assembles. Lines between `; nkfmt: off` and `; nkfmt: on` are left exactly as they are.

Other columns: set the options nkfmt should get in your `init.lua`:

```lua
config.plugins.nasmkit.format_args = { "--comment-column", "32" }
```

## Snippets: a word and Tab

Type the word at the start of a line (or after spaces) and press Tab. For example `proc` and Tab gives

```nasm
proc name, arg
    uses rbx

endproc
```

with `name` selected: type the name, Tab, `arg` is selected: type the arguments, Tab, `rbx`, Tab, and the cursor is in the empty body. Each blank (a **tab stop**) is selected when you get there, so typing replaces it; Tab again leaves it as it is. Shift+Tab goes back; Esc, or moving the cursor away from the snippet, ends the jumping. The last blank ends it too, so a Tab after that is an ordinary Tab. Every line of a snippet is indented like the line it was typed on, so `.if` inside a proc body comes out at the body's indentation.

| Word | Expands to |
|---|---|
| `proc` | `proc name, arg` / `uses rbx` / body / `endproc` |
| `.if` | `.if rax == 0` / body / `.endif` |
| `.ife` | `.if rax == 0` / body / `.else` / body / `.endif` |
| `.while` | `.while rcx != 0` / body / `.endw` |
| `.repeat` | `.repeat` / body / `.until rcx == 0` |
| `testcase` | `testcase "what it checks"` / `mov rax, 2` / `expect_eq rax, 2` / `endtest` ([[testcase]]) |
| `sections` | `section .data`, `section .bss`, `section .text` with `global _start` and `_start:` |
| `struc` | `struc Name` / `.field: resq 1` / `endstruc` |
| `opts` (or `opts_begin`) | an [[opts_begin]] table with one [[opt_flag]] and `opts_end` |
| `_start` (or `start`) | `_start:` / [[args_init]] / [[crash_report]] / body / `quit 0` |

**Every nasmkit macro** is a snippet too: its name and Tab write the first line of the "Syntax" section of its note, with each argument a tab stop. `mem_copy` and Tab gives `mem_copy DST, SRC, N` with `DST` selected; type `rdi`, Tab, `SRC` is selected, and so on. Optional arguments (`[, W]` in the syntax) are left out. A macro without arguments (`rand`) has nothing to add, so Tab after it stays an ordinary Tab.

**With autocomplete.** Type part of a name, `mem_co`: the completion list opens, and Tab completes it as always (to the name highlighted in the list); a second Tab then expands it. Inside a tab stop, Tab first accepts the completion if that changes the word, and otherwise goes on to the next stop, so typing `rdi` (already a whole word) and Tab moves on. A snippet word typed inside a tab stop expands where it is: a `.if` in the body of a `proc` snippet starts a new snippet.

**Ctrl+Alt+S** lists them all: your own first, then the ones above, then every macro, each with what it does (for a macro the first sentence of its note). Type to narrow the list, Enter inserts it at the cursor.

## Your own snippets

Put them in `~/.config/lite-xl/nasmkit_snippets.lua` (`nasmkit:edit-snippets` opens it, creating it with an example if it does not exist). The file returns a Lua table; each snippet is a word, a short description and the text:

```lua
return {
  { trigger = "loop", desc = "a counted loop with rcx",
    body = "mov rcx, ${1:10}\n.again:\n    ${0}\n    dec rcx\n    jnz .again" },
  -- the short form: word = text
  hello = 'print_lit "${1:Hello}", 10',
}
```

In the text, `${1:default}`, `${2:default}` ... are the tab stops, visited in the order of their numbers; `${0}` is where the cursor ends (after all the others). A `$` that is not followed by `{` is an ordinary `$`, so `$ - msg` needs no escaping. `\n` starts a new line (indented like the snippet's first line). A snippet of yours with the same word as a built-in or a macro wins. The file is read again whenever it changes, so a saved edit counts at once; a mistake in it is shown in the status line.

Settings (in `init.lua`):

```lua
config.plugins.nasmkit.snippets_file = "/path/to/my_snippets.lua"   -- another file
config.plugins.nasmkit.snippet_files = { "%.asm$", "%.inc$", "%.s$", "%.nasm$" }  -- where Tab expands
```

## Limits

- A tab stop is visited once: the same number twice is two separate stops (no "type once, appears twice").
- With several cursors, Tab does not expand snippets.
- Formatting needs `python3` (nkfmt is a Python script, like [[nklint]]).

## See also
- [[nkfmt]] for the formatting rules and the command line
- [[Lite XL Workflow]] for building, running and debugging from the editor
