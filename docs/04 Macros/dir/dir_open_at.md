---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# dir_open_at

Open a directory by a name relative to another open directory: `rax` = a handle for [[dir_next]], or `-errno` (C's `fdopendir(openat(...))`).

## Syntax
```nasm
dir_open_at DIRFD, NAME
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DIRFD` | file descriptor of an open directory, often `qword [H + NkDir.fd]` of another handle; `AT_FDCWD` for the current directory | register, immediate, `qword [mem]` |
| `NAME` | address of the name or relative path (an absolute path ignores `DIRFD`) | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = handle, or `-errno` as for [[dir_open]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; dir_open_at.asm - count this program's open file descriptors
%include "dir.inc"
%include "fmt.inc"

section .text
global _start
_start:
    dir_open "/proc/self"
    or_die "dir_open"
    mov rbx, rax
    dir_open_at qword [rbx + NkDir.fd], "fd"    ; /proc/self/fd, relative
    or_die "dir_open_at"
    mov r12, rax
    xor r13d, r13d
.next:
    dir_next r12
    test rax, rax
    jz .end
    inc r13
    jmp .next
.end:
    print "open file descriptors: %d\n", r13   ; 0, 1, 2 and the two handles
    dir_close r12
    dir_close rbx
    sys_exit 0
```
```text
open file descriptors: 5
```

## Notes
- Useful right after [[dir_next]] returned a subdirectory: open it by its name, through the parent's descriptor, without joining paths. Names longer than `PATH_MAX` in total still work this way.
- `dir_open PATH` is the same as `dir_open_at AT_FDCWD, PATH`.
- Close each handle with [[dir_close]]; closing the parent first is allowed (the new handle has its own descriptor).

## Under the hood
```nasm
    push DIRFD
    push NAME
    pop rsi
    pop rdi
    call nk_dir_open_at
```
`openat(DIRFD, NAME, O_RDONLY | O_DIRECTORY | O_CLOEXEC)`, then an `NkDir` block from the heap, as in [[dir_open]].

## See also
- [[dir_open]], [[dir_next]], [[dir_close]]
- [[sys_openat]], [[sys_fstatat]]
- [[dir.inc]]
