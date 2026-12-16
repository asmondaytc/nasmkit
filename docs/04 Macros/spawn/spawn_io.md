---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# spawn_io

Start a program in the background, like [[spawn]], with file descriptors of your choice as its standard input, output and error: a file, a pipe, `/dev/null`, a socket.

## Syntax
```nasm
spawn_io ARGV, IN, OUT [, ERR]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ARGV` | address of an array of string pointers ending with a 0 pointer; `ARGV[0]` is the program (searched in `PATH` if it has no `/`) | label (e.g. from [[def_argv]]), register, `qword [mem]` |
| `IN` | descriptor that becomes the child's stdin (fd 0); -1 = the child shares yours | immediate, register, `qword [mem]` |
| `OUT` | the same for stdout (fd 1) | immediate, register, `qword [mem]` |
| `ERR` | optional, the same for stderr (fd 2); default -1 | immediate, register, `qword [mem]` |

## Result
- `rax` = the child's pid, or `-errno`. A bad descriptor gives `-EBADF`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; spawn_io.asm - run "ls /" with its output going into a file
%include "spawn.inc"
%include "fmt.inc"
%include "file.inc"

def_argv ls_root, "ls", "/"
cstr out_path, "/tmp/spawn_io_demo.txt"

section .text
global _start
_start:
    sys_open out_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644o
    or_die "open"
    mov rbx, rax                    ; the file
    spawn_io ls_root, -1, rbx       ; stdin: ours; stdout: the file
    or_die "spawn_io"
    mov r12, rax
    sys_close rbx                   ; the child has its own copy now
    wait_pid r12
    print "ls ended with %d\n", rax
    read_file out_path
    or_die "read_file"
    mov rbx, rax
    xor r12d, r12d                  ; count the names
.count:
    movzx eax, byte [rbx]
    test al, al
    jz .done
    cmp al, 10
    jne .next
    inc r12
.next:
    inc rbx
    jmp .count
.done:
    print "the file lists %d names\n", r12
    sys_exit 0
```
```text
ls ended with 0
the file lists 27 names
```

## Notes
- **Close your copy** of a descriptor you made for the child once it has started, as the example does with the file. For a pipe this is essential: the reader sees end-of-file only when *every* write end is closed, yours included.
- Make such descriptors with `O_CLOEXEC` (`open`) or `pipe2(fds, O_CLOEXEC)`: then only the child's fd 0/1/2 copies survive `execve`, and no other child inherits them by accident. `spawn_io` clears the flag on the copies it puts in place.
- Any arrangement works, including the awkward ones: `OUT` = 0 when your stdin is closed, the same descriptor for `OUT` and `ERR` (like `2>&1`), or swapping 0 and 1. Descriptors that sit on 0–2 are first moved out of the way, so placing one never overwrites another.
- Collect the child with [[wait_pid]].

## Under the hood
[[nk_spawn_io]] is the routine every other macro of [[spawn.inc]] is built on. See [[spawn.inc#How a program is started]].

## See also
- [[spawn]], [[wait_pid]], [[pipe_run]], [[run_capture]]
- [[spawn.inc]]
