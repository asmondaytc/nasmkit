---
tags: [example, application]
---
# Application - ff

"Find files": a small `find` in about 240 lines of assembly, in one source file. It walks directory trees with [[dir_walk]] and prints the paths that pass every test given: a name pattern ([[glob_match]]), a type, a size, a depth limit. It is the model program for [[dir.inc]], and for `find`-style options with [[opts.inc]].

```text
$ ff apps -name '*.inc'
apps/httpd/include/httpd.inc
apps/breakout/include/breakout.inc
apps/nkdu/include/nkdu.inc
apps/view/include/view.inc
apps/notes/include/notes.inc
apps/snake/include/snake.inc
apps/todo/include/todo.inc
apps/dupes/include/dupes.inc
```

## Using it
```text
ff [DIR...] [-name GLOB] [-type f|d|l|p|s|c|b] [-size [+|-]N[c|k|M|G]] [-maxdepth N]
```
| Option | Passes when |
|---|---|
| `DIR...` | where to start (default `.`); all of them come before the options (as with `find`) |
| `-name GLOB` | the last part of the path matches `GLOB`: `*` `?` `[a-z]` `[!a]` `\*` (quote it for the shell) |
| `-type C` | `f` regular file, `d` directory, `l` symbolic link, `p` fifo, `s` socket, `c` / `b` device |
| `-size +N` / `-N` / `N` | bigger than / smaller than / exactly `N` bytes; `k`, `M`, `G` multiply by 1024, 1024², 1024³; `c` means bytes |
| `-maxdepth N` | at most `N` levels below `DIR` (0: only `DIR` itself) |
| `-h`, `-help` | the help text (on stdout, exit status 0) |

Every test given must pass. The start directories themselves are tested and printed too (at depth 0), as with `find`.

```text
$ ff lib -size +20k
lib/net.asm
lib/regex.asm
lib/hash.asm
lib/fmt.asm
lib/dir.asm
lib/spawn.asm
lib/heap.asm
lib/opts.asm
$ ff apps -maxdepth 1 -type d
apps
apps/httpd
apps/breakout
apps/nkdu
apps/view
apps/notes
apps/ff
apps/snake
apps/todo
apps/dupes
apps/seek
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

A wrong option prints what is wrong and the usage line, and exits with status 1 (as `find` does):

```text
$ ff . -type x
ff: option -type: 'x' is not one of: f, d, l, p, s, c, b
usage: ff [DIR...] [-name GLOB] [-type f|d|l|p|s|c|b] [-size [+|-]N[c|k|M|G]] [-maxdepth N]   (ff -h: help)
$ ff -name '*.c' src
ff: 'src' must come before the options
usage: ff [DIR...] [-name GLOB] [-type f|d|l|p|s|c|b] [-size [+|-]N[c|k|M|G]] [-maxdepth N]   (ff -h: help)
```

The option names can be shortened while they stay unambiguous (`-maxd 1`), and `-size=+10k` works as well as `-size +10k`.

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
| `ff_opts` (the table), `main`, `set_size` | arguments: an [[opts.inc]] table in `find` style (`OPTS_OPERANDS_FIRST + OPTS_LONG_ONLY`, exit status 1); `-type` is an [[opt_choice]] turned into a `DT_*` value with the `types` table, `-size` an [[opt_call]] that reads the sign and the unit; the start directories are the operands |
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
- **Options from a table** ([[opts.inc]]): four lines instead of a hundred, and every mistake gets a precise message (`ff: option -size: '5x' is not a size (like +10k, -500, 4096c)`). `-size` shows how an [[opt_call]] function handles a value with its own syntax.
- **A buffered output with a flush before every message to stderr.**
- **Skip early.** Returning `WALK_SKIP` for what you will not look at is cheaper than filtering afterwards.
- **`proc` everywhere**, values that must survive macro calls in `uses` registers or in memory, and `.if`/`.elseif` chains for the option values.

## See also
- [[dir.inc]], [[dir_walk]], [[glob_match]]
- [[Recipe - Walk a Directory Tree]]
- [[Recipe - Command-Line Options]], [[opts.inc]]
- [[Application - view]], [[Application - todo]]: other applications
