---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# cmd_split

Split a command line into words with the shell's quoting rules and make an argv array of them: `rax` = the array (one heap block, free it with [[mem_free]]), `rdx` = the number of words.

## Syntax
```nasm
cmd_split STRING
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STRING` | the line, NUL-terminated (not changed) | `"string literal"`, label, register, `qword [mem]` |

## Result
- `rax` = address of the array: `rdx` pointers to NUL-terminated words, then a 0 pointer. One [[mem_alloc]] block holds the array and the text.
- `rdx` = number of words (0 for an empty or blank line: then the array is just the 0 pointer).
- `rax` = `-EINVAL` if a quote is not closed or the line ends with a backslash; `-ENOMEM` if out of memory. Nothing to free then.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; cmd_split.asm - split a command line into words like the shell
%include "spawn.inc"
%include "fmt.inc"
%include "heap.inc"

section .text
global _start
_start:
    cmd_split `cp -v "My File.txt" 'it''s here'/ back\\ up`
    jerr .bad
    mov rbx, rax                    ; the argv array
    print "%d words:\n", rdx
    mov r12, rbx
.word:
    mov rax, [r12]
    test rax, rax
    jz .done
    print "  [%s]\n", rax
    add r12, 8
    jmp .word
.done:
    mem_free rbx                    ; one block: array and text
    cmd_split "echo 'oops"
    print "unbalanced: %d (-EINVAL = %d)\n", rax, -EINVAL
    sys_exit 0
.bad:
    die "cmd_split"
```
```text
5 words:
  [cp]
  [-v]
  [My File.txt]
  [its here/]
  [back up]
unbalanced: -22 (-EINVAL = -22)
```

## Notes
- The rules (the same as [[run_cmd]] and Python's `shlex.split`): blanks separate words; `'...'` is literal; in `"..."` only `\"` and `\\` are special; outside quotes a backslash makes the next character ordinary; quoted parts join the text they touch; `''` is an empty word. `$`, `*`, `|`, `>`, `;`, `#` are ordinary characters. 3000+ lines are compared with `shlex.split` in the test suite.
- The result is a ready `ARGV` for [[run]], [[spawn]] or [[run_capture]]; [[run_cmd]] is `cmd_split` + [[run]] + [[mem_free]].
- Useful on its own for reading commands from a file or a prompt (a small shell, a config file with quoted values).

## Under the hood
```nasm
    push STRING
    pop rdi
    call nk_cmd_split
```

## See also
- [[run_cmd]], [[next_token]] (simple splitting at fixed delimiters)
- [[spawn.inc]]
