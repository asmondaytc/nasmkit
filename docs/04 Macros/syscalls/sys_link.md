---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_link

Give an existing file a second name (a *hard link*). Both names then refer to the same file: same contents, same inode; the file's data is freed only when its last name is removed.

**Syscall:** number 86 (`SYS_link`) · `man 2 link` · `int link(const char *oldpath, const char *newpath);`

## Syntax
```nasm
sys_link EXISTING, NEWPATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `EXISTING` | the file that gets another name (NUL-terminated path) | label, register, string literal |
| `NEWPATH` | the new name; must not exist yet | label, register, string literal |

## Result
- `rax` = 0 on success.
- `rax` = `-EEXIST` (-17) if `NEWPATH` exists, `-EXDEV` (-18) if the two paths are on different file systems, `-EPERM` (-1) for a directory, `-ENOENT` (-2) if `EXISTING` does not exist. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
; ln.asm - sys_link: a second name for a file
%include "fmt.inc"
%include "file.inc"

section .bss
stat_a: resb STAT_SIZE
stat_b: resb STAT_SIZE

section .text
global _start
_start:
    write_file "a.txt", "one file, two names\n", 20
    or_die "write a.txt"
    sys_link "a.txt", "b.txt"
    or_die "link"
    sys_link "a.txt", "b.txt"           ; the new name exists already
    mov rbx, rax
    print "linking again: %d (-EEXIST)\n", rbx
    sys_stat "a.txt", stat_a
    sys_stat "b.txt", stat_b
    mov rax, [stat_a + 8]                  ; st_ino
    .if rax == qword [stat_b + 8]
        print "a.txt and b.txt are the same file (inode %d)\n", rax
    .endif
    sys_unlink "a.txt"
    sys_unlink "b.txt"
    sys_exit 0
```
```text
linking again: -17 (-EEXIST)
a.txt and b.txt are the same file (inode 1183372)
```
(The inode number differs from machine to machine.)

## Notes
- A hard link is not a copy: writing through one name changes the file seen through the other. To *replace* a file with a link (as [[Application - dupes]] does with `-L`), link to a temporary name in the same folder and [[sys_rename]] it over the old name: the rename is atomic, so the old name never disappears.
- Directories cannot be hard-linked, and both names must be on the same file system (`-EXDEV`); [[sys_symlink]] has neither limit.
- [[sys_unlink]] removes one name; the file is gone when no name (and no open file descriptor) is left. `st_nlink` in [[sys_stat]] counts the names.

## Under the hood
```nasm
    sys SYS_link, EXISTING, NEWPATH
```

## See also
- [[sys_unlink]], [[sys_rename]], [[sys_symlink]], [[sys_stat]]
