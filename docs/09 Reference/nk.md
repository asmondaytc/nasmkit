---
tags: [reference, tools]
aliases: [nk run, nk watch, nk doc]
---
# nk

`nk` is one command for the whole kit: it starts programs from templates, builds, runs, rebuilds on every save, debugs, checks and shows the documentation in the terminal. Underneath it calls the separate tools ([[Building with nkbuild|nkbuild]], [[Starting a Program with nknew|nknew]], [[nkgdb]], [[nklint]]), which all still work on their own.

```text
$ nk new structured hello
created: /home/you/asm/hello.asm
$ nk run
built: /home/you/asm/build/hello
5 4 3 2 1
```

## Commands

| Command | What it does |
|---|---|
| `nk new TEMPLATE NAME` | a new program from a template (`nk new` alone lists them); `nk new project DIR` makes a multi-file project |
| `nk build [WHAT]` | build with nkbuild |
| `nk run [WHAT] [-- ARGS]` | build, then run with `ARGS` |
| `nk watch [WHAT] [-- ARGS]` | build and run, then again every time a source or include file is saved; a failed build waits for the next save. Ctrl+C stops |
| `nk test [WHAT] [-- NAMES]` | build and run the tests (see [[test.inc]] and [[#nk test]]); with `NAMES`, only the tests whose name contains one of them |
| `nk debug [WHAT] [-- ARGS]` | build, then start [[nkgdb]] on the program |
| `nk lint [FILE.asm...]` | [[nklint]] on the files (default: the sources of the program here) |
| `nk doc NAME` | the note for a macro, layer or tool, as text in the terminal (paged with `less` when long): `nk doc print`, `nk doc heap.inc`, `nk doc nklint` |
| `nk doc -s WORD` | notes whose name contains `WORD` with their first line, then the notes that mention it |
| `nk version` | the kit's version (also `nk --version`, `nk -V`) |
| `nk help` | the list of commands (also `nk -h`, `nk --help`, or `nk` alone) |

`WHAT` is a `FILE.asm` or a project folder. Left out, `nk` takes the project you are in (a folder with an `nkproject` file, here or above), or else the only `.asm` file in the current folder (test files, `*_test.asm`, do not count). With several programs in the folder it asks you to name one. Arguments for your program go after `--`, so they are never mistaken for `nk`'s own: `nk run wc.asm -- notes.txt`.

## nk watch

`nk watch` is the quickest way to try things: keep it running in one terminal and your editor in another. On every save it clears the screen, builds (warnings from [[nklint]] and the size check included), runs the program and shows its exit status:

```text
=== nk watch: 10:40:05  hello.asm   (Ctrl+C stops)
built: /home/you/asm/build/hello
5 4 3 2 1
=== exit status 0; waiting for a change
```

It looks for changes twice a second (no extra package needed). For a full-screen or windowed program, use `nk run` instead: `watch` expects a program that ends.

## nk test

`nk test` runs `tools/nktest` (which also works on its own, with the same arguments). What it tests:

| WHAT | Tests |
|---|---|
| `NAME_test.asm` | that test file, built as a program of its own |
| `NAME.asm` | its test file `NAME_test.asm`, next to it |
| a project folder | every `tests/*_test.asm` (and `*_test.asm` among the project's sources), each built together with the project's sources except the one with the entry point (`_start` or `main`) |
| any other folder | every `*_test.asm` in it |
| nothing | the project you are in, else the current folder |

Each test program is announced with `== NAME`; with more than one, the last line is `== N test programs, M failed`. The exit status is 0 when every test passed. Words after `--` go to every test program, which then runs only the tests whose name contains one of them: `nk test calc_test.asm -- 'adds two'`.

## nk doc

The same notes as in Obsidian, readable in the terminal: the front matter is left out, `[[links]]` become plain words, headings are colored and code is dimmed (no colors when `NO_COLOR` is set or the output is not a terminal).

```text
$ nk doc -s queue_p
queue_pop                        Take the oldest item from a work queue. If the queue is empty but work is still going on, ...
queue_push                       Add an item at the end of a work queue, and wake one thread that waits for one. ...
```

## See also
- [[Building with nkbuild]], [[Starting a Program with nknew]], [[nkgdb]], [[nklint]], [[Lite XL Workflow]]
