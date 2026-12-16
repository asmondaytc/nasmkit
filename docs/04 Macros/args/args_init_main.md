---
tags: [macro, layer/args]
layer: "[[args.inc]]"
---
# args_init_main

Record `argc`, `argv` and the environment in a C-library program, from the three arguments `main` receives. Put it first in `main`, while `rdi`, `rsi` and `rdx` still hold them.

## Syntax
```nasm
proc main
    args_init_main
```

## Parameters
None written; it uses the registers as `main` received them:

| Register | Holds (C) |
|---|---|
| `edi` | `int argc` |
| `rsi` | `char **argv` |
| `rdx` | `char **envp` (glibc passes it as a third argument) |

## Result
Sets `nk_argc`, `nk_argv`, `nk_envp` like [[args_init]].

## Registers
- **Clobbers:** nothing that matters: `rdi` becomes `argc` sign-extended to 64 bits (the same number)
- **Preserves:** rsi, rdx and everything else; you can still use `argc`/`argv` in `rdi`/`rsi` afterwards

## Example
```nasm
; argsmain.asm - args_init_main in a C-library program
%include "proc.inc"
%include "args.inc"
%include "fmt.inc"

section .text
global main

proc main
    args_init_main              ; first: argc, argv, envp still in rdi, rsi, rdx
    arg 1
    .if rax == 0
        print "usage: argsmain NAME\n"
        return 1
    .endif
    mov rbx, rax
    env_get "USER"
    print "hello %s (USER is %s)\n", rbx, rax
    return 0
endproc
```
```text
$ USER=ted ./build/argsmain world
hello world (USER is ted)
$ ./build/argsmain
usage: argsmain NAME
```

## Notes
- `proc main` stores its own named arguments only if you name them (`proc main, argc, argv`); `args_init_main` works either way, as long as nothing has changed `rdi`, `rsi`, `rdx` before it. [[proc]]'s prologue does not touch them.
- In a `_start` program use [[args_init]]: there `argc` is on the stack, not in `rdi`.
- libc keeps its own copy of the environment (`environ`, `getenv`). [[env_get]] reads the array as it was at startup; changes made later with C's `setenv` are not seen.

## Under the hood
```nasm
    call nk_args_init_main       ; stores edi (sign-extended), rsi, rdx
```

## See also
- [[args_init]], [[arg]], [[env_get]]
- [[Program Entry - _start vs main]]
