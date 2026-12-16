---
tags: [macro, layer/debug]
layer: "[[debug.inc]]"
---
# assert

Check a condition at run time. If it is true nothing happens; if it is false the program prints `file:line: assertion failed: TEXT` and stops with `SIGABRT`.

## Syntax
```nasm
assert COND
assert COND, "TEXT"
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `COND` | a condition in exactly the syntax of [[if\|.if]]: `rax u< 10`, `qword [n] != 0`, `rbx > 0 && rbx < 100`, `!zero` … | see [[if\|.if]] |
| `TEXT` | optional message; without it the condition itself is printed | string literal |

## Result
- `COND` true: execution continues after the macro.
- `COND` false: `FILE:LINE: assertion failed: TEXT` on stderr, then the process is killed by `SIGABRT` (the shell prints `Aborted`, exit status 134; under gdb it stops right there).

## Registers
- **Clobbers:** only the flags (from the `cmp`/`test` of the condition) when the condition holds
- **Preserves:** all registers

## Example
```nasm
; asrt.asm - assert stops the program when a condition is false
%include "debug.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mov rbx, 7
    assert rbx u< 10, "index in range"
    assert rbx != 0
    print "both assertions held\n"
    assert rbx > 7
    print "not reached\n"
    sys_exit 0
```
```text
both assertions held
/home/you/asm/asrt.asm:12: assertion failed: rbx > 7
Aborted
$ echo $?
134
```

## Notes
- The condition is compiled like `.if`: memory on the left needs a size, operators need spaces, `<` is signed and `u<` unsigned. Mistakes stop the build with the same `fatal:` messages (see [[if|.if]]).
- Use `assert` for things that must never happen if the program is correct (an index in range, a pointer not 0). For errors that can happen (a missing file) use [[or_die]] or a real check.
- The registers you test must still hold what you think: library calls clobber `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`. The example keeps its value in `rbx` for that reason (see [[Clobbered Registers]]).
- Failure does not run the [[quit]]/[[term_raw]] clean-up: in a full-screen program, the terminal may need `reset` afterwards.

## Under the hood
```nasm
    ; assert rbx > 7  expands to (roughly):
    cmp rbx, 7
    jg .ok                       ; true: skip the failure call
    mov rdi, file                ; "…/asrt.asm"
    mov esi, 12                  ; __LINE__
    mov rdx, text                ; "rbx > 7"
    call nk_assert_fail          ; prints, then kill(getpid(), SIGABRT)
.ok:
```

## See also
- [[if|.if]] (condition syntax), [[dump_regs]]
- [[Error Handling]]
