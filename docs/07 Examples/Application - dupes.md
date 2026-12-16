---
tags: [example, application]
---
# Application - dupes

A duplicate-file finder in about 800 lines over three source files: it walks folders, finds files with identical contents, and reports them with the space they waste. It shows how the layers fit together on a real job: [[dir_walk]] to collect files, [[vec_sort]] to narrow them down, [[xxh64_file]] to hash them, and [[mem_eq]] (SIMD) to compare them byte by byte.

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

This first version only **reports**: nothing is changed on disk. Deleting copies (with a mandatory dry run, and rules for which copy to keep) and a full-screen chooser are planned next.

## Using it
```text
dupes [options] [DIR|FILE ...]       (default: the current folder)
```
| Option | Meaning |
|---|---|
| `-m SIZE` | only files of at least SIZE bytes; `k`, `M`, `G` suffixes (`-m 1M`); default 1 |
| `-z` | include empty files (they are all identical to each other) |
| `-n GLOB` | only files whose name matches the pattern (`-n '*.jpg'`), as in [[glob_match]] |
| `-d DEPTH` | go at most DEPTH folders down: `-d 0` only the files in the folders named |
| `-s` | skip hidden files and folders (names starting with `.`) |
| `-p` | machine-readable output: one line per file, `GROUP SIZE PATH` (no hard-link names, no summary) |
| `-q` | only the summary line |
| `-v` | also statistics on stderr: files, hard links, bytes read, errors |

Groups come most-space-wasted first; inside a group, files are sorted by path. Exit status: 0, or 1 if some file or folder could not be read (it is reported on stderr and the rest is still searched), 2 for a bad option.

What counts as a file: regular files only. **Symbolic links are never followed** (a link to a file is not a copy of it). **Hard links** (several names for one file) count as one file, shown with `also named` under it: deleting one of those names would free nothing. A folder named twice, or a folder and a folder inside it, counts each file once.

## How it finds duplicates

Reading every byte of every file would be slow, so it rules files out step by step, cheapest test first:

1. **Size.** Files of different sizes cannot be equal. After sorting all files by size ([[vec_sort]]), a file alone in its run of equal sizes is unique: most files are ruled out here without being opened.
2. **The first 4 KiB.** For files that share a size, the first 4096 bytes are hashed with [[xxh64_file]]. Different hashes: different files.
3. **The whole file.** Files that still match are hashed completely.
4. **Byte by byte.** Files with equal size and equal hashes are compared in 64 KiB blocks with [[mem_eq]]. A hash collision (two different files with the same 64-bit hash) is unlikely, but it can never cause a wrong report, and the delete mode will rely on that.

Each step sorts the whole list by the key so far (state, size, first hash, full hash) and walks runs of equal keys; a file alone in its run is marked unique. It is the same idea as `fdupes` and `jdupes`.

## How it is organised
```text
apps/dupes/
  nkproject
  include/dupes.inc    the layers, struc File (path, size, device, inode, time, hashes,
                       group), struc Group, states, externs
  src/scan.asm         dir_walk callback: options -n -s -d -m, fstatat, one File per file
  src/match.asm        hard links, the four steps, groups; sort comparisons
  src/main.asm         options, the report, sizes like "4.2 MiB"
```
The result of `match_files` is kept apart from the report: a list of groups, each pointing at its files (sorted by group, then path). The delete mode and the chooser will work on that list.

## How it is tested
- `tests/dupes/model.py` builds random trees full of traps: files of equal size that differ only in their last byte, files whose first 4 KiB are equal, empty files, hard links, symbolic links, hidden files, an unreadable file, names with spaces, `*` and UTF-8, and random options. Python computes the groups from the files' bytes and their order; `dupes -p` must print exactly the same. `make test` runs 30 such trees; a finder that prints nothing is rejected on every tree that has duplicates.
- A fixed tree checks the human report word for word, overlapping folders, `-z`, the no-duplicates message, an unreadable folder (reported, exit 1, the rest still found) and bad options.
- On `/usr/share/doc` of the development machine (59799 files) it found the same 2340 groups as a Python script using SHA-256.

## See also
- [[dir.inc]], [[hash.inc]], [[vec_sort]], [[Recipe - Walk a Directory Tree]]
- [[Application - ff]]: the other `dir_walk` program
