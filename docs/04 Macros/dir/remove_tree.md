---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# remove_tree

Delete a file, or a directory and everything in it, like `rm -r`: never following a symbolic link, going on after a failure, and optionally staying on one file system (`rm -r --one-file-system`).

## Syntax
```nasm
remove_tree PATH
remove_tree PATH, FLAGS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | what to delete: a directory, a file, a link ... | label, register, `qword [mem]`, `"literal"` |
| `FLAGS` | 0 (left out), or `REMOVE_XDEV`: do not go into a directory on another file system | immediate, register, `qword [mem]` |

## Result
- `rax` = 0 when everything was removed, else `-errno` of the **first** failure (`-EACCES`, `-EXDEV`, `-EBUSY` ...).
- `rdx` = how many entries could not be removed (0 when `rax` = 0). A directory that stays only because something in it stayed is not counted again.
- Refused, with nothing done: `""`, `"/"` (any path of only slashes) and a path whose last part is `.` or `..` give `-EINVAL` and `rdx` = 0. A missing `PATH` gives `-ENOENT` and `rdx` = 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; rmtree.asm - make a small tree with a link out of it, then remove it
%include "dir.inc"
%include "file.inc"
%include "fmt.inc"

section .text
global _start

_start:
    sys_mkdir "/tmp/nk_rm", 0700o       ; /tmp/nk_rm/a/b/f.txt and a link
    sys_mkdir "/tmp/nk_rm/a", 0700o     ; to a file outside the tree
    sys_mkdir "/tmp/nk_rm/a/b", 0700o
    write_file "/tmp/nk_rm/a/b/f.txt", msg, 6
    write_file "/tmp/nk_keep.txt", msg, 6
    sys_symlink "/tmp/nk_keep.txt", "/tmp/nk_rm/a/keep-link"

    remove_tree "/tmp/nk_rm"
    mov rbx, rdx                        ; entries not removed
    print "remove_tree: %d, %d not removed\n", rax, rbx
    file_type "/tmp/nk_rm"
    print "/tmp/nk_rm now: %d (-ENOENT: gone)\n", rax
    file_size "/tmp/nk_keep.txt"
    print "what the link pointed to: %d bytes, still there\n", rax
    remove_tree ""
    print "remove_tree of an empty path: %d (-EINVAL: refused)\n", rax
    sys_unlink "/tmp/nk_keep.txt"
    sys_exit 0

section .rodata
msg: db "hello", 10
```
```text
remove_tree: 0, 0 not removed
/tmp/nk_rm now: -2 (-ENOENT: gone)
what the link pointed to: 6 bytes, still there
remove_tree of an empty path: -22 (-EINVAL: refused)
```

## Notes
- **Symbolic links are removed, never followed**, wherever they are, also `PATH` itself: `remove_tree "link"` and `remove_tree "link/"` both remove the link and leave the directory it points to alone (trailing slashes are ignored; `rm -r link/` would empty the directory). Hard links: only this name goes, the file stays under its other names.
- **Safe against swapped directories:** every directory is opened relative to its parent's descriptor with `O_NOFOLLOW`, and every entry is removed with `unlinkat` relative to the directory it is in, never by its full path. Someone who replaces a directory with a link while the tree is being removed cannot redirect the deletion outside the tree. Only the components of `PATH` itself are looked up normally.
- **It goes on after a failure**, like `rm -r`: an entry it may not remove (the directory it is in is read-only), a directory it may not read, are left; everything else goes, and the directories above what is left stay. Read `rax` for the first reason and `rdx` for how many. An unreadable but empty directory is simply removed.
- **`REMOVE_XDEV`** compares each directory's device with `PATH`'s (`fstatat`, not following links); a mount point is not entered and counted as `-EXDEV`, so it and the directories above it stay. Without it, the mounted file system is emptied as far as possible and the mount point itself fails with `-EBUSY`.
- **Limits** are [[dir_walk]]'s: paths of `PATH_MAX` bytes or more (`-ENAMETOOLONG`) and more than `NK_WALK_MAX_DEPTH` (512) levels (`-ELOOP`) are not reached; those parts stay and are counted.
- **Thread-safe** (no static data); one open descriptor per level.

## Under the hood
```nasm
    ; rdi = PATH, rsi = FLAGS
    call nk_remove_tree                 ; lib/dir.asm
```
[[nk_remove_tree]] checks and copies `PATH` (without trailing slashes), then runs [[dir_walk]] with `WALK_POST` and its own callback: a file, link, fifo ... is removed in its call with `unlinkat(entry.dirfd, entry.name, 0)`; a directory in its after call, once everything in it is done, with `unlinkat(entry.dirfd, entry.name, AT_REMOVEDIR)`. A directory's call stores the number of failures so far in its entry's `.data`, so its after call can tell an `ENOTEMPTY` caused by a failure below it (not counted again) from something new that appeared in it. [[Application - nkdu|nkdu]] deletes with it.

## See also
- [[dir_walk]] (`WALK_POST`, the walk entry), [[sys_unlinkat]], [[sys_rmdir]]
- [[Recipe - Walk a Directory Tree#Removing a tree]]
- [[dir.inc]]
