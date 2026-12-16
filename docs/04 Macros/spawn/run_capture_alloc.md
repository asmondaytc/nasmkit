---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# run_capture_alloc

Run a program and catch **all** of its standard output in a heap block that grows as needed: `rdx` = the block (NUL-terminated), `rcx` = its length. Free it with [[mem_free]].

## Syntax
```nasm
run_capture_alloc ARGV [, INPUT, INLEN]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ARGV` | address of an array of string pointers ending with a 0 pointer; `ARGV[0]` is the program (searched in `PATH` if it has no `/`) | label (e.g. from [[def_argv]]), register, `qword [mem]` |
| `INPUT` | optional: bytes to send to its stdin; 0 (default) = it reads your stdin | label, `"literal"`, register, `qword [mem]` |
| `INLEN` | optional: how many bytes | immediate, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable).
- `rdx` = a [[mem_alloc]] block holding the output, with a 0 byte after it; `rcx` = the output's length.
- When `rax` < 0 (could not start, or `-ENOMEM`), `rdx` = 0 and nothing needs freeing.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; run_capture_alloc.asm - all of the output, however long
%include "spawn.inc"
%include "fmt.inc"
%include "heap.inc"

def_argv numbers, "seq", "1", "100000"

section .text
global _start
_start:
    run_capture_alloc numbers
    jerr .failed
    mov rbx, rdx                    ; the block (NUL-terminated)
    mov r12, rcx                    ; its length
    xor r13d, r13d                  ; count the lines
    xor ecx, ecx
.count:
    cmp rcx, r12
    jae .counted
    cmp byte [rbx + rcx], 10
    jne .next
    inc r13
.next:
    inc rcx
    jmp .count
.counted:
    lea rax, [rbx + r12 - 7]        ; the last line: "100000\n"
    print "%d bytes, %d lines, the last: %s", r12, r13, rax
    mem_free rbx
    sys_exit 0
.failed:
    die "seq"
```
```text
588895 bytes, 100000 lines, the last: 100000
```

## Notes
- The block starts at 4 KiB and doubles when less than 1 KiB is free (big blocks grow with `mremap`, without copying). If memory runs out, the rest of the output is read and dropped, the program is waited for, and `rax` = `-ENOMEM`.
- `rcx` is the true length; the output may itself contain 0 bytes, so prefer `rcx` to [[strlen]].
- Everything in [[run_capture]]'s notes applies (stderr not captured, input fed while reading, end-of-file rule).
- Uses [[heap.inc]]'s allocator, so in a `main` program free the block with [[mem_free]], not libc's `free`.

## Under the hood
```nasm
    push ARGV
    push INPUT
    push INLEN
    pop rdx
    pop rsi
    pop rdi
    call nk_run_capture_alloc   ; the same loop as nk_run_capture, growing with nk_mem_realloc
```

## See also
- [[run_capture]], [[mem_free]]
- [[spawn.inc]]
