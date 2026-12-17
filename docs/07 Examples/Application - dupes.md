---
tags: [example, application]
---
# Application - dupes

A duplicate-file finder in about 2000 lines over five source files and a header: it walks folders, finds files with identical contents, reports them with the space they waste, and, if you ask, removes the extra copies by deleting them or by replacing them with hard links, by a rule or chosen by hand on a full screen. It shows how the layers fit together on a real job: [[dir_walk_parallel]] to collect files on all cores, [[vec_sort]] to narrow them down, [[xxh64_file]] to hash them, and [[mem_eq]] (SIMD) to compare them byte by byte.

```text
$ dupes ~/Pictures
3 identical files, 4.2 MiB each (8.4 MiB wasted):
  /home/you/Pictures/2024/IMG_0412.jpg
  /home/you/Pictures/backup/IMG_0412.jpg
  /home/you/Pictures/phone/IMG_0412 (1).jpg

2 identical files, 97.7 KiB each (97.7 KiB wasted):
  /home/you/Pictures/icons/logo.png
      also named /home/you/Pictures/logo.png (a hard link: the same file)
  /home/you/Pictures/old/logo.png

2 groups of identical files: 3 extra copies, 8.5 MiB wasted (1874 files compared).
```

Without `-D`, `-L` or `-i` it only **reports**: nothing is changed on disk.

## Using it
```text
dupes [options] [DIR|FILE ...]       (default: the current folder)
```
| Option | Meaning |
|---|---|
| `-m`, `--min-size=SIZE` | only files of at least SIZE bytes; suffixes `k`, `M`, `G`, `T` (`-m 1M`); default 1 |
| `-z`, `--empty` | include empty files (they are all identical to each other) |
| `-n`, `--name=GLOB` | only files whose name matches the pattern (`-n '*.jpg'`), as in [[glob_match]] |
| `-d`, `--depth=DEPTH` | go at most DEPTH folders down: `-d 0` only the files in the folders named |
| `-s`, `--skip-hidden` | skip hidden files and folders (names starting with `.`) |
| `-p`, `--porcelain` | machine-readable output: one line per file, `GROUP SIZE PATH` (no hard-link names, no summary) |
| `-q`, `--quiet` | only the summary line |
| `-v`, `--verbose` | also statistics on stderr: files, hard links, bytes read, errors |
| `-j`, `--jobs=N` | walk the folders, hash and compare with N threads (default: one per CPU; `-j 1`: one thread, and the folders are walked depth first with [[dir_walk]]: for a spinning hard disk, where reading many files at once makes the heads jump) |
| `--hash=H` | `xxh64` (default, fast) or `sha256` (slower; the same groups, since files are compared byte by byte anyway) |
| `-i`, `--interactive` | choose on a full screen which copies to delete or link (see *Choosing by hand*) |
| `-D`, `--delete` | delete the extra copies, keeping one file of each group (see *Removing copies*) |
| `-L`, `--link` | replace the extra copies with hard links to the file kept: the space is freed and every name stays |
| `-k`, `--keep=RULE` | which copy to keep: `oldest` (default: earliest modification time), `newest`, `shortest` (path), `first` (in path order) |
| `-K`, `--prefer=DIR` | prefer keeping copies inside DIR; the rule decides among those (up to 16 times) |
| `--dry-run` | show the plan and stop |
| `--yes` | do not ask (for scripts); the plan is still shown |
| `-h`, `--help` | the help below |

The options are read by [[opts.inc]], so they work the GNU way: anywhere among the folders, short ones together (`-sq`), values attached or not (`-m10k`, `-m 10k`, `--min-size=10k`, `--min-size 10k`), long names shortened while they stay unambiguous (`--min`), `--` before a folder whose name starts with `-`. Only one of `-D`, `-i`, `-L` may be given; `-p` and `-q` exclude each other and do not go with them; `-K`, `--dry-run` and `--yes` need one of them. A mistake is reported in one line with the usage line under it, exit status 2:

```text
$ dupes -D -L .
dupes: -D, -i and -L do not mix
usage: dupes [options] [DIR|FILE ...]   (dupes -h: help)
$ dupes -k largest -D .
dupes: option -k: 'largest' is not one of: oldest, newest, shortest, first
usage: dupes [options] [DIR|FILE ...]   (dupes -h: help)
```

```text
$ dupes -h
usage: dupes [options] [DIR|FILE ...]
Find files with identical contents below each DIR (default: the current
folder) and report them, most space wasted first.

Options:
  -m, --min-size=SIZE      only files of at least SIZE bytes (10k, 2M, 1G); default 1
  -z, --empty              include empty files (all empty files are identical)
  -n, --name=GLOB          only files whose name matches GLOB ('*.jpg', 'IMG_????.*')
  -d, --depth=DEPTH        go at most DEPTH folders down (0: only the files named
                           or those in the folders named)
  -s, --skip-hidden        skip hidden files and folders (names starting with '.')
  -p, --porcelain          machine-readable: one line per file, "GROUP SIZE PATH"
  -q, --quiet              only the summary
  -v, --verbose            also statistics on stderr (files, hard links, bytes read)
  -j, --jobs=N             hash and compare with N threads (default: one per CPU;
                           -j 1 for a spinning hard disk, where parallel reads seek)
      --hash=xxh64|sha256  xxh64 (default, fast) or sha256 (for comparison; same results)
  -D, --delete             delete the extra copies, keeping one file of each group
  -i, --interactive        choose on a full screen which copies to delete or link
  -L, --link               replace the extra copies with hard links to the one kept
                           (frees the space, every name stays; same file system only)
  -k, --keep=oldest|newest|shortest|first
                           which copy to keep (default oldest)
  -K, --prefer=DIR         prefer keeping copies inside DIR (up to 16 times)
      --dry-run            show the plan and stop
      --yes                do not ask (for scripts)
  -h, --help               show this help and exit

Without -D, -i or -L nothing is changed on disk. With them the plan is
always shown first, then you are asked (unless --yes). Just before a copy
is removed it is checked again: it must still be the same file, unchanged
since the scan, with the same bytes as the copy kept. Anything else is
left alone.
Files are compared by size, then by a hash of their start, then of all of
their contents, and finally byte by byte. Hard links count as one file.
Symbolic links are not followed.
Exit status: 0, 1 if a file or folder could not be read, 2 a bad option.
```


Groups come most-space-wasted first; inside a group, files are sorted by path. Exit status: 0, or 1 if some file or folder could not be read (it is reported on stderr and the rest is still searched), 2 for a bad option.

What counts as a file: regular files only. **Symbolic links are never followed** (a link to a file is not a copy of it). **Hard links** (several names for one file) count as one file, shown with `also named` under it: deleting one of those names would free nothing. A folder named twice, or a folder and a folder inside it, counts each file once.

## Removing copies

`-D` and `-L` always show the whole plan first, then ask on the terminal:

```text
$ dupes -D -K Backup ~/Pictures
Keeping the oldest copy (-k oldest), preferring copies in the -K folders.

3 identical files, 4.2 MiB each:
  keep    /home/you/Pictures/backup/IMG_0412.jpg
  delete  /home/you/Pictures/2024/IMG_0412.jpg
  delete  /home/you/Pictures/phone/IMG_0412 (1).jpg

Plan: delete 2 files (2 names), freeing 8.4 MiB.
Delete these 2 files? Type yes to go ahead: yes
Deleted 2 files (2 names), freed 8.4 MiB.
```

Only the word `yes` goes ahead; anything else, or no terminal at all (a pipe, cron), changes nothing unless `--yes` was given. `--dry-run` shows the plan and stops.

**What is removed:** for each group, one file is kept (all its names stay). Of every other copy, *all* its names in the folders searched are removed, because deleting one name of a hard-linked file would free nothing; if a copy has more names outside those folders, the plan says that no space is freed for it. `-L` replaces each name with a hard link to the kept file: it links the kept file to a temporary name in the same folder and renames that over the old name, which is atomic, so the name never disappears even if the program is stopped halfway. Hard links need both names on one file system; copies on another are left alone.

**The last check:** just before a copy is removed, it is checked again: the name must still be the same file (device, inode), unchanged since the scan (size, modification time to the nanosecond), and its bytes must still equal the file kept, compared in full. The file kept is checked too. Anything that changed is reported and left alone, everything else is still done, and the exit status is 1:

```text
dupes: ./Music/Album/01 Song.flac changed since the scan; its group is left alone
dupes: ./Backup/Photos/2024/IMG_0412.jpg: its contents differ from the copy kept now; left alone
dupes: ./Documents/report-final.txt: changed since the scan; left alone
Deleted 4 files (4 names), freed 477.4 KiB.
3 files were left alone: see the messages above.
```

Symbolic links that pointed to a deleted copy are left as they are (they then point to nothing); `dupes` never follows or changes them.

## Choosing by hand (-i)

`dupes -i` shows one group at a time:

```text
 dupes   group 2 of 5   3 identical files, 293.0 KiB each

  keep    ./Backup/Photos/2024/IMG_0412.jpg
> DELETE  ./Photos/2024/IMG_0412.jpg
  keep    ./Photos/phone/IMG_0412 (1).jpg



Marked: 1 to delete, 0 to link, about 293.0 KiB freed
↑↓ file  ←→ group  Space/u/d/l mark  a/A rule  o open  q done  Esc cancel
```

| Key | Action |
|---|---|
| ↑ ↓, `j` `k` | choose a file of the group |
| ← →, `n` `p`, PgUp PgDn | the previous / next group; `g` `G` the first / last |
| Space | keep → DELETE → LINK → keep |
| `u` `d` `l` | mark keep / delete / link |
| `a` | this group by the `-k`/`-K` rule: one copy kept, the others to delete |
| `A` | every group by the rule |
| `o` | open the file in its usual program (`xdg-open`), to look before deciding |
| `q`, Enter | done: on to the plan and the question |
| Esc | cancel: nothing is changed |

**Nothing is marked at the start**, so no key press can delete anything by accident, and one copy of each group always stays `keep`: marking the last one is refused with a message. Hard-link names (`also named`) follow their file. After `q` the screen closes and the same plan, question and last check as `-D`/`-L` follow; `--dry-run` and `--yes` work with `-i` too. A path too long for the window is shortened in the middle (`./Backu…24/IMG_0412.jpg`), so both the folder and the file name stay visible. After the window is resized, the next key press redraws it at the new size.

## Trying it on the test folder

`apps/dupes/make-testdir.py` builds `apps/dupes/testdir`, always with the same files and time stamps: three copies of a photo, a photo edited in its last byte (not a copy), a song with a hard link and a copy in Downloads, a report under three names, notes in a hidden folder, two files whose first 4 KiB are equal, empty files and a symbolic link:

```sh
python3 apps/dupes/make-testdir.py
cd apps/dupes/testdir
../build/dupes                       # the report: 5 groups, 7 extra copies, 1.9 MiB
../build/dupes -D --dry-run          # what -D would do (keeps the oldest)
../build/dupes -D -K Backup -k newest --dry-run
../build/dupes -L                    # asks, then links the copies
../build/dupes -i                    # choose by hand
python3 ../make-testdir.py           # back to the start
```

## How it finds duplicates

Reading every byte of every file would be slow, so it rules files out step by step, cheapest test first:

1. **Size.** Files of different sizes cannot be equal. After sorting all files by size ([[vec_sort]]), a file alone in its run of equal sizes is unique: most files are ruled out here without being opened.
2. **The first 4 KiB.** For files that share a size, the first 4096 bytes are hashed with [[xxh64_file]]. Different hashes: different files.
3. **The whole file.** Files that still match are hashed completely.
4. **Byte by byte.** Files with equal size and equal hashes are compared in 64 KiB blocks with [[mem_eq]]. A hash collision (two different files with the same 64-bit hash) is unlikely, but it can never cause a wrong report, and `-D`/`-L` rely on that.

Each step sorts the whole list by the key so far (state, size, first hash, full hash) and walks runs of equal keys; a file alone in its run is marked unique. It is the same idea as `fdupes` and `jdupes`.

## Using all cores

**The walk** runs on every CPU with [[dir_walk_parallel]]: several folders are read at once, and the callback (`on_entry`, which applies the options, `stat`s the file and adds it to the list) runs on several threads at the same time. So its `struct stat` is a [[local]] (one per call, on that thread's stack) instead of a buffer in `.bss`, and adding a `File` to the shared list and printing an error line both happen under one mutex (`scan_lock`): an error line with a long path is printed whole, never mixed with another thread's. The files are collected in a different order each run, which does not matter: every later step sorts them. With `-j 1` the folders are walked by [[dir_walk]] in one thread, depth first, as before.

The hashing and the byte comparisons run on every CPU ([[parallel_for]] from [[thread.inc]]): each step first collects its jobs (one per file to hash, one per run of files to compare), then the threads take them one at a time from a shared counter. Threads print nothing: a file that cannot be read keeps its error code in the file's entry, and the messages are printed in order after the step. Group numbers come from an atomic counter (gaps do not matter: the groups are sorted afterwards). The answer is the same with `-j 1` and `-j 12`; `make test` runs the model on random trees with all cores.

On the 6-core test machine (12 threads) it is about 2.3 times faster on many small files, 2.1 times on a mix, and 3.6 times on large files (see [[Benchmark - Assembly, C++ and Python]]; those numbers were measured while the folders were still walked by one thread). Walking on all threads as well brought a run over 40,000 small files from about 100 to 66 ms on the same machine (Ryzen 5 5600X), with the same output.

## How it is organised
```text
apps/dupes/
  nkproject
  include/dupes.inc    the layers, struc File (path, size, device, inode, time, hashes,
                       group), struc Group, states, externs
  src/scan.asm         the walk (dir_walk_parallel, or dir_walk for -j 1) and its callback:
                       options -n -s -d -m, fstatat into a struc Stat, one File per
                       file (under scan_lock)
  src/match.asm        hard links, the four steps, groups; sort comparisons
  src/act.asm          -D / -L: choosing the copy to keep, the plan, asking, the
                       last check and the removal
  src/ui.asm           -i: the full-screen chooser (term_ansi.inc: raw keys, the
                       alternate screen; drawn into a buffer, one write per screen)
  src/main.asm         the option table (opts.inc) and the checks it cannot express
                       (-D/-i/-L, -p/-q), the report, sizes like "4.2 MiB"
                       (fmt_size)
```
The result of `match_files` is kept apart from the report: a list of groups, each pointing at its files (sorted by group, then path). The delete mode (`act.asm`) and the chooser (`ui.asm`) work on that list.

## How it is tested
- `tests/dupes/model.py` builds random trees full of traps: files of equal size that differ only in their last byte, files whose first 4 KiB are equal, empty files, hard links, symbolic links, hidden files, an unreadable file, names with spaces, `*` and UTF-8, and random options. Python computes the groups from the files' bytes and their order; `dupes -p` must print exactly the same. `make test` runs 30 such trees; a finder that prints nothing is rejected on every tree that has duplicates.
- The same model runs `-D --yes` and `-L --yes` with a random keep rule on 20 trees each: in every group the right file must still be there with all its names, every name of the other copies must be gone (or, for `-L`, be the same file as the one kept), and every other file must be unchanged.
- `tests/dupes/race.py` runs `dupes -D` in a pseudo-terminal and, while it waits for `yes`, changes the bytes of a copy (keeping its size and time stamps), replaces another copy with a new file, and changes a file that was to be kept: those three must be left alone, the rest done, exit status 1.
- `tests/dupes/ui_check.sh` drives `dupes -i` through tmux on fresh copies of the test folder: marking, the rule (`a`, `A`), the refusal to un-keep the last copy, linking (`l`: the two names become one file), deleting a hard-linked file (all its names go), Esc (nothing changed), `--dry-run`, a 34-column window (no line wider than the window, paths shortened) and no terminal.
- The test folder's report and `--dry-run` plan are compared word for word, the dry run must change no byte, and without a terminal `-D` must change nothing.
- A fixed tree checks the human report word for word, overlapping folders, `-z`, the no-duplicates message, an unreadable folder (reported, exit 1, the rest still found), bad options and combinations (the message and exit 2), `-h`, and the long option names.
- A tree with 40 unreadable folders, walked by all threads: exactly 40 error lines, each whole, and the same report as `-j 1`.
- On `/usr/share/doc` of the development machine (59799 files) it found the same 2340 groups as a Python script using SHA-256.

## See also
- [[dir.inc]], [[hash.inc]], [[vec_sort]], [[opts.inc]], [[Recipe - Walk a Directory Tree]]
- [[Application - ff]]: the other `dir_walk` program
- [[dir_walk_parallel]], [[Recipe - Use All CPU Cores#Walking a tree on all cores]]
