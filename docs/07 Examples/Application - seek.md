---
tags: [example, application]
---
# Application - seek

Search files for a piece of text, or with `-E` for a regular expression, and print the lines that contain it, like `grep -rnF` (`grep -rnE`), in about 750 lines of assembly in one source file. Folders are read by all CPU cores at once with [[dir_walk_parallel]], and each file is searched with the SIMD routine [[mem_find]] (AVX2: 32 positions per step). On a copy of `/usr/include` and Python's library (about 50,000 files, 1 GB) it is faster than ripgrep and about 20 times faster than GNU grep (45, 61 and 939 ms); see [How fast is it?](#how-fast-is-it).

```text
$ seek -g '*.asm' dir_walk_parallel apps
apps/nkdu/src/scan.asm:3:;   dir_walk_parallel reads the directories on all cores, so on_entry runs
apps/nkdu/src/scan.asm:250:    dir_walk_parallel qword [path], on_entry, 0, qword [opt_jobs]
apps/dupes/src/scan.asm:3:;   dir_walk_parallel reads several folders at once, so on_entry runs on
apps/dupes/src/scan.asm:124:        dir_walk_parallel qword [root], on_entry, 0, qword [opt_jobs]
apps/seek/src/seek.asm:7:;   by several threads at once (dir_walk_parallel), and each file with
apps/seek/src/seek.asm:619:        dir_walk_parallel qword [path], on_entry, 0, qword [opt_jobs]
```
On a terminal the paths are magenta, the line numbers green and every match bold red (set `NO_COLOR` to turn colors off).

## Using it
```text
seek [options] TEXT [PATH...]
```
`TEXT` is plain text: `seek 'a.b'` finds the three characters `a.b`. With `-E` it is a regular expression in grep's `-E` syntax ([[regex.inc]]: `.` `[a-z]` `\d` `\w` `\b` `^` `$` `(a|b)` `*` `+` `?` `{n,m}`):

```text
$ seek -E '0x[0-9a-f]+|[0-9]{3}' a.asm
2:add rbx, 0x10
4:mov qword [x], 255
```

 With no `PATH` it searches the current folder (paths are printed without `./`, as grep does), or standard input when that is a pipe or a file (`make 2>&1 | seek error`). A `PATH` that is a file is searched as it is; with a single file the path is left out of the lines.

| Option | Meaning |
|---|---|
| `-E`, `--regex` | `TEXT` is a regular expression; `-i` and `-w` work with it as with plain text; each line is matched on its own, so `^` and `$` are its start and end |
| `-i`, `--ignore-case` | ignore the case of ASCII letters (`seek -i error` finds `Error` and `ERROR`) |
| `-w`, `--word` | whole words only: no letter, digit or `_` just before or after the text (bytes from 128 up, the parts of UTF-8 letters, count as letters too) |
| `-l`, `--files-with-matches` | only the names of the files that contain the text |
| `-c`, `--count` | only `PATH:COUNT`, the number of matching lines, for the files that have any |
| `-q`, `--quiet` | print nothing; the exit status says whether the text is anywhere (stops at the first match) |
| `-N`, `--no-line-number` | no line numbers |
| `-g GLOB`, `--glob=GLOB` | only files whose name matches `GLOB` (`-g '*.asm'`; up to 16 times, any of them) |
| `-.`, `--hidden` | also hidden files and folders (names starting with `.`), which are skipped by default |
| `-a`, `--text` | binary files too, as text |
| `-j N`, `--jobs=N` | `N` threads (default: one per CPU). `-j 1` searches one file after another in folder order, which gives exactly `grep -r`'s order |
| `-h`, `--help` | the help text |

The options are read by [[opts.inc]], the GNU way: they can be grouped (`-iw`), stand before or after `TEXT` and the paths (`seek needle src -i`), and long names can be shortened (`--ign`). To search for a text that starts with `-`, put `--` before it: `seek -- -O2`. A mistake gives one line saying what is wrong and the usage line, exit status 2:

```text
$ seek -j many needle
seek: option -j: 'many' is not a number
usage: seek [options] TEXT [PATH...]   (seek -h: help)
```

Every file's lines come out together, but the files come in whatever order the threads finish them; pipe through `sort` (or use `-j 1`) when the order matters. Symbolic links inside folders are not followed; a link given as `PATH` is, as with grep.

A file with a NUL byte in its first 8 KiB counts as binary: instead of its lines (which would garble the terminal) `seek` prints `PATH: binary file matches`. `-a` shows the lines anyway; `-l`, `-c` and `-q` treat every file as text.

Exit status, as with grep: 0 when something was found, 1 when nothing was, 2 when a file or folder could not be read or an option was wrong (the message goes to stderr and the rest is still searched). With `-q`, 0 as soon as something is found.

## How it works

**Walking.** Each `PATH` that is a folder goes to [[dir_walk_parallel]]: a queue of folders still to read ([[queue_init]] in [[thread.inc]]), one worker per CPU taking folders from it and calling `on_entry` for every entry. `on_entry` skips hidden names and names that fail `-g` ([[glob_match]]) and searches each regular file right there, on the worker's thread.

**Reading a file.** A file up to 256 KiB is read into a buffer on the worker's stack (the threads have 1 MiB stacks); a bigger one is mapped into memory with `mmap`, so a 1 GiB file costs no copying. Reading small files instead of mapping them matters with many threads: every `munmap` makes the kernel interrupt the other cores to flush their address caches. (On this machine `read` copies from the page cache at only about 3.5 GB/s, so mapping wins for big files.)

**Searching.** [[mem_find]] (or [[mem_find_nocase]] for `-i`) finds the next copy of the text: it compares the text's first and last byte at 32 positions at once and looks closer only where both fit. For a match it finds the start of its line with [[mem_rchr]] and the end with [[mem_chr]], and the line number by counting the newlines since the last match with [[mem_count]], so lines without a match are never looked at one by one. Then the search goes on after that line.

**Patterns (`-E`).** The pattern is compiled once, before the walk, and the threads share it (a compiled [[regex.inc]] pattern is read-only). For each file, [[regex_find_line]] finds the next line that matches: it jumps with [[mem_find]] to the text every match must contain (`needle` in `ne(e)?dle`, when there is one) and tests the lines around it with a small automaton built as it goes, so most of the file is still skipped at SIMD speed. Within a matching line, [[regex_search_from]] gives each match for the colors and for `-w`; the match's own length is what gets marked.

**Output.** Each file's output is built in a growable buffer ([[buf.inc]]: [[buf_add]], [[buf_udec]] ...; its memory is taken only once a file has output) and written with one `write` under a lock ([[buf_flush]]), so lines of different files never mix. A file with more than 64 KiB of output takes the lock until it is done and writes as it goes, so memory stays small. Error messages have their own lock.

## How fast is it?

`make bench-seek` (bench/seek_bench.py) copies `/usr/include` and `/usr/lib/python3` into `/dev/shm` (memory, so the disk is not measured), makes a 1 GiB text file from them, and runs `seek`, GNU grep 3.12 and ripgrep 16 on the same searches. Before timing, every program's lines are compared with grep's: all agree.

On a Ryzen 5 5600X (6 cores, 12 threads); the tree is 53,960 files, 834 MiB. Median of 10 runs:

| search | seek | ripgrep | GNU grep | seek, 1 thread | ripgrep, 1 thread |
|---|---:|---:|---:|---:|---:|
| `PyErr_SetString` in the tree (326 lines) | 45 ms | 61 ms | 939 ms | 319 ms | 534 ms |
| `zqxjkvbwhy` in the tree (0 lines) | 50 ms | 61 ms | 1,232 ms | 340 ms | 534 ms |
| `define` in the tree (242,374 lines) | 90 ms | 89 ms | 1,144 ms | 391 ms | 590 ms |
| `-i pyerr_setstring` in the tree (326 lines) | 46 ms | 63 ms | 967 ms | 321 ms | 551 ms |
| `-w PyErr` in the tree (1 line) | 50 ms | 61 ms | 1,405 ms | 342 ms | 535 ms |
| `zqxjkvbwhy` in the 1 GiB file (0 lines) | 108 ms | 109 ms | 458 ms | 106 ms | 109 ms |
| `PyErr_SetString` in the 1 GiB file (16 lines) | 136 ms | 147 ms | 482 ms | 136 ms | 147 ms |
| `-i pyerr_setstring` in the 1 GiB file (16 lines) | 143 ms | 175 ms | 533 ms | 142 ms | 175 ms |

- **Many files:** `seek` is faster than ripgrep and 12-28 times faster than GNU grep, which uses one thread. Even on one thread it is faster than ripgrep on one thread (320 against 534 ms), and it uses less CPU time in total. With 240,000 lines of output the two are level.
- **One big file:** a single file is searched by one thread in all three programs. `seek` and ripgrep both map the file and run at about 10 GB/s; grep reads it in pieces, which costs copying (and here `read` from memory is slow, about 3.5 GB/s). With `-i` `seek` is 20 % ahead of ripgrep.
- **Memory:** for the 1 GiB file `seek` and ripgrep show about 1 GiB of peak memory: that is the mapped file, pages that already sit in the page cache and are shared, not memory taken from anything else. Over the tree `seek` peaks at 15-60 MiB: the higher figures are searches that find nothing, where the large binary libraries in the tree are mapped and scanned to the end (grep scans them too; ripgrep stops reading a file at its first NUL byte).
- **What it does not do:** ripgrep skips what `.gitignore` lists, and grep and ripgrep have many more options (context lines, Perl patterns, replacements ...). The benchmark was run before `-E` existed, with plain text: grep and ripgrep with `-F` and ripgrep with `--no-ignore --hidden`, so all three do the same work. The machine-readable results are in `bench/results/seek.json`, the full tables (with CPU time and memory) in `bench/results/SEEK.md`.

## How it is organised
```text
apps/seek/
  nkproject
  src/seek.asm     the options table (opts.inc); on_entry (the walk's callback); search_file (read or
                   map); search (the matches, their lines and line numbers);
                   show_line (colors); out_* (the per-file output buffer)
```

## How it is tested
`tests/checks/seek.sh` (part of `make test`):
- `tests/seek_corpus.py` makes a tree of about 400 text files from a small vocabulary (so `needle`, `Needle`, `NEEDLE`, `_needle` and `eta` inside `beta` occur thousands of times), plus empty files, files without a final newline, a 200 KB line, files of 256 KiB minus one, exactly and plus one (the read/map boundary), a 3 MB file and matches in the very first and last byte.
- `seek -j 1` must print exactly what GNU grep `-rF` prints, byte for byte and in the same order: 8 texts (a single byte, two words, a long one) times 7 option sets (`-i`, `-w`, `-iw`, `-N`, `-l`, `-c`) = 56 comparisons.
- With all threads, the sorted output must equal grep's (27 runs), and no file's lines may be split by another file's, also for a file with more than 64 KiB of output.
- `seek -E` must print exactly what `grep -rE` prints, in the same order: 15 patterns (classes, anchors, alternatives, counts, patterns that match empty text like `^` and `a*`) times 6 option sets = 90 comparisons; all threads with one shared pattern; a bad pattern's message; the colors of every match.
- Hidden files, `-g` against grep's `--include`, the current folder, links given as `PATH`, a single file, binary files (`-a`, `-l`), standard input, the exit statuses, `-q`, bad options, options after `TEXT` and long names (`tests/checks/opts.sh`), an unreadable file and folder and a missing path, and the colors (through `script`, with and without `NO_COLOR`).
- The search routines themselves are tested on 100,000 random cases against byte loops, on both the AVX2 and the SSE2 code, with every buffer ending at a page that cannot be read ([[mem_find]]).

## See also
- [[dir_walk_parallel]], [[mem_find]], [[thread.inc]], [[Recipe - Use All CPU Cores]]
- [[opts.inc]]: the options; [[regex.inc]]: `-E`
- [[Application - ff]] (find files by name), [[Application - dupes]] and [[Application - nkdu]] (the other programs that walk folders on all cores)
