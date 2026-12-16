---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# dir_open

Open a directory to read its entries one by one with [[dir_next]]: `rax` = a handle, or `-errno` (C's `opendir`).

## Syntax
```nasm
dir_open PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of the directory's path (NUL-terminated) | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = handle: the address of an `NkDir` block. Keep it in rbx or r12–r15 (or memory): every other macro call clobbers rax.
- `rax` = `-errno` on failure: `-ENOENT` (no such path), `-ENOTDIR` (not a directory), `-EACCES` (no permission), `-EMFILE` (too many open files), `-ENOMEM` (no memory for the handle). Test it with [[jerr]] or `or_die`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; dir_open.asm - count the files and directories in a directory
%include "dir.inc"
%include "file.inc"
%include "fmt.inc"

cstr demo, "/tmp/nk_dir_open_demo"

section .text
global _start
_start:
    sys_mkdir demo, 0700o               ; a small directory to look at
    write_file "/tmp/nk_dir_open_demo/a.txt", demo, 4
    write_file "/tmp/nk_dir_open_demo/b.txt", demo, 4
    sys_mkdir "/tmp/nk_dir_open_demo/sub", 0700o

    dir_open demo
    or_die "dir_open"
    mov rbx, rax                        ; the handle
    xor r12d, r12d                      ; files
    xor r13d, r13d                      ; directories
.next:
    dir_next rbx
    test rax, rax
    jz .end                             ; 0: no more entries
    .if rdx == DT_DIR
        inc r13
    .else
        inc r12
    .endif
    jmp .next
.end:
    dir_close rbx
    print "%d files, %d directories\n", r12, r13

    dir_open "/tmp/nk_nothing_here"     ; an error comes back as -errno
    .if rax < 0
        eprint_errno
        eprint "\n"
    .endif

    sys_unlink "/tmp/nk_dir_open_demo/a.txt"
    sys_unlink "/tmp/nk_dir_open_demo/b.txt"
    sys_rmdir "/tmp/nk_dir_open_demo/sub"
    sys_rmdir demo
    sys_exit 0
```
```text
2 files, 1 directories
No such file or directory
```

## Notes
- **Always [[dir_close]] the handle.** It holds a file descriptor and about 32 KiB of heap memory.
- A symbolic link to a directory is followed (`dir_open "/proc/self"` opens the process's directory). [[dir_walk]] does not follow links.
- The handle's file descriptor is at `[H + NkDir.fd]`: use it with `sys_fstatat`, `sys_openat` or [[dir_open_at]] to work with the entries by name, without building paths.
- To walk a whole tree, use [[dir_walk]] instead of nesting `dir_open` loops.
- The descriptor is opened with `O_CLOEXEC`: a program started with `sys_execve` does not inherit it.

## Under the hood
```nasm
    push PATH
    pop rdi
    call nk_dir_open
```
[[nk_dir_open]] does `openat(AT_FDCWD, PATH, O_RDONLY | O_DIRECTORY | O_CLOEXEC)` and takes the handle from the kit's heap ([[mem_alloc]]):

```text
NkDir:  .fd   qword   the directory's file descriptor
        .pos  qword   next record in .buf
        .len  qword   bytes of records in .buf
        .buf  32768 bytes for getdents64 (NK_DIR_BUFSZ)
```

## See also
- [[dir_next]], [[dir_close]], [[dir_open_at]], [[dir_walk]]
- [[sys_getdents64]]: what it uses
- [[dir.inc]], [[Recipe - Walk a Directory Tree]]
