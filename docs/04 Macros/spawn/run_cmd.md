---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# run_cmd

Run a command line given as one string: it is split into words with the shell's quoting rules (`'...'`, `"..."`, `\`), then run like [[run]]. No shell is started, so nothing else is special: no `$VAR`, no `*.c`, no `|`, `>` or `;`.

## Syntax
```nasm
run_cmd STRING
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STRING` | the command line, NUL-terminated | `"string literal"` (backquotes for `\n` and `\\`), label, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable).
- `rax` = `-EINVAL` if a quote is not closed or the line ends with a backslash; `-ENOENT` if the line has no words; `-ENOMEM` if the copy could not be allocated.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; run_cmd.asm - a command line as one string
%include "spawn.inc"
%include "fmt.inc"

section .text
global _start
_start:
    run_cmd "printf '[%s]\n' 'one word' two\ words three"
    print "status %d\n", rax
    run_cmd `printf '[%s]\n' "say \\"hi\\"" '$HOME' *.c`
    print "status %d\n", rax
    run_cmd "grep -q root /etc/passwd"
    print "grep status %d\n", rax
    run_cmd "echo 'no closing quote"
    print "unbalanced quote: %d\n", rax
    sys_exit 0
```
```text
[one word]
[two words]
[three]
status 0
[say "hi"]
[$HOME]
[*.c]
status 0
grep status 0
unbalanced quote: -22
```

## Notes
- **The splitting rules** are those of Python's `shlex.split` (and, for these characters, of a POSIX shell): blanks (space, tab, newline, CR) separate words; inside `'...'` everything is literal; inside `"..."` everything is literal except `\"` and `\\`; outside quotes `\x` is `x` (so `two\ words` is one word); quoted parts join the text they touch (`a'b c'd` = `ab cd`); `''` is an empty word. The test suite compares the result with `shlex.split` on 3000+ lines. One difference from `sh`: inside `"..."` a backslash before `$` or a backquote is kept (`"\$x"` gives `\$x`), because there is no `$` expansion to protect against.
- `*`, `?`, `$`, `~`, `|`, `>`, `<`, `;`, `&`, `#` are ordinary characters. If you need them, use [[run_shell]] (and then quote any user input yourself), or build the argv array directly.
- **Safe with untrusted words in the string?** Only if you quote them: `run_cmd` is not a shell, so nothing can run a second command, but spaces or quotes in a file name change how the line splits. For names from outside, prefer an argv array ([[def_argv]] or your own in `.bss`).
- The string is not changed; the words go into a heap block that `run_cmd` frees. [[cmd_split]] gives you that block if you want the words.

## Under the hood
```nasm
    push STRING
    pop rdi
    call nk_run_cmd      ; nk_cmd_split, nk_run, nk_mem_free
```
[[nk_cmd_split]] allocates one block with room for `len/2 + 2` pointers and `len + 1` bytes of text, and walks the string once with four states (between words, plain, `'...'`, `"..."`).

## See also
- [[cmd_split]], [[run]], [[run_shell]]
- [[spawn.inc]]
