---
tags: [example, application]
---
# Application - ff

"Find files": a small `find` in about 350 lines of assembly, in one source file. It walks directory trees with [[dir_walk]] and prints the paths that pass every test given: a name pattern ([[glob_match]]), a type, a size, a depth limit. It is the model program for [[dir.inc]].

```text
$ ff apps -name '*.inc'
apps/breakout/include/breakout.inc
apps/view/include/view.inc
apps/notes/include/notes.inc
apps/snake/include/snake.inc
apps/todo/include/todo.inc
```

## Using it
```text
ff [DIR...] [-name GLOB] [-type f|d|l|p|s|c|b] [-size [+|-]N[c|k|M|G]] [-maxdepth N]
```
| Option | Passes when |
|---|---|
| `DIR...` | where to start (default `.`); all of them come before the options |
| `-name GLOB` | the last part of the path matches `GLOB`: `*` `?` `[a-z]` `[!a]` `\*` (quote it for the shell) |
| `-type C` | `f` regular file, `d` directory, `l` symbolic link, `p` fifo, `s` socket, `c` / `b` device |
| `-size +N` / `-N` / `N` | bigger than / smaller than / exactly `N` bytes; `k`, `M`, `G` multiply by 1024, 1024², 1024³; `c` means bytes |
| `-maxdepth N` | at most `N` levels below `DIR` (0: only `DIR` itself) |

Every test given must pass. The start directories themselves are tested and printed too (at depth 0), as with `find`.

```text
$ ff lib -size +20k
lib/fmt.asm
lib/heap.asm
$ ff apps -maxdepth 1 -type d
apps
apps/breakout
apps/view
apps/notes
apps/ff
apps/snake
apps/todo
```

**Differences from `find`:**
- `-size` compares bytes. `find -size -1M` rounds sizes up to whole MiB first (so it only matches empty files); `ff -size -1M` means "smaller than 1048576 bytes". With the `c` suffix both agree exactly, which is what `make test` checks.
- Only these tests, always joined by "and"; no `-o`, `!`, `-exec` or `-print0`.
- Output is in directory order, like `find`: not sorted.

**Errors** go to stderr and make the exit status 1, but the walk carries on, as with `find`:

```text
$ ff /etc/ssl/private /nonexistent; echo "exit status $?"
/etc/ssl/private
ff: /etc/ssl/private: Permission denied
ff: /nonexistent: No such file or directory
exit status 1
```

A wrong option prints a message (and for an unknown one the usage line) and exits with status 1.

## Building and running
```sh
nkbuild apps/ff
apps/ff/build/ff . -name '*.asm'
```
`make test` compares `ff` with `find` (sorted output and exit status) on a test tree with nested directories, names with spaces, `*`, `?`, `\` and UTF-8, hidden files, a symbolic link loop, a dangling link, a fifo, an unreadable directory, an empty directory, 3000 files in one directory and a path longer than `PATH_MAX`, for every option and some combinations. See [[Running the Tests]].

## How it is organised
```text
apps/ff/
  nkproject      name = ff, sources = src/*.asm
  src/ff.asm     everything: options, the walk callback, the tests, output
```
| Part | What it does |
|---|---|
| `main`, `options`, `set_type`, `set_size`, `number` | arguments: start directories first, then options with their values, checked as they are read; the results go into variables in `.data`/`.bss` |
| `visit` | the [[dir_walk]] callback: reports errors, runs the tests, prints, and returns `WALK_SKIP` for a directory at `-maxdepth` |
| `matches` | the tests: [[glob_match]] on the name, the `DT_*` type, `sys_fstatat` for the size |
| `name_of` | the name `-name` looks at: [[path_base]] of the path; for a start directory like `src/`, the trailing slashes are ignored first |
| `put`, `flush` | output through a 64 KiB buffer |
| `warn` | `ff: PATH: reason` on stderr |

## How it works
**The walk.** `main` calls [[dir_walk]] once per start directory with `visit` as the callback. `visit` gets `(path, type, depth, context)`; ff keeps its settings in global variables, so the context is unused (0). A directory reached at the `-maxdepth` depth is printed if it matches, and then skipped with `WALK_SKIP`, so the walk never even opens it (which is why `ff locked -maxdepth 0` gives no error, as with `find`).

**Errors through the callback.** A directory that cannot be read arrives as a second call with `type` = `-errno`; `visit` passes it to `warn`, which notes the failure for the exit status. `dir_walk` itself also returns the number of errors.

**Output.** A tree can have hundreds of thousands of paths, and one `write` per line would make `ff` several times slower. `put` collects lines in a 64 KiB buffer and `flush` writes it when it is full, at the end, and **before every error message**, so that paths and errors still appear in the right order when both go to the same terminal or file.

**Speed.** On a warm cache `ff /usr` (800 000 paths) takes about 0.6 s, `find /usr` about 1 s: `dir_walk` opens each directory relative to its parent and reuses one read buffer per level.

## Things worth copying
- **Options checked as they are read**, each with a precise message (`ff: -size: bad size: 5x (like +10k, -500, 4096c)`), instead of a generic usage line.
- **A buffered output with a flush before every message to stderr.**
- **Skip early.** Returning `WALK_SKIP` for what you will not look at is cheaper than filtering afterwards.
- **`proc` everywhere**, values that must survive macro calls in `uses` registers or in memory, and `.if`/`.elseif` chains for the option values.

## See also
- [[dir.inc]], [[dir_walk]], [[glob_match]]
- [[Recipe - Walk a Directory Tree]]
- [[Recipe - Process Command-Line Arguments]]
- [[Application - view]], [[Application - todo]]: other applications
