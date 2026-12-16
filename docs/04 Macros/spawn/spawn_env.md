---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# spawn_env

Choose the environment (the `NAME=value` list) that every program started afterwards gets. 0 goes back to the default: your own environment.

## Syntax
```nasm
spawn_env ENVP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ENVP` | address of an array of pointers to `"NAME=value"` strings, ending with a 0 pointer; or 0 | label, register, `qword [mem]`, 0 |

## Result
- `rax` = 0. Nothing is copied: the array must stay valid while you start programs.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; spawn_env.asm - choose the environment the children get
%include "spawn.inc"
%include "fmt.inc"

def_argv show_env, "env"
def_argv show_lang, "printenv", "LANG"

section .data
my_env: dq env_lang, env_greet, 0
env_lang:  db "LANG=C", 0
env_greet: db "GREETING=hello", 0

section .text
global _start
_start:
    spawn_env my_env
    print_lit "--- the whole environment of the child:", 10
    run show_env
    spawn_env 0                     ; back to our own environment
    print_lit "--- ours again, LANG is:", 10
    run show_lang
    sys_exit 0
```
```text
--- the whole environment of the child:
LANG=C
GREETING=hello
--- ours again, LANG is:
en_GB.UTF-8
```

## Notes
- **The default environment** is the one your program was started with: the array [[args_init]] / [[args_init_main]] recorded if you called it, otherwise it is read once from `/proc/self/environ` (the same content). See [[spawn.inc#The environment]].
- The `PATH` searched for programs without a `/` is the one **in this environment**. An environment without `PATH` gets `/usr/local/bin:/bin:/usr/bin`.
- To add one variable to your own environment, build a new array: copy the pointers from `nk_envp` (recorded by [[args_init]]), add yours, end with 0.
- An empty environment (`dq 0`) is allowed, but most programs expect at least `PATH`, `HOME` and `LANG`.
- In a libc program, `setenv` changes libc's `environ`, not what `spawn.inc` uses: pass `environ` explicitly with `spawn_env` (`extern environ` ... `spawn_env qword [environ]`).

## Under the hood
```nasm
    push ENVP
    pop rdi
    call nk_spawn_env    ; stores it; nk_spawn_io uses it when it is not 0
```

## See also
- [[env_get]], [[args_init]]
- [[spawn.inc]]
