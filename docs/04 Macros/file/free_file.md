---
tags: [macro, layer/file]
layer: "[[file.inc]]"
---
# free_file

Release the memory of a buffer returned by [[read_file]].

## Syntax
```nasm
free_file DATA
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DATA` | the exact pointer [[read_file]] returned in `rax` | register, `qword [mem]` |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- `rax` = 0 on success, or `-errno` from `munmap` (for example `-EINVAL`).
- The buffer is gone. Any pointer into it is now invalid; touching it crashes the program with a segmentation fault.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A loop that would leak memory without `free_file`:
```nasm
%include "syscalls.inc"
%include "io.inc"
%include "file.inc"

section .text
global _start
_start:
    mov r12, 1000               ; read the same file 1000 times
.again:
    read_file path
    or_die "read_file"
    mov rbx, rax
    ; ... use the data at rbx ...
    free_file rbx               ; the exact pointer read_file returned
    or_die "free_file"          ; rax = 0 on success
    dec r12
    jnz .again
    print_lit "done, no memory kept", 10
    sys_exit 0

section .rodata
path: db "/etc/passwd", 0
```
```text
done, no memory kept
```

## Notes
- **Pass the exact pointer.** `free_file` reads the buffer size from the 16-byte header just before `DATA`. A pointer into the middle of the data (a moved line cursor, `rax + 1`) makes it read data bytes as the size and unmap the wrong range, or fail.
- **Free once.** A second `free_file` on the same pointer reads the header from memory that no longer exists and crashes with SIGSEGV. Set your copy to 0 after freeing if that could happen.
- Only for [[read_file]] buffers. Memory from [[alloc_pages]] or [[sys_mmap]] is released with [[sys_munmap]] and its length; C `malloc` memory with `free`.
- At program exit the kernel frees everything. `free_file` matters in long-running programs and in loops over many files.

## Under the hood
```nasm
    push DATA
    pop rdi
    call nk_free_file     ; munmap(DATA - 16, [DATA - 16])
```
See [[nk_free_file]] and the header layout in [[read_file#Under the hood]].

## See also
- [[read_file]]
- [[sys_munmap]]
- [[Recipe - Allocate Memory]]
- [[file.inc]]
