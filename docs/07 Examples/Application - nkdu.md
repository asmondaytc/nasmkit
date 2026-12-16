---
tags: [example, application]
---
# Application - nkdu

Where has the disk space gone? `nkdu` reads a directory tree on all cores, keeps it in memory, and shows it on a full screen, biggest first, like `ncdu`: walk into the big directories, find what fills them, delete it on the spot. With `-o` it writes a tab-separated report instead, for scripts. About 1400 lines over four source files and a header, and it uses many layers at once: [[dir_walk_parallel]] and its walk entry (the parent's node and an open directory for every entry) and [[thread_start]] for the scan with a progress line, a [[map.inc|map]] for the hard links, [[vec_sort]] for the order, [[opts.inc]] for the options, [[ncurses.inc]] for the screen and [[remove_tree]] to delete a tree.

```text
 .
 Total 5.3 MiB, 13 items  (by size)
    4.0 MiB [########  ] photos/
  804.0 KiB [#         ] src/
  492.0 KiB [#         ] .cache/
@       0 B [          ] pics
        0 B [          ] sparse.img




 ↑↓ move  →/Enter open  ← up  s sort  g graph  d delete  q quit
```
(A 64x12 terminal. The top line is the directory shown, the second its total; the bar is each entry's share of it. `pics` is a symbolic link, `sparse.img` a 100 MiB file with no data in it: it uses no disk space.)

## Using it
```text
nkdu [options] [DIR]        (default: the current directory)
```
| Option | Meaning |
|---|---|
| `-x`, `--one-file-system` | stay on DIR's file system: mount points below it (another disk, `/proc`, a USB stick) are not counted and not entered |
| `-s`, `--skip-hidden` | leave out names starting with `.` (by default they are counted, like `du`: otherwise the totals would hide them) |
| `-e`, `--exclude=GLOB` | leave out names matching GLOB (`-e '*.o' -e node_modules`; up to 64 times). The pattern is matched against the name, not the path, with [[glob_match]]. What it matches is not counted and not entered |
| `-j`, `--jobs=N` | read with N threads (default: one per CPU) |
| `--apparent-size` | count the bytes in the files (`st_size`) instead of the disk space they use |
| `-o`, `--output=FILE` | no screen: write the report to FILE (`-` for standard output) |
| `-a`, `--all` | with `-o`: a line for every file too, not only for directories |
| `-h`, `--help` | the help |

**Sizes** are the disk space really used: `st_blocks` × 512, as `du` counts. A sparse file counts only its blocks with data, a tiny file a whole block (4 KiB on most file systems); `--apparent-size` gives the bytes instead. A directory's size includes its own blocks. **Items** are the entries below a directory, of any kind, at any depth.

**Hard links** (one file with several names) count once: under the name whose path comes first in byte order; the other names count 0 and are marked `H`. That choice does not depend on the order in which the threads happen to find the names, so the report is the same every run. (`du` counts the name it meets first.) **Symbolic links** are counted as links (a few bytes, usually no blocks) and never followed, except DIR itself: `nkdu ~/link-to-a-dir` looks at the directory it points to.

The report has one line per directory (with `-a` per entry): size in bytes, items, path, separated by tabs, biggest first, then by path:

```text
$ cd demo && nkdu -o -
5529600	13	.
4202496	4	./photos
4202496	2	./photos/2024
823296	3	./src
802816	1	./src/build
503808	1	./.cache
$ nkdu -e '*.o' -s -o -
4222976	10	.
4202496	4	./photos
4202496	2	./photos/2024
20480	2	./src
0	0	./src/build
$ nkdu -a --apparent-size -o - | head -4
110378106	13	.
104857600	0	./sparse.img
4200160	4	./photos
4200080	2	./photos/2024
```

A directory that cannot be read is reported on stderr (`nkdu: ./private: Permission denied`), counted with its own size and marked `!`; everything else is still read, and the exit status is 1. A DIR that does not exist or is not a directory: the reason and exit status 1; a bad option: the reason, the usage line and exit status 2.

```text
$ nkdu -j
nkdu: option -j needs a value
usage: nkdu [options] [DIR]   (nkdu -h: help)
$ nkdu -o - /nonexistent
nkdu: /nonexistent: No such file or directory
```

### The screen

| Key | Action |
|---|---|
| ↑ ↓, `k` `j`, PgUp PgDn, Home End | choose an entry |
| → or Enter | open the directory |
| ← or Backspace | back up (the directory you came from stays selected) |
| `s` | sort by name / by size |
| `g` | the graph: bar, percentage, both |
| `d` | delete the entry, after a question |
| `q` | quit |

The mark in the first column: `!` could not be read, `.` something below could not be read, `H` a hard link counted under another name, `@` a symbolic link. While the tree is read, a progress line shows the entries counted so far and the directory just found (only on a terminal; it is cleared before the screen opens). The screen works down to about 40x10 (the graph gets shorter, then goes), and follows the window when it is resized.

**Deleting.** `d` asks first, on the bottom line, and only `y` deletes:

```text
 Delete .cache/ and all in it (1 entry, 492.0 KiB)? y/N
```
then
```text
 .
 Total 4.8 MiB, 11 items  (by size)
    4.0 MiB [########  ] photos/
  804.0 KiB [##        ] src/
@       0 B [          ] pics
        0 B [          ] sparse.img





 Deleted .cache: 492.0 KiB freed.
```
The totals of every directory above go down at once; nothing is read again. What `d` does, and what it refuses:
- Only entries of the tree shown can be chosen; the top itself cannot.
- Just before, the entry is looked at again (`fstatat` without following links): if it is no longer the same file or directory (device and inode), nothing is done: `X has changed since the scan: not deleted.`
- A directory is deleted like `rm -r`, by [[remove_tree]]: it never follows symbolic links (a link is removed, not what it points to), removes each entry relative to the directory it is in, and with `REMOVE_XDEV` never enters a directory on another file system (a mount point), so it and those above it stay.
- If something cannot be removed (no permission), the rest is still removed, the bottom line says why (`Could not delete all of x: Permission denied (1 not removed; 72.0 KiB freed).`), and that directory is read again from the disk, so the screen shows what is really left.

## Building and running
```sh
nkbuild apps/nkdu
apps/nkdu/build/nkdu ~
apps/nkdu/build/nkdu -x -o - / | head      # the biggest directories of the root file system
```
`make install` installs it as the command `nkdu` (it needs ncurses, like [[Application - view|view]]).

`make test` (see [[Running the Tests]]) checks it in four ways. The report is compared with a **Python model** (`tests/nkdu/model.py`, which computes the same thing with `os.lstat`) on 40 random trees with sparse files, hard links inside and across directories, symbolic links to files and directories, hidden and odd names, sometimes an unreadable directory, and random options (`-a`, `--apparent-size`, `-s`, `-e`, `-j`): the report, the error lines and the exit status must be identical. `-x` is compared with the model on `/dev`, which has mount points (`/dev/pts`, `/dev/shm`). The **screen** is driven in a private tmux session: opening, going up, sorting, the graph styles, deleting with `y` and refusing with `n` (then the files must really be gone and the total on the screen must equal a new report's), a 40x10 window and a resize; then an unreadable directory and a delete that fails half-way. And `nklint` must find nothing in the sources, struct-field sizes included.

## How it is organised
```text
apps/nkdu/
  nkproject             name = nkdu, sources = src/*.asm, include = include
  include/nkdu.inc      the layers, struc KStat (struct stat), struc Node, flags, externs
  src/scan.asm          the scan (callback, hard links, progress), totals, paths, sorting
  src/delete.asm        check the entry is unchanged, then remove_tree
  src/ui.asm            the screen and the keys
  src/main.asm          options, the start, the -o report, human sizes
```

## The tree in memory
Every entry is a `Node`: parent, size, items, device and inode, type, flags, a [[vec.inc|Vec]] of child pointers for a directory, and the name in the same heap block, right after the struct ([[mem_alloc_zero]] of `Node_size` + the name's length). The top's name is DIR as given, so a node's path is its parent's path, a `/`, and its name (`node_path`); that gives back exactly the paths the walk reported.

After the scan, `tree_totals` adds sizes and item counts from the bottom up (a recursive [[proc]]; the depth is limited by the walk anyway) and marks every directory above an unreadable one with `F_SUBERR`.

## The scan: scan.asm
[[dir_walk_parallel]] reads directories on all cores and calls `on_entry(path, type, depth, context, entry)` on several threads at once. The walk entry ([[dir_walk#The walk entry]]) gives it the entry's name, the directory the walk has open, and the parent directory's node:
1. **Filters** (`-s`, `-e`) on the entry's `.name`: `WALK_SKIP`, so a directory left out is not entered.
2. **`fstatat(entry.dirfd, entry.name, AT_SYMLINK_NOFOLLOW)`**, relative to the directory the walk has open (no second lookup of the whole path), into a `struct stat` that is a [[local]] (one per call, on that thread's stack). `-x` compares `st_dev` with the top's.
3. **A new node** ([[mem_alloc]] is thread-safe).
4. **Its parent** is the entry's `.parent`: the node that the directory's own call stored in its `.data`. The node is added to the parent's children ([[vec_push]]) **without a lock**: all entries of one directory are reported by the one thread that reads it, and the parent's node was stored before the directory was queued for that thread. A directory stores its own node in `.data` for its entries, and when it cannot be read, its error call finds the node there to mark it.
5. **Counts** are [[atomic_inc]]s.
6. **Hard links**: a file with `st_nlink` > 1 is looked up in the `links` map by a 16-byte key, device and inode ([[map_slotn]]: keys are bytes, not only text), under a [[mutex_lock|mutex]], the only one of the scan. The first name found is stored with a copy of its path; a later name with a smaller path takes the size over, any other counts 0.

(An earlier version got only the path: it kept a map from every directory's path to its node under one global lock and stat'ed every entry by its full path. With the walk entry, `nkdu -o /dev/null /usr/share` (645,000 entries, warm cache, 12 threads) went from about 690 to 515 ms, the report stayed byte for byte the same, and the program lost 90 lines.)

**Progress.** The walk runs in its own thread ([[thread_start]]), so the main thread is free: every 100 ms ([[sleep_ms]]) it prints `nkdu: 166101 entries  /usr/share/locale/nb/...` over the previous line (the directory found last: the scan stores its node, the progress thread builds its path from the parents), the path shortened from the left to fit the terminal ([[term_size]]), then [[thread_join]]. An error line clears the progress line first, so the two never mix.

## Deleting: delete.asm
`delete_node` looks at the entry once more (device and inode, see above), then calls [[remove_tree]] with `REMOVE_XDEV`: everything below is removed relative to the directory it is in, links are never followed, a mount point is not entered (`-EXDEV`), a failure does not stop the rest. Its results are the message: `rax`, the first failure, and `rdx`, how many entries stayed.

## The screen: ui.asm
Like [[Application - view|view]]: [[curses_start]], then a loop of "draw everything, read a key" ([[curses_key]]); `KEY_RESIZE` needs no code, since every draw reads the size with [[curses_size]]. Names are drawn with `put_text`, which counts columns with [[utf8_decode]] and [[char_width]] (Japanese names take two columns per character) and stops at the edge; the path in the top line is cut from the left (`...ocale/nb`) so the end stays visible. The selected row is drawn in reverse video and padded with spaces to the edge (`clrtoeol` would clear it in the normal colors). Sorting is [[vec_sort]] of the current directory's children, when it is opened or `s` is pressed; the selected entry stays selected.

## Things worth copying
- **Let the walk carry the structure.** Each directory's node travels with the walk (`.data` → `.parent`), so the tree is built without looking anything up and without a lock; only the hard-link map, shared by all directories, needs one.
- **Make results independent of the thread order** (the hard-link rule), or tests cannot compare them.
- **Read again before you delete.** The tree in memory can be minutes old; device and inode must still match.
- **A struct for `struct stat`** with the real field sizes (`struc KStat` in `nkdu.inc`) lets [[nklint]] check every access; a `local` buffer for it needs a number, so `KSTAT_BYTES` is a `%define`, checked against `KStat_size` by an `equ` that divides by zero if they ever differ.

## See also
- [[dir_walk_parallel]], [[Recipe - Walk a Directory Tree]], [[Recipe - Use All CPU Cores]]
- [[Application - dupes]] (the same walk, to find duplicate files), [[Application - view]] (the ncurses model)
