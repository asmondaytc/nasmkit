---
tags: [layer]
---
# args.inc

Command-line arguments and environment variables, for programs with or without libc.

```nasm
%include "args.inc"
_start:
    args_init               ; first line
    arg 1                   ; rax = first argument or 0
    env_get "HOME"          ; rax = value or 0
```

## When to use it
- Any program that reads its arguments or an environment variable. In a `_start` program the arguments are on the stack where the kernel put them; [[args_init]] records where, so you can get at them later from any function, after the stack has moved.
- In a libc program (`main`) [[args_init_main]] does the same from `main`'s registers.

## What it includes
- [[syscalls.inc]]. The routines are in `lib/args.asm` in `libnasmkit.a`, linked automatically; no libc needed.

## Macros
| Macro | What it does |
|---|---|
| [[args_init]] | first line of `_start`: record argc, argv, envp |
| [[args_init_main]] | first line of `main`: the same from `rdi`, `rsi`, `rdx` |
| [[arg]] `I` | `rax` = argument `I`, or 0 |
| [[env_get]] `NAME` | `rax` = value of variable `NAME`, or 0 |

## Data
| Symbol | Contents |
|---|---|
| `nk_argc` | qword: number of arguments (program name included) |
| `nk_argv` | pointer to the `argv` array |
| `nk_envp` | pointer to the environment array (`"NAME=value"` strings, 0 at the end) |

## Minimal program
```nasm
; args.asm - list the arguments and two environment variables
%include "args.inc"
%include "fmt.inc"

section .text
global _start
_start:
    args_init                   ; first line: before anything is pushed
    xor ebx, ebx
.next:
    arg rbx
    test rax, rax
    jz .env                     ; 0: no more arguments
    print "argv[%d] = %s\n", rbx, rax
    inc rbx
    jmp .next
.env:
    print "argc = %d\n", qword [nk_argc]
    env_get "LANG"
    print "LANG = %s\n", rax
    env_get "NO_SUCH_VARIABLE"
    print "NO_SUCH_VARIABLE -> %p\n", rax
    sys_exit 0
```
```text
$ LANG=en_US.UTF-8 ./build/args one "two words" 3
argv[0] = ./build/args
argv[1] = one
argv[2] = two words
argv[3] = 3
argc = 4
LANG = en_US.UTF-8
NO_SUCH_VARIABLE -> 0x0
```

## Notes
- [[args_init]] must come before anything is pushed; in `main`, [[args_init_main]] before `rdi`, `rsi`, `rdx` change.
- The names `env_get` (not `getenv`) and `arg` do not clash with libc functions, so `args.inc` can be used in C-library programs too.

## See also
- [[Program Entry - _start vs main]]: what the stack holds at `_start`
- [[Recipe - Process Command-Line Arguments]]
- [[opts.inc]]: options (`-v`, `--jobs=4`, `-h`) from a table, read with one call
- [[Application - todo]]: uses `arg` and `env_get "HOME"`
